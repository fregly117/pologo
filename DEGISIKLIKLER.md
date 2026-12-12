# PoloGo · Arayüz 2

12 Aralık 2026

## Sürümü tanıma

İlk açılışta iki sırada sekiz uygulama bulunur. Sağ kaydırınca gösterge, sola kaydırınca uygulamalar açılır. Tam haritada kaydırma hareketi haritayı taşır. Sol menüdeki renkli küre sesli komutu açar. Ayarlar → Görünüm altında simge rengini ve açılış ekranını seçebilirsin. Aynı bölümün sonunda “Arayüz 2” yazar.

## Değişen dosyalar

Yollar PoloGo kaynak dizinine göredir.

- Core/Theme.swift — Ekran ölçülerine göre çizilen mavi ve turkuaz duvar kâğıdı, albüm arka planı, sekmeler ve bölüm başlıkları.
- Views/RootView.swift — Açılış tercihi, yatay geçişler ve açık panelin altında kalan kontrollerin devre dışı bırakılması.
- Views/CarPlayViews.swift — 4 × 2 uygulama ekranı, sol menü, gösterge kartları, hız halkası ve uygulama başlıkları.
- Views/DriveWidgets.swift — Renkli ve koyu uygulama simgeleri, müzik kaynakları ve ortak sesli komut küresi.
- Views/CarPanel.swift — Kapak bulunmadığında müzik kaynağının yeni simgesini gösterir.
- Views/MapPanel.swift — Dönüş kartı, hedef arama, gösterge haritasında varış özeti ve geniş haritada seyahat çubuğu.
- Views/SearchOverlay.swift — Ev, iş ve park konumları için geniş renkli kısayollar.
- Views/VoiceOverlay.swift — Kenar aydınlatması ve ses dalgasının yanında çok renkli küre.
- Views/Panels/MusicPanel.swift — Büyük kapaklı oynatıcı ve ayrı kitaplık. Kaynak değişince kitaplık açılır.
- Views/Panels/PhonePanel.swift — Favoriler için büyük kişi kartları ve arama rozeti.
- Views/Panels/MessagesPanel.swift — Alıcı paneli, mavi hazır yanıt balonları ve dar ekranlarda simgeli dikte.
- Views/Panels/WhatsAppPanel.swift — Yeşil yanıt balonları ve alıcı başlığı için dar ekran düzeni.
- Views/Panels/CarInfoPanel.swift — Daha büyük araç görünümleri, yolculuk, yakıt ve park bölümleri.
- Views/Panels/SettingsPanel.swift — Dört ayar sekmesi ve ui.launchGrid ile ui.darkIcons tercihleri.

Bu kayıt DEGISIKLIKLER.md dosyasını günceller. Dosya eklenmedi ve silinmedi. Önceki proje aynı üst klasörde PoloGo_yedek_UI2_20261212 adıyla yedeklendi. Derleme kaynağı Claude Work içindeki PoloGo klasörüdür.

## Cihaz kontrolü

Derleme ve GitHub gönderimi yapılmadı. Kurulum sonrası park hâlinde iki yatay yönde görünümü, simge tercihlerinin kalıcılığını, kişi seçimini, müzik kaynaklarını, kitaplıktan oynatıcıya geçişi ve sesli komutu kontrol et. Simüle rotada haritanın kaydırılmasını, dönüş ve varış kartlarını doğrula.
