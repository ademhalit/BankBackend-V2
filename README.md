# BankBackend | BMT-311

ASP.NET Core 8, EF Core ve PostgreSQL ile çalışan banka otomasyonu. Müşteri ekranında hesaplar ve transferler, yönetici ekranında genel istatistikler ve Risk Masası bulunur. Eğitim amaçlıdır. Yalnızca yerelde, yapay verilerle kullanın.

## Windows üzerinde hızlı başlangıç

.NET 8 SDK ve PostgreSQL 18 sunucu araçları gerekir. İlk derleme NuGet paketlerini indirir. Arayüzdeki harici stil ve grafik kütüphaneleri için internet gerekebilir. ZIP'i çıkartıp BankBackend.sln bulunan klasörde PowerShell açın.

~~~powershell
dotnet --list-sdks
.\Demo.ps1 -Check
.\Demo.ps1
~~~

[Uygulamayı aç](http://127.0.0.1:5187/). Terminal açık kalmalı. Ctrl+C ile durdurun. Betik çalıştırma kısıtlıysa aşağıdaki elle kurulum yolunu kullanın. PostgreSQL farklı bir konumdaysa veya port doluysa örneğin aşağıdaki komutu kullanın.

~~~powershell
.\Demo.ps1 -PgBin "D:\PostgreSQL\18\bin" -DbPort 55483 -WebPort 5188
~~~

| Rol | Örnek kimlik | Demo şifresi |
|---|---|---|
| Deniz / müşteri | 00000000001 | Demo2026 |
| Ece / yönetici | 00000000002 | Demo2026 |
| Mert / müşteri | 00000000003 | Demo2026 |

İlk kurulumda Deniz'in hesabı 100.000 TL, Mert'in hesabı 2.000 TL. Transfer formunda alıcının sayısal hesap ID'sini kullanın. İlk örnekte Mert'in hesap ID'si 2.

Betik yalnızca 127.0.0.1 üzerinde ayrı bir PostgreSQL örneği başlatır. Varsayılan veritabanı portu 55482. Mevcut BankDb'ye bağlanmaz. Veriler .local altında korunur. PostgreSQL parolası rastgele üretilir ve Windows kullanıcı hesabına bağlı şifreli biçimde saklanır. .local klasörünü paylaşmayın. -Check üç sayfayı, iki rolün girişini ve istatistikleri sınayıp açtığı süreçleri kapatır. Aynı klasörde eşzamanlı iki demo çalıştırmayın.

## Elle kurulum

PostgreSQL 18 üzerinde yalnızca bu demo için yeni, boş bir veritabanı ve sahibi olan ayrı bir kullanıcı kullanın. psql ile aşağıdaki iki betiği sırayla bir kez çalıştırın. Var olan veritabanınıza uygulamayın. İkinci betik yalnızca örnek veri içindir.

~~~sh
psql -h localhost -U bankdemo -d bankdemo -v ON_ERROR_STOP=1 -f db_setup.sql
psql -h localhost -U bankdemo -d bankdemo -v ON_ERROR_STOP=1 -f database/demo.sql
~~~

Yerel ortamda ConnectionStrings__BankConnection değişkenini Npgsql bağlantı dizesiyle tanımlayın. Örnek biçim `Host=localhost;Port=5432;Database=bankdemo;Username=bankdemo;Password=<yerel-parola>`. Gerçek parolayı dosyalara veya sohbetlere yazmayın. Ardından `dotnet run --no-launch-profile --urls http://127.0.0.1:5187` çalıştırın.

## Geliştirme

Her özellik için ayrı dal açın. Örnek komut `git switch -c feature/risk-inceleme`. Değişiklikleri pull request ile inceleyin. Yeni bir makineye taşırken sadece Git'in takip ettiği kaynakları paylaşın.

API tarafında rol ve hesap sahipliği denetimleri eksik. Tarayıcıdaki rol bilgisine güvenmeyin. Parola saklama yöntemi üretime uygun değil. Her transfer bir bilgi kaydı, 50.000 TL üzeri bir transfer ayrıca uyarı oluşturur. Yönetici sayacı bunları birlikte sayıyor. Önerilen ilk işler sunucu tarafında yetki kontrolü, geçmişi koruyan hesap kapatma ve risk kayıtlarını kaynak işleme bağlama.
