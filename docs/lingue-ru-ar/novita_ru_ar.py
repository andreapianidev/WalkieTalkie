# Novita' della 4.3.2 (russo e arabo), da scrivere in tutte le lingue della scheda.
N = {
"en": "• Talky now speaks Russian and Arabic, on iPhone, iPad, Apple Watch, widgets and Mac.\n• In Arabic the interface reads right to left, while the frequency display and playback controls keep their usual layout.",
"it": "• Talky ora parla russo e arabo, su iPhone, iPad, Apple Watch, widget e Mac.\n• In arabo l'interfaccia si legge da destra a sinistra, mentre il display delle frequenze e i tasti di riproduzione restano nella disposizione di sempre.",
"de-DE": "• Talky spricht jetzt Russisch und Arabisch, auf iPhone, iPad, Apple Watch, in den Widgets und auf dem Mac.\n• Auf Arabisch läuft die Oberfläche von rechts nach links, Frequenzanzeige und Wiedergabetasten bleiben wie gewohnt.",
"fr": "• Talky parle désormais russe et arabe, sur iPhone, iPad, Apple Watch, dans les widgets et sur Mac.\n• En arabe, l'interface se lit de droite à gauche, tandis que l'affichage des fréquences et les commandes de lecture gardent leur disposition habituelle.",
"es": "• Talky ahora habla ruso y árabe, en iPhone, iPad, Apple Watch, widgets y Mac.\n• En árabe la interfaz se lee de derecha a izquierda, mientras que la pantalla de frecuencias y los controles de reproducción mantienen su disposición de siempre.",
"pt-BR": "• O Talky agora fala russo e árabe, no iPhone, iPad, Apple Watch, widgets e Mac.\n• Em árabe a interface é lida da direita para a esquerda, enquanto o mostrador de frequências e os controles de reprodução mantêm a disposição de sempre.",
"ja": "• Talkyがロシア語とアラビア語に対応しました。iPhone、iPad、Apple Watch、ウィジェット、Macで使えます。\n• アラビア語では画面が右から左に表示されます。周波数表示と再生ボタンはこれまでどおりの配置です。",
"ko": "• Talky가 이제 러시아어와 아랍어를 지원합니다. iPhone, iPad, Apple Watch, 위젯, Mac 모두에서 사용할 수 있습니다.\n• 아랍어에서는 화면이 오른쪽에서 왼쪽으로 표시되며, 주파수 표시와 재생 버튼은 기존 배치를 유지합니다.",
"zh-Hans": "• Talky 现已支持俄语和阿拉伯语，适用于 iPhone、iPad、Apple Watch、小组件和 Mac。\n• 阿拉伯语界面从右向左排列，频率显示和播放控制保持原有布局。",
"zh-Hant": "• Talky 現已支援俄文和阿拉伯文，適用於 iPhone、iPad、Apple Watch、小工具和 Mac。\n• 阿拉伯文介面由右至左排列，頻率顯示和播放控制維持原有配置。",
"th": "• Talky รองรับภาษารัสเซียและภาษาอาหรับแล้ว บน iPhone, iPad, Apple Watch, วิดเจ็ต และ Mac\n• ในภาษาอาหรับ หน้าจอจะเรียงจากขวาไปซ้าย ส่วนหน้าจอความถี่และปุ่มเล่นยังคงอยู่ในตำแหน่งเดิม",
"tr": "• Talky artık Rusça ve Arapça konuşuyor: iPhone, iPad, Apple Watch, widget'lar ve Mac'te.\n• Arapçada arayüz sağdan sola okunur, frekans ekranı ve oynatma düğmeleri ise alışılmış düzenini korur.",
"vi": "• Talky giờ đã có tiếng Nga và tiếng Ả Rập, trên iPhone, iPad, Apple Watch, tiện ích và Mac.\n• Với tiếng Ả Rập, giao diện hiển thị từ phải sang trái, còn màn hình tần số và nút phát vẫn giữ bố cục quen thuộc.",
"id": "• Talky kini berbahasa Rusia dan Arab, di iPhone, iPad, Apple Watch, widget, dan Mac.\n• Dalam bahasa Arab antarmuka dibaca dari kanan ke kiri, sementara layar frekuensi dan tombol pemutaran tetap pada tata letak biasanya.",
"ms": "• Talky kini berbahasa Rusia dan Arab, di iPhone, iPad, Apple Watch, widget dan Mac.\n• Dalam bahasa Arab antara muka dibaca dari kanan ke kiri, manakala paparan frekuensi dan butang main balik kekal pada susunan biasa.",
"pl": "• Talky mówi teraz po rosyjsku i arabsku, na iPhonie, iPadzie, Apple Watch, w widżetach i na Macu.\n• Po arabsku interfejs czyta się od prawej do lewej, a wyświetlacz częstotliwości i przyciski odtwarzania zachowują dotychczasowy układ.",
"ru": "• Talky теперь говорит по-русски и по-арабски: на iPhone, iPad, Apple Watch, в виджетах и на Mac.\n• На арабском интерфейс читается справа налево, а дисплей частот и кнопки воспроизведения остаются на привычных местах.",
"ar-SA": "• يتحدث Talky الآن الروسية والعربية، على iPhone وiPad وApple Watch والأدوات وMac.\n• بالعربية تُقرأ الواجهة من اليمين إلى اليسار، بينما يبقى عرض الترددات وأزرار التشغيل في ترتيبها المعتاد.",
}
def per(loc):
    for p in ("en","fr","es"):
        if loc.startswith(p+"-"): return N[p]
    return N[loc]
