//creato da Andrea Piani - 12/07/25 - https://www.andreapiani.com - RadioManager.swift
//  WalkieTalkie
//
//  Created by Andrea Piani on 12/07/25.
//

import Foundation
import AVFoundation
import Combine
import MediaPlayer
#if os(iOS)
import UIKit
#else
import AppKit
#endif
import os.log

/// Qualità nominale dello stream — derivata dall'URL.
enum StreamQuality: String {
    case hls = "HLS"
    case aac = "AAC"
    case mp3 = "MP3"
    case unknown = "—"
}

struct RadioStation: Identifiable {
    let id: Int
    let name: String
    let country: String
    let frequency: String
    let streamURL: String
    let genre: String
    /// `true` se la stazione richiede Talky Pro. Stored (non computed) per consentire
    /// di aggiungere stazioni Free anche con id > 30 senza dover renumerare la lista
    /// (i preferiti utente sono memorizzati per id, renumerare li romperebbe).
    let isPro: Bool

    /// Init pubblico: se `isPro` è nil applica la regola storica `id > 30`,
    /// preservando il comportamento delle stazioni 1-135 esistenti.
    init(id: Int, name: String, country: String, frequency: String, streamURL: String, genre: String, isPro: Bool? = nil) {
        self.id = id
        self.name = name
        self.country = country
        self.frequency = frequency
        self.streamURL = streamURL
        self.genre = genre
        self.isPro = isPro ?? (id > 30)
    }

    /// Qualità inferita dall'URL (HLS > AAC > MP3 in affidabilità su iOS).
    var quality: StreamQuality {
        let lower = streamURL.lowercased()
        if lower.contains(".m3u8") || lower.contains("/playlist") { return .hls }
        if lower.contains(".aac") || lower.contains("aac") { return .aac }
        if lower.contains(".mp3") || lower.contains("mp3") { return .mp3 }
        return .unknown
    }

    /// Etichetta da mostrare quando la frequenza è "—" (stazioni internet senza FM reale).
    /// Mostra il genere in uppercase per riempire il display vintage.
    var displayLabel: String {
        if frequency == "—" || frequency.isEmpty {
            return genre.uppercased()
        }
        return frequency
    }

    /// Emoji bandiera del paese, derivata dal nome paese italiano.
    var flagEmoji: String { RadioStation.flagMap[country] ?? "🌍" }

    /// Il paese nella lingua di chi usa l'app. `country` resta il nome
    /// italiano, che fa da chiave per raggruppare e filtrare; il codice ISO
    /// si ricava dalla bandiera, cosi' l'elenco dei paesi resta uno solo.
    var countryName: String { RadioStation.countryName(for: country) }

    static func countryName(for country: String) -> String {
        guard let flag = flagMap[country] else { return country }
        let code = String(flag.unicodeScalars.compactMap { scalar -> Character? in
            guard (0x1F1E6...0x1F1FF).contains(scalar.value),
                  let letter = UnicodeScalar(scalar.value - 0x1F1E6 + 65) else { return nil }
            return Character(letter)
        })
        return Locale.current.localizedString(forRegionCode: code) ?? country
    }

    /// Le gratuite in cima: chi non ha Pro deve vedere subito che cosa puo'
    /// ascoltare del suo Paese, non una fila di lucchetti.
    static func freeFirst(_ stations: [RadioStation]) -> [RadioStation] {
        stations.sorted { ($0.isPro ? 1 : 0, $0.name) < ($1.isPro ? 1 : 0, $1.name) }
    }

    private static let flagMap: [String: String] = [
        "Italia": "🇮🇹", "Francia": "🇫🇷", "Germania": "🇩🇪", "UK": "🇬🇧",
        "Spagna": "🇪🇸", "USA": "🇺🇸", "Olanda": "🇳🇱", "Belgio": "🇧🇪",
        "Svizzera": "🇨🇭", "Austria": "🇦🇹", "Norvegia": "🇳🇴", "Danimarca": "🇩🇰",
        "Svezia": "🇸🇪", "Finlandia": "🇫🇮", "Islanda": "🇮🇸", "Polonia": "🇵🇱",
        "Rep. Ceca": "🇨🇿", "Slovacchia": "🇸🇰", "Slovenia": "🇸🇮", "Croazia": "🇭🇷",
        "Serbia": "🇷🇸", "Bulgaria": "🇧🇬", "Estonia": "🇪🇪", "Lettonia": "🇱🇻",
        "Lituania": "🇱🇹", "Ungheria": "🇭🇺", "Romania": "🇷🇴", "Ucraina": "🇺🇦",
        "Russia": "🇷🇺", "Grecia": "🇬🇷", "Turchia": "🇹🇷", "Israele": "🇮🇱", "Libano": "🇱🇧",
        "Portogallo": "🇵🇹", "Sud Africa": "🇿🇦", "Marocco": "🇲🇦", "Egitto": "🇪🇬",
        "Kenya": "🇰🇪", "Nigeria": "🇳🇬", "India": "🇮🇳", "Pakistan": "🇵🇰",
        "Corea del Sud": "🇰🇷", "Giappone": "🇯🇵", "Thailandia": "🇹🇭", "Indonesia": "🇮🇩", "Malesia": "🇲🇾",
        "Filippine": "🇵🇭", "Singapore": "🇸🇬", "Vietnam": "🇻🇳", "Nuova Zelanda": "🇳🇿",
        "Australia": "🇦🇺", "Messico": "🇲🇽", "Argentina": "🇦🇷", "Brasile": "🇧🇷",
        "Cile": "🇨🇱", "Colombia": "🇨🇴", "Costa Rica": "🇨🇷", "Ecuador": "🇪🇨", "Guatemala": "🇬🇹", "Panama": "🇵🇦", "Perù": "🇵🇪", "Uruguay": "🇺🇾",
        "Cuba": "🇨🇺", "Rep. Dominicana": "🇩🇴", "Hong Kong": "🇭🇰",
        "Irlanda": "🇮🇪", "Capo Verde": "🇨🇻", "Groenlandia": "🇬🇱", "Bermuda": "🇧🇲",
        "Giamaica": "🇯🇲", "Bahamas": "🇧🇸", "Trinidad": "🇹🇹", "Senegal": "🇸🇳",
        "Canada": "🇨🇦", "Cina": "🇨🇳", "Taiwan": "🇹🇼", "Arabia Saudita": "🇸🇦", "Emirati Arabi Uniti": "🇦🇪",
        "Venezuela": "🇻🇪", "Algeria": "🇩🇿", "Tunisia": "🇹🇳",
        "Honduras": "🇭🇳", "El Salvador": "🇸🇻", "Nicaragua": "🇳🇮", "Bolivia": "🇧🇴", "Paraguay": "🇵🇾",
        "Porto Rico": "🇵🇷", "Haiti": "🇭🇹", "Barbados": "🇧🇧", "Bangladesh": "🇧🇩",
        "Sri Lanka": "🇱🇰", "Nepal": "🇳🇵", "Iran": "🇮🇷", "Iraq": "🇮🇶", "Siria": "🇸🇾",
        "Giordania": "🇯🇴", "Kuwait": "🇰🇼", "Qatar": "🇶🇦", "Bahrein": "🇧🇭", "Oman": "🇴🇲",
        "Kazakistan": "🇰🇿", "Uzbekistan": "🇺🇿", "Georgia": "🇬🇪", "Armenia": "🇦🇲", "Azerbaigian": "🇦🇿",
        "Mongolia": "🇲🇳", "Cambogia": "🇰🇭", "Afghanistan": "🇦🇫", "Albania": "🇦🇱", "Bosnia ed Erzegovina": "🇧🇦",
        "Macedonia del Nord": "🇲🇰", "Montenegro": "🇲🇪", "Kosovo": "🇽🇰", "Moldavia": "🇲🇩", "Malta": "🇲🇹",
        "Cipro": "🇨🇾", "Lussemburgo": "🇱🇺", "Bielorussia": "🇧🇾", "Andorra": "🇦🇩", "Monaco": "🇲🇨",
        "Ghana": "🇬🇭", "Etiopia": "🇪🇹", "Costa d'Avorio": "🇨🇮", "Camerun": "🇨🇲", "Tanzania": "🇹🇿",
        "Uganda": "🇺🇬", "Congo": "🇨🇩", "Angola": "🇦🇴", "Mozambico": "🇲🇿", "Zimbabwe": "🇿🇼",
        "Madagascar": "🇲🇬", "Mauritius": "🇲🇺", "Libia": "🇱🇾", "Sudan": "🇸🇩", "Mali": "🇲🇱",
        "Burkina Faso": "🇧🇫", "Ruanda": "🇷🇼", "Riunione": "🇷🇪", "Fiji": "🇫🇯",
        "Internet": "🌐"
    ]
}

class RadioManager: NSObject, ObservableObject {
    static let shared = RadioManager()
    
    private var radioPlayer: AVPlayer?
    /// Controllo "ascolto vero" in sospeso, vedi `scheduleListenCheck`.
    private var listenCheck: DispatchWorkItem?
    private var silenceCheck: DispatchWorkItem?
    /// Pausa chiesta da chi ascolta, anche staccando le cuffie: finita una telefonata la radio non riparte da sola.
    private var pausedByHand = false
    /// Il player si e' fermato con un errore: un altro `play()` non lo riaccende.
    private var spent = false
    /// Da quando si sente la stazione, nil finche' non e' partita.
    private var heardSince: Date?
    private var rejoin: DispatchWorkItem?
    private var rejoins = 0
    /// Le radio ancora da provare per il primo ascolto (`playFirstStation`).
    private var waitingStations: [RadioStation] = []

    /// Le stazioni Pro si provano qualche minuto al giorno, come le bande dal vivo.
    private let proTaste = DailyAllowance(dayKey: "pro_station_day", usedKey: "pro_station_used")
    private var tasteClock: Timer?
    /// La stazione fermata a prova finita: si riprende se arriva Talky Pro.
    private var stationCutShort: RadioStation?
    private let logger = Logger.shared
    
    @Published var isPlaying = false
    @Published var currentStation: RadioStation?
    @Published var volume: Float = 0.5
    @Published var isBuffering = false
    /// Diventa `true` quando l'utente tenta di riprodurre una stazione Pro senza essere Pro.
    /// La UI dovrebbe osservare questo flag, mostrare il paywall e poi resettarlo a `false`.
    @Published var blockedByPaywall: Bool = false
    /// Il brano che lo stream dichiara adesso (ICY o ID3), se lo dichiara.
    @Published private(set) var trackTitle: String?

    // MARK: - Favorites & Recents (persisted in UserDefaults)
    @Published private(set) var favoriteStationIds: Set<Int> = []
    @Published private(set) var recentStationIds: [Int] = []

    private let favoritesKey = "talky_favorite_station_ids"
    private let recentsKey = "talky_recent_station_ids"
    private let lastStationKey = "talky_last_station_id"
    private let maxRecents = 10
    
    // Lista di stazioni radio internazionali — URL verificati live (maggio 2026).
    // Il flag Pro è esplicito per ogni stazione; la regola storica `id > 30` vale
    // come default per le prime 135 stazioni, le nuove specificano `isPro` esplicito.
    /// Le stazioni che l'app conosce. Quelle che non partono vanno a riposo
    /// da sole (StationHealth): l'elenco mostrato e' `radioStations`.
    let catalog: [RadioStation] = [
        // MARK: - Free (Italia + grandi broadcaster europei)
        // Italia
        RadioStation(id: 1, name: "RTL 102.5", country: "Italia", frequency: "102.5", streamURL: "https://dd782ed59e2a4e86aabf6fc508674b59.msvdn.net/audiostream/S97044836/tbbP8T1ZRPBL/playlist_audio.m3u8", genre: "Pop"),
        RadioStation(id: 2, name: "Radio Deejay", country: "Italia", frequency: "106.2", streamURL: "https://4c4b867c89244861ac216426883d1ad0.msvdn.net/radiodeejay/radiodeejay/master_ma.m3u8", genre: "Pop"),
        RadioStation(id: 3, name: "Rai Radio 1", country: "Italia", frequency: "89.7", streamURL: "http://icestreaming.rai.it/1.mp3", genre: "News"),
        RadioStation(id: 4, name: "Rai Radio 2", country: "Italia", frequency: "91.7", streamURL: "http://icestreaming.rai.it/2.mp3", genre: "Pop"),
        RadioStation(id: 5, name: "Rai Radio 3", country: "Italia", frequency: "93.7", streamURL: "http://icestreaming.rai.it/3.mp3", genre: "Classical"),
        RadioStation(id: 6, name: "Radio Italia", country: "Italia", frequency: "98.7", streamURL: "https://radioitaliasmi.akamaized.net/hls/live/2093120/RISMI/stream01/streamPlaylist.m3u8", genre: "Italian"),
        RadioStation(id: 7, name: "Radio 24", country: "Italia", frequency: "104.4", streamURL: "http://shoutcast2.radio24.it:8000/", genre: "News"),
        RadioStation(id: 8, name: "Radio 105", country: "Italia", frequency: "105.0", streamURL: "http://icecast.unitedradio.it/Radio105.mp3", genre: "Pop"),
        RadioStation(id: 9, name: "Virgin Radio Italia", country: "Italia", frequency: "104.5", streamURL: "http://icecast.unitedradio.it/Virgin.mp3", genre: "Rock"),
        RadioStation(id: 10, name: "Radio Capital", country: "Italia", frequency: "103.0", streamURL: "https://4c4b867c89244861ac216426883d1ad0.msvdn.net/radiocapital/radiocapital/master_ma.m3u8", genre: "Rock"),
        RadioStation(id: 11, name: "Radio Kiss Kiss", country: "Italia", frequency: "97.0", streamURL: "https://kk.fluidstream.eu/KissKiss1.mp3", genre: "Pop"),
        RadioStation(id: 12, name: "RMC Radio Monte Carlo", country: "Italia", frequency: "100.7", streamURL: "http://icecast.unitedradio.it/RMC.mp3", genre: "Easy"),
        RadioStation(id: 13, name: "RDS", country: "Italia", frequency: "100.3", streamURL: "https://stream.rds.radio/audio/rds.stream_aac64/chunklist.m3u8", genre: "Pop"),
        RadioStation(id: 14, name: "Radio M2O", country: "Italia", frequency: "92.8", streamURL: "https://4c4b867c89244861ac216426883d1ad0.msvdn.net/radiom2o/radiom2o/master_ma.m3u8", genre: "Dance"),
        RadioStation(id: 15, name: "Radio Freccia", country: "Italia", frequency: "94.5", streamURL: "https://dd782ed59e2a4e86aabf6fc508674b59.msvdn.net/live/S3160845/0tuSetc8UFkF/playlist_audio.m3u8", genre: "Rock"),
        // Francia
        RadioStation(id: 16, name: "NRJ", country: "Francia", frequency: "100.3", streamURL: "https://streaming.nrjaudio.fm/oumvmk8fnozc", genre: "Pop"),
        RadioStation(id: 17, name: "France Inter", country: "Francia", frequency: "87.8", streamURL: "http://icecast.radiofrance.fr/franceinter-hifi.aac", genre: "Talk"),
        RadioStation(id: 18, name: "France Info", country: "Francia", frequency: "105.5", streamURL: "http://direct.franceinfo.fr/live/franceinfo-midfi.mp3", genre: "News"),
        RadioStation(id: 19, name: "FIP", country: "Francia", frequency: "105.1", streamURL: "http://icecast.radiofrance.fr/fip-hifi.aac", genre: "Eclectic"),
        // Germania
        RadioStation(id: 20, name: "Antenne Bayern", country: "Germania", frequency: "103.2", streamURL: "https://s1-webradio.antenne.de/antenne", genre: "Pop"),
        RadioStation(id: 21, name: "1LIVE", country: "Germania", frequency: "106.7", streamURL: "https://wdr-1live-live.icecastssl.wdr.de/wdr/1live/live/mp3/128/stream.mp3", genre: "Pop"),
        RadioStation(id: 22, name: "SWR3", country: "Germania", frequency: "99.9", streamURL: "https://liveradio.swr.de/sw282p3/swr3/play.mp3", genre: "Pop"),
        // UK
        RadioStation(id: 23, name: "BBC Radio 2", country: "UK", frequency: "88.0", streamURL: "http://as-hls-ww-live.akamaized.net/pool_74208725/live/ww/bbc_radio_two/bbc_radio_two.isml/bbc_radio_two-audio%3d128000.norewind.m3u8", genre: "Pop"),
        RadioStation(id: 24, name: "BBC Radio 4", country: "UK", frequency: "92.4", streamURL: "http://as-hls-ww-live.akamaized.net/pool_55057080/live/ww/bbc_radio_fourfm/bbc_radio_fourfm.isml/bbc_radio_fourfm-audio%3d128000.norewind.m3u8", genre: "Talk"),
        RadioStation(id: 25, name: "BBC World Service", country: "UK", frequency: "648", streamURL: "http://stream.live.vc.bbcmedia.co.uk/bbc_world_service", genre: "News"),
        RadioStation(id: 26, name: "Capital FM", country: "UK", frequency: "95.8", streamURL: "https://media-ssl.musicradio.com/CapitalMP3", genre: "Pop"),
        // Spagna
        RadioStation(id: 27, name: "Los 40", country: "Spagna", frequency: "93.9", streamURL: "https://playerservices.streamtheworld.com/api/livestream-redirect/LOS40.mp3", genre: "Pop"),
        RadioStation(id: 28, name: "Cadena SER", country: "Spagna", frequency: "105.4", streamURL: "https://playerservices.streamtheworld.com/api/livestream-redirect/CADENASER.mp3", genre: "News"),
        // Olanda + Belgio
        RadioStation(id: 29, name: "Radio 538", country: "Olanda", frequency: "102.1", streamURL: "https://playerservices.streamtheworld.com/api/livestream-redirect/RADIO538.mp3", genre: "Dance"),
        RadioStation(id: 30, name: "Studio Brussel", country: "Belgio", frequency: "100.7", streamURL: "https://icecast.vrtcdn.be/stubru-high.mp3", genre: "Alternative"),

        // MARK: - Pro internazionali (id 31+)
        // Francia
        RadioStation(id: 31, name: "Europe 1", country: "Francia", frequency: "104.7", streamURL: "https://europe1.lmn.fm/europe1.mp3", genre: "News"),
        // UK
        RadioStation(id: 32, name: "BBC Radio 6 Music", country: "UK", frequency: "—", streamURL: "http://as-hls-ww-live.akamaized.net/pool_81827798/live/ww/bbc_6music/bbc_6music.isml/bbc_6music-audio%3d320000.norewind.m3u8", genre: "Alternative"),
        RadioStation(id: 33, name: "Classic FM", country: "UK", frequency: "100.0", streamURL: "http://ice-the.musicradio.com/ClassicFMMP3", genre: "Classical"),
        RadioStation(id: 34, name: "LBC", country: "UK", frequency: "97.3", streamURL: "http://media-ice.musicradio.com/LBCUK", genre: "Talk"),
        // Spagna
        RadioStation(id: 35, name: "Cadena 100", country: "Spagna", frequency: "100.0", streamURL: "http://cadena100-streamers-mp3.flumotion.com/cope/cadena100.mp3", genre: "Pop"),
        // USA
        RadioStation(id: 36, name: "Radio Paradise", country: "USA", frequency: "—", streamURL: "http://stream-uk1.radioparadise.com/aac-320", genre: "Eclectic"),
        RadioStation(id: 37, name: "101 Smooth Jazz", country: "USA", frequency: "101.0", streamURL: "http://jking.cdnstream1.com/b22139_128mp3", genre: "Jazz"),
        RadioStation(id: 38, name: "Classic Vinyl HD", country: "USA", frequency: "—", streamURL: "https://icecast.walmradio.com:8443/classic", genre: "Oldies"),
        RadioStation(id: 39, name: "Adroit Jazz Underground", country: "USA", frequency: "—", streamURL: "https://icecast.walmradio.com:8443/jazz", genre: "Jazz"),
        // Australia
        RadioStation(id: 40, name: "Triple J", country: "Australia", frequency: "105.7", streamURL: "https://streaming.abc-cdn.net.au/audio/hls/triplejnsw.m3u8?source=web", genre: "Alternative"),
        RadioStation(id: 41, name: "ABC News Radio", country: "Australia", frequency: "630", streamURL: "http://abc.streamguys1.com/live/newsradio/icecast.audio", genre: "News"),
        RadioStation(id: 42, name: "2GB Sydney", country: "Australia", frequency: "873", streamURL: "https://playerservices.streamtheworld.com/api/livestream-redirect/2GB.mp3", genre: "Talk"),
        // Olanda
        RadioStation(id: 43, name: "NPO Radio 2", country: "Olanda", frequency: "92.6", streamURL: "http://icecast.omroep.nl/radio2-bb-mp3", genre: "Pop"),
        RadioStation(id: 44, name: "Qmusic", country: "Olanda", frequency: "100.7", streamURL: "https://icecast-qmusicnl-cdp.triple-it.nl/Qmusic_nl_live_96.mp3", genre: "Pop"),
        // Belgio
        RadioStation(id: 45, name: "VRT Radio 1", country: "Belgio", frequency: "91.7", streamURL: "https://quantumcast.vrtcdn.be/radio1/mp3-128", genre: "Talk"),
        RadioStation(id: 46, name: "Joe", country: "Belgio", frequency: "95.0", streamURL: "https://icecast-qmusicbe-cdp.triple-it.nl/joe.mp3", genre: "Oldies"),
        // Svizzera
        RadioStation(id: 47, name: "Energy Zurich", country: "Svizzera", frequency: "100.9", streamURL: "https://energyzuerich.ice.infomaniak.ch/energyzuerich-high.mp3", genre: "Dance"),
        RadioStation(id: 48, name: "SRF 3", country: "Svizzera", frequency: "99.1", streamURL: "https://stream.srg-ssr.ch/srgssr/srf3/mp3/128", genre: "Pop"),
        RadioStation(id: 49, name: "Radio Swiss Jazz", country: "Svizzera", frequency: "—", streamURL: "https://stream.srg-ssr.ch/srgssr/rsj/mp3/128", genre: "Jazz"),
        // Austria
        RadioStation(id: 50, name: "Ö3 Hitradio", country: "Austria", frequency: "99.9", streamURL: "https://orf-live.ors-shoutcast.at/oe3-q2a", genre: "Pop"),
        RadioStation(id: 51, name: "FM4", country: "Austria", frequency: "103.8", streamURL: "https://orf-live.ors-shoutcast.at/fm4-q2a", genre: "Alternative"),
        // Norvegia
        RadioStation(id: 52, name: "NRK P3", country: "Norvegia", frequency: "92.0", streamURL: "https://cdn0-47115-liveicecast0.dna.contentdelivery.net/p3_mp3_h", genre: "Pop"),
        RadioStation(id: 53, name: "P4 Norge", country: "Norvegia", frequency: "100.7", streamURL: "https://p4.p4groupaudio.com/P04_AH", genre: "Pop"),
        // Danimarca
        RadioStation(id: 54, name: "DR P3", country: "Danimarca", frequency: "96.5", streamURL: "http://live-icy.gslb01.dr.dk/A/A05H.mp3", genre: "Pop"),
        RadioStation(id: 55, name: "Nova FM", country: "Danimarca", frequency: "94.6", streamURL: "https://live-bauerdk.sharp-stream.com/nova_dk_mp3", genre: "Pop"),
        // Svezia
        RadioStation(id: 56, name: "Sveriges Radio P3", country: "Svezia", frequency: "99.3", streamURL: "https://live1.sr.se/p3-mp3-96", genre: "Pop"),
        RadioStation(id: 57, name: "RIX FM", country: "Svezia", frequency: "106.7", streamURL: "https://fm01-ice.stream.khz.se/fm01_mp3", genre: "Pop"),
        RadioStation(id: 58, name: "Bandit Rock", country: "Svezia", frequency: "106.3", streamURL: "http://fm02-ice.stream.khz.se/fm02_mp3", genre: "Rock"),
        // Finlandia
        RadioStation(id: 59, name: "Yle Radio Suomi", country: "Finlandia", frequency: "94.0", streamURL: "http://icecast.live.yle.fi/radio/YleRS/icecast.audio", genre: "Talk"),
        RadioStation(id: 60, name: "YleX", country: "Finlandia", frequency: "91.9", streamURL: "http://icecast.live.yle.fi/radio/YleX/icecast.audio", genre: "Pop"),
        // Islanda
        RadioStation(id: 61, name: "Bylgjan", country: "Islanda", frequency: "98.9", streamURL: "http://icecast.365net.is:8000/orbbylgjan.aac", genre: "Pop"),
        RadioStation(id: 62, name: "Rás 2", country: "Islanda", frequency: "90.1", streamURL: "http://netradio.ruv.is/ras2.aac", genre: "Pop"),
        // Polonia
        RadioStation(id: 63, name: "RMF FM", country: "Polonia", frequency: "102.8", streamURL: "http://195.150.20.242:8000/rmf_fm", genre: "Pop"),
        RadioStation(id: 64, name: "Radio Zet", country: "Polonia", frequency: "90.9", streamURL: "https://zt.cdn.eurozet.pl/zet-old.mp3", genre: "Pop"),
        RadioStation(id: 65, name: "Radio 357", country: "Polonia", frequency: "—", streamURL: "https://n-11-21.dcs.redcdn.pl/sc/o2/radio357/live/radio357_pr.livx?preroll=0", genre: "Talk"),
        // Repubblica Ceca
        RadioStation(id: 66, name: "Evropa 2", country: "Rep. Ceca", frequency: "88.2", streamURL: "https://ice.actve.net/fm-evropa2-128", genre: "Pop"),
        RadioStation(id: 67, name: "Frekvence 1", country: "Rep. Ceca", frequency: "102.5", streamURL: "https://ice.actve.net/fm-frekvence1-128", genre: "Pop"),
        // Slovacchia
        RadioStation(id: 68, name: "Fun Radio", country: "Slovacchia", frequency: "94.3", streamURL: "http://stream.funradio.sk:8000/fun128.mp3", genre: "Pop"),
        RadioStation(id: 69, name: "Rádio Expres", country: "Slovacchia", frequency: "92.5", streamURL: "https://stream.bauermedia.sk/128.mp3", genre: "Pop"),
        // Slovenia
        RadioStation(id: 70, name: "Radio 1", country: "Slovenia", frequency: "94.9", streamURL: "http://live.radio.si/Radio1", genre: "Pop"),
        RadioStation(id: 71, name: "Val 202", country: "Slovenia", frequency: "98.9", streamURL: "http://mp3.rtvslo.si/val202", genre: "Pop"),
        // Croazia
        RadioStation(id: 72, name: "Otvoreni Radio", country: "Croazia", frequency: "97.1", streamURL: "http://stream.otvoreni.hr/otvoreni", genre: "Pop"),
        RadioStation(id: 73, name: "Extra FM", country: "Croazia", frequency: "93.6", streamURL: "http://streams.extrafm.hr:8110/", genre: "Pop"),
        // Serbia
        RadioStation(id: 74, name: "Naxi ExYu", country: "Serbia", frequency: "—", streamURL: "https://naxidigital-exyu128ssl.streaming.rs:8242/", genre: "Pop"),
        // Bulgaria
        RadioStation(id: 75, name: "BG Radio", country: "Bulgaria", frequency: "91.9", streamURL: "http://stream.radioreklama.bg/bgradio128", genre: "Pop"),
        RadioStation(id: 76, name: "NRJ Bulgaria", country: "Bulgaria", frequency: "104.5", streamURL: "http://play.global.audio/nrj128", genre: "Pop"),
        // Estonia
        RadioStation(id: 77, name: "Vikerraadio", country: "Estonia", frequency: "104.1", streamURL: "http://icecast.err.ee/vikerraadio.mp3", genre: "Talk"),
        // Lettonia
        RadioStation(id: 79, name: "Radio SWH", country: "Lettonia", frequency: "105.2", streamURL: "http://80.232.162.149:8000/swh96mp3", genre: "Pop"),
        // Lituania
        RadioStation(id: 80, name: "M-1 Plius", country: "Lituania", frequency: "106.8", streamURL: "http://radio.m-1.fm/m1plius/mp3", genre: "Pop"),
        // Ungheria
        RadioStation(id: 81, name: "Retro Rádió", country: "Ungheria", frequency: "104.2", streamURL: "https://icast.connectmedia.hu/5001/live.mp3", genre: "Oldies"),
        RadioStation(id: 82, name: "Klubrádió", country: "Ungheria", frequency: "92.9", streamURL: "https://a7.asurahosting.com:8160/radio.mp3", genre: "Talk"),
        // Romania
        RadioStation(id: 83, name: "Kiss FM", country: "Romania", frequency: "96.1", streamURL: "https://live.kissfm.ro/kissfm.aacp", genre: "Pop"),
        RadioStation(id: 84, name: "Radio România", country: "Romania", frequency: "98.6", streamURL: "http://89.238.227.6:8006/", genre: "News"),
        // Ucraina
        RadioStation(id: 85, name: "Hit FM", country: "Ucraina", frequency: "96.4", streamURL: "http://195.95.206.17/HitFM", genre: "Pop"),
        RadioStation(id: 86, name: "Kiss FM Ukraine", country: "Ucraina", frequency: "106.5", streamURL: "http://online.kissfm.ua/KissFM", genre: "Dance"),
        // Russia
        RadioStation(id: 87, name: "Europa Plus", country: "Russia", frequency: "106.2", streamURL: "http://ep256.hostingradio.ru:8052/europaplus256.mp3", genre: "Pop"),
        RadioStation(id: 88, name: "Vesti FM", country: "Russia", frequency: "97.6", streamURL: "http://icecast.vgtrk.cdnvideo.ru/vestifm_mp3_192kbps", genre: "News"),
        RadioStation(id: 89, name: "Retro FM", country: "Russia", frequency: "88.3", streamURL: "http://retroserver.streamr.ru:8043/retro256.mp3", genre: "Oldies"),
        // Grecia
        RadioStation(id: 90, name: "Sfera", country: "Grecia", frequency: "102.2", streamURL: "http://sfera.live24.gr/sfera4132", genre: "Pop"),
        RadioStation(id: 91, name: "Sport FM", country: "Grecia", frequency: "94.6", streamURL: "http://netradio.live24.gr/sportfm7712", genre: "Sport"),
        // Turchia
        RadioStation(id: 344, name: "Power Türk", country: "Turchia", frequency: "—", streamURL: "https://live.powerapp.com.tr/powerturk/abr/powerturk/128/playlist.m3u8", genre: "Pop", isPro: true),
        // Israele
        RadioStation(id: 93, name: "Galgalatz", country: "Israele", frequency: "91.8", streamURL: "https://glzicylv01.bynetcdn.com/glglz_mp3", genre: "Rock"),
        RadioStation(id: 94, name: "Kan Bet", country: "Israele", frequency: "95.5", streamURL: "https://25583.live.streamtheworld.com/KAN_BET.mp3", genre: "Talk"),
        // Portogallo
        RadioStation(id: 95, name: "Antena 1", country: "Portogallo", frequency: "95.7", streamURL: "http://streaming-live-app.rtp.pt/liveradio/antena180a/playlist.m3u8", genre: "Pop"),
        RadioStation(id: 96, name: "RFM", country: "Portogallo", frequency: "93.2", streamURL: "https://23603.live.streamtheworld.com/RFMAAC.aac", genre: "Pop"),
        // Sud Africa
        RadioStation(id: 97, name: "5FM", country: "Sud Africa", frequency: "98.4", streamURL: "https://playerservices.streamtheworld.com/api/livestream-redirect/5FM.mp3", genre: "Pop"),
        RadioStation(id: 98, name: "Metro FM", country: "Sud Africa", frequency: "94.7", streamURL: "https://playerservices.streamtheworld.com/api/livestream-redirect/METRO_FM.mp3", genre: "Urban"),
        RadioStation(id: 99, name: "Jacaranda FM", country: "Sud Africa", frequency: "94.2", streamURL: "https://edge.iono.fm/xice/jacarandafm_live_medium.aac", genre: "Pop"),
        // Marocco
        RadioStation(id: 100, name: "Radio Aswat", country: "Marocco", frequency: "97.9", streamURL: "https://aswat.ice.infomaniak.ch/aswat-high.mp3", genre: "Pop"),
        RadioStation(id: 101, name: "Radio Mars", country: "Marocco", frequency: "98.4", streamURL: "https://radiomars.ice.infomaniak.ch/radiomars-128.mp3", genre: "Sport"),
        // Egitto
        RadioStation(id: 102, name: "Nogoum FM", country: "Egitto", frequency: "100.6", streamURL: "https://9090streaming.mobtada.com/9090FMEGYPT", genre: "Pop"),
        // Kenya
        RadioStation(id: 103, name: "Kameme FM", country: "Kenya", frequency: "101.1", streamURL: "https://kamemefm-atunwadigital.streamguys1.com/kamemefm", genre: "World"),
        // Nigeria
        RadioStation(id: 104, name: "Splash FM", country: "Nigeria", frequency: "105.5", streamURL: "https://edge.mixlr.com/channel/cfeki", genre: "World"),
        // India
        RadioStation(id: 105, name: "AIR FM Rainbow Delhi", country: "India", frequency: "102.6", streamURL: "https://d3r9rhourdc02u.cloudfront.net/assets/radio/airdelhi02/air002_Auto.m3u8", genre: "Pop"),
        RadioStation(id: 106, name: "Vividh Bharati", country: "India", frequency: "1188", streamURL: "https://air.pc.cdn.bitgravity.com/air/live/pbaudio001/playlist.m3u8", genre: "Bollywood"),
        // Pakistan
        RadioStation(id: 107, name: "FM 101 Islamabad", country: "Pakistan", frequency: "101.0", streamURL: "https://whmsonic.radio.gov.pk:7008/stream", genre: "World"),
        // Giappone
        RadioStation(id: 108, name: "Japan Hits", country: "Giappone", frequency: "—", streamURL: "http://quincy.torontocast.com:2020/stream.mp3", genre: "J-Pop"),
        RadioStation(id: 109, name: "Jazz Sakura", country: "Giappone", frequency: "—", streamURL: "http://kathy.torontocast.com:3330/stream/1/", genre: "Jazz"),
        // Thailandia
        RadioStation(id: 110, name: "Cool Fahrenheit", country: "Thailandia", frequency: "93.0", streamURL: "https://coolism-web.cdn.byteark.com/stream/1/", genre: "Pop"),
        // Indonesia
        // Malesia
        RadioStation(id: 112, name: "988 FM", country: "Malesia", frequency: "98.8", streamURL: "https://28103.live.streamtheworld.com/988_FMAAC.aac", genre: "Pop"),
        // Filippine
        RadioStation(id: 113, name: "Easy Rock Manila", country: "Filippine", frequency: "96.3", streamURL: "https://azura.easyrock.com.ph/listen/easy_rock_manila/radio.mp3", genre: "Rock"),
        // Singapore
        RadioStation(id: 114, name: "YES 933", country: "Singapore", frequency: "93.3", streamURL: "https://playerservices.streamtheworld.com/api/livestream-redirect/YES933_PREM.aac", genre: "Pop"),
        RadioStation(id: 115, name: "Love 972", country: "Singapore", frequency: "97.2", streamURL: "https://playerservices.streamtheworld.com/api/livestream-redirect/LOVE972FMAAC.aac", genre: "Pop"),
        // Vietnam
        RadioStation(id: 116, name: "VOV1", country: "Vietnam", frequency: "100.0", streamURL: "https://str.vov.gov.vn/vovlive/vov1vov5Vietnamese.sdp_aac/playlist.m3u8", genre: "News"),
        // Nuova Zelanda
        RadioStation(id: 117, name: "The Rock", country: "Nuova Zelanda", frequency: "90.2", streamURL: "https://digitalstreams.mediaworks.nz/rock_net_icy", genre: "Rock"),
        RadioStation(id: 118, name: "Magic FM NZ", country: "Nuova Zelanda", frequency: "97.4", streamURL: "https://mediaworks.streamguys1.com/magic_net_icy", genre: "Easy"),
        // Messico
        RadioStation(id: 119, name: "Los 40 México", country: "Messico", frequency: "102.5", streamURL: "https://playerservices.streamtheworld.com/api/livestream-redirect/LOS40_MEXICOAAC.aac", genre: "Pop"),
        RadioStation(id: 120, name: "Exa FM", country: "Messico", frequency: "104.9", streamURL: "https://playerservices.streamtheworld.com/api/livestream-redirect/XHPSFMAAC.aac", genre: "Pop"),
        // Argentina
        RadioStation(id: 121, name: "Aspen 102.3", country: "Argentina", frequency: "102.3", streamURL: "https://playerservices.streamtheworld.com/api/livestream-redirect/ASPEN.mp3", genre: "Pop"),
        RadioStation(id: 122, name: "La 100", country: "Argentina", frequency: "99.9", streamURL: "https://playerservices.streamtheworld.com/api/livestream-redirect/FM999_56.mp3", genre: "Pop"),
        // Brasile
        RadioStation(id: 123, name: "Alpha FM", country: "Brasile", frequency: "101.7", streamURL: "https://playerservices.streamtheworld.com/api/livestream-redirect/RADIO_ALPHAFM_ADP.aac", genre: "Easy"),
        RadioStation(id: 124, name: "Rádio Mix FM", country: "Brasile", frequency: "106.3", streamURL: "https://playerservices.streamtheworld.com/api/livestream-redirect/MIXFM_SAOPAULOAAC.aac", genre: "Pop"),
        // Cile
        RadioStation(id: 125, name: "Pudahuel", country: "Cile", frequency: "90.5", streamURL: "http://26593.live.streamtheworld.com:3690/PUDAHUEL_SC", genre: "Pop"),
        // Colombia
        RadioStation(id: 126, name: "Caracol Radio", country: "Colombia", frequency: "100.9", streamURL: "https://playerservices.streamtheworld.com/api/livestream-redirect/CARACOL_RADIOAAC.aac", genre: "News"),
        // Perù
        RadioStation(id: 127, name: "RPP Noticias", country: "Perù", frequency: "89.7", streamURL: "https://mdstrm.com/audio/5fab3416b5f9ef165cfab6e9/icecast.audio", genre: "News"),
        RadioStation(id: 128, name: "Radio Panamericana", country: "Perù", frequency: "100.5", streamURL: "https://mdstrm.com/audio/6598b62dded1380470f4e539/icecast.audio", genre: "Pop"),
        // Uruguay
        RadioStation(id: 129, name: "Azul FM", country: "Uruguay", frequency: "101.9", streamURL: "https://azul-2.nty.uy/", genre: "Pop"),
        RadioStation(id: 130, name: "Del Sol FM", country: "Uruguay", frequency: "99.5", streamURL: "http://radio.dl.uy:9950/radio", genre: "Talk"),
        // Cuba
        // Internet/Genre-based
        RadioStation(id: 132, name: "Frisky", country: "Internet", frequency: "—", streamURL: "http://stream2.friskyradio.com/frisky_mp3_hi", genre: "Electronic"),
        RadioStation(id: 133, name: "Dance Wave!", country: "Internet", frequency: "—", streamURL: "http://stream1.dancewave.online:8080/dance.mp3", genre: "Dance"),
        RadioStation(id: 134, name: "Rock Antenne Heavy Metal", country: "Internet", frequency: "—", streamURL: "https://stream.rockantenne.de/heavy-metal/stream/mp3", genre: "Metal"),

        // MARK: - Free aggiuntive (verificate maggio 2026) — isPro: false esplicito
        RadioStation(id: 137, name: "Skyrock", country: "Francia", frequency: "96.0", streamURL: "http://icecast.skyrock.net/s/natio_mp3_128k", genre: "Hip-Hop", isPro: false),
        RadioStation(id: 138, name: "RFI Monde", country: "Francia", frequency: "89.0", streamURL: "https://rfimonde64k.ice.infomaniak.ch/rfimonde-64.mp3", genre: "News", isPro: false),
        RadioStation(id: 139, name: "NDR 2", country: "Germania", frequency: "87.6", streamURL: "https://icecast.ndr.de/ndr/ndr2/niedersachsen/mp3/128/stream.mp3", genre: "Pop", isPro: false),
        RadioStation(id: 140, name: "Heart London", country: "UK", frequency: "106.2", streamURL: "https://media-ssl.musicradio.com/HeartLondon", genre: "Pop", isPro: false),
        RadioStation(id: 141, name: "Smooth Radio", country: "UK", frequency: "100.0", streamURL: "https://media-ssl.musicradio.com/SmoothUK", genre: "Easy", isPro: false),
        RadioStation(id: 142, name: "talkSPORT", country: "UK", frequency: "1089", streamURL: "https://radio.talksport.com/stream", genre: "Sport", isPro: false),
        RadioStation(id: 143, name: "NPO Radio 1", country: "Olanda", frequency: "97.5", streamURL: "https://icecast.omroep.nl/radio1-bb-mp3", genre: "News", isPro: false),

        // MARK: - Pro aggiuntive (verificate maggio 2026) — espansione USA / UK / Asia / NL / Oceania
        // Olanda + Polonia
        RadioStation(id: 144, name: "NPO 3FM", country: "Olanda", frequency: "96.5", streamURL: "https://icecast.omroep.nl/3fm-bb-mp3", genre: "Pop"),
        RadioStation(id: 145, name: "Sky Radio NL", country: "Olanda", frequency: "101.2", streamURL: "https://22343.live.streamtheworld.com/SKYRADIO.mp3", genre: "Pop"),
        RadioStation(id: 146, name: "Antyradio", country: "Polonia", frequency: "94.0", streamURL: "https://an.cdn.eurozet.pl/ant-waw.mp3", genre: "Rock"),
        // UK extra
        RadioStation(id: 147, name: "talkRADIO", country: "UK", frequency: "—", streamURL: "https://radio.talkradio.co.uk/stream", genre: "Talk"),
        RadioStation(id: 148, name: "Times Radio", country: "UK", frequency: "—", streamURL: "https://timesradio.wireless.radio/stream", genre: "News"),
        RadioStation(id: 149, name: "Heart 80s", country: "UK", frequency: "—", streamURL: "https://media-ssl.musicradio.com/Heart80s", genre: "Oldies"),
        // USA extra
        RadioStation(id: 150, name: "KEXP 90.3", country: "USA", frequency: "90.3", streamURL: "https://kexp.streamguys1.com/kexp160.aac", genre: "Alternative"),
        RadioStation(id: 151, name: "WNYC FM", country: "USA", frequency: "93.9", streamURL: "https://fm939.wnyc.org/wnycfm", genre: "News"),
        RadioStation(id: 152, name: "WBEZ Chicago", country: "USA", frequency: "91.5", streamURL: "https://stream.wbez.org/wbez128.mp3", genre: "News"),
        RadioStation(id: 153, name: "KQED FM", country: "USA", frequency: "88.5", streamURL: "https://streams.kqed.org/kqedradio", genre: "News"),
        RadioStation(id: 154, name: "WFMU", country: "USA", frequency: "91.1", streamURL: "https://stream0.wfmu.org/freeform-128k", genre: "Eclectic"),
        RadioStation(id: 155, name: "NPR News", country: "USA", frequency: "—", streamURL: "https://npr-ice.streamguys1.com/live.mp3", genre: "News"),
        RadioStation(id: 156, name: "WBLS", country: "USA", frequency: "107.5", streamURL: "https://stream.revma.ihrhls.com/zc3073", genre: "Urban"),
        RadioStation(id: 157, name: "Hot 97", country: "USA", frequency: "97.1", streamURL: "https://playerservices.streamtheworld.com/api/livestream-redirect/WQHTFMAAC.aac", genre: "Hip-Hop"),
        RadioStation(id: 158, name: "Bloomberg Radio", country: "USA", frequency: "1130", streamURL: "https://playerservices.streamtheworld.com/api/livestream-redirect/WBBRAMAAC.aac", genre: "News"),
        // Messico
        RadioStation(id: 159, name: "W Radio", country: "Messico", frequency: "96.9", streamURL: "https://playerservices.streamtheworld.com/api/livestream-redirect/WRADIO_MEXICOAAC.aac", genre: "News"),
        // Australia extra
        RadioStation(id: 160, name: "ABC Classic FM", country: "Australia", frequency: "92.9", streamURL: "https://streaming.abc-cdn.net.au/audio/hls/classicfmnsw.m3u8?source=web", genre: "Classical"),
        // Hong Kong
        RadioStation(id: 161, name: "RTHK Radio 1", country: "Hong Kong", frequency: "92.6", streamURL: "http://stm.rthk.hk/radio1", genre: "Talk"),
        RadioStation(id: 162, name: "RTHK Radio 2", country: "Hong Kong", frequency: "94.8", streamURL: "http://stm.rthk.hk/radio2", genre: "Pop"),
        RadioStation(id: 163, name: "RTHK Radio 3", country: "Hong Kong", frequency: "97.9", streamURL: "http://stm.rthk.hk/radio3", genre: "Talk"),

        // MARK: - Free aggiuntive (round 2, verificate maggio 2026 via radio-browser API)
        // Major broadcaster atlantici/europei occidentali estesi al Free tier.
        RadioStation(id: 164, name: "RTÉ Radio 1", country: "Irlanda", frequency: "89.0", streamURL: "https://playerservices.streamtheworld.com/api/livestream-redirect/RTE_1_INT.mp3", genre: "News", isPro: false),
        RadioStation(id: 165, name: "Today FM", country: "Irlanda", frequency: "100.0", streamURL: "https://stream.audioxi.com/TD", genre: "Pop", isPro: false),
        RadioStation(id: 166, name: "Rádio Renascença", country: "Portogallo", frequency: "103.4", streamURL: "http://22653.live.streamtheworld.com/RADIO_RENASCENCA_SC", genre: "News", isPro: false),

        // MARK: - Pro aggiuntive (round 2) — focus Oceano Atlantico + espansione globale
        // Irlanda extra
        RadioStation(id: 167, name: "Newstalk", country: "Irlanda", frequency: "106.0", streamURL: "https://edge.audioxi.com/NT", genre: "News"),
        RadioStation(id: 168, name: "8radio", country: "Irlanda", frequency: "—", streamURL: "https://edge4.audioxi.com/8RADIO", genre: "Alternative"),
        // Portogallo extra
        RadioStation(id: 169, name: "Rádio Observador", country: "Portogallo", frequency: "98.7", streamURL: "http://195.23.85.126:8455/stream", genre: "News"),
        // Islanda extra
        RadioStation(id: 170, name: "X977", country: "Islanda", frequency: "97.7", streamURL: "http://icecast.365net.is:8000/orbXid.aac", genre: "Rock"),
        // Atlantico — isole + africa atlantica
        RadioStation(id: 171, name: "RCV Rádio Cabo Verde", country: "Capo Verde", frequency: "—", streamURL: "https://a3.asurahosting.com:6980/radio.mp3", genre: "World"),
        RadioStation(id: 172, name: "Nanoq FM", country: "Groenlandia", frequency: "—", streamURL: "http://getnanoq.retro-radio.dk/Nanoq-TX-1", genre: "Pop"),
        RadioStation(id: 173, name: "Dr. Dick's Dub Shack", country: "Bermuda", frequency: "—", streamURL: "http://streamer.radio.co/s0635c8b0d/listen", genre: "Reggae"),
        RadioStation(id: 174, name: "Dakar Musique", country: "Senegal", frequency: "—", streamURL: "http://listen.senemultimedia.net:8090/stream", genre: "World"),
        // Caraibi atlantici
        RadioStation(id: 175, name: "Alpha Boys School Radio", country: "Giamaica", frequency: "—", streamURL: "http://alphaboys-live.streamguys1.com/alphaboys.mp3", genre: "Jazz"),
        RadioStation(id: 176, name: "Mello FM", country: "Giamaica", frequency: "88.0", streamURL: "http://peridot.streamguys.com:5660/live", genre: "Reggae"),
        RadioStation(id: 177, name: "Global FM", country: "Bahamas", frequency: "99.5", streamURL: "http://ice64.securenetsystems.net/GLOBALBS", genre: "Pop"),
        RadioStation(id: 178, name: "Guardian Radio", country: "Bahamas", frequency: "96.9", streamURL: "https://radiostreams.streamcomedia.com:8000/969guardianradio", genre: "News"),
        RadioStation(id: 179, name: "BOOM 94FM", country: "Trinidad", frequency: "94.1", streamURL: "https://s8.yesstreaming.net:17103/stream", genre: "Pop"),
        RadioStation(id: 180, name: "Radio Tambrin", country: "Trinidad", frequency: "92.7", streamURL: "http://ice42.securenetsystems.net/TAMBRIN", genre: "News"),
        // Atlantico nord — Canada
        RadioStation(id: 181, name: "680 News Toronto", country: "Canada", frequency: "680", streamURL: "https://rogers-hls.leanstream.co/rogers/tor680.stream/playlist.m3u8", genre: "News"),
        // Asia
        RadioStation(id: 182, name: "CCTV-13 News", country: "Cina", frequency: "—", streamURL: "https://piccpndali.v.myalicdn.com/audio/cctv13_2.m3u8", genre: "News"),
        RadioStation(id: 183, name: "FM Kahoku", country: "Giappone", frequency: "78.7", streamURL: "http://radio.kahoku.net:8000/;", genre: "Talk"),
        RadioStation(id: 184, name: "J1 Gold", country: "Giappone", frequency: "—", streamURL: "http://jenny.torontocast.com:8062/", genre: "J-Pop"),
        RadioStation(id: 185, name: "Taipei Radio", country: "Taiwan", frequency: "93.1", streamURL: "https://stream.ginnet.cloud/live0130lo-yfyo/_definst_/fm/playlist.m3u8", genre: "News"),
        RadioStation(id: 186, name: "Radio Taiwan International", country: "Taiwan", frequency: "—", streamURL: "https://streamak0138.akamaized.net/live0138lh-mbm9/_definst_/rti3/chunklist.m3u8", genre: "News"),
        RadioStation(id: 187, name: "Barangay LS 97.1", country: "Filippine", frequency: "97.1", streamURL: "http://28093.live.streamtheworld.com:3690/MORFM_S01AAC_SC", genre: "Talk"),
        RadioStation(id: 188, name: "Love Radio Dagupan", country: "Filippine", frequency: "98.3", streamURL: "https://loveradiodagupan.radioca.st/", genre: "Pop"),
        RadioStation(id: 189, name: "RFI Tiếng Việt", country: "Vietnam", frequency: "—", streamURL: "https://rfienvietnamien64k.ice.infomaniak.ch/rfienvietnamien-64.mp3", genre: "News"),
        RadioStation(id: 190, name: "VOV Giao Thong", country: "Vietnam", frequency: "91.0", streamURL: "https://play.vovgiaothong.vn/live/gthn/playlist.m3u8", genre: "News"),
        // Mediterraneo orientale + Medio Oriente
        RadioStation(id: 191, name: "Real FM", country: "Grecia", frequency: "97.8", streamURL: "http://netradio.live24.gr/realfm", genre: "News"),
        RadioStation(id: 192, name: "Arabesk FM", country: "Turchia", frequency: "—", streamURL: "http://yayin.arabeskfm.biz:8042/", genre: "Pop"),
        RadioStation(id: 193, name: "Al Arabiya FM", country: "Arabia Saudita", frequency: "99.0", streamURL: "https://fm.alarabiya.net/fm/myStream/playlist.m3u8", genre: "News"),
        RadioStation(id: 194, name: "Mp3Quran Tarateel", country: "Arabia Saudita", frequency: "—", streamURL: "https://qurango.net/radio/tarateel", genre: "World"),
        // America Latina
        RadioStation(id: 195, name: "La Ranchera Monterrey", country: "Messico", frequency: "1050", streamURL: "http://streamingcwsradio20.com:9410/stream", genre: "Latin"),
        RadioStation(id: 196, name: "La Kalle", country: "Colombia", frequency: "96.9", streamURL: "http://26683.live.streamtheworld.com/LA_KALLE_SC", genre: "Urban"),
        RadioStation(id: 197, name: "Radiónica RTVC", country: "Colombia", frequency: "99.1", streamURL: "http://shoutcast.rtvc.gov.co:8010/;", genre: "Alternative"),
        RadioStation(id: 198, name: "Unión Radio", country: "Venezuela", frequency: "90.3", streamURL: "http://ur58.lorini.net:2080/stream", genre: "News"),
        RadioStation(id: 199, name: "Bío-Bío Chile", country: "Cile", frequency: "99.7", streamURL: "https://unlimited3-cl.dps.live/biobiosantiago/aac/icecast.audio", genre: "News"),
        RadioStation(id: 200, name: "Radio Rivadavia", country: "Argentina", frequency: "630", streamURL: "https://playerservices.streamtheworld.com/api/livestream-redirect/RIVADAVIA.mp3", genre: "News"),
        RadioStation(id: 201, name: "Rock & Pop", country: "Argentina", frequency: "95.9", streamURL: "https://playerservices.streamtheworld.com/api/livestream-redirect/ROCKANDPOPAAC.aac", genre: "Rock"),
        RadioStation(id: 202, name: "Rádio Saudade FM", country: "Brasile", frequency: "99.7", streamURL: "https://playerservices.streamtheworld.com/api/livestream-redirect/SAUDADE_FMAAC.aac", genre: "Oldies"),
        // Oceania
        RadioStation(id: 203, name: "ABC Radio National", country: "Australia", frequency: "—", streamURL: "http://abc.streamguys1.com/live/rnnsw/icecast.audio", genre: "News"),
        RadioStation(id: 204, name: "ABC Country", country: "Australia", frequency: "—", streamURL: "https://streaming.abc-cdn.net.au/audio/hls/abccountry.m3u8?source=web", genre: "Country"),
        RadioStation(id: 205, name: "RNZ National", country: "Nuova Zelanda", frequency: "101.4", streamURL: "http://radionz-ice.streamguys.com/national.mp3", genre: "News"),
        // Europa centrale extra
        RadioStation(id: 206, name: "Rádió 1 Budapest", country: "Ungheria", frequency: "96.4", streamURL: "http://icast.connectmedia.hu/5201/live.mp3", genre: "Pop"),
        RadioStation(id: 207, name: "Kossuth Rádió", country: "Ungheria", frequency: "107.8", streamURL: "http://mr-stream.mediaconnect.hu/4734/mr1.aac", genre: "News"),
        // Africa
        RadioStation(id: 208, name: "94.7 Joburg", country: "Sud Africa", frequency: "94.7", streamURL: "http://27953.live.streamtheworld.com/FM947AAC_SC", genre: "Pop"),
        RadioStation(id: 209, name: "702 Johannesburg", country: "Sud Africa", frequency: "92.7", streamURL: "http://23543.live.streamtheworld.com:3690/FM702_SC", genre: "Talk"),

        // MARK: - Free aggiuntive (round 3, maggio 2026) — copertura generi senza stazioni gratuite
        // Jazz
        RadioStation(id: 210, name: "FIP Jazz", country: "Francia", frequency: "—", streamURL: "https://icecast.radiofrance.fr/fipjazz-midfi.mp3", genre: "Jazz", isPro: false),
        RadioStation(id: 211, name: "Smooth Jazz Florida", country: "USA", frequency: "—", streamURL: "https://streaming.live365.com/a57422", genre: "Jazz", isPro: false),
        // Oldies
        RadioStation(id: 212, name: "WDR 4", country: "Germania", frequency: "100.5", streamURL: "https://wdr-wdr4-live.icecastssl.wdr.de/wdr/wdr4/live/mp3/128/stream.mp3", genre: "Oldies", isPro: false),
        RadioStation(id: 213, name: "181.fm Oldies", country: "USA", frequency: "—", streamURL: "http://listen.181fm.com/181-greatoldies_128k.mp3", genre: "Oldies", isPro: false),
        // Electronic
        RadioStation(id: 214, name: "FIP Electro", country: "Francia", frequency: "—", streamURL: "https://icecast.radiofrance.fr/fipelectro-midfi.mp3", genre: "Electronic", isPro: false),
        // World
        RadioStation(id: 215, name: "FIP World", country: "Francia", frequency: "—", streamURL: "https://icecast.radiofrance.fr/fipworld-midfi.mp3", genre: "World", isPro: false),
        // Reggae
        RadioStation(id: 216, name: "FIP Reggae", country: "Francia", frequency: "—", streamURL: "https://icecast.radiofrance.fr/fipreggae-midfi.mp3", genre: "Reggae", isPro: false),
        // Hip-Hop
        RadioStation(id: 217, name: "181.fm Old School HipHop", country: "USA", frequency: "—", streamURL: "http://listen.181fm.com/181-oldschool_128k.mp3", genre: "Hip-Hop", isPro: false),
        // Urban
        RadioStation(id: 218, name: "Los 40 Urban", country: "Spagna", frequency: "—", streamURL: "https://playerservices.streamtheworld.com/api/livestream-redirect/LOS40_URBAN.mp3", genre: "Urban", isPro: false),
        // Metal
        RadioStation(id: 219, name: "90s90s Heavy Metal", country: "Germania", frequency: "—", streamURL: "https://streams.90s90s.de/metal/mp3-192/streams.90s90s.de/", genre: "Metal", isPro: false),
        // J-Pop
        RadioStation(id: 220, name: "J-Pop Sakura", country: "Giappone", frequency: "—", streamURL: "https://quincy.torontocast.com:2070/stream.mp3", genre: "J-Pop", isPro: false),
        // Country
        RadioStation(id: 221, name: "977 Country", country: "USA", frequency: "—", streamURL: "https://playerservices.streamtheworld.com/api/livestream-redirect/977_COUNTRY.mp3", genre: "Country", isPro: false),
        RadioStation(id: 222, name: "1.fm Country", country: "Internet", frequency: "—", streamURL: "https://strm112.1.fm/country_mobile_mp3", genre: "Country", isPro: false),
        // Bollywood
        RadioStation(id: 223, name: "Bollywood Radio", country: "India", frequency: "—", streamURL: "https://drive.uber.radio/uber/bollywoodnow/icecast.audio", genre: "Bollywood", isPro: false),
        RadioStation(id: 224, name: "Hits Of Bollywood", country: "India", frequency: "—", streamURL: "https://stream.zeno.fm/8ty8szwpwfeuv", genre: "Bollywood", isPro: false),
        // Latin
        RadioStation(id: 225, name: "1.fm Reggaeton", country: "Internet", frequency: "—", streamURL: "https://strm112.1.fm/reggaeton_mobile_mp3", genre: "Latin", isPro: false),
        RadioStation(id: 226, name: "1.fm Samba", country: "Internet", frequency: "—", streamURL: "https://strm112.1.fm/samba_mobile_mp3", genre: "Latin", isPro: false),
        // Bonus free — FIP tematiche + Mouv'
        RadioStation(id: 227, name: "FIP Rock", country: "Francia", frequency: "—", streamURL: "https://icecast.radiofrance.fr/fiprock-midfi.mp3", genre: "Rock", isPro: false),
        RadioStation(id: 228, name: "FIP Groove", country: "Francia", frequency: "—", streamURL: "https://icecast.radiofrance.fr/fipgroove-midfi.mp3", genre: "Eclectic", isPro: false),
        RadioStation(id: 229, name: "FIP Pop", country: "Francia", frequency: "—", streamURL: "https://icecast.radiofrance.fr/fippop-midfi.mp3", genre: "Pop", isPro: false),
        RadioStation(id: 230, name: "Mouv'", country: "Francia", frequency: "—", streamURL: "https://icecast.radiofrance.fr/mouv-midfi.mp3", genre: "Hip-Hop", isPro: false),

        // MARK: - Pro aggiuntive (round 3, maggio 2026) — espansione globale
        RadioStation(id: 231, name: "Oldie Antenne", country: "Germania", frequency: "—", streamURL: "https://s1-webradio.oldie-antenne.de/oldie-antenne", genre: "Oldies"),
        RadioStation(id: 232, name: "181.fm The Beat", country: "USA", frequency: "—", streamURL: "http://listen.181fm.com/181-beat_128k.mp3", genre: "Hip-Hop"),
        RadioStation(id: 233, name: "90s90s HipHop", country: "Germania", frequency: "—", streamURL: "https://streams.90s90s.de/hiphop/mp3-192/streams.90s90s.de/", genre: "Hip-Hop"),
        RadioStation(id: 234, name: "America's Country", country: "USA", frequency: "—", streamURL: "https://ais-sa2.cdnstream1.com/1976_128.mp3", genre: "Country"),
        RadioStation(id: 235, name: "181.fm Kickin' Country", country: "USA", frequency: "—", streamURL: "http://listen.181fm.com/181-kickincountry_128k.mp3", genre: "Country"),
        RadioStation(id: 236, name: "181.fm Rock 40", country: "USA", frequency: "—", streamURL: "http://listen.181fm.com/181-rock40_128k.mp3", genre: "Rock"),
        RadioStation(id: 237, name: "181.fm 80s Hairband", country: "USA", frequency: "—", streamURL: "http://listen.181fm.com/181-hairband_128k.mp3", genre: "Rock"),
        RadioStation(id: 238, name: "Jazz Radio Blues", country: "Francia", frequency: "—", streamURL: "http://jazzblues.ice.infomaniak.ch/jazzblues-high.mp3", genre: "Jazz"),
        RadioStation(id: 239, name: "Bayern 1 Oberbayern", country: "Germania", frequency: "93.7", streamURL: "https://dispatcher.rndfnk.com/br/br1/obb/mp3/mid", genre: "Oldies"),
        RadioStation(id: 240, name: "Radio Paradise World", country: "USA", frequency: "—", streamURL: "https://stream.radioparadise.com/world-etc-128", genre: "World"),
        RadioStation(id: 241, name: "FIP Nouveautés", country: "Francia", frequency: "—", streamURL: "https://icecast.radiofrance.fr/fipnouveautes-midfi.mp3", genre: "Pop"),

        // MARK: - Free aggiuntive (maggio 2026) — riempimento generi sottorappresentati
        // Italian
        RadioStation(id: 345, name: "Italia Festival", country: "Italia", frequency: "—", streamURL: "https://icy.unitedradio.it/um073.mp3", genre: "Italian", isPro: false),
        // Metal
        RadioStation(id: 243, name: "Big R Radio 80s Metal", country: "USA", frequency: "—", streamURL: "http://bigrradio.cdnstream1.com/5186_128", genre: "Metal", isPro: false),
        // Classical
        RadioStation(id: 244, name: "France Musique", country: "Francia", frequency: "91.7", streamURL: "http://direct.francemusique.fr/live/francemusique-midfi.mp3", genre: "Classical", isPro: false),
        // Electronic
        RadioStation(id: 245, name: "EuroDance 90", country: "Francia", frequency: "—", streamURL: "https://stream-eurodance90.fr/radio/8000/128.mp3", genre: "Electronic", isPro: false),
        // J-Pop
        RadioStation(id: 246, name: "Stereo Anime", country: "Giappone", frequency: "—", streamURL: "https://radio.stereoanime.com/listen/stereoanime/128", genre: "J-Pop", isPro: false),
        // Reggae
        RadioStation(id: 247, name: "Reggae Chill Cafe", country: "Canada", frequency: "—", streamURL: "https://maggie.torontocast.com:2020/stream/reggaechillcafe", genre: "Reggae", isPro: false),
        // Sport
        RadioStation(id: 248, name: "Nostalgie", country: "Francia", frequency: "—", streamURL: "https://streaming.nrjaudio.fm/oug7girb92oc", genre: "Pop", isPro: false),
        // Latin
        RadioStation(id: 249, name: "Rumba 98.1", country: "Venezuela", frequency: "98.1", streamURL: "https://cast20.plugstreaming.com:2020/stream/r981/", genre: "Latin", isPro: false),

        // MARK: - Pro aggiuntive (maggio 2026) — riempimento paesi/generi
        // Italian extra
        RadioStation(id: 250, name: "Radio Birikina", country: "Italia", frequency: "—", streamURL: "http://wma01.fluidstream.net/birikina", genre: "Italian"),
        // Classical extra
        RadioStation(id: 251, name: "Your Classical Relax", country: "USA", frequency: "—", streamURL: "http://relax.stream.publicradio.org/relax.mp3", genre: "Classical"),
        // Electronic extra
        RadioStation(id: 346, name: "Lounge Radio Ibiza", country: "Spagna", frequency: "—", streamURL: "https://stream.laut.fm/lounge-radio-ibiza", genre: "Electronic", isPro: true),
        // J-Pop extra
        RadioStation(id: 253, name: "Anime Para Ti", country: "Giappone", frequency: "—", streamURL: "https://stream.zeno.fm/qpn8mkt8c4duv", genre: "J-Pop"),
        // Sport extra
        RadioStation(id: 254, name: "BBC Radio 5 Live", country: "UK", frequency: "909", streamURL: "http://as-hls-ww-live.akamaized.net/pool_89021708/live/ww/bbc_radio_five_live/bbc_radio_five_live.isml/bbc_radio_five_live-audio%3d128000.norewind.m3u8", genre: "Sport"),
        // Paesi con 1 sola stazione — seconda stazione
        RadioStation(id: 255, name: "RdMix 70s 80s 90s", country: "Canada", frequency: "—", streamURL: "https://cast1.torontocast.com:1830/stream", genre: "Oldies"),
        RadioStation(id: 256, name: "Latvijas Radio 2", country: "Lettonia", frequency: "91.5", streamURL: "https://muste.latvijasradio.lv/shoutcast/mp4:lr2a.stream/playlist.m3u8", genre: "Pop"),
        RadioStation(id: 257, name: "Relax FM Lietuva", country: "Lituania", frequency: "—", streamURL: "https://stream1.relaxfm.lt/relaxfm128.mp3", genre: "Easy"),
        RadioStation(id: 258, name: "OK Radio", country: "Serbia", frequency: "—", streamURL: "https://sslstream.okradio.net/", genre: "Pop"),
        RadioStation(id: 261, name: "Cuban Flow Radio", country: "Cuba", frequency: "—", streamURL: "http://nap.casthost.net:9194/stream.mp3", genre: "Latin"),
        RadioStation(id: 262, name: "Romance 106", country: "Cuba", frequency: "106.1", streamURL: "http://s13.myradiostream.com:41400/;", genre: "Latin"),
        RadioStation(id: 263, name: "Radio Pakistan MW", country: "Pakistan", frequency: "1008", streamURL: "https://whmsonic.radio.gov.pk:8042/stream", genre: "World"),
        RadioStation(id: 264, name: "106 Family News", country: "Thailandia", frequency: "106.0", streamURL: "https://radio11.plathong.net/7138/;stream.mp3", genre: "News"),
        RadioStation(id: 265, name: "Bond 92.9 FM", country: "Nigeria", frequency: "92.9", streamURL: "https://go.webgateready.com/bondfm", genre: "World"),
        RadioStation(id: 267, name: "CNR China News", country: "Cina", frequency: "—", streamURL: "https://ngcdn001.cnr.cn/live/zgzs/index.m3u8", genre: "News"),

        // MARK: - Free aggiuntive (maggio 2026) — grandi broadcaster pubblici europei
        RadioStation(id: 268, name: "France Culture", country: "Francia", frequency: "93.5", streamURL: "http://icecast.radiofrance.fr/franceculture-hifi.aac", genre: "Talk", isPro: false),
        RadioStation(id: 269, name: "Deutschlandfunk", country: "Germania", frequency: "101.8", streamURL: "https://st01.sslstream.dlf.de/dlf/01/128/mp3/stream.mp3", genre: "News", isPro: false),
        RadioStation(id: 270, name: "SRo1 Rádio Slovensko", country: "Slovacchia", frequency: "93.9", streamURL: "http://live.slovakradio.sk:8000/Slovensko_256.mp3", genre: "News", isPro: false),
        RadioStation(id: 271, name: "Sveriges Radio P1", country: "Svezia", frequency: "92.4", streamURL: "https://live1.sr.se/p1-mp3-96", genre: "Talk", isPro: false),
        RadioStation(id: 272, name: "DR P4 København", country: "Danimarca", frequency: "94.9", streamURL: "http://live-icy.gslb01.dr.dk/A/A08H.mp3", genre: "Pop", isPro: false),
        RadioStation(id: 273, name: "NRK P1", country: "Norvegia", frequency: "89.3", streamURL: "https://cdn0-47115-liveicecast0.dna.contentdelivery.net/p1_mp3_h", genre: "Pop", isPro: false),
        RadioStation(id: 274, name: "MNM", country: "Belgio", frequency: "101.4", streamURL: "https://quantumcast.vrtcdn.be/mnm/mp3-128/quantumcast.vrtcdn.be/", genre: "Pop", isPro: false),
        RadioStation(id: 275, name: "Radio Swiss Classic", country: "Svizzera", frequency: "—", streamURL: "https://stream.srg-ssr.ch/srgssr/rsc_fr/mp3/128", genre: "Classical", isPro: false),
        RadioStation(id: 276, name: "RTL2 France", country: "Francia", frequency: "103.5", streamURL: "https://live.m6radio.quortex.io/webpHJPXnXrN7B6J7Q8mcqmxP/grouprtl2/national/long/index.m3u8", genre: "Rock", isPro: false),
        RadioStation(id: 277, name: "Rock Antenne", country: "Germania", frequency: "—", streamURL: "https://stream.rockantenne.de/rockantenne/stream/mp3", genre: "Rock", isPro: false),

        // MARK: - Pro aggiuntive (maggio 2026) — top radio-browser globali + nuovi paesi
        RadioStation(id: 278, name: "MANGORADIO", country: "Germania", frequency: "—", streamURL: "https://mangoradio.stream.laut.fm/mangoradio", genre: "Pop"),
        RadioStation(id: 279, name: "REYFM Original", country: "Germania", frequency: "—", streamURL: "https://listen.reyfm.de/original_192kbps.mp3", genre: "Pop"),
        RadioStation(id: 280, name: "RFI Afrique", country: "Francia", frequency: "—", streamURL: "https://rfiafrique64k.ice.infomaniak.ch/rfiafrique-64.mp3", genre: "World"),
        RadioStation(id: 281, name: "Mosaique FM", country: "Tunisia", frequency: "94.9", streamURL: "http://radio.mosaiquefm.net:8000/mosalive", genre: "World"),
        RadioStation(id: 282, name: "Antinea Radio", country: "Algeria", frequency: "—", streamURL: "https://listen.radioking.com/radio/6640/stream/347", genre: "World"),
        RadioStation(id: 283, name: "Deep House Radio", country: "USA", frequency: "—", streamURL: "https://deephouse-radio.com/api/stream/free", genre: "Electronic"),
        RadioStation(id: 284, name: "Bassdrive", country: "USA", frequency: "—", streamURL: "http://stream.bassdrive.uk:8200", genre: "Electronic"),
        RadioStation(id: 285, name: "Christmas Vinyl HD", country: "USA", frequency: "—", streamURL: "https://icecast.walmradio.com:8443/christmas", genre: "Easy"),
        RadioStation(id: 286, name: "80s80s Radio", country: "Germania", frequency: "—", streamURL: "https://streams.80s80s.de/web/mp3-192/streams.80s80s.de/", genre: "Oldies"),
        RadioStation(id: 287, name: "977 80s", country: "USA", frequency: "—", streamURL: "https://playerservices.streamtheworld.com/api/livestream-redirect/977_80.mp3", genre: "Oldies"),
        RadioStation(id: 288, name: "977 The Mix", country: "USA", frequency: "—", streamURL: "https://playerservices.streamtheworld.com/api/livestream-redirect/977_MIX.mp3", genre: "Pop"),
        RadioStation(id: 289, name: "Radio Kiss Kiss Napoli", country: "Italia", frequency: "—", streamURL: "https://ice07.fluidstream.net/KKNapoli.mp3", genre: "Pop"),
        RadioStation(id: 290, name: "RFE/RL Radio Farda", country: "Rep. Ceca", frequency: "—", streamURL: "https://stream.radiojar.com/cp13r2cpn3quv", genre: "News"),

        // MARK: - Free aggiuntive (maggio 2026) — round 4 globale
        RadioStation(id: 291, name: "NPO Radio 4", country: "Olanda", frequency: "94.3", streamURL: "https://icecast.omroep.nl/radio4-bb-mp3", genre: "Classical", isPro: false),
        RadioStation(id: 292, name: "ABC Triple J Unearthed", country: "Australia", frequency: "—", streamURL: "https://streaming.abc-cdn.net.au/audio/hls/triplejunearthed.m3u8?source=web", genre: "Alternative", isPro: false),
        RadioStation(id: 293, name: "Radio Mitre", country: "Argentina", frequency: "790", streamURL: "https://playerservices.streamtheworld.com/api/livestream-redirect/AM790_56.mp3", genre: "News", isPro: false),
        RadioStation(id: 294, name: "METRO 95.1", country: "Argentina", frequency: "95.1", streamURL: "https://playerservices.streamtheworld.com/api/livestream-redirect/METRO.mp3", genre: "Pop", isPro: false),
        RadioStation(id: 295, name: "Kronehit", country: "Austria", frequency: "105.8", streamURL: "https://secureonair.krone.at/kronehit.mp3", genre: "Pop", isPro: false),
        RadioStation(id: 296, name: "Fun Radio France", country: "Francia", frequency: "101.9", streamURL: "https://live.m6radio.quortex.io/webpHJPXnXrN7B6J7Q8mcqmxP/groupfun/national/long/index.m3u8", genre: "Pop", isPro: false),
        RadioStation(id: 297, name: "CADENA 100", country: "Spagna", frequency: "100.0", streamURL: "http://cadena100-streamers-mp3-low.flumotion.com/cope/cadena100-low.mp3", genre: "Pop", isPro: false),
        RadioStation(id: 311, name: "CBS Music FM", country: "Corea del Sud", frequency: "—", streamURL: "https://m-aac.cbs.co.kr/mweb_cbs939/_definst_/cbs939.stream/playlist.m3u8", genre: "Classical", isPro: false),
        RadioStation(id: 312, name: "103 FM", country: "Costa Rica", frequency: "103.1", streamURL: "https://playerservices.streamtheworld.com/api/livestream-redirect/CRC_103_1AAC.aac", genre: "Pop", isPro: false),
        RadioStation(id: 313, name: "Radio La Otra", country: "Ecuador", frequency: "91.3", streamURL: "https://laotrafm.makrodigital.com/stream/laotrafmquito", genre: "Talk", isPro: false),
        RadioStation(id: 314, name: "Stereo 100", country: "Guatemala", frequency: "100.0", streamURL: "https://sh1.radioonlinehd.com:8056/stream?type=.mp3", genre: "Latin", isPro: false),
        RadioStation(id: 315, name: "Fabulosa Estéreo", country: "Panama", frequency: "100.5", streamURL: "https://www.streaming507.net:8130/stream", genre: "Latin", isPro: false),
        RadioStation(id: 316, name: "Salsa Radio", country: "Rep. Dominicana", frequency: "—", streamURL: "http://radio.domiplay.net:2002/", genre: "Salsa", isPro: false),
        RadioStation(id: 317, name: "Al Bal Radio", country: "Libano", frequency: "—", streamURL: "https://albal-lbnet2.radioca.st/stream", genre: "Arabic", isPro: false),
        RadioStation(id: 318, name: "Sky News Arabia Radio", country: "Emirati Arabi Uniti", frequency: "—", streamURL: "https://stream.skynewsarabia.com/hls/sna.m3u8", genre: "News", isPro: false),

        // MARK: - Pro aggiuntive (maggio 2026) — round 4 globale
        RadioStation(id: 298, name: "ROCK FM Russia", country: "Russia", frequency: "—", streamURL: "http://nashe1.hostingradio.ru/rock-128.mp3", genre: "Rock"),
        RadioStation(id: 299, name: "Dorozhnoe Radio", country: "Russia", frequency: "—", streamURL: "http://dorognoe.hostingradio.ru:8000/radio", genre: "Pop"),
        RadioStation(id: 300, name: "Radio Vanya", country: "Russia", frequency: "—", streamURL: "https://icecast-radiovanya.cdnvideo.ru/radiovanya", genre: "Pop"),
        RadioStation(id: 301, name: "DFM Russian Dance", country: "Russia", frequency: "—", streamURL: "https://dfm-dfmrusdance.hostingradio.ru/dfmrusdance96.aacp", genre: "Dance"),
        RadioStation(id: 302, name: "Radio Russkie Pesni", country: "Russia", frequency: "—", streamURL: "http://listen.rusongs.ru/ru-mp3-128", genre: "Pop"),
        RadioStation(id: 303, name: "WALM HD", country: "USA", frequency: "—", streamURL: "https://icecast.walmradio.com:8443/walm", genre: "Eclectic"),
        RadioStation(id: 304, name: "WALM Old Time Radio", country: "USA", frequency: "—", streamURL: "https://icecast.walmradio.com:8443/otr", genre: "Eclectic"),
        RadioStation(id: 305, name: "Ambient Sleeping Pill", country: "USA", frequency: "—", streamURL: "http://radio.stereoscenic.com/asp-h", genre: "Electronic"),
        RadioStation(id: 347, name: "181.fm Super 70s", country: "USA", frequency: "—", streamURL: "http://listen.181fm.com/181-70s_128k.mp3", genre: "Oldies", isPro: true),
        RadioStation(id: 307, name: "Dance Wave Retro!", country: "Ungheria", frequency: "—", streamURL: "http://stream1.dancewave.online:8080/retrodance.mp3", genre: "Dance"),
        RadioStation(id: 308, name: "Radio Disney Mexico", country: "Messico", frequency: "92.1", streamURL: "https://playerservices.streamtheworld.com/api/livestream-redirect/XHFOFMAAC.aac", genre: "Pop"),
        RadioStation(id: 309, name: "Radio FG", country: "Francia", frequency: "—", streamURL: "https://radiofg.impek.com/fg.mp3", genre: "Dance"),
        RadioStation(id: 310, name: "Antena 3 Portugal", country: "Portogallo", frequency: "100.3", streamURL: "http://streaming-live-app.rtp.pt/liveradio/antena380a/playlist.m3u8", genre: "Pop"),
        RadioStation(id: 319, name: "95.5 Jazz", country: "Costa Rica", frequency: "—", streamURL: "https://streaming.radio.co/s36bd2a451/listen", genre: "Jazz"),
        RadioStation(id: 320, name: "Radio Canela", country: "Ecuador", frequency: "—", streamURL: "https://canelaradio.makrodigital.com:9280/stream", genre: "Latin"),
        RadioStation(id: 321, name: "L.A. Mega", country: "Panama", frequency: "98.1", streamURL: "https://usest-mcp1.golivestream.net:19360/lamega981fm/lamega981fm.m3u8", genre: "Latin"),
        RadioStation(id: 322, name: "Bachata Radio", country: "Rep. Dominicana", frequency: "—", streamURL: "http://radio.domiplay.net:8002/", genre: "Bachata"),
        RadioStation(id: 323, name: "Adeem", country: "Libano", frequency: "—", streamURL: "https://usa19.fastcast4u.com/adeem", genre: "Arabic"),
        RadioStation(id: 324, name: "Free FM 80 Tokyo", country: "Giappone", frequency: "—", streamURL: "https://freefm80.radioca.st/", genre: "80s"),
        RadioStation(id: 325, name: "Exclusively Pink Floyd", country: "Emirati Arabi Uniti", frequency: "—", streamURL: "https://streaming.exclusive.radio/er/pinkfloyd/icecast.audio", genre: "Rock"),

        // MARK: - Free aggiuntive (maggio 2026) — grandi broadcaster + flagship verificate via radio-browser + curl
        RadioStation(id: 326, name: "RMC", country: "Francia", frequency: "—", streamURL: "https://audio.bfmtv.com/rmcradio_128.mp3", genre: "Talk", isPro: false),
        RadioStation(id: 327, name: "BFM Radio", country: "Francia", frequency: "—", streamURL: "https://audio.bfmtv.com/bfmradio_128.mp3", genre: "News", isPro: false),
        RadioStation(id: 328, name: "Sud Radio", country: "Francia", frequency: "—", streamURL: "https://ice.creacast.com/sudradio", genre: "Talk", isPro: false),
        RadioStation(id: 329, name: "LOS 40 Principales", country: "Spagna", frequency: "—", streamURL: "https://playerservices.streamtheworld.com/api/livestream-redirect/Los40.mp3", genre: "Pop", isPro: false),
        RadioStation(id: 330, name: "Heart 70s", country: "UK", frequency: "—", streamURL: "https://media-ssl.musicradio.com/Heart70sMP3", genre: "Oldies", isPro: false),
        RadioStation(id: 331, name: "Gold", country: "UK", frequency: "—", streamURL: "https://media-ssl.musicradio.com/GoldMP3", genre: "Oldies", isPro: false),
        RadioStation(id: 332, name: "SomaFM Groove Salad", country: "USA", frequency: "—", streamURL: "https://ice5.somafm.com/groovesalad-128-mp3", genre: "Electronic", isPro: false),
        RadioStation(id: 333, name: "SomaFM Secret Agent", country: "USA", frequency: "—", streamURL: "https://ice6.somafm.com/secretagent-128-mp3", genre: "Easy", isPro: false),
        RadioStation(id: 334, name: "Virgin Radio Romania", country: "Romania", frequency: "—", streamURL: "https://astreaming.edi.ro:8443/VirginRadio_aac", genre: "Dance", isPro: false),

        // MARK: - Pro aggiuntive (maggio 2026) — nicchia / specializzate verificate via radio-browser + curl
        RadioStation(id: 335, name: "SomaFM Space Station", country: "USA", frequency: "—", streamURL: "https://ice5.somafm.com/spacestation-128-aac", genre: "Electronic", isPro: true),
        RadioStation(id: 336, name: "SomaFM Underground 80s", country: "USA", frequency: "—", streamURL: "https://ice6.somafm.com/u80s-128-mp3", genre: "80s", isPro: true),
        RadioStation(id: 337, name: "SomaFM Indie Pop Rocks", country: "USA", frequency: "—", streamURL: "https://ice6.somafm.com/indiepop-128-aac", genre: "Alternative", isPro: true),
        RadioStation(id: 338, name: "SomaFM PopTron", country: "USA", frequency: "—", streamURL: "https://ice2.somafm.com/poptron-128-mp3", genre: "Electronic", isPro: true),
        RadioStation(id: 339, name: "REYFM Houseparty", country: "Germania", frequency: "—", streamURL: "https://listen.reyfm.de/houseparty_192kbps.mp3", genre: "Dance", isPro: true),
        RadioStation(id: 340, name: "Nostalgie Dance 90", country: "Francia", frequency: "—", streamURL: "https://stream.rcs.revma.com/54xm7543ehuvv", genre: "Dance", isPro: true),
        RadioStation(id: 341, name: "Radio Mirchi", country: "India", frequency: "—", streamURL: "https://eu8.fastcast4u.com/proxy/clyedupq/stream", genre: "Bollywood", isPro: true),
        RadioStation(id: 342, name: "Funky Radio", country: "USA", frequency: "—", streamURL: "https://funkyradio.streamingmedia.it/play.mp3", genre: "Urban", isPro: true),
        RadioStation(id: 343, name: "ABC Lounge Radio", country: "Francia", frequency: "—", streamURL: "https://str1.openstream.co/589", genre: "Jazz", isPro: true),

        // MARK: - Dicembre 2026: almeno una radio gratuita per ogni Paese, e i Paesi che mancavano.
        // Provate una per una con AVPlayer il 27/12/2026.
        RadioStation(id: 348, name: "La Mejor Monterrey", country: "Messico", frequency: "92.5", streamURL: "https://playerservices.streamtheworld.com/api/livestream-redirect/XHSROFM_SC", genre: "Latin", isPro: false),
        RadioStation(id: 349, name: "Alfa 91.3", country: "Messico", frequency: "91.3", streamURL: "https://playerservices.streamtheworld.com/api/livestream-redirect/XHFAJ_FMAAC.aac", genre: "Pop", isPro: false),
        RadioStation(id: 350, name: "La Z", country: "Messico", frequency: "107.3", streamURL: "https://playerservices.streamtheworld.com/api/livestream-redirect/XEQR_FMAAC.aac", genre: "Latin", isPro: false),
        RadioStation(id: 351, name: "Amor 95.3", country: "Messico", frequency: "95.3", streamURL: "https://playerservices.streamtheworld.com/api/livestream-redirect/XHSHFMAAC.aac", genre: "Easy", isPro: false),
        RadioStation(id: 352, name: "Rock en Español", country: "Messico", frequency: "—", streamURL: "https://playerservices.streamtheworld.com/api/livestream-redirect/ACIR20_s01AAC.aac", genre: "Rock", isPro: false),
        RadioStation(id: 353, name: "Cumbia Total", country: "Messico", frequency: "—", streamURL: "https://playerservices.streamtheworld.com/api/livestream-redirect/ACIR40_S01AAC.aac", genre: "Latin", isPro: false),
        RadioStation(id: 354, name: "El Fonógrafo", country: "Messico", frequency: "—", streamURL: "https://playerservices.streamtheworld.com/api/livestream-redirect/XEJP_AMAAC.aac", genre: "Oldies", isPro: false),
        RadioStation(id: 355, name: "Radio Fórmula", country: "Messico", frequency: "103.3", streamURL: "https://mdstrm.com/audio/6102ce7ef33d0b0830ec3adc/live.m3u8", genre: "News", isPro: false),
        RadioStation(id: 356, name: "La Ke Buena", country: "Messico", frequency: "92.9", streamURL: "https://playerservices.streamtheworld.com/api/livestream-redirect/KEBUENAAAC.aac", genre: "Latin", isPro: true),
        RadioStation(id: 357, name: "Mix 106.5", country: "Messico", frequency: "106.5", streamURL: "https://playerservices.streamtheworld.com/api/livestream-redirect/XHDFMFMAAC.aac", genre: "Pop", isPro: true),
        RadioStation(id: 358, name: "La Mejor Querétaro", country: "Messico", frequency: "92.7", streamURL: "https://playerservices.streamtheworld.com/api/livestream-redirect/XHXEAAC.aac", genre: "Latin", isPro: true),
        RadioStation(id: 359, name: "Banda 93.3", country: "Messico", frequency: "93.3", streamURL: "https://playerservices.streamtheworld.com/api/livestream-redirect/XHQQ_FMAAC.aac", genre: "Latin", isPro: true),
        RadioStation(id: 360, name: "Tríos y Boleros", country: "Messico", frequency: "—", streamURL: "https://playerservices.streamtheworld.com/api/livestream-redirect/ACIR17_s01AAC.aac", genre: "Latin", isPro: true),
        RadioStation(id: 361, name: "Exa FM Monterrey", country: "Messico", frequency: "97.3", streamURL: "https://playerservices.streamtheworld.com/api/livestream-redirect/XHRSMTYFMAAC.aac", genre: "Pop", isPro: true),
        RadioStation(id: 362, name: "La Octava", country: "Messico", frequency: "88.1", streamURL: "https://playerservices.streamtheworld.com/api/livestream-redirect/XHFO_FMAAC.aac", genre: "News", isPro: true),
        RadioStation(id: 363, name: "Arman FM", country: "Afghanistan", frequency: "98.1", streamURL: "https://stream.zeno.fm/zhsfxpeqczzvv", genre: "Pop", isPro: false),
        RadioStation(id: 364, name: "Aykhanum Radio", country: "Afghanistan", frequency: "—", streamURL: "https://stream.zeno.fm/ynwu3bzocuauv", genre: "World", isPro: true),
        RadioStation(id: 365, name: "My Music Radio", country: "Albania", frequency: "97.3", streamURL: "https://live.top-media.al/mmr", genre: "Pop", isPro: false),
        RadioStation(id: 366, name: "Club FM", country: "Albania", frequency: "100.4", streamURL: "https://cp1.sednastream.com/proxy/clubfm?mp=/stream", genre: "Dance", isPro: false),
        RadioStation(id: 367, name: "Radio Shqip", country: "Albania", frequency: "92.0", streamURL: "https://cp1.sednastream.com/proxy/radioshqip?mp=/stream", genre: "World", isPro: true),
        RadioStation(id: 368, name: "Jil FM", country: "Algeria", frequency: "—", streamURL: "https://webradio1.tda.dz:8001/Jeunesse_64K.mp3", genre: "Pop", isPro: false),
        RadioStation(id: 369, name: "El Bahdja", country: "Algeria", frequency: "—", streamURL: "https://webradio3.tda.dz:8001/ElBahdja_64K.mp3", genre: "Arabic", isPro: false),
        RadioStation(id: 370, name: "Flaix FM Andorra", country: "Andorra", frequency: "—", streamURL: "https://streaming.giraweb.com/8020/stream", genre: "Dance", isPro: false),
        RadioStation(id: 371, name: "Rádio Luanda", country: "Angola", frequency: "—", streamURL: "https://paineldj5.com.br:20089/stream", genre: "Pop", isPro: false),
        RadioStation(id: 372, name: "Rádio MFM", country: "Angola", frequency: "—", streamURL: "https://centova87.instainternet.com/proxy/radiomfm?mp=/live", genre: "News", isPro: true),
        RadioStation(id: 373, name: "MBC FM", country: "Arabia Saudita", frequency: "—", streamURL: "https://radio-mbcfm.mbc.net/radio-mbcfm_1.m3u8", genre: "Arabic", isPro: false),
        RadioStation(id: 374, name: "Panorama FM", country: "Arabia Saudita", frequency: "—", streamURL: "https://radio-panoramafm.mbc.net/radio-panoramafm_1.m3u8", genre: "Arabic", isPro: true),
        RadioStation(id: 375, name: "Lav Radio", country: "Armenia", frequency: "—", streamURL: "https://eu.stream4cast.com/proxy/lavradio/stream", genre: "Pop", isPro: false),
        RadioStation(id: 376, name: "Public Radio of Armenia", country: "Armenia", frequency: "—", streamURL: "https://eu1.stream4cast.com/proxy/publicra/stream", genre: "News", isPro: false),
        RadioStation(id: 377, name: "Xəzər FM", country: "Azerbaigian", frequency: "103.0", streamURL: "https://s40.myradiostream.com/:22546/listen.mp3", genre: "Pop", isPro: false),
        RadioStation(id: 378, name: "Yurd FM", country: "Azerbaigian", frequency: "—", streamURL: "https://icecast.livetv.az/yurdfm", genre: "World", isPro: true),
        RadioStation(id: 379, name: "More 94 FM", country: "Bahamas", frequency: "94.9", streamURL: "https://morefmbahamas.radioca.st/stream", genre: "Pop", isPro: false),
        RadioStation(id: 380, name: "Live FM 107.2", country: "Bahrein", frequency: "107.2", streamURL: "https://stream.aiir.com/dbv0rxpwp6ytv", genre: "Pop", isPro: false),
        RadioStation(id: 381, name: "Mellow Bangla", country: "Bangladesh", frequency: "—", streamURL: "https://radio.mellowbangla.com/stream", genre: "Pop", isPro: false),
        RadioStation(id: 382, name: "Peoples Radio", country: "Bangladesh", frequency: "91.6", streamURL: "https://s3.myradiostream.com:14498/listen.mp3", genre: "Pop", isPro: false),
        RadioStation(id: 383, name: "HOTT 95.3", country: "Barbados", frequency: "95.3", streamURL: "https://ice64.securenetsystems.net/HOTT953", genre: "Urban", isPro: false),
        RadioStation(id: 384, name: "VOB", country: "Barbados", frequency: "92.9", streamURL: "https://ice66.securenetsystems.net:80/VOB929", genre: "News", isPro: true),
        RadioStation(id: 385, name: "Magic 102.7", country: "Bermuda", frequency: "102.7", streamURL: "https://iic.streamguys1.com/MAGIC", genre: "Easy", isPro: false),
        RadioStation(id: 386, name: "Radius FM", country: "Bielorussia", frequency: "—", streamURL: "https://stream2.datacenter.by/radiusfm_main", genre: "Pop", isPro: false),
        RadioStation(id: 387, name: "Radio Unistar", country: "Bielorussia", frequency: "—", streamURL: "https://edge2.usp.unistar.by/hls/unistar_main/96k.m3u8", genre: "Pop", isPro: true),
        RadioStation(id: 388, name: "Stereo 97", country: "Bolivia", frequency: "—", streamURL: "https://stream.consultoradas.com/8340/stream", genre: "Pop", isPro: false),
        RadioStation(id: 389, name: "Radio Gigante", country: "Bolivia", frequency: "—", streamURL: "https://cloudstream2032.conectarhosting.com:7311/;", genre: "Latin", isPro: false),
        RadioStation(id: 390, name: "Radio Panamericana Bolivia", country: "Bolivia", frequency: "—", streamURL: "https://stream.zeno.fm/pnwpbyfambruv", genre: "News", isPro: false),
        RadioStation(id: 391, name: "Radio Fides La Paz", country: "Bolivia", frequency: "—", streamURL: "https://usa13.fastcast4u.com/proxy/fideslapaz?mp=/1", genre: "News", isPro: true),
        RadioStation(id: 392, name: "Radio M Plus", country: "Bosnia ed Erzegovina", frequency: "—", streamURL: "https://team-data.ba:10000/stream", genre: "World", isPro: false),
        RadioStation(id: 393, name: "Antena Sarajevo", country: "Bosnia ed Erzegovina", frequency: "—", streamURL: "https://stream.rsgmedia.ba/listen/antena_sarajevo/radio.mp3", genre: "Pop", isPro: false),
        RadioStation(id: 394, name: "BH Radio 1", country: "Bosnia ed Erzegovina", frequency: "—", streamURL: "https://webtvstream.bhtelecom.ba/bh_radio1.m3u8", genre: "News", isPro: true),
        RadioStation(id: 395, name: "Antena 1", country: "Brasile", frequency: "94.7", streamURL: "https://antenaone.crossradio.com.br/stream/1/", genre: "Easy", isPro: false),
        RadioStation(id: 396, name: "CBN São Paulo", country: "Brasile", frequency: "—", streamURL: "https://playerservices.streamtheworld.com/api/livestream-redirect/CBN_SPAAC.aac", genre: "News", isPro: false),
        RadioStation(id: 397, name: "89 A Rádio Rock", country: "Brasile", frequency: "89.1", streamURL: "https://playerservices.streamtheworld.com/api/livestream-redirect/RADIO_89FM_ADP.aac", genre: "Rock", isPro: true),
        RadioStation(id: 398, name: "BandNews FM São Paulo", country: "Brasile", frequency: "—", streamURL: "https://playerservices.streamtheworld.com/api/livestream-redirect/BANDNEWSFM_SPAAC.m3u8", genre: "News", isPro: true),
        RadioStation(id: 399, name: "Radio Vanilla", country: "Bulgaria", frequency: "—", streamURL: "https://play.global.audio/vanillahi.aac", genre: "Easy", isPro: false),
        RadioStation(id: 400, name: "Radio Veselina", country: "Bulgaria", frequency: "—", streamURL: "https://bss1.neterra.tv/veselina/veselina.m3u8", genre: "World", isPro: false),
        RadioStation(id: 401, name: "Radio Biwi Inter", country: "Burkina Faso", frequency: "—", streamURL: "https://sonic.mediacp.eu/8040/;", genre: "World", isPro: false),
        RadioStation(id: 402, name: "Pop Radio 21", country: "Cambogia", frequency: "—", streamURL: "https://listen.radioking.com/radio/318317/stream/365846", genre: "Pop", isPro: false),
        RadioStation(id: 403, name: "Sweet FM Siem Reap", country: "Cambogia", frequency: "88.0", streamURL: "https://n12.rcs.revma.com/whn9hqwstk3vv", genre: "Pop", isPro: true),
        RadioStation(id: 404, name: "Radio Balafon", country: "Camerun", frequency: "—", streamURL: "https://broadcasting-channels.com:9043/listen.mp3", genre: "World", isPro: false),
        RadioStation(id: 405, name: "CRTV Poste National", country: "Camerun", frequency: "—", streamURL: "https://10gb1.acangroup.org:8000/postenational", genre: "News", isPro: true),
        RadioStation(id: 406, name: "RCV+", country: "Capo Verde", frequency: "—", streamURL: "https://a8.my-control-panel.com:8670/radio.mp3", genre: "World", isPro: false),
        RadioStation(id: 407, name: "Los 40 Chile", country: "Cile", frequency: "—", streamURL: "https://playerservices.streamtheworld.com/api/livestream-redirect/LOS40_CHILEAAC.aac", genre: "Pop", isPro: false),
        RadioStation(id: 408, name: "Radio Cooperativa", country: "Cile", frequency: "—", streamURL: "https://unlimited3-cl.dps.live/cooperativafm/mp3/icecast.audio", genre: "News", isPro: false),
        RadioStation(id: 409, name: "ADN Radio", country: "Cile", frequency: "—", streamURL: "https://playerservices.streamtheworld.com/api/livestream-redirect/ADNAAC.aac", genre: "Sport", isPro: true),
        RadioStation(id: 410, name: "CNR Music Radio", country: "Cina", frequency: "—", streamURL: "https://ngcdn001.cnr.cn/live/yyzs/index.m3u8", genre: "Pop", isPro: false),
        RadioStation(id: 411, name: "Zucca Radio", country: "Cipro", frequency: "—", streamURL: "https://stream.zuccaradio.com/stream", genre: "Pop", isPro: false),
        RadioStation(id: 412, name: "Radio Navagio", country: "Cipro", frequency: "—", streamURL: "https://radio-navagio.com/stream", genre: "World", isPro: true),
        RadioStation(id: 413, name: "Olímpica Stereo Bogotá", country: "Colombia", frequency: "105.9", streamURL: "https://playerservices.streamtheworld.com/api/livestream-redirect/OLP_BOGOTAAAC.aac", genre: "Latin", isPro: false),
        RadioStation(id: 414, name: "Radioacktiva", country: "Colombia", frequency: "97.9", streamURL: "https://playerservices.streamtheworld.com/api/livestream-redirect/RADIO_ACTIVAAAC.aac", genre: "Rock", isPro: false),
        RadioStation(id: 415, name: "Bésame Medellín", country: "Colombia", frequency: "94.9", streamURL: "https://playerservices.streamtheworld.com/api/livestream-redirect/BESAME_MEDELLINAAC.aac", genre: "Easy", isPro: true),
        RadioStation(id: 416, name: "Top Congo FM", country: "Congo", frequency: "—", streamURL: "https://topcongofm2.ice.infomaniak.ch/topcongofm2-64.mp3", genre: "News", isPro: false),
        RadioStation(id: 417, name: "Alpha Blondy FM", country: "Costa d'Avorio", frequency: "—", streamURL: "https://listen.radioking.com/radio/364633/stream/414370", genre: "Reggae", isPro: false),
        RadioStation(id: 418, name: "Radio Côte d'Ivoire", country: "Costa d'Avorio", frequency: "—", streamURL: "https://play.radioking.io/radio-cote-divoire1", genre: "News", isPro: false),
        RadioStation(id: 419, name: "Antena Zagreb", country: "Croazia", frequency: "—", streamURL: "https://audio.social3.hr/listen/antena_aac/radio", genre: "Pop", isPro: false),
        RadioStation(id: 420, name: "Radio Campesina Cubana", country: "Cuba", frequency: "—", streamURL: "https://stream.laut.fm/radiocampesinacubana", genre: "Salsa", isPro: false),
        RadioStation(id: 421, name: "On Sport FM", country: "Egitto", frequency: "—", streamURL: "https://carina.streamerr.co:2020/stream/OnSportFM", genre: "Sport", isPro: false),
        RadioStation(id: 422, name: "ABC", country: "El Salvador", frequency: "100.1", streamURL: "https://streaming.rcs.com.sv/proxy/abc/stream", genre: "Pop", isPro: false),
        RadioStation(id: 423, name: "YSKL", country: "El Salvador", frequency: "104.1", streamURL: "https://media.dominiocreativo.com:8000/stream/1/", genre: "News", isPro: false),
        RadioStation(id: 424, name: "Radio Astral", country: "El Salvador", frequency: "102.9", streamURL: "https://free.rcast.net/74066", genre: "Rock", isPro: true),
        RadioStation(id: 425, name: "Star FM Eesti", country: "Estonia", frequency: "—", streamURL: "https://ice.leviracloud.eu/star96-aac", genre: "Pop", isPro: false),
        RadioStation(id: 426, name: "Relax Cafe", country: "Estonia", frequency: "—", streamURL: "https://stream.relaxfm.ee/cafe", genre: "Easy", isPro: true),
        RadioStation(id: 427, name: "Sheger FM", country: "Etiopia", frequency: "102.1", streamURL: "https://stream.zenolive.com/y91n1vtbaw5tv", genre: "Talk", isPro: false),
        RadioStation(id: 428, name: "Ethio FM", country: "Etiopia", frequency: "107.8", streamURL: "https://stream.zeno.fm/72y045deqeruv", genre: "News", isPro: true),
        RadioStation(id: 429, name: "Legend FM", country: "Fiji", frequency: "—", streamURL: "https://stream.rcs.revma.com/7wnnz47a303vv", genre: "Easy", isPro: false),
        RadioStation(id: 430, name: "Radio Sargam", country: "Fiji", frequency: "—", streamURL: "https://stream.rcs.revma.com/8a38ru8a303vv", genre: "Bollywood", isPro: true),
        RadioStation(id: 431, name: "DZRH Manila", country: "Filippine", frequency: "—", streamURL: "https://azura.dzrh.com.ph/listen/dzrh_manila/radio.mp3", genre: "News", isPro: false),
        RadioStation(id: 432, name: "Radio SuomiPop", country: "Finlandia", frequency: "—", streamURL: "https://aud-stream-suomipop.nm-elemental.nelonenmedia.fi/playlist-256000.m3u8", genre: "Pop", isPro: false),
        RadioStation(id: 433, name: "Ar Daidardo", country: "Georgia", frequency: "—", streamURL: "https://tv.cdn.xsg.ge/cld9-0386/ardaidardo/tracks-a1/mono.m3u8", genre: "Pop", isPro: false),
        RadioStation(id: 434, name: "Radio Chveneburi", country: "Georgia", frequency: "—", streamURL: "https://radio.cdn.xsg.ge/cld9-1050/chveneburi/index.m3u8", genre: "World", isPro: true),
        RadioStation(id: 435, name: "Joy FM", country: "Ghana", frequency: "99.7", streamURL: "https://mmg.streamguys1.com/JoyFM-mp3", genre: "News", isPro: false),
        RadioStation(id: 436, name: "Peace FM", country: "Ghana", frequency: "104.3", streamURL: "https://peacefm-atunwadigital.streamguys1.com/peacefm", genre: "Talk", isPro: false),
        RadioStation(id: 437, name: "Ghana Music Radio", country: "Ghana", frequency: "—", streamURL: "https://streaming.radio.co/s92f890821/listen", genre: "Urban", isPro: true),
        RadioStation(id: 438, name: "ZIP 103 FM", country: "Giamaica", frequency: "103.0", streamURL: "https://stream.zeno.fm/c0ytcn43vxquv", genre: "Reggae", isPro: false),
        RadioStation(id: 439, name: "RJR 94 FM", country: "Giamaica", frequency: "94.0", streamURL: "https://stream.zeno.fm/ebqnzkvyv9duv", genre: "News", isPro: false),
        RadioStation(id: 440, name: "Mazaj FM", country: "Giordania", frequency: "—", streamURL: "https://mazajfm.ice.infomaniak.ch/mazajfm-192.mp3", genre: "Arabic", isPro: false),
        RadioStation(id: 441, name: "Radio Hala", country: "Giordania", frequency: "—", streamURL: "https://hala-alrayamedia.radioca.st/;", genre: "Pop", isPro: false),
        RadioStation(id: 442, name: "ERT Zeppelin", country: "Grecia", frequency: "—", streamURL: "https://radiostreaming.ert.gr/ert-zeppelin", genre: "Rock", isPro: false),
        RadioStation(id: 443, name: "KNR", country: "Groenlandia", frequency: "—", streamURL: "https://i1.cdn.jetstre.am:8000/sz=knr=audio192", genre: "News", isPro: false),
        RadioStation(id: 444, name: "Caraïbes FM", country: "Haiti", frequency: "—", streamURL: "https://stream.zeno.fm/54k0v7x14neuv", genre: "News", isPro: false),
        RadioStation(id: 445, name: "Radio Scoop FM", country: "Haiti", frequency: "107.7", streamURL: "https://studio.sitegenial.com/8006/stream", genre: "Talk", isPro: false),
        RadioStation(id: 446, name: "Estéreo Clase", country: "Honduras", frequency: "92.9", streamURL: "https://stream.zeno.fm/k6grbcx0zceuv", genre: "Oldies", isPro: false),
        RadioStation(id: 447, name: "HRN", country: "Honduras", frequency: "—", streamURL: "https://ice42.securenetsystems.net/HRN", genre: "News", isPro: false),
        RadioStation(id: 448, name: "Rock N' Pop", country: "Honduras", frequency: "—", streamURL: "https://ice42.securenetsystems.net/ROCKNPOP", genre: "Rock", isPro: true),
        RadioStation(id: 449, name: "RTHK Putonghua", country: "Hong Kong", frequency: "—", streamURL: "https://rthkradiopth-live.akamaized.net/hls/live/2040082/radiopth/master.m3u8", genre: "News", isPro: false),
        RadioStation(id: 450, name: "Mettaswara Koplo", country: "Indonesia", frequency: "—", streamURL: "https://mettaswara.com:8700//koplo", genre: "World", isPro: false),
        RadioStation(id: 451, name: "RRI Pro 3", country: "Indonesia", frequency: "—", streamURL: "https://stream-node0.rri.co.id/streaming/14/9014/kbrn.mp3", genre: "News", isPro: false),
        RadioStation(id: 452, name: "Radio Navahang", country: "Iran", frequency: "—", streamURL: "https://navairan.com/;stream.nsv", genre: "Pop", isPro: false),
        RadioStation(id: 453, name: "Radio Faaz", country: "Iran", frequency: "—", streamURL: "https://free.rcast.net/230792", genre: "Pop", isPro: true),
        RadioStation(id: 454, name: "Sumer FM", country: "Iraq", frequency: "—", streamURL: "https://l3.itworkscdn.net/itwaudio/9012/stream", genre: "Arabic", isPro: false),
        RadioStation(id: 455, name: "80s Bylgjan", country: "Islanda", frequency: "—", streamURL: "https://icecast.visir.is/orb80s.aac", genre: "80s", isPro: false),
        RadioStation(id: 456, name: "Glglz", country: "Israele", frequency: "—", streamURL: "https://api.bynetcdn.com/Redirector/glz/glglz/ICE-LIVE", genre: "Pop", isPro: false),
        RadioStation(id: 457, name: "Kan Gimel", country: "Israele", frequency: "—", streamURL: "https://27873.live.streamtheworld.com/KAN_GIMMEL.mp3", genre: "Pop", isPro: true),
        RadioStation(id: 458, name: "Zhana FM", country: "Kazakistan", frequency: "—", streamURL: "https://live.zhanafm.kz:8443/zhanafm_onair", genre: "Pop", isPro: false),
        RadioStation(id: 459, name: "NS Radio Rock", country: "Kazakistan", frequency: "—", streamURL: "https://icecast.ns.kz/radions", genre: "Rock", isPro: true),
        RadioStation(id: 460, name: "Classic 105", country: "Kenya", frequency: "105.2", streamURL: "https://classic105-atunwadigital.streamguys1.com/classic105", genre: "Pop", isPro: false),
        RadioStation(id: 461, name: "Radio Citizen", country: "Kenya", frequency: "—", streamURL: "https://radiocitizen-atunwadigital.streamguys1.com/radiocitizen/playlist.m3u8", genre: "Talk", isPro: false),
        RadioStation(id: 462, name: "Radio Plus", country: "Kosovo", frequency: "—", streamURL: "https://cast2.my-control-panel.com/proxy/radiopl1/stream", genre: "Pop", isPro: false),
        RadioStation(id: 463, name: "Radio Kuwait", country: "Kuwait", frequency: "—", streamURL: "https://kwtkrdota.cdn.mangomolo.com/k1rdo/k1rdo.stream_aac/chunklist.m3u8", genre: "News", isPro: false),
        RadioStation(id: 464, name: "Retro FM 70 80 90", country: "Lettonia", frequency: "—", streamURL: "https://playerservices.streamtheworld.com/api/livestream-redirect/RETRO_LATVIJA_FM_70_80_90S.mp3", genre: "Oldies", isPro: false),
        RadioStation(id: 465, name: "Radio Funoon Tripoli", country: "Libia", frequency: "—", streamURL: "https://stream.zeno.fm/z9wfrdpmgg0uv", genre: "Arabic", isPro: false),
        RadioStation(id: 466, name: "Radijas Lietus", country: "Lituania", frequency: "—", streamURL: "https://stream.m-1.fm/lietus/mp3", genre: "Pop", isPro: false),
        RadioStation(id: 467, name: "Free Radio Luxembourg", country: "Lussemburgo", frequency: "—", streamURL: "https://listen.radioking.com/radio/66160/stream/137599", genre: "Pop", isPro: false),
        RadioStation(id: 468, name: "Radio Bubamara", country: "Macedonia del Nord", frequency: "105.2", streamURL: "https://stream.bubamara.com.mk/live", genre: "Pop", isPro: false),
        RadioStation(id: 469, name: "Jazz FM Skopje", country: "Macedonia del Nord", frequency: "—", streamURL: "https://radio.jazzfm.mk/listen/jazzfm/live", genre: "Jazz", isPro: true),
        RadioStation(id: 470, name: "Top Radio Madagascar", country: "Madagascar", frequency: "102.8", streamURL: "https://listen.radioking.com/radio/309053/stream/356036", genre: "Pop", isPro: false),
        RadioStation(id: 471, name: "Sinar FM", country: "Malesia", frequency: "—", streamURL: "https://n08a-eu.rcs.revma.com/azatk0tbv4uvv/8_1ksmof3jo7vso02/playlist.m3u8", genre: "Pop", isPro: false),
        RadioStation(id: 472, name: "Radio Dambé", country: "Mali", frequency: "—", streamURL: "https://stream.zenolive.com/pynbqy45xreuv", genre: "World", isPro: false),
        RadioStation(id: 473, name: "89.7 Bay", country: "Malta", frequency: "89.7", streamURL: "https://stream.v3.network/proxy/897bay/stream.mp3", genre: "Pop", isPro: false),
        RadioStation(id: 474, name: "Magic Malta", country: "Malta", frequency: "—", streamURL: "https://s46.myradiostream.com:6076/stream", genre: "Easy", isPro: true),
        RadioStation(id: 475, name: "Hit Radio", country: "Marocco", frequency: "—", streamURL: "https://stream.zeno.fm/une3a02mb", genre: "Pop", isPro: false),
        RadioStation(id: 476, name: "Medi1 Tarab", country: "Marocco", frequency: "—", streamURL: "https://cdn.live.easybroadcast.io/medi1radio/Tarab", genre: "Arabic", isPro: true),
        RadioStation(id: 477, name: "Radio One Mauritius", country: "Mauritius", frequency: "—", streamURL: "https://centova57.instainternet.com/proxy/vivavoceltd?mp=/stream", genre: "Pop", isPro: false),
        RadioStation(id: 478, name: "Radio Plus Mauritius", country: "Mauritius", frequency: "—", streamURL: "https://stream.radioplus.mu:8000/radio.mp3", genre: "News", isPro: false),
        RadioStation(id: 479, name: "Radio Noroc", country: "Moldavia", frequency: "—", streamURL: "https://stream.noroc.tv/radionoroc_128", genre: "Pop", isPro: false),
        RadioStation(id: 480, name: "Radio Relax Moldova", country: "Moldavia", frequency: "—", streamURL: "https://stream.dixi.md:9443/RadioRelax", genre: "Easy", isPro: false),
        RadioStation(id: 481, name: "Riviera Radio", country: "Monaco", frequency: "106.5", streamURL: "https://media-ssl.musicradio.com/RivieraRadioMP3", genre: "Pop", isPro: false),
        RadioStation(id: 482, name: "Elgen Nutag", country: "Mongolia", frequency: "96.9", streamURL: "https://a6.asurahosting.com:7210/radio.mp3", genre: "World", isPro: false),
        RadioStation(id: 483, name: "MNB Radio 1", country: "Mongolia", frequency: "—", streamURL: "https://live.mnb.mn/hls/radio1.stream.m3u8", genre: "News", isPro: false),
        RadioStation(id: 484, name: "Radio D plus", country: "Montenegro", frequency: "—", streamURL: "https://radiodplus.radioca.st/xstream", genre: "Pop", isPro: false),
        RadioStation(id: 485, name: "Radio Elmag Nostalgija", country: "Montenegro", frequency: "—", streamURL: "https://radio.elmag.me/nostalgija.mp3", genre: "Oldies", isPro: true),
        RadioStation(id: 486, name: "99 FM Moçambique", country: "Mozambico", frequency: "99.0", streamURL: "https://streaming2.99fm.co.mz/stream", genre: "Urban", isPro: false),
        RadioStation(id: 487, name: "Hits FM Nepal", country: "Nepal", frequency: "91.2", streamURL: "https://usa15.fastcast4u.com/proxy/hitsfm912?mp=/1", genre: "Pop", isPro: false),
        RadioStation(id: 488, name: "Radio Nepal", country: "Nepal", frequency: "—", streamURL: "https://stream1.radionepal.gov.np/live/", genre: "News", isPro: false),
        RadioStation(id: 489, name: "La Tuani", country: "Nicaragua", frequency: "—", streamURL: "https://server.multimediamb.com/9300/stream", genre: "Pop", isPro: false),
        RadioStation(id: 490, name: "Fiesta Latina", country: "Nicaragua", frequency: "89.1", streamURL: "https://radios.solumedia.com/6596/stream", genre: "Latin", isPro: false),
        RadioStation(id: 491, name: "Rock FM", country: "Nicaragua", frequency: "105.5", streamURL: "https://securestream.us/radio/8050/radio.mp3", genre: "Rock", isPro: true),
        RadioStation(id: 492, name: "Wazobia FM Lagos", country: "Nigeria", frequency: "95.1", streamURL: "https://wazobiafmlagos951-atunwadigital.streamguys1.com/wazobiafmlagos951", genre: "Talk", isPro: false),
        RadioStation(id: 493, name: "Nigeria Info Lagos", country: "Nigeria", frequency: "99.3", streamURL: "https://nigeriainfofmlagos993-atunwadigital.streamguys1.com/nigeriainfofmlagos993", genre: "News", isPro: true),
        RadioStation(id: 494, name: "The Breeze", country: "Nuova Zelanda", frequency: "93.4", streamURL: "https://mediaworks.streamguys1.com/breeze-akl-high_icy", genre: "Easy", isPro: false),
        RadioStation(id: 495, name: "Newstalk ZB", country: "Nuova Zelanda", frequency: "—", streamURL: "https://playerservices.streamtheworld.com/api/livestream-redirect/NZME_01AAC.m3u8", genre: "News", isPro: true),
        RadioStation(id: 496, name: "Muscat FM", country: "Oman", frequency: "—", streamURL: "https://stream.aiir.com/r9fyk1khuywtv", genre: "Arabic", isPro: false),
        RadioStation(id: 497, name: "Hala FM", country: "Oman", frequency: "—", streamURL: "https://listen-halafm.sharp-stream.com/halafmlow.mp3", genre: "Arabic", isPro: true),
        RadioStation(id: 498, name: "FM 93 Karachi", country: "Pakistan", frequency: "93.0", streamURL: "https://whmsonic.radio.gov.pk:7022/stream", genre: "Pop", isPro: false),
        RadioStation(id: 499, name: "Rock & Pop Paraguay", country: "Paraguay", frequency: "—", streamURL: "https://cp9.serverse.com/proxy/rockandpop/stream", genre: "Rock", isPro: false),
        RadioStation(id: 500, name: "Monumental 1080", country: "Paraguay", frequency: "1080", streamURL: "https://mdstrm.com/audio/62d81ca6a459e4082203c95b/icecast.audio", genre: "News", isPro: false),
        RadioStation(id: 501, name: "Radio Oxígeno", country: "Perù", frequency: "—", streamURL: "https://mdstrm.com/audio/5fab0687bcd6c2389ee9480c/live.m3u8", genre: "Rock", isPro: false),
        RadioStation(id: 502, name: "Radio Moda", country: "Perù", frequency: "97.3", streamURL: "https://us-b4-p-e-zs14-audio.cdn.mdstrm.com/live-audio-aw/6839e1c82cc4c480fcd318dd", genre: "Urban", isPro: true),
        RadioStation(id: 503, name: "ESKA", country: "Polonia", frequency: "—", streamURL: "https://waw.ic.smcdn.pl/6130-1.mp3", genre: "Pop", isPro: false),
        RadioStation(id: 504, name: "La Nueva 94", country: "Porto Rico", frequency: "94.7", streamURL: "https://liveaudio.lamusica.com/PR_WODA_icy", genre: "Urban", isPro: false),
        RadioStation(id: 505, name: "Play 96.5", country: "Porto Rico", frequency: "96.5", streamURL: "https://liveaudio.lamusica.com/PR_WRXD_icy", genre: "Pop", isPro: false),
        RadioStation(id: 506, name: "Zeta 93", country: "Porto Rico", frequency: "93.7", streamURL: "https://liveaudio.lamusica.com/PR_WZNT_icy", genre: "Salsa", isPro: true),
        RadioStation(id: 507, name: "Al Araby Radio", country: "Qatar", frequency: "—", streamURL: "https://l3.itworkscdn.net/alarabyradiolive/alarabyradio_audio/icecast.audio", genre: "News", isPro: false),
        RadioStation(id: 508, name: "Al Jazeera English", country: "Qatar", frequency: "—", streamURL: "https://live-hls-audio-web-aje.getaj.net/VOICE-AJE/01.m3u8", genre: "News", isPro: false),
        RadioStation(id: 509, name: "Kiss Radio", country: "Rep. Ceca", frequency: "—", streamURL: "https://icecast1.play.cz/kissdelta128.mp3", genre: "Pop", isPro: false),
        RadioStation(id: 510, name: "Rádio Beat", country: "Rep. Ceca", frequency: "—", streamURL: "https://icecast2.play.cz/beat128aac", genre: "Rock", isPro: true),
        RadioStation(id: 511, name: "Exo FM", country: "Riunione", frequency: "—", streamURL: "https://exofmreunion.ice.infomaniak.ch/exofmreunion-64.aac", genre: "Pop", isPro: false),
        RadioStation(id: 512, name: "Réunion La 1ère", country: "Riunione", frequency: "—", streamURL: "https://reunion.ice.infomaniak.ch/reunion-128.mp3", genre: "News", isPro: true),
        RadioStation(id: 513, name: "KISS FM Kigali", country: "Ruanda", frequency: "102.3", streamURL: "https://kissfm-atunwadigital.streamguys1.com/kissfm", genre: "Urban", isPro: false),
        RadioStation(id: 514, name: "Radio Rwanda", country: "Ruanda", frequency: "—", streamURL: "https://listen.rba.co.rw:8008/rwanda/", genre: "News", isPro: false),
        RadioStation(id: 515, name: "Russkoe Radio", country: "Russia", frequency: "105.7", streamURL: "https://rusradio.hostingradio.ru/rusradio96.aacp", genre: "Pop", isPro: false),
        RadioStation(id: 516, name: "FM Sénégal", country: "Senegal", frequency: "103.1", streamURL: "https://stream-154.zeno.fm/t8gcyq6ts0quv", genre: "World", isPro: false),
        RadioStation(id: 517, name: "Radio S Južni", country: "Serbia", frequency: "—", streamURL: "https://stream.radios.rs:9038/;*.mp3", genre: "World", isPro: false),
        RadioStation(id: 518, name: "UFM 100.3", country: "Singapore", frequency: "100.3", streamURL: "https://playerservices.streamtheworld.com/api/livestream-redirect/UFM_1003_SC", genre: "Pop", isPro: false),
        RadioStation(id: 519, name: "WARNA 942", country: "Singapore", frequency: "94.2", streamURL: "https://playerservices.streamtheworld.com/api/livestream-redirect/WARNA942FM_PREM.aac", genre: "Pop", isPro: true),
        RadioStation(id: 520, name: "Radio Nasaem", country: "Siria", frequency: "—", streamURL: "https://stream.zeno.fm/u1wbm3k7gxquv", genre: "Arabic", isPro: false),
        RadioStation(id: 521, name: "Radio Aktual", country: "Slovenia", frequency: "—", streamURL: "https://live.radio.si/Aktual", genre: "Pop", isPro: false),
        RadioStation(id: 522, name: "Hiru FM", country: "Sri Lanka", frequency: "—", streamURL: "https://radio.lotustechnologieslk.net:2020/stream/hirufmgarden/stream/1/", genre: "Pop", isPro: false),
        RadioStation(id: 523, name: "Shakthi FM", country: "Sri Lanka", frequency: "—", streamURL: "https://mbc.thestreamtech.com:8086/stream", genre: "World", isPro: false),
        RadioStation(id: 524, name: "Hot 102.7 FM", country: "Sud Africa", frequency: "102.7", streamURL: "https://edge.iono.fm/xice/57_high.aac", genre: "Oldies", isPro: false),
        RadioStation(id: 525, name: "Radio 702", country: "Sud Africa", frequency: "—", streamURL: "https://playerservices.streamtheworld.com/api/livestream-redirect/FM702_192AAC.aac", genre: "Talk", isPro: false),
        RadioStation(id: 526, name: "Radio Dabanga", country: "Sudan", frequency: "—", streamURL: "https://stream.dabangasudan.org/", genre: "News", isPro: false),
        RadioStation(id: 527, name: "Hawa al Sudan", country: "Sudan", frequency: "—", streamURL: "https://stream.zeno.fm/mqctx1bfd8zuv", genre: "Arabic", isPro: true),
        RadioStation(id: 528, name: "BCC Music", country: "Taiwan", frequency: "—", streamURL: "https://n03.rcs.revma.com/ndk05tyy2tzuv", genre: "Pop", isPro: false),
        RadioStation(id: 529, name: "East Africa Radio", country: "Tanzania", frequency: "—", streamURL: "https://eatv.radioca.st/stream", genre: "Urban", isPro: false),
        RadioStation(id: 530, name: "Capital Radio Tanzania", country: "Tanzania", frequency: "—", streamURL: "https://capitalradio.radioca.st/stream", genre: "News", isPro: true),
        RadioStation(id: 531, name: "Green Wave", country: "Thailandia", frequency: "106.5", streamURL: "https://atimehd2.smartclick.co.th/greenwave/hls/greenwave.m3u8", genre: "Easy", isPro: false),
        RadioStation(id: 532, name: "EFM", country: "Thailandia", frequency: "94.0", streamURL: "https://atimehd2.smartclick.co.th/efm/hls/efm.m3u8", genre: "Pop", isPro: true),
        RadioStation(id: 533, name: "Music Radio 97", country: "Trinidad", frequency: "97.1", streamURL: "https://ice42.securenetsystems.net/MR97", genre: "Pop", isPro: false),
        RadioStation(id: 534, name: "Talk City 91.1", country: "Trinidad", frequency: "91.1", streamURL: "https://media.streambrothers.com:8450/stream", genre: "Talk", isPro: false),
        RadioStation(id: 535, name: "Mosaïque FM", country: "Tunisia", frequency: "—", streamURL: "https://radio.mosaiquefm.net/mosalive", genre: "Pop", isPro: false),
        RadioStation(id: 536, name: "Diwan FM", country: "Tunisia", frequency: "—", streamURL: "https://streaming.diwanfm.net/stream", genre: "Pop", isPro: true),
        RadioStation(id: 537, name: "Joy Türk", country: "Turchia", frequency: "—", streamURL: "https://playerservices.streamtheworld.com/api/livestream-redirect/JOY_TURK_SC", genre: "Pop", isPro: false),
        RadioStation(id: 538, name: "Radio ROKS", country: "Ucraina", frequency: "103.6", streamURL: "https://online.radioroks.ua/RadioROKS_HD", genre: "Rock", isPro: false),
        RadioStation(id: 539, name: "Crooze FM", country: "Uganda", frequency: "91.2", streamURL: "https://stream-159.zeno.fm/vyxwdk08apxtv", genre: "Pop", isPro: false),
        RadioStation(id: 540, name: "Radio Simba", country: "Uganda", frequency: "—", streamURL: "https://radiosimba-atunwadigital.streamguys1.com/radiosimba", genre: "Talk", isPro: true),
        RadioStation(id: 541, name: "Oxygen 80s", country: "Ungheria", frequency: "—", streamURL: "https://oxygenmusic.hu:8443/oxygenthe80shits", genre: "80s", isPro: false),
        RadioStation(id: 542, name: "Aire FM", country: "Uruguay", frequency: "100.3", streamURL: "https://streaming3.hostingmontevideo.com/8064/stream", genre: "Latin", isPro: false),
        RadioStation(id: 543, name: "FM Inolvidable", country: "Uruguay", frequency: "93.1", streamURL: "https://inolvidable-2.nty.uy/", genre: "Oldies", isPro: false),
        RadioStation(id: 544, name: "Radio Sarandí", country: "Uruguay", frequency: "690", streamURL: "https://radiolatina.live:10977/sarandi", genre: "News", isPro: true),
        RadioStation(id: 545, name: "Temp FM", country: "Uzbekistan", frequency: "—", streamURL: "https://tempradio-live.uz/streamaac", genre: "Pop", isPro: false),
        RadioStation(id: 546, name: "VOV3", country: "Vietnam", frequency: "—", streamURL: "https://audio-lss.vov.vn/live/vov3.m3u8", genre: "Pop", isPro: false),
        RadioStation(id: 547, name: "ZiFM Stereo", country: "Zimbabwe", frequency: "—", streamURL: "https://edge.iono.fm/xice/134_medium.aac", genre: "Pop", isPro: false)
    ]
    
    private override init() {
        super.init()
        loadPersistedState()
        setupRemoteCommandCenter()
        #if os(iOS)
        // La sessione audio qui non si attiva: e' del walkie finche' una stazione non parte.
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleAudioInterruption(_:)),
            name: AVAudioSession.interruptionNotification,
            object: AVAudioSession.sharedInstance()
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleRouteChange(_:)),
            name: AVAudioSession.routeChangeNotification,
            object: AVAudioSession.sharedInstance()
        )
        let closing = UIApplication.willTerminateNotification
        #else
        let closing = NSApplication.willTerminateNotification
        #endif
        // Un avvio nuovo non suona niente: se l'app era stata chiusa mentre
        // suonava, il widget "In onda" smette di dirlo.
        publishToWidgets()
        // Chiusa mentre suona: senza questo il widget direbbe IN ONDA fino al lancio successivo.
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(appWillTerminate),
            name: closing,
            object: nil
        )
    }

    private func loadPersistedState() {
        let defaults = UserDefaults.standard
        if let favs = defaults.array(forKey: favoritesKey) as? [Int] {
            favoriteStationIds = Set(favs)
        }
        if let rec = defaults.array(forKey: recentsKey) as? [Int] {
            recentStationIds = rec
        }
    }

    #if os(iOS)
    /// Swap the shared `AVAudioSession` to `.playback` for radio streaming.
    /// Pure playback (no `.mixWithOthers`) so Now Playing widget works and
    /// we pause Apple Music / Spotify instead of layering on top of them.
    /// Called from `playStation()` — never at init, to avoid clobbering the
    /// walkie's `.playAndRecord` session.
    /// Nessuna opzione: Bluetooth A2DP e AirPlay con `.playback` ci sono gia', e chiederli fa rifiutare
    /// tutto con -50. Fino alla 4.7.2 la radio restava cosi' nella sessione del walkie.
    private func activateAudioSessionForPlayback() {
        do {
            let audioSession = AVAudioSession.sharedInstance()
            try audioSession.setCategory(.playback, mode: .default)
            try audioSession.setActive(true)
            logger.logAudioInfo("Radio audio session attivata (.playback)")
        } catch {
            Faults.shared.report(.radioFailed, "audio session", error)
            logger.logAudioError(error, context: "Attivazione radio audio session")
        }
    }

    /// Restore the walkie session (`.playAndRecord` + `.defaultToSpeaker`) when
    /// the user explicitly stops the radio, so mic capture works again.
    private func restoreWalkieAudioSession() {
        do {
            let audioSession = AVAudioSession.sharedInstance()
            try audioSession.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker, .allowBluetoothHFP])
            try audioSession.setActive(true)
            logger.logAudioInfo("Audio session ripristinata per walkie (.playAndRecord)")
        } catch {
            logger.logAudioError(error, context: "Ripristino walkie audio session")
        }
    }

    @objc private func handleRouteChange(_ notification: Notification) {
        guard let raw = notification.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt,
              AVAudioSession.RouteChangeReason(rawValue: raw) == .oldDeviceUnavailable else { return }
        DispatchQueue.main.async { [weak self] in
            guard let self, self.currentStation != nil else { return }
            self.pauseRadio()
        }
    }

    @objc private func handleAudioInterruption(_ notification: Notification) {
        guard let info = notification.userInfo,
              let typeRaw = info[AVAudioSessionInterruptionTypeKey] as? UInt,
              let type = AVAudioSession.InterruptionType(rawValue: typeRaw) else { return }

        switch type {
        case .began:
            // System paused us (phone call / Siri / alarm). Reflect this in state
            // so the LA and Now Playing widget show the paused state immediately.
            DispatchQueue.main.async { [weak self] in if self?.isPlaying == true { self?.showStopped() } }
        case .ended:
            let optionsRaw = (info[AVAudioSessionInterruptionOptionKey] as? UInt) ?? 0
            let options = AVAudioSession.InterruptionOptions(rawValue: optionsRaw)
            guard options.contains(.shouldResume) else {
                self.logger.logAudioInfo("Audio interruption ended — system says no resume")
                return
            }
            DispatchQueue.main.async { [weak self] in
                guard let self = self, self.currentStation != nil, !self.isPlaying, !self.pausedByHand else { return }
                // Reactivate the session and resume playback. Reactivation can fail
                // if another app stole the focus permanently (rare); log and bail.
                do {
                    try AVAudioSession.sharedInstance().setActive(true)
                } catch {
                    self.logger.logAudioError(error, context: "Reattivazione audio session post-interruzione")
                    return
                }
                self.resumeRadio()
                self.logger.logAudioInfo("Audio interruption ended — radio resumed")
            }
        @unknown default:
            break
        }
    }
    #endif

    // MARK: - Radio Controls
    
    func playStation(_ station: RadioStation) {
        // Pro gate: blocca la riproduzione delle stazioni internazionali premium per utenti non Pro.
        // La UI osserva `blockedByPaywall` e si occupa di mostrare il paywall.
        //
        // Il pass a 3 ore guadagnato con un rewarded vale quanto l'abbonamento
        // per QUESTA stazione e per il tempo che gli resta: e' l'unico modo in
        // cui un utente Free puo' passare di qui.
        if isBehindPaywall(station) {
            logger.logInfo("Riproduzione bloccata da paywall per stazione Pro: \(station.name)")
            blockedByPaywall = true
            return
        }

        // La radio parte: da qui in poi l'utente puo' arrivare all'uscita dalla
        // modalita' radio, che e' l'unico punto in cui l'app mostra un
        // interstitial. E' il momento giusto per chiederlo, con tutto il tempo
        // dell'ascolto davanti per caricarsi.
        #if os(iOS)
        Task { @MainActor in
            AdManager.shared.prepareInterstitialForRadioSession()
        }
        #endif

        // Cleanup intermedio: chiamato da playStation come reset, NON come stop
        // utente. Saltiamo il resync walkie altrimenti per un frame appare la
        // walkie LA fra una stazione e l'altra.
        stopRadio(resyncWalkieAfter: false)

        guard let url = URL(string: station.streamURL) else {
            logger.logAudioError(NSError(domain: "RadioManager", code: -1, userInfo: [NSLocalizedDescriptionKey: "URL non valido"]), context: "Play station")
            return
        }

        currentStation = station
        open(url, name: station.name)
        setupNowPlayingInfo(for: station)
        startOrUpdateLiveActivity(for: station)
        #if os(iOS)
        FirebaseManager.shared.trackRadioUsage(station: "\(station.name) - \(station.country)")
        #endif
        recordPlayedStation(station)
        publishToWidgets()

        logger.logAudioInfo("Avviata riproduzione: \(station.name) - \(station.country)")
    }

    /// Un player nuovo sulla stazione scelta. Vale anche per riprenderla dopo una caduta: fermarla e
    /// ripartire da capo toglierebbe la Live Activity, che dal secondo piano non si riapre.
    private func open(_ url: URL, name: String) {
        teardownPlayer()
        #if os(iOS)
        // Prima del player: dopo `play()` sarebbe un'interruzione, e i comandi a schermo bloccato si sfasano.
        activateAudioSessionForPlayback()
        #endif
        isBuffering = true
        trackTitle = nil
        unavailable = false
        pausedByHand = false
        spent = false
        heardSince = nil

        let player = AVPlayer(url: url)
        player.volume = volume
        radioPlayer = player
        #if targetEnvironment(simulator)
        player.isMuted = true
        #endif
        // La forma d'onda sullo schermo della radio.
        RadioScope.shared.attach(url: url, player: player, name: name)

        // KVO sul player per stato di riproduzione e sul currentItem per il fallimento
        // dello stream. AVPlayer.error NON è KVO-osservabile in modo affidabile: gli
        // errori di rete (404, expired stream, redirect rotto) si propagano via
        // AVPlayerItem.status = .failed e via la notifica AVPlayerItemFailedToPlayToEndTime.
        player.addObserver(self, forKeyPath: "timeControlStatus", options: [.new], context: nil)
        if let item = player.currentItem {
            item.addObserver(self, forKeyPath: "status", options: [.new], context: nil)
            NotificationCenter.default.addObserver(
                self,
                selector: #selector(handlePlayerItemFailedToPlay(_:)),
                name: .AVPlayerItemFailedToPlayToEndTime,
                object: item
            )
            NotificationCenter.default.addObserver(
                self,
                selector: #selector(handlePlayerItemEnded(_:)),
                name: .AVPlayerItemDidPlayToEndTime,
                object: item
            )
            NotificationCenter.default.addObserver(
                self,
                selector: #selector(handlePlayerItemNewErrorLogEntry(_:)),
                name: .AVPlayerItemNewErrorLogEntry,
                object: item
            )
            listenForTrackTitle(on: item)
        }

        player.play()
        isPlaying = true
    }

    /// La prima radio di chi non ne ha mai ascoltata una. Se in otto secondi non
    /// suona si passa alla successiva: chi apre Talky per provarlo non deve
    /// trovare silenzio.
    func playFirstStation() {
        waitingStations = firstStations
        playNextWaiting()
    }

    /// Chiuso il paywall aperto a prova finita: con Pro torna la stazione di
    /// prima, senza Pro una gratuita. Chi ascoltava non resta in silenzio.
    func resumeAfterTaste() {
        guard let station = stationCutShort else { return }
        stationCutShort = nil
        guard currentStation == nil else { return }
        playStation(isBehindPaywall(station) ? resumeStation : station)
    }

    private func startTasteClock() {
        guard tasteClock == nil, let station = currentStation, needsPro(station) else { return }
        tasteClock = Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { [weak self] _ in
            self?.spendTaste()
        }
    }

    private func stopTasteClock() {
        tasteClock?.invalidate()
        tasteClock = nil
    }

    private func spendTaste() {
        guard let station = currentStation, needsPro(station) else { return stopTasteClock() }
        guard radioPlayer?.timeControlStatus == .playing else { return }
        proTaste.spend(5)
        guard proTaste.secondsLeft == 0 else { return }
        logger.logInfo("Prova delle stazioni Pro finita per oggi: \(station.name)")
        stopRadio()
        stationCutShort = station
        blockedByPaywall = true
    }

    private func playNextWaiting() {
        guard let station = waitingStations.first else { return }
        let rest = Array(waitingStations.dropFirst())
        playStation(station)
        waitingStations = rest
        DispatchQueue.main.asyncAfter(deadline: .now() + 8) { [weak self] in
            guard let self, self.isPlaying, self.currentStation?.id == station.id,
                  self.radioPlayer?.timeControlStatus != .playing else { return }
            Faults.shared.report(.radioSilent, station.name + " first listen")
            self.playNextWaiting()
        }
    }

    #if DEBUG
    /// `-provaGuasto <indirizzo>` suona una radio rotta o muta sul telefono vero (`prova_guasti_iphone.sh`),
    /// poi rimette l'ultima stazione e i recenti di chi lo usa.
    func provaGuasto(_ address: String) {
        let last = UserDefaults.standard.object(forKey: lastStationKey)
        let recents = recentStationIds
        playStation(RadioStation(id: -1, name: "Prova", country: "IT", frequency: "0", streamURL: address, genre: "Prova", isPro: false))
        recentStationIds = recents
        UserDefaults.standard.set(recents, forKey: recentsKey)
        UserDefaults.standard.set(last, forKey: lastStationKey)
    }
    #endif

    private func recordPlayedStation(_ station: RadioStation) {
        UserDefaults.standard.set(station.id, forKey: lastStationKey)
        // Sposta in cima ai recenti (rimuovi duplicato precedente)
        var rec = recentStationIds.filter { $0 != station.id }
        rec.insert(station.id, at: 0)
        if rec.count > maxRecents { rec = Array(rec.prefix(maxRecents)) }
        recentStationIds = rec
        UserDefaults.standard.set(rec, forKey: recentsKey)
    }
    
    /// Bitrate dichiarato dallo stream, quando il server lo comunica.
    var streamKbps: Int? {
        guard let rate = radioPlayer?.currentItem?.accessLog()?.events.last?.indicatedBitrate, rate > 0 else { return nil }
        return Int((rate / 1000).rounded())
    }

    func stopRadio(resyncWalkieAfter: Bool = true) {
        waitingStations = []
        rejoin?.cancel()
        rejoin = nil
        rejoins = 0
        stopTasteClock()
        teardownPlayer()
        RadioScope.shared.detach()
        isPlaying = false
        isBuffering = false
        currentStation = nil
        trackTitle = nil
        unavailable = false

        // Cancella Now Playing Info
        clearNowPlayingInfo()
        // Il reset fra una stazione e l'altra non conta: lo scrive playStation.
        if resyncWalkieAfter { publishToWidgets() }

        #if os(iOS)
        // Termina la Live Activity radio se attiva. Se si tratta di uno stop
        // utente esplicito (non un reset interno fra una stazione e l'altra),
        // lascia che il walkie riconquisti la Dynamic Island se ci sono ancora
        // peer connessi.
        if #available(iOS 16.2, *) {
            LiveActivityManager.shared.endRadio()
            if resyncWalkieAfter {
                LiveActivityManager.shared.resyncWalkieFromCurrentState()
            }
        }

        // Only on explicit user stop: hand the audio session back to the
        // walkie. Inter-station resets (resyncWalkieAfter=false) keep the
        // .playback category so the next playStation() doesn't pay another
        // category-swap latency.
        if resyncWalkieAfter {
            restoreWalkieAudioSession()
        }
        #endif

        logger.logAudioInfo("Radio fermata")
    }

    func pauseRadio() {
        pausedByHand = true
        rejoin?.cancel()
        rejoin = nil
        radioPlayer?.pause()
        showStopped()
        logger.logAudioInfo("Radio in pausa")
    }

    func resumeRadio() {
        guard let station = currentStation else { return playStation(resumeStation) }
        rejoins = 0
        if spent || radioPlayer == nil, let url = URL(string: station.streamURL) {
            open(url, name: station.name)
        } else {
            pausedByHand = false
            radioPlayer?.play()
            isPlaying = true
        }
        setupNowPlayingInfo(for: station)
        startOrUpdateLiveActivity(for: station)
        publishToWidgets()

        logger.logAudioInfo("Radio ripresa")
    }

    /// Ferma, per scelta o per il sistema: lo dicono anche schermo bloccato, Live Activity e widget.
    private func showStopped() {
        isPlaying = false
        isBuffering = false
        if let station = currentStation {
            setupNowPlayingInfo(for: station)
            startOrUpdateLiveActivity(for: station)
        }
        publishToWidgets()
    }

    // MARK: - Live Activity glue

    /// Avvia la LA radio se non esiste, altrimenti la aggiorna.
    /// Chiamato dai punti che già aggiornano `MPNowPlayingInfoCenter`.
    private func startOrUpdateLiveActivity(for station: RadioStation) {
        #if os(iOS)
        guard #available(iOS 16.2, *) else { return }
        let manager = LiveActivityManager.shared
        // Il manager gestisce internamente start vs update: end+request se non c'è già
        // un'activity, update altrimenti. La logica "esiste già?" è incapsulata lì.
        manager.startOrUpdateRadio(
            stationName: station.name,
            country: station.countryName,
            flag: station.flagEmoji,
            frequency: station.frequency,
            genre: station.genre,
            isPlaying: isPlaying,
            isBuffering: isBuffering
        )
        #endif
    }
    
    func setVolume(_ newVolume: Float) {
        volume = newVolume
        radioPlayer?.volume = newVolume
    }
    
    /// Il catalogo meno le stazioni che di recente non sono partite.
    var radioStations: [RadioStation] {
        catalog.filter { !StationHealth.shared.isResting($0.id) }
    }

    // MARK: - Free / Pro Stations

    /// Stazioni disponibili a tutti gli utenti (italiane + grandi broadcaster europei).
    var freeStations: [RadioStation] {
        radioStations.filter { !$0.isPro }
    }

    /// Il filtro Pro del Mac.
    var proStations: [RadioStation] { radioStations.filter(\.isPro) }

    /// Pool di stazioni effettivamente navigabili dall'utente:
    /// - utente Pro → tutte
    /// - utente Free → solo le free
    /// Usata da next/prev/jump/resume per evitare di sbattere sul paywall a ogni tap.
    var availableStations: [RadioStation] {
        let isProUser = UserDefaults.standard.bool(forKey: "fastboot_isProUser")
        return isProUser ? radioStations : freeStations
    }

    // MARK: - Favorites

    /// Stazioni preferite ordinate alfabeticamente per nome.
    var favoriteStations: [RadioStation] {
        favoriteStationIds.compactMap { id in radioStations.first { $0.id == id } }
            .sorted { $0.name < $1.name }
    }

    func isFavorite(_ station: RadioStation) -> Bool {
        favoriteStationIds.contains(station.id)
    }

    func toggleFavorite(_ station: RadioStation) {
        if favoriteStationIds.contains(station.id) {
            favoriteStationIds.remove(station.id)
        } else {
            favoriteStationIds.insert(station.id)
        }
        UserDefaults.standard.set(Array(favoriteStationIds), forKey: favoritesKey)
        publishToWidgets()
        logger.logInfo("Favorites: toggled \(station.name) → \(favoriteStationIds.contains(station.id) ? "ON" : "OFF")")
    }

    // MARK: - Recents

    /// Ultime stazioni riprodotte (più recenti prima, max 10).
    var recentStations: [RadioStation] {
        recentStationIds.compactMap { id in radioStations.first { $0.id == id } }
    }

    // MARK: - Last Station (auto-resume)

    /// ID dell'ultima stazione riprodotta, persistito tra sessioni.
    var lastStationId: Int? {
        let v = UserDefaults.standard.integer(forKey: lastStationKey)
        return v == 0 ? nil : v
    }

    /// Restituisce l'ultima stazione riprodotta filtrata in base ai diritti utente.
    /// Per gli utenti Free, se l'ultima stazione era Pro si effettua fallback alla prima Free
    /// (evita di sbattere sul paywall ad ogni ingresso in modalità FM).
    /// Usata da ContentView per auto-resume all'apertura della modalità FM.
    var resumeStation: RadioStation {
        let pool = availableStations
        if let id = lastStationId, let s = pool.first(where: { $0.id == id }) {
            return s
        }
        // Mai ascoltata una radio: si parte da casa sua. Il catalogo non e' mai
        // vuoto, ma a riposo possono esserci anche tutte quelle di un Paese.
        return firstStations.first ?? catalog[0]
    }

    /// Le radio da proporre a chi non ne ha ancora ascoltata una, in ordine.
    var firstStations: [RadioStation] {
        FirstStation.candidates(country: deviceCountry, free: freeStations.map { ($0.id, $0.country) })
            .compactMap { id in freeStations.first { $0.id == id } }
    }

    // MARK: - Locale-based grouping

    /// Paese del dispositivo mappato in italiano (es. "IT" → "Italia").
    /// Vuoto se il catalogo non ha radio di li': mai un altro Paese al suo posto.
    /// Usato per mostrare la sezione "Vicino a te" in cima al browser.
    var deviceCountry: String {
        let code: String
        if #available(iOS 16, macOS 13, *) {
            code = Locale.current.region?.identifier ?? ""
        } else {
            code = Locale.current.regionCode ?? ""
        }
        return RadioManager.regionToCountry[code] ?? ""
    }

    /// Stazioni del paese dell'utente (sezione "Vicino a te").
    var localStations: [RadioStation] {
        RadioStation.freeFirst(radioStations.filter { $0.country == deviceCountry })
    }

    /// Tutte le coppie (paese, stazioni) ordinate: paese locale per primo, poi alfabetico.
    /// Cache lazy: `radioStations` è `let` e `deviceCountry` è derivato dal Locale (immutabile
    /// a runtime), quindi è sicuro calcolare una sola volta ed evitare il re-bucket
    /// di 135 record su ogni keystroke della search bar.
    var stationsGroupedByCountry: [(country: String, stations: [RadioStation])] {
        _stationsGroupedByCountry
    }

    private lazy var _stationsGroupedByCountry: [(country: String, stations: [RadioStation])] = {
        let local = deviceCountry
        let grouped = Dictionary(grouping: radioStations) { $0.country }
        return grouped
            .map { (country: $0.key, stations: RadioStation.freeFirst($0.value)) }
            .sorted { a, b in
                if a.country == local { return true }
                if b.country == local { return false }
                return RadioStation.countryName(for: a.country)
                    .localizedCaseInsensitiveCompare(RadioStation.countryName(for: b.country)) == .orderedAscending
            }
    }()

    /// Tutte le coppie (genere, stazioni) ordinate alfabeticamente.
    /// Cache lazy: i dati sono statici, calcoliamo una sola volta.
    var stationsGroupedByGenre: [(genre: String, stations: [RadioStation])] {
        _stationsGroupedByGenre
    }

    private lazy var _stationsGroupedByGenre: [(genre: String, stations: [RadioStation])] = {
        let grouped = Dictionary(grouping: radioStations) { $0.genre }
        return grouped
            .map { (genre: $0.key, stations: $0.value.sorted { $0.name < $1.name }) }
            .sorted { $0.genre < $1.genre }
    }()

    // MARK: - Jump navigation (long-press +10/-10)

    /// Salta avanti di N stazioni (con wrap-around).
    /// Naviga solo tra le stazioni accessibili all'utente (free per Free, tutte per Pro)
    /// così un long-press +10 non finisce mai su una stazione Pro per un utente Free.
    func jumpStations(by offset: Int) {
        let pool = availableStations
        guard !pool.isEmpty else { return }
        // Se la stazione corrente non è nel pool (es. Pro scaduto mid-sessione) si parte da 0.
        let currentIndex = currentStation.flatMap { c in pool.firstIndex { $0.id == c.id } } ?? 0
        let count = pool.count
        let newIndex = ((currentIndex + offset) % count + count) % count
        playStation(pool[newIndex])
    }

    private static let regionToCountry: [String: String] = [
        "IT": "Italia", "FR": "Francia", "DE": "Germania", "GB": "UK", "UK": "UK",
        "TW": "Taiwan", "CN": "Cina", "HK": "Hong Kong", "CA": "Canada", "IE": "Irlanda",
        "HN": "Honduras", "SV": "El Salvador", "NI": "Nicaragua", "BO": "Bolivia", "PY": "Paraguay",
        "PR": "Porto Rico", "HT": "Haiti", "BB": "Barbados", "BD": "Bangladesh",
        "LK": "Sri Lanka", "NP": "Nepal", "IR": "Iran", "IQ": "Iraq", "SY": "Siria",
        "JO": "Giordania", "KW": "Kuwait", "QA": "Qatar", "BH": "Bahrein", "OM": "Oman",
        "KZ": "Kazakistan", "UZ": "Uzbekistan", "GE": "Georgia", "AM": "Armenia", "AZ": "Azerbaigian",
        "MN": "Mongolia", "KH": "Cambogia", "AF": "Afghanistan", "AL": "Albania", "BA": "Bosnia ed Erzegovina",
        "MK": "Macedonia del Nord", "ME": "Montenegro", "XK": "Kosovo", "MD": "Moldavia", "MT": "Malta",
        "CY": "Cipro", "LU": "Lussemburgo", "BY": "Bielorussia", "AD": "Andorra", "MC": "Monaco",
        "GH": "Ghana", "ET": "Etiopia", "CI": "Costa d'Avorio", "CM": "Camerun", "TZ": "Tanzania",
        "UG": "Uganda", "CD": "Congo", "AO": "Angola", "MZ": "Mozambico", "ZW": "Zimbabwe",
        "MG": "Madagascar", "MU": "Mauritius", "LY": "Libia", "SD": "Sudan", "ML": "Mali",
        "BF": "Burkina Faso", "RW": "Ruanda", "RE": "Riunione", "FJ": "Fiji",
        "VE": "Venezuela", "SA": "Arabia Saudita", "TN": "Tunisia", "DZ": "Algeria",
        "SN": "Senegal", "CV": "Capo Verde", "JM": "Giamaica", "BS": "Bahamas",
        "TT": "Trinidad", "BM": "Bermuda", "GL": "Groenlandia",
        "ES": "Spagna", "US": "USA", "NL": "Olanda", "BE": "Belgio",
        "CH": "Svizzera", "AT": "Austria", "NO": "Norvegia", "DK": "Danimarca",
        "SE": "Svezia", "FI": "Finlandia", "IS": "Islanda", "PL": "Polonia",
        "CZ": "Rep. Ceca", "SK": "Slovacchia", "SI": "Slovenia", "HR": "Croazia",
        "RS": "Serbia", "BG": "Bulgaria", "EE": "Estonia", "LV": "Lettonia",
        "LT": "Lituania", "HU": "Ungheria", "RO": "Romania", "UA": "Ucraina",
        "RU": "Russia", "GR": "Grecia", "TR": "Turchia", "IL": "Israele",
        "PT": "Portogallo", "ZA": "Sud Africa", "MA": "Marocco", "EG": "Egitto",
        "KE": "Kenya", "NG": "Nigeria", "IN": "India", "PK": "Pakistan",
        "JP": "Giappone", "TH": "Thailandia", "ID": "Indonesia", "MY": "Malesia",
        "PH": "Filippine", "SG": "Singapore", "VN": "Vietnam", "NZ": "Nuova Zelanda",
        "AU": "Australia", "MX": "Messico", "AR": "Argentina", "BR": "Brasile",
        "CL": "Cile", "CO": "Colombia", "CR": "Costa Rica", "CU": "Cuba",
        "DO": "Rep. Dominicana", "EC": "Ecuador", "GT": "Guatemala", "KR": "Corea del Sud",
        "LB": "Libano", "PA": "Panama", "PE": "Perù", "UY": "Uruguay", "AE": "Emirati Arabi Uniti"
    ]

    // MARK: - Station Selection

    func nextStation() {
        // Naviga solo tra le stazioni effettivamente disponibili per evitare paywall storm.
        let pool = availableStations
        guard let current = currentStation,
              let currentIndex = pool.firstIndex(where: { $0.id == current.id }) else {
            if let first = pool.first {
                playStation(first)
            }
            return
        }

        let nextIndex = (currentIndex + 1) % pool.count
        playStation(pool[nextIndex])
    }

    func previousStation() {
        // Naviga solo tra le stazioni effettivamente disponibili per evitare paywall storm.
        let pool = availableStations
        guard let current = currentStation,
              let currentIndex = pool.firstIndex(where: { $0.id == current.id }) else {
            if let lastStation = pool.last {
                playStation(lastStation)
            }
            return
        }

        let previousIndex = currentIndex == 0 ? pool.count - 1 : currentIndex - 1
        playStation(pool[previousIndex])
    }
    
    // MARK: - Now Playing Info
    
    private func setupNowPlayingInfo(for station: RadioStation) {
        var nowPlayingInfo = [String: Any]()
        nowPlayingInfo[MPMediaItemPropertyTitle] = station.name
        // Niente "FM" qui dentro.
        //
        // Questa riga finisce sulla schermata di blocco, nel Centro di
        // Controllo e in CarPlay, ed e' il posto dove Talky diceva piu' forte
        // una cosa non vera: "Germania - 87.6 FM" mentre sta riproducendo uno
        // stream internet. Tre recensioni tedesche da una stella dicono
        // esattamente questo ("Das angebliche Radio ist ein Fake. Das iPhone
        // besitzt keinen Radioempfaenger"), e avevano ragione sul cartello,
        // non sulla funzione: le stazioni ci sono e suonano, solo che arrivano
        // dalla rete. La frequenza resta visibile nel browser come dato della
        // stazione, che e' cio' che e': su cosa trasmette quell'emittente nel
        // suo paese.
        nowPlayingInfo[MPMediaItemPropertyArtist] = "\(station.countryName) · \(station.genre)"
        #if os(iOS)
        nowPlayingInfo[MPMediaItemPropertyAlbumTitle] = "radio.now_playing_album".localized
        #else
        nowPlayingInfo[MPMediaItemPropertyAlbumTitle] = "Talky · Internet Radio"
        #endif
        nowPlayingInfo[MPMediaItemPropertyGenre] = station.genre
        nowPlayingInfo[MPNowPlayingInfoPropertyIsLiveStream] = true
        nowPlayingInfo[MPNowPlayingInfoPropertyPlaybackRate] = isPlaying ? 1.0 : 0.0
        
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nowPlayingInfo
        logger.logAudioInfo("Now Playing Info configurato per \(station.name)")
    }
    
    private func clearNowPlayingInfo() {
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
        logger.logAudioInfo("Now Playing Info cancellato")
    }
    
    private func setupRemoteCommandCenter() {
        let commandCenter = MPRemoteCommandCenter.shared()

        // I callback di MPRemoteCommandCenter sono invocati off-main da MediaPlayer.
        // La classe non è @MainActor per evitare ripple negli altri call site
        // (ContentView, AudioManager etc), quindi marshal-iamo esplicitamente sul main
        // dentro ogni handler. Tutte le mutazioni di @Published avvengono su main.

        // Play command
        commandCenter.playCommand.addTarget { [weak self] _ in
            DispatchQueue.main.async {
                // Il tasto delle cuffie a radio spenta non deve accenderla durante il walkie.
                if self?.currentStation != nil { self?.resumeRadio() }
            }
            return .success
        }

        // Pause command
        commandCenter.pauseCommand.addTarget { [weak self] _ in
            DispatchQueue.main.async { self?.pauseRadio() }
            return .success
        }

        // Next track command
        commandCenter.nextTrackCommand.addTarget { [weak self] _ in
            DispatchQueue.main.async { self?.nextStation() }
            return .success
        }

        // Previous track command
        commandCenter.previousTrackCommand.addTarget { [weak self] _ in
            DispatchQueue.main.async { self?.previousStation() }
            return .success
        }

        logger.logAudioInfo("Remote Command Center configurato")
    }
    
    // MARK: - Error Handling
    
    /// La stazione scelta non si sente, anche dopo averci riprovato.
    @Published private(set) var unavailable = false

    private static let rejoinAfter: [TimeInterval] = [2, 6, 15]

    /// Il flusso e' caduto. Galleria, passaggio dal Wi-Fi al cellulare: a chi stava ascoltando si riprova
    /// da soli tre volte, poi la stazione resta scelta e Play la riapre. Sul main.
    private func dropped(_ error: Error?) {
        logger.logAudioWarning("Stream radio caduto: \(error?.localizedDescription ?? "chiuso dal server")")
        guard !spent else { return }
        spent = true
        if let heardSince, Date().timeIntervalSince(heardSince) > 30 { rejoins = 0 }
        guard heardSince != nil || rejoins > 0, !pausedByHand, rejoins < Self.rejoinAfter.count,
              let station = currentStation, let url = URL(string: station.streamURL) else {
            unavailable = true
            return showStopped()
        }
        isPlaying = true
        isBuffering = true
        let retry = DispatchWorkItem { [weak self] in
            guard let self, self.currentStation?.id == station.id else { return }
            self.rejoin = nil
            self.open(url, name: station.name)
        }
        rejoin = retry
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.rejoinAfter[rejoins], execute: retry)
        rejoins += 1
    }

    #if os(iOS)
    private static let listenSeconds = ReviewPromptManager.radioListenSeconds
    #else
    private static let listenSeconds = ReviewPrompt.radioListenSeconds
    #endif

    /// Un ascolto conta per la richiesta di recensione solo se la stessa
    /// stazione suona ancora dopo `radioListenSeconds`: chi cambia stazione
    /// o trova un flusso che non parte non ha visto la radio funzionare.
    private func scheduleListenCheck(stationID: Int) {
        listenCheck?.cancel()
        let check = DispatchWorkItem { [weak self] in
            guard let self, self.isPlaying, self.currentStation?.id == stationID else { return }
            #if os(iOS)
            ReviewPromptManager.shared.recordListening()
            #else
            ReviewPrompt.shared.recordListening()
            #endif
        }
        listenCheck = check
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.listenSeconds, execute: check)
    }

    /// Uno stream puo' restare in attesa per sempre senza dare errore: la rotella gira e non si sente niente.
    private func watchForSilence(_ player: AVPlayer) {
        silenceCheck?.cancel()
        let check = DispatchWorkItem { [weak self, weak player] in
            guard let self, let player, player === self.radioPlayer, self.isPlaying,
                  player.timeControlStatus == .waitingToPlayAtSpecifiedRate, let station = self.currentStation else { return }
            Faults.shared.report(.radioSilent, station.name)
        }
        silenceCheck = check
        DispatchQueue.main.asyncAfter(deadline: .now() + Faults.patience, execute: check)
    }

    // MARK: - KVO Observer

    override func observeValue(forKeyPath keyPath: String?, of object: Any?, change: [NSKeyValueChangeKey : Any]?, context: UnsafeMutableRawPointer?) {
        // Identity guard: KVO callbacks for a previously-released player can land
        // here after `radioPlayer` was replaced. Without this check, we'd read state
        // from the NEW player while the event came from the OLD one, producing
        // stale `isBuffering`/`isPlaying` updates and "stuck spinner" bugs.
        if keyPath == "timeControlStatus", let player = object as? AVPlayer {
            DispatchQueue.main.async { [weak self] in
                guard let self = self, player === self.radioPlayer else { return }
                switch player.timeControlStatus {
                case .playing:
                    self.silenceCheck?.cancel()
                    self.waitingStations = []
                    self.isBuffering = false
                    self.isPlaying = true
                    self.heardSince = self.heardSince ?? Date()
                    self.startTasteClock()
                    if let id = self.currentStation?.id {
                        StationHealth.shared.played(id)
                        self.scheduleListenCheck(stationID: id)
                    }
                    self.unavailable = false
                    if let station = self.currentStation {
                        self.startOrUpdateLiveActivity(for: station)
                    }
                case .paused:
                    self.silenceCheck?.cancel()
                    // Fermata dal sistema, per esempio staccando le cuffie. Una ripresa in attesa resta tale.
                    if self.isPlaying, self.rejoin == nil { self.showStopped() }
                case .waitingToPlayAtSpecifiedRate:
                    self.isBuffering = true
                    self.watchForSilence(player)
                    if let station = self.currentStation {
                        self.startOrUpdateLiveActivity(for: station)
                    }
                @unknown default:
                    break
                }
            }
        } else if keyPath == "status", let item = object as? AVPlayerItem {
            DispatchQueue.main.async { [weak self] in
                guard let self = self, item === self.radioPlayer?.currentItem else { return }
                if item.status == .failed {
                    self.silenceCheck?.cancel()
                    if let station = self.currentStation {
                        StationHealth.shared.failed(station.id, item.error)
                        Faults.shared.report(.radioFailed, station.name, item.error)
                    }
                    if self.waitingStations.isEmpty {
                        self.dropped(item.error)
                    } else {
                        self.playNextWaiting()
                    }
                }
            }
        }
    }

    @objc private func handlePlayerItemFailedToPlay(_ notification: Notification) {
        stoppedPlaying(notification.object, notification.userInfo?[AVPlayerItemFailedToPlayToEndTimeErrorKey] as? Error)
    }

    /// Una diretta non finisce: se il server chiude senza errore la radio tace lo stesso.
    @objc private func handlePlayerItemEnded(_ notification: Notification) {
        stoppedPlaying(notification.object, nil)
    }

    private func stoppedPlaying(_ item: Any?, _ error: Error?) {
        let item = item as? AVPlayerItem
        DispatchQueue.main.async { [weak self] in
            guard let self, let item, item === self.radioPlayer?.currentItem, let station = self.currentStation else { return }
            Faults.shared.report(.radioStopped, station.name, error)
            self.dropped(error)
        }
    }

    @objc private func handlePlayerItemNewErrorLogEntry(_ notification: Notification) {
        guard let item = notification.object as? AVPlayerItem,
              let entry = item.errorLog()?.events.last else { return }
        self.logger.logAudioWarning("Stream errorLog: \(entry.errorComment ?? "?") (\(entry.errorStatusCode))")
    }

    /// Removes all observers and tears down the current player. Centralised so
    /// stop/replace paths can share one idempotent implementation — duplicating
    /// `removeObserver` in two places risked NSInternalInconsistencyException
    /// if a path nilled the player without removing the observer first.
    private func teardownPlayer() {
        silenceCheck?.cancel()
        guard let player = radioPlayer else { return }
        player.pause()
        player.removeObserver(self, forKeyPath: "timeControlStatus")
        if let item = player.currentItem {
            item.removeObserver(self, forKeyPath: "status")
            NotificationCenter.default.removeObserver(self, name: .AVPlayerItemFailedToPlayToEndTime, object: item)
            NotificationCenter.default.removeObserver(self, name: .AVPlayerItemDidPlayToEndTime, object: item)
            NotificationCenter.default.removeObserver(self, name: .AVPlayerItemNewErrorLogEntry, object: item)
        }
        radioPlayer = nil
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
        stopRadio()
    }
}
// MARK: - Widget radio

extension RadioManager {
    /// Le preferite nell'ordine in cui si ascoltano davvero: prima quella
    /// suonata per ultima, poi le altre per nome. E' l'ordine dei tasti del
    /// widget e la stazione del controllo "La mia radio preferita".
    var presetStations: [RadioStation] {
        let rank = Dictionary(recentStationIds.enumerated().map { ($1, $0) }, uniquingKeysWith: min)
        // Dal catalogo intero e non da `favoriteStations`, che salta le
        // stazioni a riposo: una preferita che ha dato errore resta sul widget,
        // e chi la tocca la riprova.
        let favorites = favoriteStationIds.compactMap { id in catalog.first { $0.id == id } }
        return favorites.sorted {
            (rank[$0.id] ?? .max, $0.name) < (rank[$1.id] ?? .max, $1.name)
        }
    }

    #if os(iOS)
    /// Dal play di un widget o di un controllo: l'app puo' essere in
    /// background o appena lanciata per l'occasione. Si mette in modalita'
    /// radio, come farebbe il selettore, cosi' all'apertura l'interfaccia
    /// corrisponde a quello che si sente, e si spegne l'ascolto HF/CB/POC.
    func playFromWidget(_ station: RadioStation) {
        // Il widget l'ha creduta aperta ma per l'app non lo e' (Pro scaduto,
        // pass finito): niente cambio di modalita', la CB o il POC che si
        // stavano ascoltando continuano, e niente paywall a sorpresa alla
        // prossima apertura. Il widget torna a mostrare il lucchetto.
        guard !isBehindPaywall(station) else {
            logger.logInfo("Play dal widget su stazione chiusa: \(station.name)")
            RadioShelf.reloadEverything()
            return
        }
        UserDefaults.standard.set(true, forKey: "talky_is_radio_mode")
        if #available(iOS 16.0, *) { LiveRadio.shared.stop() }
        playStation(station)
    }
    #endif

    /// Preferite e stazione in onda per i widget. Lo scaffale ricarica solo
    /// quelli il cui dato e' cambiato davvero.
    func publishToWidgets() {
        let favorites = presetStations
        let shelf = favorites.isEmpty ? recentStations : favorites
        RadioShelf.savePresets(shelf.prefix(8).map(card), recents: favorites.isEmpty)

        let last = lastStationId.flatMap { id in catalog.first { $0.id == id } }
        let onAir = (currentStation ?? last).map {
            OnAirCard(station: card($0),
                      title: currentStation == nil ? nil : trackTitle,
                      playing: currentStation != nil && isPlaying)
        }
        RadioShelf.saveOnAir(onAir)
    }

    /// Stazione Pro che oggi non si puo' piu' ascoltare gratis.
    func isBehindPaywall(_ station: RadioStation) -> Bool {
        needsPro(station) && proTaste.secondsLeft == 0
    }

    /// Stazione Pro senza Talky Pro e senza pass di 3 ore.
    func needsPro(_ station: RadioStation) -> Bool {
        station.isPro && !UserDefaults.standard.bool(forKey: "fastboot_isProUser") && passExpiry(station) == nil
    }

    /// L'app sta per chiudersi: la stazione resta sul widget, ma spenta.
    @objc fileprivate func appWillTerminate() {
        guard let station = currentStation else { return }
        RadioShelf.saveOnAir(OnAirCard(station: card(station), title: nil, playing: false))
    }

    private func card(_ station: RadioStation) -> PresetCard {
        PresetCard(id: station.id, name: station.name, flag: station.flagEmoji,
                   dial: station.displayLabel, isPro: station.isPro,
                   passUntil: passExpiry(station))
    }

    /// Il pass di 3 ore si guadagna con un annuncio, e sul Mac non ce ne sono.
    private func passExpiry(_ station: RadioStation) -> Date? {
        #if os(iOS)
        StationPassManager.shared.expiry(for: station.id).flatMap { $0 > Date() ? $0 : nil }
        #else
        nil
        #endif
    }

    /// Il titolo del brano arriva dentro lo stream: ICY sugli Icecast e
    /// Shoutcast, ID3 negli HLS. Molte stazioni non lo mandano.
    fileprivate func listenForTrackTitle(on item: AVPlayerItem) {
        let tap = AVPlayerItemMetadataOutput(identifiers: nil)
        tap.setDelegate(self, queue: .main)
        item.add(tap)
    }

    fileprivate func showTrackTitle(_ raw: String?, from tap: AVPlayerItemMetadataOutput) {
        // Un titolo in ritardo dalla stazione di prima non si mostra su quella nuova.
        guard radioPlayer?.currentItem?.outputs.contains(where: { $0 === tap }) == true else { return }
        let title = raw?.trimmingCharacters(in: .whitespacesAndNewlines)
        let clean = (title?.isEmpty ?? true) || title == currentStation?.name ? nil : title
        guard clean != trackTitle else { return }
        trackTitle = clean
        publishToWidgets()
    }
}

extension RadioManager: AVPlayerItemMetadataOutputPushDelegate {
    nonisolated func metadataOutput(_ output: AVPlayerItemMetadataOutput,
                                    didOutputTimedMetadataGroups groups: [AVTimedMetadataGroup],
                                    from track: AVPlayerItemTrack?) {
        let items = groups.flatMap(\.items)
        guard let item = items.first(where: { $0.identifier == .icyMetadataStreamTitle })
                ?? items.first(where: { $0.commonKey == .commonKeyTitle }) else { return }
        Task { @MainActor in
            let raw: String?
            if #available(iOS 16.0, macOS 13.0, *) {
                raw = try? await item.load(.stringValue)
            } else {
                raw = item.stringValue
            }
            self.showTrackTitle(raw, from: output)
        }
    }
}
