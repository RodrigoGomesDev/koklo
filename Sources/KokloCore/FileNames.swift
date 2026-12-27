import Foundation

public enum FileNames {
    /// A safe name for a downloaded file: no folders, no hidden files, and "relatorio 2.pdf" instead of writing
    /// over an existing "relatorio.pdf".
    public static func free(_ suggested: String, taken: (String) -> Bool) -> String {
        let last = suggested.split(whereSeparator: { $0 == "/" || $0 == "\\" || $0 == ":" }).last.map(String.init) ?? ""
        var clean = String(last.unicodeScalars.filter { !["Cc", "Cf"].contains(category($0)) })
        while clean.hasPrefix(".") { clean.removeFirst() }
        clean = clean.trimmingCharacters(in: .whitespaces)
        if clean.isEmpty { clean = "arquivo" }
        if clean.utf8.count > 200 {
            let ending = (clean as NSString).pathExtension.prefix(12)
            var stem = (clean as NSString).deletingPathExtension
            while stem.utf8.count > 180 { stem.removeLast() }
            clean = ending.isEmpty ? stem : "\(stem).\(ending)"
        }
        guard taken(clean) else { return clean }
        let ending = (clean as NSString).pathExtension
        let stem = (clean as NSString).deletingPathExtension
        var number = 2
        while true {
            let candidate = ending.isEmpty ? "\(stem) \(number)" : "\(stem) \(number).\(ending)"
            if !taken(candidate) { return candidate }
            number += 1
        }
    }

    private static func category(_ scalar: Unicode.Scalar) -> String {
        switch scalar.properties.generalCategory {
        case .control: "Cc"
        case .format: "Cf"
        default: ""
        }
    }

    /// "4,1 MB" in the way the guide writes sizes.
    public static func size(_ bytes: Int64) -> String {
        if bytes < 1_000 { return "\(bytes) bytes" }
        if bytes < 1_000_000 { return "\(bytes / 1_000) KB" }
        let value = Double(bytes) / (bytes < 1_000_000_000 ? 1_000_000 : 1_000_000_000)
        let unit = bytes < 1_000_000_000 ? "MB" : "GB"
        return String(format: "%.1f %@", value, unit).replacingOccurrences(of: ".", with: ",")
    }
}
