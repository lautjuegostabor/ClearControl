import Foundation

// Pure rotation math, testable independently of WidgetKit and PhotoKit.
enum AlbumSchedule {
    static func slot(_ date: Date, seconds: TimeInterval) -> Int {
        Int(floor(date.timeIntervalSince1970 / seconds))
    }
    static func nextDate(_ date: Date, seconds: TimeInterval) -> Date {
        Date(timeIntervalSince1970: Double(slot(date, seconds: seconds) + 1) * seconds)
    }
    static func index(slot: Int, count: Int, shuffled: Bool, albumID: String) -> Int {
        guard count > 1 else { return 0 }
        let step = ((slot % count) + count) % count
        guard shuffled else { return step }
        var seed: UInt64 = 14695981039346656037
        for byte in albumID.utf8 { seed = (seed ^ UInt64(byte)) &* 1099511628211 }
        let offset = Int(seed % UInt64(count))
        var stride = Int((seed >> 16) % UInt64(count - 1)) + 1
        func gcd(_ a: Int, _ b: Int) -> Int {
            var x = a, y = b
            while y != 0 { let r = x % y; x = y; y = r }
            return x
        }
        while gcd(stride, count) != 1 { stride = stride % (count - 1) + 1 }
        return Int((Int64(step) * Int64(stride) + Int64(offset)) % Int64(count))
    }
}
