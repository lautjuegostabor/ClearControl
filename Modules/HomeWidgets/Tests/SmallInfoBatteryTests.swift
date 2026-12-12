import Foundation

@main struct SmallInfoBatteryTests {
    static func main() {
        assert(SmallInfoBatteryPolicy.level(-1) == nil)
        assert(SmallInfoBatteryPolicy.level(.nan) == nil)
        assert(SmallInfoBatteryPolicy.level(0.89) == 89)
        assert(SmallInfoBatteryPolicy.level(1) == 100)
        for n in 0...100 {
            assert(SmallInfoBatteryPolicy.state(level: n, plugged: true, lowPower: true) == .charging)
            assert(SmallInfoBatteryPolicy.state(level: n, plugged: false, lowPower: true) == .saving)
            assert(SmallInfoBatteryPolicy.state(level: n, plugged: false, lowPower: false) == (n <= 10 ? .critical : .normal))
        }
        assert(SmallInfoBatteryPolicy.state(level: nil, plugged: nil, lowPower: false) == .unknown)
        assert(SmallInfoBatteryPolicy.state(level: nil, plugged: true, lowPower: false) == .charging)
        let now = Date(timeIntervalSince1970: 10_000)
        let disconnected = SmallInfoBatteryEvent(connected: false, at: now)
        let connected = SmallInfoBatteryEvent(connected: true, at: now)
        assert(SmallInfoBatteryPolicy.resolve(native: true, event: disconnected, at: now) == true)
        assert(SmallInfoBatteryPolicy.resolve(native: false, event: connected, at: now) == false)
        assert(SmallInfoBatteryPolicy.resolve(native: true, event: disconnected, at: now.addingTimeInterval(121)) == true)
        assert(SmallInfoBatteryPolicy.resolve(native: nil, event: connected, at: now.addingTimeInterval(120)) == true)
        assert(SmallInfoBatteryPolicy.resolve(native: nil, event: connected, at: now.addingTimeInterval(121)) == nil)
        assert(SmallInfoBatteryPolicy.resolve(native: nil, event: connected, at: now.addingTimeInterval(-1)) == nil)
        assert(SmallInfoBatteryPolicy.resolve(native: nil, event: nil, at: now) == nil)
        assert(SmallInfoBatteryPolicy.resolve(native: nil, event: disconnected, at: now) == false)
        assert(SmallInfoBatteryPolicy.level(0.58) == 58)
        let suite = "hello.battery.test." + UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        try! SmallInfoBatteryEventStore.save(connected, defaults: defaults)
        assert(SmallInfoBatteryEventStore.read(defaults: defaults) == connected)
        try! SmallInfoBatteryEventStore.save(disconnected, defaults: defaults)
        assert(SmallInfoBatteryEventStore.read(defaults: defaults) == disconnected)
        print("305 state cases, 5 level cases, 8 event-resolution cases and 2 persistence checks passed")
    }
}
