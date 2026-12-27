package com.immaginet.talky.radio

import java.util.Locale

/**
 * [country] resta il nome italiano come su iPhone: e' la chiave per raggruppare, filtrare e
 * confrontare il catalogo. [isPro] vale `id > 30` salvo indicazione, e alcune stazioni oltre
 * il 30 sono gratis: i preferiti sono salvati per id, quindi non si rinumera.
 */
data class RadioStation(
    val id: Int,
    val name: String,
    val country: String,
    val frequency: String,
    val streamUrl: String,
    val genre: String,
    val isPro: Boolean = id > 30
) {
    /** Le stazioni nate su internet non hanno frequenza: il display mostra il genere. */
    val displayLabel: String
        get() = if (frequency == "—" || frequency.isEmpty()) genre.uppercase() else frequency

    /** Qualita' nominale dedotta dall'indirizzo, null se non si capisce. */
    val quality: String?
        get() {
            val url = streamUrl.lowercase()
            return when {
                ".m3u8" in url || "/playlist" in url -> "HLS"
                "aac" in url -> "AAC"
                "mp3" in url -> "MP3"
                else -> null
            }
        }

    val flag: String get() = flagOf(country)

    fun countryName(locale: Locale = Locale.getDefault()): String = countryName(country, locale)

    companion object {
        private val isoCodes = mapOf(
            "Italia" to "IT", "Francia" to "FR", "Germania" to "DE", "UK" to "GB", "Spagna" to "ES",
            "USA" to "US", "Olanda" to "NL", "Belgio" to "BE", "Svizzera" to "CH", "Austria" to "AT",
            "Norvegia" to "NO", "Danimarca" to "DK", "Svezia" to "SE", "Finlandia" to "FI",
            "Islanda" to "IS", "Polonia" to "PL", "Rep. Ceca" to "CZ", "Slovacchia" to "SK",
            "Slovenia" to "SI", "Croazia" to "HR", "Serbia" to "RS", "Bulgaria" to "BG",
            "Estonia" to "EE", "Lettonia" to "LV", "Lituania" to "LT", "Ungheria" to "HU",
            "Romania" to "RO", "Ucraina" to "UA", "Russia" to "RU", "Grecia" to "GR",
            "Turchia" to "TR", "Israele" to "IL", "Libano" to "LB", "Portogallo" to "PT",
            "Sud Africa" to "ZA", "Marocco" to "MA", "Egitto" to "EG", "Kenya" to "KE",
            "Nigeria" to "NG", "India" to "IN", "Pakistan" to "PK", "Corea del Sud" to "KR",
            "Giappone" to "JP", "Thailandia" to "TH", "Indonesia" to "ID", "Malesia" to "MY",
            "Filippine" to "PH", "Singapore" to "SG", "Vietnam" to "VN", "Nuova Zelanda" to "NZ",
            "Australia" to "AU", "Messico" to "MX", "Argentina" to "AR", "Brasile" to "BR",
            "Cile" to "CL", "Colombia" to "CO", "Costa Rica" to "CR", "Ecuador" to "EC",
            "Guatemala" to "GT", "Panama" to "PA", "Perù" to "PE", "Uruguay" to "UY", "Cuba" to "CU",
            "Rep. Dominicana" to "DO", "Hong Kong" to "HK", "Irlanda" to "IE", "Capo Verde" to "CV",
            "Groenlandia" to "GL", "Bermuda" to "BM", "Giamaica" to "JM", "Bahamas" to "BS",
            "Trinidad" to "TT", "Senegal" to "SN", "Canada" to "CA", "Cina" to "CN", "Taiwan" to "TW",
            "Arabia Saudita" to "SA", "Emirati Arabi Uniti" to "AE", "Venezuela" to "VE",
            "Algeria" to "DZ", "Tunisia" to "TN",
            "Honduras" to "HN", "El Salvador" to "SV", "Nicaragua" to "NI", "Bolivia" to "BO",
            "Paraguay" to "PY", "Porto Rico" to "PR", "Haiti" to "HT", "Barbados" to "BB",
            "Bangladesh" to "BD", "Sri Lanka" to "LK", "Nepal" to "NP",
            "Iran" to "IR", "Iraq" to "IQ", "Siria" to "SY", "Giordania" to "JO",
            "Kuwait" to "KW", "Qatar" to "QA", "Bahrein" to "BH", "Oman" to "OM",
            "Kazakistan" to "KZ", "Uzbekistan" to "UZ", "Georgia" to "GE", "Armenia" to "AM",
            "Azerbaigian" to "AZ", "Mongolia" to "MN", "Cambogia" to "KH", "Afghanistan" to "AF",
            "Albania" to "AL", "Bosnia ed Erzegovina" to "BA", "Macedonia del Nord" to "MK", "Montenegro" to "ME",
            "Kosovo" to "XK", "Moldavia" to "MD", "Malta" to "MT", "Cipro" to "CY",
            "Lussemburgo" to "LU", "Bielorussia" to "BY", "Andorra" to "AD", "Monaco" to "MC",
            "Ghana" to "GH", "Etiopia" to "ET", "Costa d'Avorio" to "CI", "Camerun" to "CM",
            "Tanzania" to "TZ", "Uganda" to "UG", "Congo" to "CD", "Angola" to "AO",
            "Mozambico" to "MZ", "Zimbabwe" to "ZW", "Madagascar" to "MG", "Mauritius" to "MU",
            "Libia" to "LY", "Sudan" to "SD", "Mali" to "ML", "Burkina Faso" to "BF",
            "Ruanda" to "RW", "Riunione" to "RE", "Fiji" to "FJ"
        )

        fun flagOf(country: String): String {
            val code = isoCodes[country] ?: return "🌐"
            return code.map { String(Character.toChars(0x1F1E6 + (it - 'A'))) }.joinToString("")
        }

        fun countryName(country: String, locale: Locale = Locale.getDefault()): String {
            val code = isoCodes[country] ?: return country
            return Locale.Builder().setRegion(code).build().getDisplayCountry(locale)
        }

        /** Il paese del telefono con il nome del catalogo; vuoto se il catalogo non ha radio di li'. */
        fun countryOfRegion(region: String): String =
            isoCodes.entries.firstOrNull { it.value == region }?.key.orEmpty()
    }
}
