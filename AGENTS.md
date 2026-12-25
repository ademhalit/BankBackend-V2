# BankBackend üzerinde çalışma

- Kullanıcıyla Türkçe iletişim kur. Önce README.md ve ilgili controller, model, HTML ve SQL dosyalarını incele.
- Program.cs uygulamayı başlatır. Data/BankDbContext.cs EF eşlemesini içerir. Models/ veritabanı modelleridir. Controllers/TransferContoller.cs mevcut dosya adıdır. wwwroot altında index.html, dashboard.html ve admin_dashboard.html aynı kökenden API çağırır.
- Yalnızca izole demo üzerinde çalış. Gerçek BankDb bağlantısı, kişisel veri, .local, kullanıcı ayarları veya yedekler ekleme. Gizli değerleri çıktıya yazma.
- db_setup.sql boş veritabanı kurulumu, database/demo.sql örnek verilerdir. Şema değişince EF eşlemelerini ve ilk kurulumu birlikte güncelle. Mevcut örnekler için ayrıca sürümlü SQL geçişi hazırla. Veri silme veya kümeyi sıfırlama.
- Transferde iki bakiyeyi ve hareket kaydını tek transaction içinde tut. Hata halinde bakiyelerin ve işlem sayısının korunmasını test et. Tutarlar için decimal kullan. Sunucuda yetki kontrolü yap.
- Windows kontrolü için .\Demo.ps1 -Check çalıştır. Şema değiştiyse yeni bir çalışma kopyasında da dene. Arayüz değişikliklerinde iki rolü tarayıcıda sınayarak sonuçları bildir.
- Her değişiklikte kapsamı dar tut. Kullanıcı istemeden push, birleştirme veya yayın yapma.
