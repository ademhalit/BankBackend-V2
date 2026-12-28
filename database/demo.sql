-- Local demo only. Run once in a freshly initialized database.
BEGIN;
INSERT INTO public.musteriler(ad,soyad,tc_kimlik_no,sifre,rol)
SELECT ad, 'Demo', tc, encode(sha256(convert_to('Demo2026','UTF8')),'hex'), rol
FROM (VALUES ('Deniz','00000000001','MUSTERI'),('Ece','00000000002','ADMIN'),('Mert','00000000003','MUSTERI')) AS demo(ad,tc,rol);
INSERT INTO public.hesaplar(musteri_id,hesap_no,bakiye,sube_id)
SELECT musteri_id, 'TR1001', 100000, (SELECT sube_id FROM public.subeler WHERE sube_kodu='MERKEZ') FROM public.musteriler WHERE tc_kimlik_no='00000000001'
UNION ALL
SELECT musteri_id, 'TR1002', 2000, (SELECT sube_id FROM public.subeler WHERE sube_kodu='MERKEZ') FROM public.musteriler WHERE tc_kimlik_no='00000000003';
COMMIT;
