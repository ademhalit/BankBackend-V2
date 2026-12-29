-- Optional BMT311 presentation extension. Isolated local demo only.
BEGIN;
CREATE OR REPLACE VIEW public.vw_sube_ozeti AS
SELECT s.sube_id,s.sube_kodu,s.sube_adi,
count(h.hesap_id) FILTER (WHERE h.aktif_mi IS TRUE) AS aktif_hesap_sayisi,
coalesce(sum(h.bakiye) FILTER (WHERE h.aktif_mi IS TRUE),0) AS toplam_bakiye
FROM public.subeler s LEFT JOIN public.hesaplar h ON h.sube_id=s.sube_id
GROUP BY s.sube_id,s.sube_kodu,s.sube_adi;
CREATE OR REPLACE VIEW public.vw_hesap_ozeti AS
SELECT h.hesap_id,h.hesap_no,h.hesap_adi,m.ad || ' ' || m.soyad AS musteri_adi,s.sube_adi,h.bakiye,h.aktif_mi
FROM public.hesaplar h JOIN public.musteriler m ON m.musteri_id=h.musteri_id
JOIN public.subeler s ON s.sube_id=h.sube_id;
CREATE OR REPLACE VIEW public.vw_risk_uyarilari AS
SELECT risk_id,hesap_id,islem_id,supheli_olay,olay_tarihi FROM public.risk_masasi WHERE uyari_mi IS TRUE;
DO $$
BEGIN
IF NOT EXISTS (SELECT FROM pg_roles WHERE rolname='bankbackend_demo_rapor') THEN
CREATE ROLE bankbackend_demo_rapor NOLOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE;
ELSIF EXISTS (SELECT FROM pg_roles WHERE rolname='bankbackend_demo_rapor' AND (rolcanlogin OR rolsuper OR rolcreaterole OR rolcreatedb)) THEN
RAISE EXCEPTION 'Unexpected existing role'; END IF;
IF NOT EXISTS (SELECT FROM pg_roles WHERE rolname='bankbackend_demo_sube') THEN
CREATE ROLE bankbackend_demo_sube NOLOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE;
ELSIF EXISTS (SELECT FROM pg_roles WHERE rolname='bankbackend_demo_sube' AND (rolcanlogin OR rolsuper OR rolcreaterole OR rolcreatedb)) THEN
RAISE EXCEPTION 'Unexpected existing role'; END IF;
END $$;
GRANT USAGE ON SCHEMA public TO bankbackend_demo_rapor,bankbackend_demo_sube;
REVOKE ALL ON public.vw_sube_ozeti,public.vw_hesap_ozeti,public.vw_risk_uyarilari FROM PUBLIC;
GRANT SELECT ON public.vw_sube_ozeti,public.vw_hesap_ozeti,public.vw_risk_uyarilari TO bankbackend_demo_rapor;
GRANT SELECT,INSERT,UPDATE ON public.subeler TO bankbackend_demo_sube;
GRANT DELETE ON public.subeler TO bankbackend_demo_sube;
REVOKE DELETE ON public.subeler FROM bankbackend_demo_sube;
COMMIT;
