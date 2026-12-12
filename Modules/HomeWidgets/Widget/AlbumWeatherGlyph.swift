import Foundation

// Preserve the user's explicit choices even when the WMO cache groups them.
enum AlbumWeatherGlyph {
    static func asset(condition: String?, code: Int?, day: Bool) -> String? {
        if let condition {
            let s = condition.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "es_AR")).lowercased().filter { $0.isLetter || $0.isNumber }
            func has(_ words: String...) -> Bool { words.contains { s.contains($0) } }
            if has("hurricane","huracan","tropicalstorm","tormentatropical","dust","polvo","sandstorm","tormentadearena") { return "duststorm" }
            if has("hail","granizo") { return "blowing-snow" }
            if has("strongstorm","severethunder","tormentafuerte","tormentassever","tormentaintensa","tormentasfuertes") { return "rainfall" }
            if has("isolatedthunder","scatteredthunder","tormentasaislad","tormentaaislad","tormentasdispers","tormentadispers") { return "wet" }
            if has("sunshower","sunrain","lluviaconsol","chubascoscons","chubascoconsol") { return "rain-cloud" }
            if has("heavyrain","lluviaintens","lluviafuerte","lluviasintens","lluviasfuertes","torrential","torrencial") { return "rainfall" }
            if has("freezingdrizzle","lloviznahelada","lloviznacongel","drizzle","llovizna") { return "moderate-rain" }
            if has("freezingrain","lluviahelada","lluviacongel") { return "rainfall" }
            if has("blizzard","blowingsnow","ventisca","nievellevad","nievesoplada","nievelevantada") { return "blowing-snow" }
            if has("sleet","wintrymix","aguanieve","mezclainvernal") { return "blowing-snow" }
            if has("snow","flurries","nieve","nevada","frioextremo","friointenso","frigid") { return "snow-storm" }
            if has("thunder","tormenta","electrica") { return "cloud-lightning" }
            if has("rain","lluv","shower","chubasc","chaparr") { return "heavy-rain" }
            if has("fog","haze","mist","smok","niebla","neblina","bruma","humo","calima") { return "fog" }
            if has("breezy","brisa","wind","viento","ventoso") { return day ? "windy-weather" : "night-wind" }
            if has("partlycloud","partiallycloud","parcial") { return day ? "cloud" : "night" }
            if has("mayormentenubl","mostlycloud","mostlyovercast") { return day ? "clouds" : "night" }
            if has("hot","calor") { return "sun" }
            if has("mostlyclear","mostlysunny","mayormentedespej","mayormentesolead","clear","sunny","despejad","solead") { return day ? "sun" : "moon-and-stars" }
            if has("cloud","overcast","nublad","nubos","cubierto") { return "clouds" }
        }
        guard let code else { return nil }
        switch code {
        case 0, 1: return day ? "sun" : "moon-and-stars"
        case 2: return day ? "cloud" : "night"
        case 3: return "clouds"
        case 45, 48: return "fog"
        case 51...57: return "moderate-rain"
        case 61, 63, 80, 81: return "heavy-rain"
        case 65, 66, 67, 82: return "rainfall"
        case 71, 73, 75, 77, 85, 86: return "snow-storm"
        case 95: return "cloud-lightning"
        case 96, 99: return "blowing-snow"
        default: return nil
        }
    }
}
