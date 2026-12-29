-- BMT311: pgAdmin Query Tool'da bölümleri tek tek seçip çalıştırın.
-- Parola sütununu göstermeyin; demo verisini değiştirmeyen sorgular.
SELECT musteri_id, ad, soyad, rol, aktif_mi FROM public.musteriler ORDER BY musteri_id;
SELECT * FROM public.subeler ORDER BY sube_id;
SELECT * FROM public.hesaplar ORDER BY hesap_id;
SELECT * FROM public.islem_hareketleri ORDER BY islem_id DESC;
SELECT * FROM public.risk_masasi ORDER BY risk_id DESC;

-- 3 rapor görünümü
SELECT * FROM public.vw_sube_ozeti;
SELECT * FROM public.vw_hesap_ozeti;
SELECT * FROM public.vw_risk_uyarilari;

-- Stored function ve procedure/trigger tanımları
SELECT * FROM public.sp_genelistatistik();
SELECT pg_get_functiondef('public.sp_paratransferi(integer,integer,numeric,text)'::regprocedure);
SELECT tgname, pg_get_triggerdef(oid) FROM pg_trigger
WHERE tgrelid='public.islem_hareketleri'::regclass AND NOT tgisinternal;
SELECT pg_get_functiondef('public.fn_supheliislemkontrol()'::regprocedure);

-- GRANT/REVOKE sonucunun güvenli testi: herhangi bir yetkiyi değiştirmez.
SELECT
  has_table_privilege('bankbackend_demo_rapor','public.vw_hesap_ozeti','SELECT') AS rapor_view_okur,
  has_table_privilege('bankbackend_demo_rapor','public.musteriler','SELECT') AS rapor_tablo_okur,
  has_table_privilege('bankbackend_demo_sube','public.subeler','UPDATE') AS sube_gunceller,
  has_table_privilege('bankbackend_demo_sube','public.subeler','DELETE') AS sube_siler;
SET ROLE bankbackend_demo_rapor;
SELECT * FROM public.vw_sube_ozeti;
RESET ROLE;

-- Veri bütünlüğü: primary key, foreign key ve check kısıtları.
SELECT conrelid::regclass AS tablo, conname, pg_get_constraintdef(oid) AS kisit
FROM pg_constraint WHERE connamespace='public'::regnamespace ORDER BY conrelid::regclass::text,conname;
SELECT tablename,indexname,indexdef FROM pg_indexes WHERE schemaname='public' ORDER BY tablename,indexname;

-- CRUD SQL örneği. Gerçek kayda dokunmaz, rollback ile geri alınır.
BEGIN;
INSERT INTO public.subeler(sube_kodu,sube_adi,adres)
VALUES ('SUNUM_TEST','Sunum Deneme','Demo adres');
SELECT * FROM public.subeler WHERE sube_kodu='SUNUM_TEST';
UPDATE public.subeler SET sube_adi='Sunum Guncel' WHERE sube_kodu='SUNUM_TEST';
SELECT * FROM public.subeler WHERE sube_kodu='SUNUM_TEST';
DELETE FROM public.subeler WHERE sube_kodu='SUNUM_TEST';
ROLLBACK;
