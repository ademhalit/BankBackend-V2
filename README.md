# BankBackend | BMT-311

ASP.NET Core 8, EF Core ve PostgreSQL ile çalışan banka otomasyonu. Müşteri ekranında hesaplar ve transferler, yönetici ekranında genel istatistikler ve Risk Masası bulunur. Eğitim amaçlıdır. Yalnızca yerelde, yapay verilerle kullanın.

## Windows üzerinde hızlı başlangıç

.NET 8 SDK ve PostgreSQL 18 sunucu araçları gerekir. İlk derleme NuGet paketlerini indirir. Arayüz, yerel CSS ve JavaScript dosyalarını kullanır; ilk NuGet kurulumu haricinde internet gerekmez. Depoyu klonlayın veya ZIP olarak indirin ve BankBackend.sln bulunan klasörde PowerShell açın.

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

Betik yalnızca 127.0.0.1 üzerinde ayrı bir PostgreSQL örneği başlatır. Varsayılan veritabanı portu 55482. Mevcut BankDb'ye bağlanmaz. Veriler .local altında korunur. PostgreSQL parolası rastgele üretilir ve Windows kullanıcı hesabına bağlı şifreli biçimde saklanır. .local klasörünü paylaşmayın. -Check ayrı bir test ortamında iki rolü, yetkilendirmeyi, transfer bütünlüğünü ve üç CRUD nesnesini sınayıp açtığı süreçleri kapatır. Aynı klasörde eşzamanlı iki demo çalıştırmayın.

## Elle kurulum

PostgreSQL 18 üzerinde yalnızca bu demo için yeni, boş bir veritabanı ve sahibi olan ayrı bir kullanıcı kullanın. psql ile aşağıdaki iki betiği sırayla bir kez çalıştırın. Var olan veritabanınıza uygulamayın. İkinci betik yalnızca örnek veri içindir.

~~~sh
psql -h localhost -U bankdemo -d bankdemo -v ON_ERROR_STOP=1 -f db_setup.sql
psql -h localhost -U bankdemo -d bankdemo -v ON_ERROR_STOP=1 -f database/demo.sql
~~~

Yerel ortamda ConnectionStrings__BankConnection değişkenini Npgsql bağlantı dizesiyle tanımlayın. Örnek biçim `Host=localhost;Port=5432;Database=bankdemo;Username=bankdemo;Password=<yerel-parola>`. Gerçek parolayı dosyalara veya sohbetlere yazmayın. Ardından `dotnet run --no-launch-profile --urls http://127.0.0.1:5187` çalıştırın.

## Geliştirme

Her özellik için ayrı dal açın. Örnek komut `git switch -c feature/risk-inceleme`. Değişiklikleri pull request ile inceleyin. Yeni bir makineye taşırken sadece Git'in takip ettiği kaynakları paylaşın.


## Güvenlik ve veri bütünlüğü güncellemesi

- Sunucu oturumu HttpOnly cookie ile yönetilir; yönetici API'leri rol kontrolü, müşteri API'leri hesap sahipliği kontrolü kullanır. API yazma isteklerinde X-Bank-Request: 1 başlığı gerekir.
- Parolalar ASP.NET Core Identity PBKDF2 ile saklanır. Eski SHA256 demo parolaları ilk başarılı girişte dönüştürülür. Düz metin parolalar artık kabul edilmez.
- Transfer ve ATM hareketleri serializable transaction içinde kaydedilir; eşzamanlı çakışmalarda 409 döndürülür. Para yatırma sadece simülasyondur.
- Hesap ve müşteri kapatma geçmişi korur; hesap bakiyesi sıfır olmalı.
- Risk kaydı kaynak işlem numarasına bağlanır; sayaç yalnızca yüksek tutarlı uyarıları sayar. Eski risk kayıtlarında işlem bağlantısı geriye dönük tahmin edilmez.
- Var olan izole demo için database/migrations/001_security.sql geçişi otomatik uygulanır. Yeni kurulum şemayı doğrudan içerir.
- Demo.ps1 -Check ayrı bir test veritabanı kurar; rol, oturum, CSRF başlığı, parola gizliliği ve transfer bütünlüğünü sınar.

Bu proje gerçek bankacılık için değildir. Sadece localhost ve yapay verilerle kullanın. Gerçek ödeme entegrasyonu, çok faktörlü doğrulama, üretim düzeyinde anahtar yönetimi, bağımsız güvenlik denetimi ve kapsamlı testler bulunmaz.

## BMT-311 CRUD ve sube guncellemesi

- Yonetici panelinde Musteriler, Hesaplar ve Subeler icin ekleme, listeleme, guncelleme ve silme islemleri bulunur. Yalnizca baglantisiz kayitlar fiziksel olarak silinir; islem gecmisi olan sifir bakiyeli hesaplar kapatilir. Sube baglantisi olan kayit silinemez.
- Her hesap bir musteriye ve bir subeye baglidir; gecerli sube secimi zorunludur. Onceki demo hesaplari Merkez Demo Subesi ile eslestirilir.
- Transfer API'si `CALL public.sp_paratransferi(...)` cagirir; iki hesap bakiyesi ve islem kaydi tek transaction icinde guncellenir. Risk trigger'lari ayni transaction icinde calisir.
- Mevcut demo icin `database/migrations/002_branches_crud.sql` otomatik uygulanir; onceki veriler korunur.
- `Demo.ps1 -Check -DbPort 55483 -WebPort 5188` ayri bir demo kumesinde uc CRUD nesnesini, yetkilendirmeyi ve transfer butunlugunu sinar.

## Sunum için isteğe bağlı PostgreSQL VIEW ve yetki örnekleri
Yalnızca izole demo veritabanında, veritabanı sahibi ile database/sunum_view_yetki.sql dosyasını bir kez çalıştırın. Üç rapor görünümü ve iki NOLOGIN yetki rolü oluşturur. Uygulamanın C# oturum/rol yetkileri değişmez. pgAdmin Query Tool'da database/sunum_sorgulari.sql bölümlerini tek tek çalıştırarak tablo, görünüm, procedure, trigger ve GRANT/REVOKE sonuçlarını gösterin. CRUD örneği ROLLBACK kullanır.
