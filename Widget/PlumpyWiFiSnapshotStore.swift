import Foundation

// Every invocation reads the durable snapshot, not an in-memory defaults cache.
// The old defaults key is retained as a migration fallback and mirror.
struct PlumpyWiFiSnapshotStore {
    let url: URL
    let defaults: UserDefaults
    let key: String

    func read() -> Bool {
        if let data = try? Data(contentsOf: url), data.count == 1,
           let byte = data.first, byte == 0 || byte == 1 {
            return byte == 1
        }
        return defaults.bool(forKey: key)
    }

    func write(_ value: Bool) {
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(),
                                                    withIntermediateDirectories: true)
            try Data([value ? 1 : 0]).write(to: url, options: .atomic)
        } catch {
            // Ensure the fallback is not masked by an older snapshot.
            try? FileManager.default.removeItem(at: url)
        }
        defaults.set(value, forKey: key)
    }
}
