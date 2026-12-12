# PoloGo 1.1 · Yatay iPhone arayüzü

12 Aralık 2026 • build-11 kaynak kopyası

## Derleme için

Güncelleme doğrudan Masaüstü → Claude Work → PoloGo klasörüne uygulandı. Derleme için bu klasördeki project.yml ve PoloGo alt klasörünü birlikte kullan. Güncelleme öncesi doğrulanmış yedek aynı dizindeki PoloGo_yedek_2026-12-12 klasöründe.

## Değiştirilen dosyalar

Tüm yollar PoloGo/ kaynak klasörüne göredir.

- **Core/Theme.swift** — Petrol yeşili ve gece mavisi kıvrımlı duvar kâğıdı, okunaklı ikincil metinler, ortak sekme ve arama bileşenleri. Mevcut iOS 26 cam katmanı ve eski sürüm alternatifi korundu. Saydamlığı azaltma seçeneği için opak zemin eklendi.
- **Views/RootView.swift** — Yatay genişliğe göre sol çubuk ve kenar boşlukları ayarlandı. Bildirimler görüşme kartının altına taşındı. Hareketi azaltma seçeneği gözetildi.
- **Views/CarPlayViews.swift** — Gösterge kartları kullanılabilir yüksekliği eşit paylaşıyor. Albüm kapağı, medya düğmeleri, araç ve hız göstergesi kısa ekranlara uyarlanıyor. Uygulama ızgarasının son satırı ortalandı.
- **Views/DriveWidgets.swift** — Simge parlaması azaltıldı. Açık ve tek yönlü Türkçe dönüş ifadeleri için gösterilen ok eşleştirildi. Hız uyarısının hareketi erişilebilirlik ayarına bağlandı.
- **Views/MapPanel.swift** — İki katmanlı rota çizgisi, daha geniş manevra kartı, ses menüsü ve yolculuk çubuğu düzenlendi. Harita alt bilgisine alan bırakıldı.
- **Views/SearchOverlay.swift** — Hedefler kaydırılabilir alana taşındı. Arama, temizleme ve vazgeçme denetimleri büyütüldü.
- **Views/VoiceOverlay.swift** — Çok renkli ses dalgası, hareketi azaltma desteği ve tam yüzeyden basılabilen onay ve iptal düğmeleri eklendi.
- **Views/Panels/MusicPanel.swift** — Oynatıcı genişliği ve albüm yerleşimi ekrana uyarlandı. Kaynak seçimi, kitaplık sekmeleri, YouTube Music ve taşıma kontrolleri düzenlendi.
- **Views/Panels/PhonePanel.swift** — Büyük sekmeler, kişi eylemleri ve kısa ekranda kaydırılabilen tuş takımı eklendi.
- **Views/Panels/MessagesPanel.swift** — Kişi sütunu genişliğe uyarlanıyor. Seçili alıcı ve hazır yanıt satırları belirginleştirildi.
- **Views/Panels/WhatsAppPanel.swift** — Dar alanda sesle yazma ve uygulamayı açma düğmeleri simgeye dönüşüyor. Kişi ve mesaj alanları yeniden boyutlandırıldı.
- **Views/Panels/CarInfoPanel.swift** — Dört araç görünümü, motor menüsü ve yolculuk kartı düzenlendi. Dururken saatlik tüketimle çelişen birim etiketi düzeltildi.
- **Views/Panels/SettingsPanel.swift** — İşleve göre renkli simgeler, daha geniş ayar satırları ve ortak tema seçici eklendi.

## Kapsam ve kontrol

Eklenen tek dosya DEGISIKLIKLER.md. Silinen dosya yok. Servisler, AppModel, TR, sesli komut yorumlayıcısı, kayıt anahtarları, varlıklar, 3B model, proje tanımı ve iş akışı korunmuştur. Rota hesabı ve sesli talimatlar aynı kaldı. Gösterimde yalnızca tek bir açık “sağa dönün” ya da “sola dönün” benzeri komut kullanılır. Dönel kavşak, U dönüşü ve varış simgeleri olduğu gibi kalır.

Derleme, GitHub gönderimi ve cihaz testi yapılmadı. İlk cihaz kontrolünde park hâlinde kısa ve geniş ekranları, otomatik/açık/koyu temaları, uzun adres ve parça adlarını, klavye açıkken aramayı, sesli komutları ve dört araç açısını dene. Simüle rotada gösterge ve tam harita dönüş yönlerini, sesli yönergeyi ve haritanın alt kenarını birlikte doğrula.
