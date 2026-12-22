//creato da Andrea Piani - 22/12/26 - https://www.andreapiani.com - FirstStation.swift
//  Talky (iOS e Mac)
//
//  Quale radio parte a chi non ne ha mai ascoltata una. Fino alla 4.3.2 era
//  RTL 102.5 per tutti, in italiano anche a Taiwan e negli Stati Uniti.

nonisolated enum FirstStation {
    /// Musica senza confini, su server che rispondono da tutto il mondo:
    /// SomaFM Groove Salad, Heart 70s, 181.fm Oldies.
    static let anywhere = [332, 330, 213]

    /// Paesi senza una radio gratuita loro, ma con una nella loro lingua o di
    /// casa loro: Los 40 e il reggaeton per l'America Latina, il samba in Brasile.
    private static let kindred: [String: [Int]] = {
        var map = ["Brasile": [226]]
        for country in ["Messico", "Colombia", "Cile", "Perù", "Uruguay", "Cuba", "Venezuela"] {
            map[country] = [27, 225]
        }
        return map
    }()

    /// Le stazioni da provare, in ordine: due del Paese, poi quelle affini, poi
    /// quelle buone ovunque. Solo fra le gratuite: la prima radio non puo'
    /// finire sulla pagina di Talky Pro.
    static func candidates(country: String, free: [(id: Int, country: String)]) -> [Int] {
        let playable = Set(free.map(\.id))
        let home = free.filter { $0.country == country }.map(\.id).prefix(2)
        var seen = Set<Int>()
        return (home + (kindred[country] ?? []) + anywhere).filter { playable.contains($0) && seen.insert($0).inserted }
    }
}
