import Darwin
import WebKit

/// The memory a process holds, the figure Activity Monitor shows. WebKit's processes are this user's, so they can
/// be asked about too.
enum Footprint {
    static func of(_ process: Int) -> Int {
        var info = rusage_info_v4()
        let answered = withUnsafeMutablePointer(to: &info) { pointer in
            pointer.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) {
                proc_pid_rusage(pid_t(process), RUSAGE_INFO_V4, $0)
            }
        }
        return answered == 0 ? Int(info.ri_phys_footprint) : 0
    }

    /// A process number WebKit does not make public; nil if a later macOS drops it.
    @MainActor static func process(_ name: String, of object: NSObject) -> Int? {
        guard object.responds(to: NSSelectorFromString(name)), let id = object.value(forKey: name) as? Int else {
            return nil
        }
        return id == 0 ? nil : id
    }
}
