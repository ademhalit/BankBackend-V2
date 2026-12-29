-- BankBackend | pgAdmin Query Tool | Yalnızca SELECT
-- Bir sorguyu SELECT'ten noktalı virgüle kadar seçip çalıştırın.
-- Değişiklikleri web arayüzünden yapın. Sonra aynı SELECT'i yeniden çalıştırın.

-- 0 | Doğru bağlantı mı? Demo için postgres, 55482 ve musteriler beklenir.
SELECT current_database() AS veritabani, inet_server_port() AS port,
       current_user AS kullanici, to_regclass('public.musteriler') AS tablo;

-- 1 | Müşteri. Sunum için ayrılan yapay kimlik. Önce 0 satır olmalı.
-- Ekleme, soyadı güncelleme ve silme sonrasında aynı sorguyu tekrarlayın.
SELECT musteri_id, ad, soyad, rol, aktif_mi, kayit_tarihi
FROM public.musteriler
WHERE tc_kimlik_no = '00000000091';

-- 2 | Tüm müşteriler. Parola ve kimlik numarası gösterilmez.
SELECT musteri_id, ad, soyad, rol, aktif_mi
FROM public.musteriler ORDER BY musteri_id DESC;

-- 3 | Şubeler. Sunumda SUNUM91 kodlu yeni bir şube kullanılabilir.
SELECT sube_id, sube_kodu, sube_adi, adres
FROM public.subeler ORDER BY sube_id DESC;

-- 4 | Sunum müşterisinin hesapları. Ad, şube ve aktiflik değişimini gösterir.
SELECT h.hesap_id, h.hesap_adi, h.bakiye, h.aktif_mi,
       m.musteri_id, m.ad, m.soyad, s.sube_kodu, s.sube_adi
FROM public.hesaplar h
JOIN public.musteriler m ON m.musteri_id = h.musteri_id
JOIN public.subeler s ON s.sube_id = h.sube_id
WHERE m.tc_kimlik_no = '00000000091' ORDER BY h.hesap_id DESC;

-- 5 | Gerçek trigger tanımları. Etkinlik O ise normal oturumda çalışır.
SELECT tgname AS tetikleyici, tgenabled AS durum,
       pg_get_triggerdef(oid, true) AS tanim
FROM pg_trigger
WHERE tgrelid = 'public.islem_hareketleri'::regclass AND NOT tgisinternal
ORDER BY tgname;

-- 6 | İki trigger fonksiyonunun güncel kaynak kodu, satır satır.
SELECT t.tgname, k.satir, k.kod
FROM pg_trigger t
CROSS JOIN LATERAL regexp_split_to_table(pg_get_functiondef(t.tgfoid), E'\n')
    WITH ORDINALITY AS k(kod, satir)
WHERE t.tgrelid = 'public.islem_hareketleri'::regclass AND NOT t.tgisinternal
ORDER BY t.tgname, k.satir;

-- 7 | Transfer öncesi ve sonrası bakiyeler. Alıcı alanına hesap_id girilir.
SELECT hesap_id, hesap_adi, bakiye
FROM public.hesaplar WHERE aktif_mi IS TRUE ORDER BY hesap_id;

-- 8 | Son on hareket ile otomatik risk kayıtları. Aynı islem_id'yi izleyin.
-- 50.000 dahil altı: bilgi. 50.000 üstü: bilgi ve uyarı.
SELECT i.islem_id, i.gonderen_hesap_id, i.alici_hesap_id, i.miktar,
       r.risk_id, r.uyari_mi, r.supheli_olay
FROM (SELECT * FROM public.islem_hareketleri ORDER BY islem_id DESC LIMIT 10) i
LEFT JOIN public.risk_masasi r ON r.islem_id = i.islem_id
ORDER BY i.islem_id DESC, r.uyari_mi, r.risk_id;

-- 9 | Transfer prosedürünün güncel kaynak kodu. Transfer yapmaz.
SELECT k.satir, k.kod
FROM regexp_split_to_table(pg_get_functiondef(
    'public.sp_paratransferi(integer,integer,numeric,text)'::regprocedure
), E'\n') WITH ORDINALITY AS k(kod, satir)
ORDER BY k.satir;

-- 10 | Yönetici ekranındaki istatistiklerin kaynağı.
SELECT * FROM public.sp_genelistatistik();

-- 11 | Şube özeti. LEFT JOIN ve GROUP BY içeren görünüm.
SELECT * FROM public.vw_sube_ozeti ORDER BY sube_id;

-- 12 | Yetki örneği. Beklenen sonuç true, false, true, false.
SELECT has_table_privilege('bankbackend_demo_rapor','public.vw_hesap_ozeti','SELECT') AS rapor_view_okur,
       has_table_privilege('bankbackend_demo_rapor','public.musteriler','SELECT') AS rapor_tablo_okur,
       has_table_privilege('bankbackend_demo_sube','public.subeler','UPDATE') AS sube_gunceller,
       has_table_privilege('bankbackend_demo_sube','public.subeler','DELETE') AS sube_siler;

-- 13 | Tabloların anahtarları, benzersizlik ve kontrol kuralları.
SELECT conrelid::regclass AS tablo, conname AS ad, pg_get_constraintdef(oid) AS kural
FROM pg_constraint WHERE connamespace = 'public'::regnamespace
AND contype IN ('p','f','u','c') ORDER BY 1, 2;
