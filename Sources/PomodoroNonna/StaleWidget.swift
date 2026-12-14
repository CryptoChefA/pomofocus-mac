import Darwin
import Foundation
import WidgetKit

/// macOS keeps the widget's process alive for days, so after an update the old one is often
/// still running. Everything it draws is then refused ("Bundle version did not match") and
/// the widget freezes. Ending it once after each update lets macOS start the new one.
enum StaleWidget {
    static let processName = "PomofocusWidgetExtension"
    private static let key = "widgetRestartedForBuild"

    @MainActor static func restartAfterUpdate() async {
        let defaults = UserDefaults.standard
        guard let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String,
              defaults.string(forKey: key) != build else { return }
        defaults.set(build, forKey: key)
        let ended = end(processName)
        guard ended > 0 else { return }
        // macOS notices the old one has gone, then starts the new one to draw this.
        try? await Task.sleep(for: .seconds(2))
        WidgetCenter.shared.reloadAllTimelines()
    }

    /// Ends this user's processes with exactly this name. Returns how many.
    @discardableResult
    static func end(_ name: String) -> Int {
        processes(named: name).filter { kill($0, SIGTERM) == 0 }.count
    }

    static func processes(named name: String) -> [pid_t] {
        var pids = [pid_t](repeating: 0, count: Int(proc_listpids(UInt32(PROC_UID_ONLY), getuid(), nil, 0)) / MemoryLayout<pid_t>.size + 64)
        let bytes = proc_listpids(UInt32(PROC_UID_ONLY), getuid(), &pids, Int32(pids.count * MemoryLayout<pid_t>.size))
        return pids.prefix(max(0, Int(bytes)) / MemoryLayout<pid_t>.size).filter { pid in
            var buffer = [CChar](repeating: 0, count: 256)
            return pid > 0 && proc_name(pid, &buffer, UInt32(buffer.count)) > 0 && String(cString: buffer) == name
        }
    }
}
