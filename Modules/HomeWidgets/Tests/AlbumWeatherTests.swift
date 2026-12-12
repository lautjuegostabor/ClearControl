import Foundation
@main
struct AlbumWeatherTests {
    static func main() {
        let cases: [(String,String)] = [
            ("Rain", "heavy-rain"), ("Lluvia", "heavy-rain"),
            ("Sun Showers","rain-cloud"), ("Lluvia con sol","rain-cloud"),
            ("Heavy Rain","rainfall"), ("Lluvia intensa","rainfall"),
            ("Isolated Thunderstorms","wet"), ("Tormentas aisladas","wet"),
            ("Scattered Thunderstorms","wet"), ("Tormentas dispersas","wet"),
            ("Strong Storms","rainfall"), ("Tormenta fuerte","rainfall"),
            ("Hail","blowing-snow"), ("Granizo","blowing-snow"),
            ("Hurricane","duststorm"), ("Huracán","duststorm"),
            ("Tropical Storm","duststorm"), ("Blowing Snow","blowing-snow"),
            ("Snow","snow-storm"), ("Freezing Drizzle","moderate-rain"),
            ("Clear","sun"), ("Cloudy","clouds"), ("Fog","fog"),
            ("Thunderstorms","cloud-lightning"), ("Windy","windy-weather"),
            ("Blizzard","blowing-snow"), ("Blowing Dust","duststorm"), ("Breezy","windy-weather"),
            ("Drizzle","moderate-rain"), ("Flurries","snow-storm"), ("Foggy","fog"),
            ("Frigid","snow-storm"), ("Haze","fog"), ("Heavy Snow","snow-storm"), ("Hot","sun"),
            ("Mostly Clear","sun"), ("Mostly Cloudy","clouds"), ("Partly Cloudy","cloud"),
            ("Sleet","blowing-snow"), ("Smoky","fog"), ("Sun Flurries","snow-storm"),
            ("Wintry Mix","blowing-snow"), ("Freezing Rain","rainfall"),
            ("Tormenta de nieve","snow-storm"), ("Nieve levantada por viento","blowing-snow")
        ]
        for (state,expected) in cases {
            precondition(AlbumWeatherGlyph.asset(condition: state, code: 95, day: true) == expected, state)
        }
        precondition(AlbumWeatherGlyph.asset(condition: "Clear", code: 0, day: false) == "moon-and-stars")
        precondition(AlbumWeatherGlyph.asset(condition: nil, code: 65, day: true) == "rainfall")
        precondition(AlbumWeatherGlyph.asset(condition: nil, code: nil, day: true) == nil)
        for count in [1, 2, 3, 4, 17, 64, 301] {
            for shuffled in [false,true] {
                let selected = (0..<count).map { AlbumSchedule.index(slot: $0 + 9876, count: count, shuffled: shuffled, albumID: "test-album") }
                precondition(Set(selected).count == count)
                precondition(selected.allSatisfy { (0..<count).contains($0) })
                if count > 1 {
                    precondition(AlbumSchedule.index(slot: 9876 + count, count: count, shuffled: shuffled, albumID: "test-album") != selected.last!)
                }
            }
        }
        let date = Date(timeIntervalSince1970: 1801)
        precondition(AlbumSchedule.slot(date, seconds: 1800) == 1)
        precondition(AlbumSchedule.nextDate(date, seconds: 1800).timeIntervalSince1970 == 3600)
        print("Album weather and rotation mappings passed")
    }
}
