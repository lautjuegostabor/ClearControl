import Foundation

@main
struct PlumpyStateTests {
    static func main() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let suite = "ClearControl.Tests." + UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { try? FileManager.default.removeItem(at: directory); defaults.removePersistentDomain(forName: suite) }
        let key = "state"
        let url = directory.appendingPathComponent("state")
        let a = PlumpyWiFiSnapshotStore(url: url, defaults: defaults, key: key)
        let b = PlumpyWiFiSnapshotStore(url: url, defaults: UserDefaults(suiteName: suite)!, key: key)
        precondition(!a.read())
        defaults.set(true, forKey: key)
        precondition(a.read(), "Migration failed")
        a.write(false)
        precondition(!b.read(), "False did not propagate")
        b.write(true)
        precondition(a.read(), "True did not propagate")
        defaults.set(false, forKey: key)
        precondition(a.read(), "Stale preferences overrode durable state")
        try Data([255]).write(to: url, options: .atomic)
        precondition(!a.read(), "Invalid snapshot must use fallback")
        print("Plumpy snapshot: all checks passed")
    }
}
