import AppKit
import KokloCore
import Observation
import WebKit

/// Files being saved to the Downloads folder.
@MainActor @Observable
final class Downloads: NSObject, WKDownloadDelegate {
    struct Running: Identifiable {
        let id: Int64
        var name: String
        var received: Int64
        var expected: Int64
    }

    /// One just saved, shown for a moment in the sidebar.
    struct Done: Identifiable {
        let id: Int64
        var name: String
        var file: URL
    }

    private(set) var running: [Running] = []
    private(set) var finished: [Done] = []
    private(set) var changes = 0

    @ObservationIgnored private let store: Store
    @ObservationIgnored let folder: URL
    @ObservationIgnored private var active: [ObjectIdentifier: Job] = [:]
    /// Downloads started from a private window are not written down.
    @ObservationIgnored private var unrecorded: Set<ObjectIdentifier> = []
    @ObservationIgnored private var nextUnrecorded: Int64 = -1

    private struct Job {
        var download: WKDownload
        var id: Int64
        var file: URL
        var watch: NSKeyValueObservation?
    }

    init(store: Store, folder: URL) {
        self.store = store
        self.folder = folder
        super.init()
    }

    func take(_ download: WKDownload, isPrivate: Bool) {
        download.delegate = self
        if isPrivate { unrecorded.insert(ObjectIdentifier(download)) }
        // Held until it has a destination, or WebKit drops it.
        active[ObjectIdentifier(download)] = Job(download: download, id: 0, file: folder)
    }

    func download(
        _ download: WKDownload, decideDestinationUsing response: URLResponse, suggestedFilename: String
    ) async -> URL? {
        let key = ObjectIdentifier(download)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let name = FileNames.free(suggestedFilename) { candidate in
            FileManager.default.fileExists(atPath: folder.appending(path: candidate).path)
                || active.values.contains { $0.file.lastPathComponent == candidate }
        }
        let file = folder.appending(path: name)
        let source = download.originalRequest?.url ?? response.url ?? file
        var id = nextUnrecorded
        if unrecorded.contains(key) {
            nextUnrecorded -= 1
        } else {
            id = (try? store.addDownload(name: name, path: file.path, url: source)) ?? nextUnrecorded
        }
        let progress = download.progress
        let number = id
        let watch = progress.observe(\.completedUnitCount) { [weak self] progress, _ in
            let received = progress.completedUnitCount
            let expected = progress.totalUnitCount
            Task { @MainActor in self?.update(number, received: received, expected: expected) }
        }
        active[key] = Job(download: download, id: id, file: file, watch: watch)
        running.append(Running(id: id, name: name, received: 0, expected: max(0, response.expectedContentLength)))
        changes += 1
        return file
    }

    private func update(_ id: Int64, received: Int64, expected: Int64) {
        guard let index = running.firstIndex(where: { $0.id == id }) else { return }
        running[index].received = received
        if expected > 0 { running[index].expected = expected }
    }

    func downloadDidFinish(_ download: WKDownload) {
        guard let job = end(download) else { return }
        let size = (try? FileManager.default.attributesOfItem(atPath: job.file.path)[.size] as? Int64) ?? 0
        if job.id > 0 { try? store.finishDownload(job.id, bytes: size) }
        changes += 1
        finished.append(Done(id: job.id, name: job.file.lastPathComponent, file: job.file))
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(12))
            self?.dismiss(job.id)
        }
        // The Downloads stack in the Dock bounces, as with Safari.
        DistributedNotificationCenter.default().post(
            name: Notification.Name("com.apple.DownloadFileFinished"), object: job.file.path)
    }

    func download(_ download: WKDownload, didFailWithError error: any Error, resumeData: Data?) {
        guard let job = end(download) else { return }
        if job.id > 0 { try? store.removeDownload(job.id) }
        try? FileManager.default.removeItem(at: job.file)
        changes += 1
    }

    private func end(_ download: WKDownload) -> Job? {
        let key = ObjectIdentifier(download)
        unrecorded.remove(key)
        guard let job = active.removeValue(forKey: key) else { return nil }
        running.removeAll { $0.id == job.id }
        return job
    }

    #if DEBUG
        /// Pictures show one on its way and one just saved.
        func stage() {
            running = [Running(id: -90, name: "mapa-do-parque.pdf", received: 640, expected: 1000)]
            finished = [Done(id: -91, name: "roteiro-da-travessia.pdf", file: folder)]
        }

        func unstage() {
            running = []
            finished = []
        }
    #endif

    func dismiss(_ id: Int64) {
        finished.removeAll { $0.id == id }
    }

    func cancel(_ id: Int64) {
        guard let job = active.values.first(where: { $0.id == id }) else { return }
        job.download.cancel { _ in }
        download(job.download, didFailWithError: CocoaError(.userCancelled), resumeData: nil)
    }
}
