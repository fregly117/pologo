# PoloGo · YouTube Music kitaplığı ve mesajlaşma

12 Aralık 2026

## Bu sürüm

- Views/Panels/PoloYTLibrary.swift eklendi. Tam ekran arama, son altı arama, kapaklı sonuçlar, seçim ve oynatma kontrolü burada. Aramalar müzik paneli açıkken bellekte tutulur. Web düğmesi giriş ve listelere erişim sağlar.
- Views/Panels/MusicPanel.swift artık YouTube Music kitaplığını ayrı açar. Diğer müzik kaynakları kendi kitaplıklarını kullanır. Şimdi Çalıyor tasarımı korunmuştur.
- Views/Panels/WhatsAppPanel.swift kaldırıldı. Views/CarPlayViews.swift ızgarasında yerine Sesli Komut eklendi. Views/DriveWidgets.swift içindeki eski simge kaldırıldı.
- Core/AppModel.swift ve Core/VoiceCommand.swift içinden kaldırılan uygulamaya ait komutlar, yönlendirmeler ve bağlantılar çıkarıldı. Mesajlar ve sesli SMS komutu korunmuştur.
- project.yml içinden yalnızca artık kullanılmayan whatsapp sorgu şeması silindi. OKUBENI.md kullanım bilgileri ve DEGISIKLIKLER.md güncellendi.

Önceki sürüm aynı üst dizindeki PoloGo_yedek_Muzik_20261212 klasöründedir. GitHub aktarımında silinen paneli de depodan kaldır ve yeni Swift dosyasını ekle.

## Doğrulama

Örnek sayfa verileriyle sonuç eşleme, Türkçe metin, tekrarlar, boş sayfa ve bağlantı kontrolleri denendi. Canlı siteye, oturuma ve bölgeye göre sonuçlar değişebilir. iOS derlemesi ve cihaz testi yapılmadı. Park hâlinde giriş, arama sırasında mevcut parçanın devam etmesi, sonuç seçimi, sıradaki şarkı, Web görünümü ve Mesajlar kontrol edilmeli.
