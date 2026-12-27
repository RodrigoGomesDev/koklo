import Foundation

/// The searchbr query engine, ported from its TypeScript (`packages/core`): it reads the index files that
/// searchbr builds and answers on this Mac. Format version 2. Nothing is sent anywhere.
public final class Searchbr: Sendable {
    public struct Result: Equatable, Sendable {
        public var url: URL
        public var title: String
        public var snippet: String
        /// Words plus links.
        public var score: Double
        public var linkingSites: Int
        public var why: [Term]
    }

    /// Where one word of the query was found in a result.
    public struct Term: Equatable, Sendable {
        public var word: String
        public var inTitle: Bool
        public var inHeadings: Bool
        public var inBody: Bool
        /// Used by other sites when they link to the page.
        public var inLinks: Bool
    }

    public struct Outcome: Equatable, Sendable {
        public var terms: [String]
        public var matched: Int
        public var results: [Result]
    }

    public struct IndexError: Error, CustomStringConvertible {
        public let description: String
    }

    private struct Manifest: Decodable {
        struct Bm25: Decodable { var k1: Double }
        struct Ranking: Decodable { var links: Double; var rerank: Int }
        var format: Int
        var docs: Int
        var bm25: Bm25
        var ranking: Ranking?
    }

    private struct Posting {
        var doc: Int
        var tf: (title: Int, headings: Int, body: Int, anchor: Int)
        var wtf: Double
    }

    private static let header = 8
    private static let docBytes = 24
    private static let scale = 64.0

    private let manifest: Manifest
    private let lex: [(first: [UInt16], offset: Int, length: Int)]
    private let terms: Data
    private let postings: Data
    private let docs: Data
    private let ranks: Data
    private let snippets: Data

    public var pageCount: Int { manifest.docs }

    /// The folder with `manifest.json` and the six `.bin` files. Big files are mapped, not read into memory.
    public init(folder: URL) throws {
        func file(_ name: String) throws -> Data {
            try Data(contentsOf: folder.appending(path: name), options: .mappedIfSafe)
        }
        manifest = try JSONDecoder().decode(Manifest.self, from: file("manifest.json"))
        guard manifest.format == 2 else { throw IndexError(description: "index format \(manifest.format)") }
        let lexData = try file("lex.bin")
        try Self.check(lexData, "lex.bin")
        var reader = ByteReader(lexData, at: Self.header)
        let blocks = try reader.varint()
        lex = try (0..<blocks).map { _ in
            let first = try reader.string()
            return (Array(first.utf16), try reader.varint(), try reader.varint())
        }
        terms = try file("terms.bin")
        postings = try file("post.bin")
        docs = try file("docs.bin")
        snippets = try file("snip.bin")
        let rankData = try file("rank.bin")
        try Self.check(rankData, "rank.bin")
        ranks = rankData
    }

    private static func check(_ data: Data, _ name: String) throws {
        guard data.count >= header, data.prefix(4) == Data("SBR1".utf8) else {
            throw IndexError(description: "\(name) is not a searchbr file")
        }
    }

    // MARK: - Words, exactly as the index builder cuts them

    private static func isMark(_ scalar: Unicode.Scalar) -> Bool {
        switch scalar.properties.generalCategory {
        case .nonspacingMark, .spacingMark, .enclosingMark: true
        default: false
        }
    }

    private static func isWordScalar(_ scalar: Unicode.Scalar) -> Bool {
        switch scalar.properties.generalCategory {
        case .uppercaseLetter, .lowercaseLetter, .titlecaseLetter, .modifierLetter, .otherLetter, .decimalNumber,
            .letterNumber, .otherNumber:
            true
        default: false
        }
    }

    /// Accent and case folding.
    public static func fold(_ text: String) -> String {
        func once(_ input: String) -> String {
            var out = String.UnicodeScalarView()
            for scalar in input.decomposedStringWithCompatibilityMapping.unicodeScalars where !isMark(scalar) {
                out.append(scalar)
            }
            return String(out).lowercased()
        }
        return once(once(text))
    }

    public static func tokenize(_ text: String) -> [String] {
        var words: [String] = []
        var current = String.UnicodeScalarView()
        func close() {
            if !current.isEmpty {
                let word = String(current)
                if word.utf16.count <= 64 { words.append(word) }
                current = String.UnicodeScalarView()
            }
        }
        for scalar in fold(text).unicodeScalars {
            if isWordScalar(scalar) { current.append(scalar) } else { close() }
        }
        close()
        return words
    }

    private static let stopwords: Set<String> = Set(
        ("a o as os um uma uns umas de da do das dos d em na no nas nos num numa e ou que se ao aos para pra por pelo "
            + "pela pelos pelas com sem sob sobre entre ate apos como mais mas muito ja nao sim seu sua seus suas ele "
            + "ela eles elas isso isto esse essa este esta aquele aquela lhe me te nos vos foi ser era tem ter ha the "
            + "of and to in for on is are").split(separator: " ").map(String.init))

    /// Query words without repeats; very common words are dropped unless there is nothing else.
    public static func queryTerms(_ query: String) -> [String] {
        var seen: Set<String> = []
        let all = tokenize(query).filter { seen.insert($0).inserted }
        let content = all.filter { !stopwords.contains($0) }
        return content.isEmpty ? all : content
    }

    // MARK: - Search

    private func entry(for term: String) throws -> (df: Int, offset: Int, length: Int)? {
        // The index is sorted the way JavaScript compares text, by UTF-16 units.
        let key = Array(term.utf16)
        var low = 0
        var high = lex.count - 1
        var found = -1
        while low <= high {
            let middle = (low + high) / 2
            if !key.lexicographicallyPrecedes(lex[middle].first) {
                found = middle
                low = middle + 1
            } else {
                high = middle - 1
            }
        }
        guard found >= 0 else { return nil }
        var reader = ByteReader(try slice(terms, lex[found].offset, lex[found].length), at: 0)
        var previous: [UInt8] = []
        let wanted = Array(term.utf8)
        for _ in 0..<(try reader.varint()) {
            let shared = try reader.varint()
            let suffix = try reader.bytes(try reader.varint())
            guard shared <= previous.count else { throw IndexError(description: "broken term block") }
            previous = Array(previous.prefix(shared)) + suffix
            let entry = (df: try reader.varint(), offset: try reader.varint(), length: try reader.varint())
            if previous == wanted { return entry }
        }
        return nil
    }

    private func slice(_ data: Data, _ offset: Int, _ length: Int) throws -> Data {
        guard offset >= 0, length >= 0, offset + length <= data.count else {
            throw IndexError(description: "read past the end of an index file")
        }
        let start = data.startIndex + offset
        return data.subdata(in: start..<start + length)
    }

    private func linkRank(_ doc: Int) -> Double {
        let index = Self.header + doc
        return index < ranks.count ? Double(ranks[ranks.startIndex + index]) / 255 : 0
    }

    /// The best `count` pages, at most `perSite` from one host.
    public func search(_ query: String, count: Int = 10, perSite: Int = 2) throws -> Outcome {
        let words = Self.queryTerms(query)
        var lists: [(word: String, df: Int, postings: [Int: Posting])] = []
        var scores: [Int: Double] = [:]
        for word in words {
            guard let entry = try entry(for: word) else { continue }
            var reader = ByteReader(try slice(postings, entry.offset, entry.length), at: 0)
            var doc = 0
            var found: [Int: Posting] = [:]
            found.reserveCapacity(entry.df)
            let idf = log(1 + (Double(manifest.docs - entry.df) + 0.5) / (Double(entry.df) + 0.5))
            for _ in 0..<entry.df {
                doc += try reader.varint()
                let tf = (try reader.varint(), try reader.varint(), try reader.varint(), try reader.varint())
                let wtf = Double(try reader.u16()) / Self.scale
                found[doc] = Posting(doc: doc, tf: tf, wtf: wtf)
                let k1 = manifest.bm25.k1
                scores[doc, default: 0] += wtf <= 0 ? 0 : (idf * wtf * (k1 + 1)) / (k1 + wtf)
            }
            lists.append((word, entry.df, found))
        }

        // Words choose the candidates; the best of them by words then get the links added.
        let byWords = scores.sorted { $0.value != $1.value ? $0.value > $1.value : $0.key < $1.key }
        let best = byWords.first?.value ?? 0
        let links = manifest.ranking?.links ?? 0.1
        let rerank = manifest.ranking?.rerank ?? 200
        func total(_ pair: (key: Int, value: Double)) -> (doc: Int, score: Double) {
            (pair.key, pair.value + links * linkRank(pair.key) * best)
        }
        let head = byWords.prefix(rerank).map(total).sorted {
            $0.score != $1.score ? $0.score > $1.score : $0.doc < $1.doc
        }
        let ranked = head + byWords.dropFirst(rerank).map(total)

        var results: [Result] = []
        var hosts: [String: Int] = [:]
        var titles: Set<String> = []
        for (doc, score) in ranked {
            if results.count >= count { break }
            var record = ByteReader(try slice(docs, Self.header + doc * Self.docBytes, Self.docBytes), at: 0)
            let snipOffset = Int(try record.u32())
            let snipLength = Int(try record.u32())
            record.skip(2 + 2 + 4 + 2)
            let linkingSites = Int(try record.u16())
            var snip = ByteReader(try slice(snippets, snipOffset, snipLength), at: 0)
            let address = try snip.string()
            let title = try snip.string()
            let total = try snip.varint()
            let sentences = try (0..<total).map { _ in try snip.string() }
            guard let url = URL(string: address), ["http", "https"].contains(url.scheme ?? "") else { continue }
            let host = url.host() ?? address
            if hosts[host, default: 0] >= perSite { continue }
            // A second page of a site with the same title is a copy.
            if !titles.insert(host + "\u{0}" + Self.tokenize(title).joined(separator: " ")).inserted { continue }
            hosts[host, default: 0] += 1
            results.append(
                Result(
                    url: url, title: title, snippet: Self.pick(sentences, words), score: score,
                    linkingSites: linkingSites,
                    why: lists.compactMap { list in
                        list.postings[doc].map {
                            Term(
                                word: list.word, inTitle: $0.tf.title > 0, inHeadings: $0.tf.headings > 0,
                                inBody: $0.tf.body > 0, inLinks: $0.tf.anchor > 0)
                        }
                    }))
        }
        return Outcome(terms: words, matched: scores.count, results: results)
    }

    /// The stored sentence with the most query words; the earlier one on a tie.
    private static func pick(_ sentences: [String], _ words: [String]) -> String {
        var best = sentences.first ?? ""
        var most = -1
        for sentence in sentences {
            let present = Set(tokenize(sentence))
            let hits = words.filter(present.contains).count
            if hits > most {
                best = sentence
                most = hits
            }
        }
        return best
    }
}

/// Little-endian reader for the index files.
struct ByteReader {
    private let data: Data
    private var position: Int

    init(_ data: Data, at offset: Int) {
        self.data = data
        position = data.startIndex + offset
    }

    private mutating func byte() throws -> UInt8 {
        guard position < data.endIndex else { throw Searchbr.IndexError(description: "read past the end") }
        defer { position += 1 }
        return data[position]
    }

    mutating func varint() throws -> Int {
        var result = 0
        var shift = 0
        while true {
            let next = try byte()
            result |= Int(next & 0x7F) << shift
            if next < 0x80 { return result }
            shift += 7
            guard shift <= 56 else { throw Searchbr.IndexError(description: "number too long") }
        }
    }

    mutating func u16() throws -> UInt16 {
        let low = UInt16(try byte())
        return low | UInt16(try byte()) << 8
    }

    mutating func u32() throws -> UInt32 {
        let low = UInt32(try u16())
        return low | UInt32(try u16()) << 16
    }

    mutating func bytes(_ count: Int) throws -> [UInt8] {
        guard count >= 0, position + count <= data.endIndex else {
            throw Searchbr.IndexError(description: "read past the end")
        }
        defer { position += count }
        return Array(data[position..<position + count])
    }

    mutating func string() throws -> String {
        String(decoding: try bytes(try varint()), as: UTF8.self)
    }

    mutating func skip(_ count: Int) { position += count }
}
