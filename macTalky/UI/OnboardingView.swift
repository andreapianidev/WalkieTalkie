//creato da Andrea Piani - 02/08/26 - https://www.andreapiani.com - OnboardingView.swift
//  macTalky
//
//  Onboarding al primo avvio, replicato dallo spirito di quello iOS ma in
//  forma di sheet desktop: 5 pagine, e la prima fa ascoltare una radio vera.
//  Localizzato in-code in 18 lingue, le stesse di iOS (dalla 4.3.1 anche russo e arabo).

import SwiftUI

// MARK: - Localizzazione onboarding

/// Stringhe dell'onboarding per lingua. Chiave = code ISO 639-1 (+ script per il cinese).
private enum OBString {
    case welcomeTitle, welcomeBody
    case networkTitle, networkBody, networkTip, micGranted
    case liveTitle, liveBody
    case widgetsTitle, widgetsBody
    case proNote
    case next, back, start
    case needsTalky, invite, inviteMessage

    var text: String {
        let lang = Self.languageKey
        return Self.table[lang]?[self] ?? Self.table["en"]![self]!
    }

    // La stessa scelta di MacString: onboarding e resto dell'app non devono
    // finire in due lingue diverse quando la prima preferenza non e' fra le 16.
    private static var languageKey: String { MacString.languageKey }

    private static let table: [String: [OBString: String]] = [
        "en": [
            .welcomeTitle: "Your Mac is also a walkie-talkie",
            .welcomeBody: "Hold the big TALK key (or the Space bar) to speak. Release to listen. One voice at a time, like a real radio.",
            .networkTitle: "No internet. No accounts.",
            .networkBody: "Talky finds Talky devices (iPhone, Android, Mac) on your Wi-Fi network automatically. Grant microphone access to transmit your voice.",
            .networkTip: "All devices must be on the same Wi-Fi network. There's nothing to pair: everyone starts on the public channel and finds each other on their own.",
            .micGranted: "Microphone authorized",
            .liveTitle: "Real CB, shortwave and POC on your Mac",
            .liveBody: "Real receivers and channels around the world, the one nearest to you, with its spectrum and waterfall live. On POC you can talk too. 10 free minutes a day, unlimited with Talky Pro.",
            .proNote: "Talky Pro and the Themes Pack are shared with the iOS app: one purchase unlocks iPhone, iPad and Mac.",
            .widgetsTitle: "Widgets on your desktop",
            .widgetsBody: "Talky channel, Propagation and Sun & bands, with live SFI, Kp and band data. Right-click the desktop, Edit Widgets, search for Talky.",
            .next: "Continue", .back: "Back", .start: "Start",
            .needsTalky: "Talky talks to other devices that have Talky: install it on the phone of whoever is with you too.",
            .invite: "Invite someone with you",
            .inviteMessage: "Let's talk with Talky, the walkie-talkie that works without internet:",
        ],
        "it": [
            .welcomeTitle: "Il tuo Mac è anche un walkie-talkie",
            .welcomeBody: "Tieni premuto il grande tasto TALK (o la barra spaziatrice) per parlare. Rilascia per ascoltare. Una voce alla volta, come una radio vera.",
            .networkTitle: "Niente internet. Niente account.",
            .networkBody: "Talky trova i dispositivi Talky (iPhone, Android, Mac) sulla tua rete Wi-Fi automaticamente. Concedi il microfono per trasmettere la voce.",
            .networkTip: "Tutti i dispositivi devono stare sulla stessa rete Wi-Fi. Non c'è niente da abbinare a mano: si parte tutti dal canale pubblico e ci si trova da soli.",
            .micGranted: "Microfono autorizzato",
            .liveTitle: "CB, onde corte e POC veri sul tuo Mac",
            .liveBody: "Ricevitori e canali veri in tutto il mondo, quello più vicino a te, con spettro e cascata dal vivo. Su POC puoi anche parlare. 10 minuti gratis al giorno, senza limiti con Talky Pro.",
            .proNote: "Talky Pro e il Pacchetto Temi sono condivisi con l'app iOS: un solo acquisto sblocca iPhone, iPad e Mac.",
            .widgetsTitle: "Widget sulla scrivania",
            .widgetsBody: "Canale Talky, Propagazione e Sole e bande, con SFI, Kp e bande dal vivo. Clic destro sulla scrivania, Modifica widget, cerca Talky.",
            .next: "Continua", .back: "Indietro", .start: "Inizia",
            .needsTalky: "Talky parla con altri dispositivi che hanno Talky: installala anche sul telefono di chi è con te.",
            .invite: "Invita chi è con te",
            .inviteMessage: "Parliamo con Talky, il walkie-talkie che funziona senza internet:",
        ],
        "de": [
            .welcomeTitle: "Dein Mac ist auch ein Walkie-Talkie",
            .welcomeBody: "Halte die große TALK-Taste (oder die Leertaste) gedrückt, um zu sprechen. Loslassen zum Zuhören. Eine Stimme nach der anderen, wie bei einem echten Funkgerät.",
            .networkTitle: "Kein Internet. Keine Konten.",
            .networkBody: "Talky findet Talky-Geräte (iPhone, Android, Mac) in deinem WLAN automatisch. Erlaube den Mikrofonzugriff, um deine Stimme zu übertragen.",
            .networkTip: "Alle Geräte müssen im selben WLAN sein. Es gibt nichts zu koppeln: Alle starten auf dem öffentlichen Kanal und finden sich von selbst.",
            .micGranted: "Mikrofon autorisiert",
            .liveTitle: "Echter CB-Funk, Kurzwelle und POC auf deinem Mac",
            .liveBody: "Echte Empfänger und Kanäle auf der ganzen Welt, der nächste zu dir, mit Spektrum und Wasserfall live. Auf POC kannst du auch sprechen. 10 Minuten täglich kostenlos, ohne Limit mit Talky Pro.",
            .proNote: "Talky Pro und das Themes-Paket werden mit der iOS-App geteilt: Ein Kauf schaltet iPhone, iPad und Mac frei.",
            .widgetsTitle: "Widgets auf dem Schreibtisch",
            .widgetsBody: "Talky-Kanal, Ausbreitung und Sonne & Bänder, mit aktuellen SFI-, Kp- und Banddaten. Rechtsklick auf den Schreibtisch, Widgets bearbeiten, nach Talky suchen.",
            .next: "Weiter", .back: "Zurück", .start: "Los geht's",
            .needsTalky: "Talky spricht mit anderen Geräten, die Talky haben: Installiere es auch auf dem Handy der Person bei dir.",
            .invite: "Jemanden in deiner Nähe einladen",
            .inviteMessage: "Lass uns mit Talky sprechen, dem Walkie-Talkie, das ohne Internet funktioniert:",
        ],
        "es": [
            .welcomeTitle: "Tu Mac también es un walkie-talkie",
            .welcomeBody: "Mantén pulsada la gran tecla TALK (o la barra espaciadora) para hablar. Suelta para escuchar. Una voz a la vez, como una radio de verdad.",
            .networkTitle: "Sin internet. Sin cuentas.",
            .networkBody: "Talky encuentra automáticamente los dispositivos Talky (iPhone, Android, Mac) en tu red Wi-Fi. Concede acceso al micrófono para transmitir tu voz.",
            .networkTip: "Todos los dispositivos deben estar en la misma red Wi-Fi. No hay nada que emparejar: todos empiezan en el canal público y se encuentran solos.",
            .micGranted: "Micrófono autorizado",
            .liveTitle: "CB, onda corta y POC reales en tu Mac",
            .liveBody: "Receptores y canales reales en todo el mundo, el más cercano a ti, con su espectro y su cascada en directo. En POC también puedes hablar. 10 minutos gratis al día, sin límite con Talky Pro.",
            .proNote: "Talky Pro y el Pack de Temas se comparten con la app de iOS: una sola compra desbloquea iPhone, iPad y Mac.",
            .widgetsTitle: "Widgets en el escritorio",
            .widgetsBody: "Canal Talky, Propagación y Sol y bandas, con SFI, Kp y bandas en directo. Clic derecho en el escritorio, Editar widgets, busca Talky.",
            .next: "Continuar", .back: "Atrás", .start: "Empezar",
            .needsTalky: "Talky habla con otros dispositivos que tienen Talky: instálala también en el teléfono de quien está contigo.",
            .invite: "Invita a quien está contigo",
            .inviteMessage: "Hablemos con Talky, el walkie-talkie que funciona sin internet:",
        ],
        "fr": [
            .welcomeTitle: "Votre Mac est aussi un talkie-walkie",
            .welcomeBody: "Maintenez la grande touche TALK (ou la barre d'espace) pour parler. Relâchez pour écouter. Une voix à la fois, comme une vraie radio.",
            .networkTitle: "Pas d'internet. Pas de compte.",
            .networkBody: "Talky trouve automatiquement les appareils Talky (iPhone, Android, Mac) sur votre réseau Wi-Fi. Autorisez le micro pour transmettre votre voix.",
            .networkTip: "Tous les appareils doivent être sur le même réseau Wi-Fi. Rien à appairer : tout le monde démarre sur le canal public et se trouve tout seul.",
            .micGranted: "Micro autorisé",
            .liveTitle: "La vraie CB, les ondes courtes et le POC sur votre Mac",
            .liveBody: "De vrais récepteurs et canaux partout dans le monde, le plus proche de vous, avec son spectre et sa cascade en direct. Sur POC, vous pouvez aussi parler. 10 minutes gratuites par jour, sans limite avec Talky Pro.",
            .proNote: "Talky Pro et le Pack de thèmes sont partagés avec l'app iOS : un seul achat débloque iPhone, iPad et Mac.",
            .widgetsTitle: "Des widgets sur le bureau",
            .widgetsBody: "Canal Talky, Propagation et Soleil et bandes, avec SFI, Kp et bandes en direct. Clic droit sur le bureau, Modifier les widgets, cherchez Talky.",
            .next: "Continuer", .back: "Retour", .start: "Commencer",
            .needsTalky: "Talky parle avec les autres appareils qui ont Talky : installez-la aussi sur le téléphone de la personne avec vous.",
            .invite: "Inviter la personne avec vous",
            .inviteMessage: "Parlons avec Talky, le talkie-walkie qui marche sans internet :",
        ],
        "ja": [
            .welcomeTitle: "Macはトランシーバーにもなります",
            .welcomeBody: "大きなTALKキー、またはスペースキーを押し続けて話します。離すと受信。本物の無線機のように、一度に一人ずつ。",
            .networkTitle: "インターネット不要。アカウント不要。",
            .networkBody: "TalkyはWi-Fiネットワーク上のTalkyデバイス(iPhone、Android、Mac)を自動で見つけます。声を送信するにはマイクを許可してください。",
            .networkTip: "すべての端末を同じWi-Fiネットワークに接続してください。手動でペアリングするものはありません。全員が公開チャンネルから始まり、自動で見つかります。",
            .micGranted: "マイク許可済み",
            .liveTitle: "本物のCB・短波・POCをMacで",
            .liveBody: "世界中の本物の受信機とチャンネルから、いちばん近いものを選び、スペクトラムとウォーターフォールをライブ表示。POCでは話すこともできます。毎日10分無料、Talky Proなら無制限。",
            .proNote: "Talky ProとテーマパックはiOSアプリと共通。1回の購入でiPhone・iPad・Macすべてで使えます。",
            .widgetsTitle: "デスクトップにウィジェット",
            .widgetsBody: "Talkyチャンネル、伝搬、太陽とバンド。SFI・Kp・バンドをライブ表示。デスクトップを右クリック、ウィジェットを編集、Talkyを検索。",
            .next: "続ける", .back: "戻る", .start: "開始",
            .needsTalky: "TalkyはTalkyが入っている他の端末と話します。一緒にいる人の端末にもインストールしてください。",
            .invite: "一緒にいる人を招待",
            .inviteMessage: "インターネットなしで使えるトランシーバー、Talkyで話そう：",
        ],
        "ko": [
            .welcomeTitle: "Mac은 무전기도 됩니다",
            .welcomeBody: "큰 TALK 버튼이나 스페이스바를 누른 채 말하세요. 놓으면 수신합니다. 진짜 무전기처럼 한 번에 한 명씩.",
            .networkTitle: "인터넷 불필요. 계정 불필요.",
            .networkBody: "Talky는 Wi-Fi 네트워크의 Talky 기기(iPhone, Android, Mac)를 자동으로 찾습니다. 음성을 전송하려면 마이크를 허용하세요.",
            .networkTip: "모든 기기가 같은 Wi-Fi 네트워크에 있어야 합니다. 따로 페어링할 것은 없습니다. 모두 공개 채널에서 시작해 알아서 서로를 찾습니다.",
            .micGranted: "마이크 허용됨",
            .liveTitle: "Mac에서 진짜 CB, 단파, POC",
            .liveBody: "전 세계의 실제 수신기와 채널 중 가장 가까운 것을 골라 스펙트럼과 워터폴을 실시간으로. POC에서는 말할 수도 있습니다. 매일 10분 무료, Talky Pro는 무제한.",
            .proNote: "Talky Pro와 테마 팩은 iOS 앱과 공유됩니다. 한 번 구매로 iPhone, iPad, Mac 모두 잠금 해제.",
            .widgetsTitle: "데스크탑 위젯",
            .widgetsBody: "Talky 채널, 전파 상태, 태양과 밴드, 실시간 SFI, Kp, 밴드 데이터. 데스크탑에서 오른쪽 클릭, 위젯 편집, Talky 검색.",
            .next: "계속", .back: "뒤로", .start: "시작",
            .needsTalky: "Talky는 Talky가 있는 다른 기기와 대화합니다. 함께 있는 사람의 휴대폰에도 설치하세요.",
            .invite: "함께 있는 사람 초대",
            .inviteMessage: "인터넷 없이 되는 무전기 Talky로 이야기해요:",
        ],
        "pt": [
            .welcomeTitle: "Seu Mac também é um walkie-talkie",
            .welcomeBody: "Segure a grande tecla TALK (ou a barra de espaço) para falar. Solte para ouvir. Uma voz por vez, como um rádio de verdade.",
            .networkTitle: "Sem internet. Sem contas.",
            .networkBody: "O Talky encontra automaticamente os dispositivos Talky (iPhone, Android, Mac) na sua rede Wi-Fi. Conceda o microfone para transmitir sua voz.",
            .networkTip: "Todos os aparelhos precisam estar na mesma rede Wi-Fi. Não há nada para parear: todo mundo começa no canal público e se encontra sozinho.",
            .micGranted: "Microfone autorizado",
            .liveTitle: "PX, ondas curtas e POC de verdade no seu Mac",
            .liveBody: "Receptores e canais reais no mundo todo, o mais perto de você, com espectro e cascata ao vivo. No POC você também pode falar. 10 minutos grátis por dia, sem limite com o Talky Pro.",
            .proNote: "O Talky Pro e o Pacote de Temas são compartilhados com o app iOS: uma compra desbloqueia iPhone, iPad e Mac.",
            .widgetsTitle: "Widgets na mesa",
            .widgetsBody: "Canal Talky, Propagação e Sol e faixas, com SFI, Kp e bandas ao vivo. Clique com o botão direito na mesa, Editar widgets, procure Talky.",
            .next: "Continuar", .back: "Voltar", .start: "Começar",
            .needsTalky: "O Talky fala com outros dispositivos que têm o Talky: instale também no celular de quem está com você.",
            .invite: "Convide quem está com você",
            .inviteMessage: "Vamos conversar pelo Talky, o walkie-talkie que funciona sem internet:",
        ],
        "th": [
            .welcomeTitle: "Mac ของคุณเป็นวิทยุสื่อสารได้ด้วย",
            .welcomeBody: "กดปุ่ม TALK ขนาดใหญ่ (หรือแป้น Space) ค้างไว้เพื่อพูด ปล่อยเพื่อฟัง ทีละเสียงเหมือนวิทยุจริง",
            .networkTitle: "ไม่ต้องใช้อินเทอร์เน็ต ไม่ต้องมีบัญชี",
            .networkBody: "Talky ค้นหาอุปกรณ์ Talky (iPhone, Android, Mac) บนเครือข่าย Wi-Fi โดยอัตโนมัติ อนุญาตไมโครโฟนเพื่อส่งเสียงของคุณ",
            .networkTip: "อุปกรณ์ทุกเครื่องต้องอยู่บนเครือข่าย Wi-Fi เดียวกัน ไม่มีอะไรต้องจับคู่ ทุกคนเริ่มที่ช่องสาธารณะและหากันเจอเอง",
            .micGranted: "อนุญาตไมโครโฟนแล้ว",
            .liveTitle: "CB คลื่นสั้น และ POC จริงบน Mac",
            .liveBody: "เครื่องรับและช่องจริงทั่วโลก เลือกเครื่องที่ใกล้คุณที่สุด พร้อมสเปกตรัมและวอเตอร์ฟอลล์สด บน POC คุณพูดได้ด้วย ฟรีวันละ 10 นาที ไม่จำกัดด้วย Talky Pro",
            .proNote: "Talky Pro และแพ็กธีมใช้ร่วมกับแอป iOS: ซื้อครั้งเดียวปลดล็อกทั้ง iPhone, iPad และ Mac",
            .widgetsTitle: "วิดเจ็ตบนเดสก์ท็อป",
            .widgetsBody: "ช่อง Talky, การแพร่กระจายคลื่น และ ดวงอาทิตย์และย่าน พร้อมข้อมูล SFI, Kp และย่านความถี่สด คลิกขวาที่เดสก์ท็อป แก้ไขวิดเจ็ต แล้วค้นหา Talky",
            .next: "ต่อไป", .back: "ย้อนกลับ", .start: "เริ่ม",
            .needsTalky: "Talky คุยกับอุปกรณ์อื่นที่มี Talky: ติดตั้งในโทรศัพท์ของคนที่อยู่กับคุณด้วย",
            .invite: "เชิญคนที่อยู่กับคุณ",
            .inviteMessage: "มาคุยกันด้วย Talky วอล์กกี้ทอล์กกี้ที่ใช้ได้โดยไม่ต้องมีอินเทอร์เน็ต:",
        ],
        "tr": [
            .welcomeTitle: "Mac'in aynı zamanda bir telsiz",
            .welcomeBody: "Konuşmak için büyük TALK tuşunu (veya boşluk tuşunu) basılı tutun. Dinlemek için bırakın. Gerçek bir telsiz gibi, aynı anda tek ses.",
            .networkTitle: "İnternet yok. Hesap yok.",
            .networkBody: "Talky, Wi-Fi ağınızdaki Talky cihazlarını (iPhone, Android, Mac) otomatik bulur. Sesinizi iletmek için mikrofona izin verin.",
            .networkTip: "Tüm cihazlar aynı Wi-Fi ağında olmalı. Eşleştirilecek bir şey yok: herkes ortak kanaldan başlar ve birbirini kendiliğinden bulur.",
            .micGranted: "Mikrofon izni verildi",
            .liveTitle: "Mac'inde gerçek CB, kısa dalga ve POC",
            .liveBody: "Dünyanın her yerinden gerçek alıcılar ve kanallar, sana en yakını, spektrumu ve şelalesiyle canlı. POC'de konuşabilirsin de. Her gün 10 dakika ücretsiz, Talky Pro ile sınırsız.",
            .proNote: "Talky Pro ve Tema Paketi iOS uygulamasıyla ortaktır: tek satın alma iPhone, iPad ve Mac'i açar.",
            .widgetsTitle: "Masaüstünde widget'lar",
            .widgetsBody: "Talky kanalı, Yayılım ve Güneş ve bantlar, canlı SFI, Kp ve bant verileriyle. Masaüstüne sağ tıkla, Widget'ları Düzenle, Talky'yi ara.",
            .next: "Devam", .back: "Geri", .start: "Başla",
            .needsTalky: "Talky, Talky yüklü diğer cihazlarla konuşur: yanındaki kişinin telefonuna da yükle.",
            .invite: "Yanındakini davet et",
            .inviteMessage: "İnternetsiz çalışan telsiz Talky ile konuşalım:",
        ],
        "vi": [
            .welcomeTitle: "Mac của bạn cũng là bộ đàm",
            .welcomeBody: "Giữ phím TALK lớn (hoặc phím Space) để nói. Thả ra để nghe. Mỗi lần một giọng nói, như bộ đàm thật.",
            .networkTitle: "Không cần internet. Không cần tài khoản.",
            .networkBody: "Talky tự động tìm các thiết bị Talky (iPhone, Android, Mac) trên mạng Wi-Fi của bạn. Cho phép micrô để truyền giọng nói.",
            .networkTip: "Tất cả thiết bị phải ở cùng một mạng Wi-Fi. Không có gì phải ghép nối: mọi người đều bắt đầu ở kênh công khai và tự tìm thấy nhau.",
            .micGranted: "Đã cho phép micrô",
            .liveTitle: "CB, sóng ngắn và POC thật trên Mac",
            .liveBody: "Máy thu và kênh thật khắp thế giới, chọn cái gần bạn nhất, với phổ tần và thác nước trực tiếp. Trên POC bạn cũng có thể nói. 10 phút miễn phí mỗi ngày, không giới hạn với Talky Pro.",
            .proNote: "Talky Pro và Gói chủ đề dùng chung với ứng dụng iOS: mua một lần, mở khóa iPhone, iPad và Mac.",
            .widgetsTitle: "Widget trên màn hình nền",
            .widgetsBody: "Kênh Talky, Truyền sóng và Mặt trời và băng tần, với dữ liệu SFI, Kp và băng tần trực tiếp. Bấm chuột phải vào màn hình nền, Sửa tiện ích, tìm Talky.",
            .next: "Tiếp tục", .back: "Quay lại", .start: "Bắt đầu",
            .needsTalky: "Talky nói chuyện với thiết bị khác có Talky: hãy cài cả trên điện thoại của người đang ở cùng bạn.",
            .invite: "Mời người đang ở cùng bạn",
            .inviteMessage: "Mình nói chuyện bằng Talky nhé, bộ đàm chạy không cần internet:",
        ],
        "ms": [
            .welcomeTitle: "Mac anda juga sebuah walkie-talkie",
            .welcomeBody: "Tahan kekunci TALK besar (atau bar Space) untuk bercakap. Lepaskan untuk mendengar. Satu suara pada satu masa, seperti radio sebenar.",
            .networkTitle: "Tiada internet. Tiada akaun.",
            .networkBody: "Talky mencari peranti Talky (iPhone, Android, Mac) pada rangkaian Wi-Fi anda secara automatik. Benarkan mikrofon untuk menghantar suara anda.",
            .networkTip: "Semua peranti mesti berada pada rangkaian Wi-Fi yang sama. Tiada apa-apa untuk digandingkan: semua bermula pada saluran awam dan menemui satu sama lain sendiri.",
            .micGranted: "Mikrofon dibenarkan",
            .liveTitle: "CB, gelombang pendek dan POC sebenar di Mac anda",
            .liveBody: "Penerima dan saluran sebenar di seluruh dunia, yang paling dekat dengan anda, dengan spektrum dan air terjun secara langsung. Di POC anda juga boleh bercakap. 10 minit percuma sehari, tanpa had dengan Talky Pro.",
            .proNote: "Talky Pro dan Pek Tema dikongsi dengan apl iOS: satu pembelian membuka iPhone, iPad dan Mac.",
            .widgetsTitle: "Widget di desktop",
            .widgetsBody: "Saluran Talky, Perambatan dan Matahari & jalur, dengan data SFI, Kp dan jalur secara langsung. Klik kanan pada desktop, Edit Widget, cari Talky.",
            .next: "Teruskan", .back: "Kembali", .start: "Mula",
            .needsTalky: "Talky bercakap dengan peranti lain yang ada Talky: pasangkannya juga pada telefon orang yang bersama anda.",
            .invite: "Jemput orang yang bersama anda",
            .inviteMessage: "Jom bercakap dengan Talky, walkie-talkie yang berfungsi tanpa internet:",
        ],
        "zh-Hans": [
            .welcomeTitle: "你的 Mac 也是对讲机",
            .welcomeBody: "按住大大的 TALK 键（或空格键）即可说话。松开即收听。一次一个声音,就像真正的对讲机。",
            .networkTitle: "无需互联网。无需账号。",
            .networkBody: "Talky 会自动发现 Wi-Fi 网络中的 Talky 设备(iPhone、Android、Mac)。授权麦克风即可传输语音。",
            .networkTip: "所有设备必须连到同一个 Wi-Fi 网络。没有什么需要手动配对：大家都从公开频道开始，会自己找到彼此。",
            .micGranted: "麦克风已授权",
            .liveTitle: "在 Mac 上收听真实的 CB、短波和 POC",
            .liveBody: "来自全球的真实接收机和频道，为你选最近的一台，频谱和瀑布图实时显示。在 POC 上你也可以说话。每天免费 10 分钟，Talky Pro 不限时长。",
            .proNote: "Talky Pro 和主题包与 iOS 应用通用:一次购买,解锁 iPhone、iPad 和 Mac。",
            .widgetsTitle: "桌面小组件",
            .widgetsBody: "Talky 频道、传播和太阳与波段，实时显示 SFI、Kp 和波段数据。在桌面上点按右键，编辑小组件，搜索 Talky。",
            .next: "继续", .back: "返回", .start: "开始",
            .needsTalky: "Talky 只和装了 Talky 的其他设备通话：请在你身边那个人的手机上也安装它。",
            .invite: "邀请身边的人",
            .inviteMessage: "一起用 Talky 聊吧，不用互联网的对讲机：",
        ],
        "zh-Hant": [
            .welcomeTitle: "你的 Mac 也是對講機",
            .welcomeBody: "按住大大的 TALK 鍵（或空白鍵）即可說話。放開即收聽。一次一個聲音,就像真正的對講機。",
            .networkTitle: "無需網際網路。無需帳號。",
            .networkBody: "Talky 會自動發現 Wi-Fi 網路中的 Talky 裝置(iPhone、Android、Mac)。授權麥克風即可傳送語音。",
            .networkTip: "所有裝置必須連到同一個 Wi-Fi 網路。沒有什麼需要手動配對：大家都從公開頻道開始，會自己找到彼此。",
            .micGranted: "麥克風已授權",
            .liveTitle: "在 Mac 上收聽真實的 CB、短波和 POC",
            .liveBody: "來自全球的真實接收機和頻道，為你選最近的一台，頻譜和瀑布圖即時顯示。在 POC 上你也可以說話。每天免費 10 分鐘，Talky Pro 不限時長。",
            .proNote: "Talky Pro 與主題包與 iOS 應用程式通用:一次購買,解鎖 iPhone、iPad 與 Mac。",
            .widgetsTitle: "桌面小工具",
            .widgetsBody: "Talky 頻道、傳播和太陽與波段，即時顯示 SFI、Kp 和波段資料。在桌面上按右鍵，編輯小工具，搜尋 Talky。",
            .next: "繼續", .back: "返回", .start: "開始",
            .needsTalky: "Talky 只和裝了 Talky 的其他裝置通話：請在你身邊那個人的手機上也安裝它。",
            .invite: "邀請身邊的人",
            .inviteMessage: "一起用 Talky 聊吧，不用網際網路的對講機：",
        ],
        "id": [
            .welcomeTitle: "Mac-mu juga bisa jadi walkie talkie",
            .welcomeBody: "Tahan tombol besar TALK (atau tombol spasi) untuk bicara. Lepas untuk mendengar. Satu suara dalam satu waktu, seperti HT sungguhan.",
            .networkTitle: "Tanpa internet. Tanpa akun.",
            .networkBody: "Talky otomatis menemukan perangkat Talky (iPhone, Android, Mac) di jaringan Wi-Fi-mu. Izinkan mikrofon untuk mengirim suaramu.",
            .networkTip: "Semua perangkat harus ada di jaringan Wi-Fi yang sama. Tidak ada yang perlu dipasangkan: semua mulai di saluran publik dan saling menemukan sendiri.",
            .micGranted: "Mikrofon diizinkan",
            .liveTitle: "CB, gelombang pendek, dan POC sungguhan di Mac-mu",
            .liveBody: "Penerima dan saluran sungguhan di seluruh dunia, yang paling dekat denganmu, dengan spektrum dan waterfall langsung. Di POC kamu juga bisa bicara. Gratis 10 menit sehari, tanpa batas dengan Talky Pro.",
            .proNote: "Talky Pro dan Paket Tema berlaku juga di aplikasi iOS: satu pembelian membuka iPhone, iPad, dan Mac.",
            .widgetsTitle: "Widget di desktop",
            .widgetsBody: "Saluran Talky, Propagasi, dan Matahari & pita, dengan data SFI, Kp, dan pita langsung. Klik kanan desktop, Edit Widget, cari Talky.",
            .next: "Lanjut", .back: "Kembali", .start: "Mulai",
            .needsTalky: "Talky bicara dengan perangkat lain yang juga punya Talky: pasang juga di ponsel orang yang bersamamu.",
            .invite: "Ajak orang di dekatmu",
            .inviteMessage: "Ayo ngobrol pakai Talky, walkie talkie yang bisa tanpa internet:",
        ],
        "pl": [
            .welcomeTitle: "Twój Mac to też krótkofalówka",
            .welcomeBody: "Przytrzymaj duży klawisz TALK (albo spację), aby mówić. Puść, aby słuchać. Jeden głos naraz, jak w prawdziwym radiu.",
            .networkTitle: "Bez internetu. Bez kont.",
            .networkBody: "Talky automatycznie znajduje urządzenia Talky (iPhone, Android, Mac) w Twojej sieci Wi-Fi. Zezwól na dostęp do mikrofonu, aby nadawać głos.",
            .networkTip: "Wszystkie urządzenia muszą być w tej samej sieci Wi-Fi. Nie trzeba niczego parować: wszyscy zaczynają na kanale publicznym i znajdują się sami.",
            .micGranted: "Mikrofon dozwolony",
            .liveTitle: "Prawdziwe CB, fale krótkie i POC na Twoim Macu",
            .liveBody: "Prawdziwe odbiorniki i kanały na całym świecie, ten najbliżej Ciebie, z widmem i wodospadem na żywo. Na POC możesz też mówić. 10 darmowych minut dziennie, bez ograniczeń z Talky Pro.",
            .proNote: "Talky Pro i Pakiet motywów są wspólne z aplikacją na iOS: jeden zakup odblokowuje iPhone'a, iPada i Maca.",
            .widgetsTitle: "Widżety na biurku",
            .widgetsBody: "Kanał Talky, Propagacja oraz Słońce i pasma, z danymi SFI, Kp i pasm na żywo. Kliknij prawym przyciskiem biurko, Edytuj widżety, wyszukaj Talky.",
            .next: "Dalej", .back: "Wstecz", .start: "Zaczynamy",
            .needsTalky: "Talky rozmawia z innymi urządzeniami, które mają Talky: zainstaluj je też na telefonie osoby, która jest z Tobą.",
            .invite: "Zaproś kogoś, kto jest z Tobą",
            .inviteMessage: "Pogadajmy przez Talky, krótkofalówkę, która działa bez internetu:",
        ],
        "ru": [
            .welcomeTitle: "Ваш Mac теперь ещё и рация",
            .welcomeBody: "Удерживайте большую клавишу TALK (или пробел), чтобы говорить. Отпустите, чтобы слушать. Один голос за раз, как у настоящей рации.",
            .networkTitle: "Без интернета. Без аккаунтов.",
            .networkBody: "Talky сам находит устройства Talky (iPhone, Android, Mac) в вашей сети Wi-Fi. Разрешите доступ к микрофону, чтобы передавать голос.",
            .networkTip: "Все устройства должны быть в одной сети Wi-Fi. Ничего сопрягать не нужно: все начинают на общем канале и находят друг друга сами.",
            .micGranted: "Микрофон разрешён",
            .liveTitle: "Настоящий CB, короткие волны и POC на вашем Mac",
            .liveBody: "Настоящие приёмники и каналы по всему миру, ближайший к вам, со спектром и водопадом в реальном времени. В POC можно и говорить. 10 бесплатных минут в день, без ограничений с Talky Pro.",
            .proNote: "Talky Pro и набор тем общие с приложением для iOS: одна покупка открывает iPhone, iPad и Mac.",
            .widgetsTitle: "Виджеты на рабочем столе",
            .widgetsBody: "Канал Talky, Прохождение и Солнце и диапазоны, с данными SFI, Kp и диапазонов в реальном времени. Щёлкните правой кнопкой по рабочему столу, «Изменить виджеты», найдите Talky.",
            .next: "Продолжить", .back: "Назад", .start: "Начать",
            .needsTalky: "Talky говорит с другими устройствами, где установлен Talky: установите его и на телефон того, кто рядом с вами.",
            .invite: "Пригласить кого-то с собой",
            .inviteMessage: "Давай общаться через Talky, рацию, которая работает без интернета:",
        ],
        "ar": [
            .welcomeTitle: "جهاز Mac الخاص بك لاسلكي أيضًا",
            .welcomeBody: "اضغط مع الاستمرار على مفتاح TALK الكبير (أو مفتاح المسافة) لتتحدث. أفلته لتستمع. صوت واحد في كل مرة، مثل جهاز لاسلكي حقيقي.",
            .networkTitle: "دون إنترنت. دون حسابات.",
            .networkBody: "يجد Talky أجهزة Talky (iPhone وAndroid وMac) على شبكة Wi-Fi تلقائيًا. اسمح بالوصول إلى الميكروفون لإرسال صوتك.",
            .networkTip: "يجب أن تكون كل الأجهزة على شبكة Wi-Fi نفسها. لا شيء تحتاج إلى إقرانه: الجميع يبدأ على القناة العامة ويجد بعضهم بعضًا تلقائيًا.",
            .micGranted: "الميكروفون مسموح",
            .liveTitle: "CB حقيقي وموجات قصيرة وPOC على Mac",
            .liveBody: "أجهزة استقبال وقنوات حقيقية حول العالم، أقربها إليك، مع الطيف والشلال مباشرة. على POC يمكنك التحدث أيضًا. 10 دقائق مجانية يوميًا، ودون حدود مع Talky Pro.",
            .proNote: "يُشارك Talky Pro وحزمة السمات مع تطبيق iOS: شراء واحد يفتح iPhone وiPad وMac.",
            .widgetsTitle: "أدوات على سطح المكتب",
            .widgetsBody: "قناة Talky والانتشار والشمس والنطاقات، مع بيانات SFI وKp والنطاقات مباشرة. انقر بزر الماوس الأيمن على سطح المكتب، ثم «تعديل الأدوات»، وابحث عن Talky.",
            .next: "متابعة", .back: "رجوع", .start: "ابدأ",
            .needsTalky: "يتحدث Talky مع الأجهزة الأخرى التي عليها Talky: ثبّته أيضًا على هاتف من معك.",
            .invite: "ادعُ شخصًا معك",
            .inviteMessage: "لنتحدث عبر Talky، اللاسلكي الذي يعمل دون إنترنت:",
        ],
    ]
}

// MARK: - View

struct OnboardingView: View {
    @EnvironmentObject private var engine: WalkieEngine
    @Environment(\.dismiss) private var dismiss

    var onFinish: () -> Void

    @ObservedObject private var radio = RadioManager.shared
    @State private var page = 0
    private let pageCount = 5

    var body: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 26)

            // La sheet ha altezza fissa e la pagina di rete ora porta anche
            // il promemoria sulla stessa Wi-Fi: in tedesco e thai quel blocco
            // cresce parecchio, quindi il contenuto scorre invece di essere
            // tagliato contro il bordo inferiore.
            ScrollView(.vertical, showsIndicators: false) {
                Group {
                    // Prima un ascolto vero, poi le bande dal vivo, il walkie e il
                    // microfono.
                    switch page {
                    case 0: ListenPage(radio: radio)
                    case 1: pageView(icon: "dot.radiowaves.left.and.right",
                                     tint: Talky.amber,
                                     title: OBString.liveTitle.text,
                                     body: OBString.liveBody.text)
                    case 2: walkiePage
                    case micPage: networkPage
                    default: widgetsPage
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
            }
            .frame(maxHeight: .infinity)

            // Dots
            HStack(spacing: 8) {
                ForEach(0..<pageCount, id: \.self) { i in
                    Circle()
                        .fill(i == page ? Talky.amber : Talky.dim.opacity(0.3))
                        .frame(width: 7, height: 7)
                }
            }
            .padding(.bottom, 18)

            // Controls
            //
            // Guideline 5.1.1(iv): dalla pagina che spiega il microfono si esce
            // **solo** passando per il prompt di sistema. Apple ha respinto la
            // 1.1.1 (77) perche' il bottone "Skip" permetteva di chiudere il
            // messaggio rinviando la richiesta: "the user should always proceed
            // to the permission request after the message". Skip e' quindi
            // sparito del tutto — la sheet ha gia' `.interactiveDismissDisabled()`,
            // quindi ora l'unico modo di finire l'onboarding e' attraversare
            // `micPage`, e li' il prompt parte sempre.
            HStack {
                Spacer()

                if page > 0 {
                    Button(OBString.back.text) {
                        withAnimation(.easeOut(duration: 0.18)) { page -= 1 }
                    }
                    .buttonStyle(ChipButtonStyle(accent: Talky.dim))
                }

                Button(page == pageCount - 1 ? OBString.start.text : OBString.next.text) {
                    advance()
                }
                // Finche' non suona niente il tasto pieno, e quello di Invio, e'
                // "Ascolta adesso".
                .buttonStyle(ChipButtonStyle(filled: !waitsForListening))
                .keyboardShortcut(waitsForListening ? nil : .defaultAction)
            }
            .padding(.horizontal, 26)
            .padding(.bottom, 22)
        }
        .frame(width: 520, height: 520)
        .background(Talky.coal)
    }

    private var waitsForListening: Bool { page == 0 && radio.currentStation == nil }

    private func finish() {
        onFinish()
        dismiss()
    }

    /// Indice della pagina che spiega a cosa serve il microfono.
    private var micPage: Int { 3 }

    /// Avanza di una pagina. Uscendo da `micPage` con il permesso ancora da
    /// decidere si presenta prima il prompt di sistema e si aspetta la risposta,
    /// cosi' la richiesta arriva mentre il messaggio che la spiega e' ancora a
    /// schermo. Se l'utente aveva gia' negato, `requestAccess` ritorna subito e
    /// non lo si blocca: la sua decisione resta quella.
    private func advance() {
        guard page == micPage, !engine.hasMicPermission, !engine.micPermissionDenied else {
            step()
            return
        }
        engine.requestMicPermission { step() }
    }

    private func step() {
        if page == pageCount - 1 {
            finish()
        } else {
            withAnimation(.easeOut(duration: 0.18)) { page += 1 }
        }
    }

    // MARK: - Pages

    private func pageView(icon: String, tint: Color, title: String, body: String) -> some View {
        VStack(spacing: 16) {
            Image(systemName: icon)
                .font(.system(size: 56))
                .foregroundStyle(tint)
                .shadow(color: tint.opacity(0.6), radius: 14)
            Text(title)
                .font(.talkyTitle(21))
                .foregroundStyle(Talky.text)
                .multilineTextAlignment(.center)
            Text(body)
                .font(.system(size: 13, design: .rounded))
                .foregroundStyle(Talky.dim)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 40)
    }

    private var networkPage: some View {
        VStack(spacing: 16) {
            pageView(icon: "wifi.circle.fill",
                     tint: Talky.teal,
                     title: OBString.networkTitle.text,
                     body: OBString.networkBody.text)
            // Nessun bottone dedicato al microfono: la richiesta parte dal
            // "Continue" in fondo alla sheet (vedi `advance()`). Prima ce n'era
            // uno etichettato "Enable microphone", respinto dalla 5.1.1(iv)
            // perche' spingeva verso il "si'"; sostituirlo con un secondo
            // "Continue" avrebbe messo due bottoni identici nella stessa
            // schermata, quindi la pagina ora si limita a spiegare.
            // Il Mac parla solo TALKY1 su Bonjour/TCP: senza la stessa rete Wi-Fi
            // non vede nessuno, ed e' la causa piu' probabile di un "non si
            // connette". Detto qui, dove l'utente sta gia' guardando la rete.
            Label(OBString.networkTip.text, systemImage: "wifi")
                .font(.system(size: 11, design: .rounded))
                .foregroundStyle(Talky.dim.opacity(0.8))
                .multilineTextAlignment(.leading)
                .padding(.horizontal, 46)
                .fixedSize(horizontal: false, vertical: true)

            if engine.hasMicPermission {
                Label(OBString.micGranted.text, systemImage: "checkmark.circle.fill")
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(Talky.signal)
            }
        }
    }

    /// Il walkie parla solo con chi ha Talky: detto qui, con l'invito sotto
    /// mano, e non scoperto davanti a un elenco di dispositivi vuoto.
    private var walkiePage: some View {
        VStack(spacing: 16) {
            pageView(icon: "mic.circle.fill",
                     tint: Talky.signal,
                     title: OBString.welcomeTitle.text,
                     body: OBString.welcomeBody.text)
            Text(OBString.needsTalky.text)
                .font(.system(size: 12, weight: .semibold, design: .rounded))
                .foregroundStyle(Talky.text)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 46)
                .fixedSize(horizontal: false, vertical: true)
            InviteLink()
                .buttonStyle(ChipButtonStyle(accent: Talky.teal))
        }
    }

    private var widgetsPage: some View {
        VStack(spacing: 16) {
            pageView(icon: "square.grid.2x2.fill",
                     tint: Talky.teal,
                     title: OBString.widgetsTitle.text,
                     body: OBString.widgetsBody.text)
            Text(OBString.proNote.text)
                .font(.system(size: 11, design: .rounded))
                .foregroundStyle(Talky.dim.opacity(0.8))
                .multilineTextAlignment(.center)
                .padding(.horizontal, 46)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// L'invito a chi si ha vicino: dal Mac si manda il link a un telefono.
struct InviteLink: View {
    /// Lo stesso link universale dell'invito iOS.
    private static let storeURL = URL(string: "https://apps.apple.com/app/id6748584483")!

    var body: some View {
        ShareLink(item: Self.storeURL, message: Text(OBString.inviteMessage.text)) {
            Label(OBString.invite.text, systemImage: "square.and.arrow.up")
        }
    }
}

// MARK: - Ascolto vero

/// Un tasto solo: parte una radio del Paese di chi ha davanti il Mac. L'audio
/// non parte mai da solo.
private struct ListenPage: View {
    @ObservedObject var radio: RadioManager

    private var isOnAir: Bool { radio.isPlaying && !radio.isBuffering && radio.currentStation != nil }
    private var hasFailed: Bool { radio.currentStation != nil && !radio.isPlaying && !radio.isBuffering }

    var body: some View {
        VStack(spacing: 18) {
            if let station = radio.currentStation {
                receiver(station)
                    .transition(.scale(scale: 0.94).combined(with: .opacity))
            } else {
                listenButton
                    .transition(.scale(scale: 1.08).combined(with: .opacity))
            }
            VStack(spacing: 8) {
                Text(text("title"))
                    .font(.talkyTitle(21))
                    .foregroundStyle(Talky.text)
                Text(text("body"))
                    .font(.system(size: 13, design: .rounded))
                    .foregroundStyle(Talky.dim)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .multilineTextAlignment(.center)
        }
        .padding(.horizontal, 40)
        .animation(.spring(response: 0.5, dampingFraction: 0.85), value: radio.currentStation == nil)
    }

    private func text(_ part: String) -> String {
        let state = hasFailed ? "failed_" : radio.currentStation == nil ? "" : "live_"
        return Tour.text("onboarding_listen_\(state)\(part)")
    }

    private var listenButton: some View {
        Button { radio.playFirstStation() } label: {
            ZStack {
                BroadcastRings(color: Talky.amber)
                    .frame(width: 250, height: 250)
                Circle()
                    .fill(Talky.amber)
                    .frame(width: 140, height: 140)
                VStack(spacing: 6) {
                    Image(systemName: "play.fill")
                        .font(.system(size: 36))
                    Text(Tour.text("onboarding_listen_button"))
                        .font(.system(size: 15, weight: .bold, design: .rounded))
                        .multilineTextAlignment(.center)
                        .lineLimit(2)
                        .minimumScaleFactor(0.6)
                }
                .foregroundStyle(Talky.coal)
                .frame(width: 116)
            }
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .keyboardShortcut(.defaultAction)
    }

    private func receiver(_ station: RadioStation) -> some View {
        VStack(spacing: 14) {
            VStack(spacing: 10) {
                HStack(spacing: 12) {
                    Text(station.flagEmoji)
                        .font(.system(size: 28))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(station.name)
                            .font(.system(size: 15, weight: .bold, design: .rounded))
                            .foregroundStyle(Talky.text)
                        Text("\(station.countryName) · \(station.genre)")
                            .font(.system(size: 11, design: .rounded))
                            .foregroundStyle(Talky.dim)
                    }
                    .lineLimit(1)
                    Spacer(minLength: 0)
                    if radio.isBuffering { ProgressView().controlSize(.small) }
                }
                TuningScale(position: TuningScale.position(frequency: station.frequency, id: station.id), settled: isOnAir)
                    .frame(height: 30)
                StationScope(radio: radio)
                    .frame(height: 110)
            }
            .padding(14)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.black))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Talky.stroke, lineWidth: 1))

            Button { radio.playAnotherFreeStation() } label: {
                Label(Tour.text("onboarding_listen_another"), systemImage: "forward.fill")
            }
            .buttonStyle(ChipButtonStyle())
        }
    }
}
