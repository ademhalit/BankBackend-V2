BEGIN;
--
-- PostgreSQL database dump
--



-- Dumped from database version 18.0
-- Dumped by pg_dump version 18.0

SET statement_timeout = 0;
SET lock_timeout = 0;
SET idle_in_transaction_session_timeout = 0;

SET client_encoding = 'UTF8';
SET standard_conforming_strings = on;
SELECT pg_catalog.set_config('search_path', '', false);
SET check_function_bodies = false;
SET xmloption = content;
SET client_min_messages = warning;
SET row_security = off;

--
-- Name: public; Type: SCHEMA; Schema: -; Owner: -
--

CREATE SCHEMA IF NOT EXISTS public;


--
-- Name: SCHEMA public; Type: COMMENT; Schema: -; Owner: -
--




--
-- Name: fn_islemtakip(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.fn_islemtakip() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
BEGIN
    -- Her işlem hareketinde Risk Masasına bilgi amaçlı kayıt at
    INSERT INTO risk_masasi (hesap_id, supheli_olay)
    VALUES (NEW.gonderen_hesap_id, 'Hesaptan para çıkışı oldu. Kontrol edilebilir.');
    
    RETURN NEW;
END;
$$;


--
-- Name: fn_supheliislemkontrol(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.fn_supheliislemkontrol() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
BEGIN
    -- Eğer işlem miktarı 50.000 TL üzerindeyse Risk Masasına kaydet
    IF NEW.miktar > 50000 THEN
        INSERT INTO risk_masasi (hesap_id, supheli_olay, olay_tarihi)
        VALUES (NEW.gonderen_hesap_id, 'Yüksek Tutar Transferi: ' || NEW.miktar, NOW());
    END IF;
    RETURN NEW;
END;
$$;


--
-- Name: sp_genelistatistik(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.sp_genelistatistik() RETURNS TABLE(toplam_musteri integer, toplam_para numeric, toplam_islem integer, toplam_risk integer)
    LANGUAGE plpgsql
    AS $$
BEGIN
    RETURN QUERY SELECT
        (SELECT COUNT(*)::INTEGER FROM musteriler),
        (SELECT COALESCE(SUM(bakiye), 0) FROM hesaplar),
        (SELECT COUNT(*)::INTEGER FROM islem_hareketleri),
        (SELECT COUNT(*)::INTEGER FROM risk_masasi);
END;
$$;


--
-- Name: sp_paratransferi(integer, integer, numeric); Type: PROCEDURE; Schema: public; Owner: -
--

CREATE PROCEDURE public.sp_paratransferi(IN p_gonderen_id integer, IN p_alici_id integer, IN p_miktar numeric)
    LANGUAGE plpgsql
    AS $$
DECLARE
    v_bakiye DECIMAL;
BEGIN
    -- 1. ADIM: Gönderenin parası yetiyor mu bak?
    SELECT bakiye INTO v_bakiye FROM hesaplar WHERE hesap_id = p_gonderen_id;
    
    IF v_bakiye < p_miktar THEN
        RAISE EXCEPTION 'Yetersiz Bakiye! İşlem iptal edildi.';
    END IF;

    -- 2. ADIM: Parayı gönderenden düş
    UPDATE hesaplar SET bakiye = bakiye - p_miktar WHERE hesap_id = p_gonderen_id;

    -- 3. ADIM: Parayı alıcıya ekle
    UPDATE hesaplar SET bakiye = bakiye + p_miktar WHERE hesap_id = p_alici_id;

    -- 4. ADIM: Dekontu (Logu) yaz
    INSERT INTO islem_hareketleri (gonderen_hesap_id, alici_hesap_id, miktar, aciklama)
    VALUES (p_gonderen_id, p_alici_id, p_miktar, 'Para Transferi');
    
    -- Hata çıkmazsa veritabanı bunları otomatik onaylar (COMMIT).
END;
$$;


SET default_tablespace = '';

SET default_table_access_method = heap;

--
-- Name: hesaplar; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.hesaplar (
    hesap_id integer NOT NULL,
    musteri_id integer NOT NULL,
    hesap_no character varying(20) NOT NULL,
    bakiye numeric(15,2) DEFAULT 0.00,
    aktif_mi boolean DEFAULT true,
    olusturma_tarihi timestamp without time zone DEFAULT CURRENT_TIMESTAMP
);


--
-- Name: hesaplar_hesap_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.hesaplar_hesap_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: hesaplar_hesap_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.hesaplar_hesap_id_seq OWNED BY public.hesaplar.hesap_id;


--
-- Name: islem_hareketleri; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.islem_hareketleri (
    islem_id integer NOT NULL,
    gonderen_hesap_id integer,
    alici_hesap_id integer,
    miktar numeric(15,2) NOT NULL,
    aciklama character varying(100),
    islem_tarihi timestamp without time zone DEFAULT CURRENT_TIMESTAMP
);


--
-- Name: islem_hareketleri_islem_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.islem_hareketleri_islem_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: islem_hareketleri_islem_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.islem_hareketleri_islem_id_seq OWNED BY public.islem_hareketleri.islem_id;


--
-- Name: musteriler; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.musteriler (
    musteri_id integer NOT NULL,
    ad character varying(50) NOT NULL,
    soyad character varying(50) NOT NULL,
    tc_kimlik_no character(11) NOT NULL,
    sifre character varying(100) NOT NULL,
    rol character varying(20) DEFAULT 'MUSTERI'::character varying,
    kayit_tarihi timestamp without time zone DEFAULT CURRENT_TIMESTAMP
);


--
-- Name: musteriler_musteri_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.musteriler_musteri_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: musteriler_musteri_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.musteriler_musteri_id_seq OWNED BY public.musteriler.musteri_id;


--
-- Name: risk_masasi; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.risk_masasi (
    risk_id integer NOT NULL,
    hesap_id integer,
    supheli_olay character varying(200),
    olay_tarihi timestamp without time zone DEFAULT CURRENT_TIMESTAMP
);


--
-- Name: risk_masasi_risk_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.risk_masasi_risk_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: risk_masasi_risk_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.risk_masasi_risk_id_seq OWNED BY public.risk_masasi.risk_id;


--
-- Name: hesaplar hesap_id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.hesaplar ALTER COLUMN hesap_id SET DEFAULT nextval('public.hesaplar_hesap_id_seq'::regclass);


--
-- Name: islem_hareketleri islem_id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.islem_hareketleri ALTER COLUMN islem_id SET DEFAULT nextval('public.islem_hareketleri_islem_id_seq'::regclass);


--
-- Name: musteriler musteri_id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.musteriler ALTER COLUMN musteri_id SET DEFAULT nextval('public.musteriler_musteri_id_seq'::regclass);


--
-- Name: risk_masasi risk_id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.risk_masasi ALTER COLUMN risk_id SET DEFAULT nextval('public.risk_masasi_risk_id_seq'::regclass);


--
-- Name: hesaplar hesaplar_hesap_no_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.hesaplar
    ADD CONSTRAINT hesaplar_hesap_no_key UNIQUE (hesap_no);


--
-- Name: hesaplar hesaplar_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.hesaplar
    ADD CONSTRAINT hesaplar_pkey PRIMARY KEY (hesap_id);


--
-- Name: islem_hareketleri islem_hareketleri_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.islem_hareketleri
    ADD CONSTRAINT islem_hareketleri_pkey PRIMARY KEY (islem_id);


--
-- Name: musteriler musteriler_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.musteriler
    ADD CONSTRAINT musteriler_pkey PRIMARY KEY (musteri_id);


--
-- Name: musteriler musteriler_tc_kimlik_no_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.musteriler
    ADD CONSTRAINT musteriler_tc_kimlik_no_key UNIQUE (tc_kimlik_no);


--
-- Name: risk_masasi risk_masasi_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.risk_masasi
    ADD CONSTRAINT risk_masasi_pkey PRIMARY KEY (risk_id);


--
-- Name: islem_hareketleri trg_islemgozcusu; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER trg_islemgozcusu AFTER INSERT ON public.islem_hareketleri FOR EACH ROW EXECUTE FUNCTION public.fn_islemtakip();


--
-- Name: islem_hareketleri trg_supheliislem; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER trg_supheliislem AFTER INSERT ON public.islem_hareketleri FOR EACH ROW EXECUTE FUNCTION public.fn_supheliislemkontrol();


--
-- Name: islem_hareketleri fk_alici; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.islem_hareketleri
    ADD CONSTRAINT fk_alici FOREIGN KEY (alici_hesap_id) REFERENCES public.hesaplar(hesap_id);


--
-- Name: islem_hareketleri fk_gonderen; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.islem_hareketleri
    ADD CONSTRAINT fk_gonderen FOREIGN KEY (gonderen_hesap_id) REFERENCES public.hesaplar(hesap_id);


--
-- Name: hesaplar fk_musteri; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.hesaplar
    ADD CONSTRAINT fk_musteri FOREIGN KEY (musteri_id) REFERENCES public.musteriler(musteri_id) ON DELETE CASCADE;


--
-- PostgreSQL database dump complete
--




SET search_path TO public;
ALTER TABLE public.musteriler ADD COLUMN IF NOT EXISTS aktif_mi boolean NOT NULL DEFAULT true;
ALTER TABLE public.musteriler ALTER COLUMN sifre TYPE varchar(100);
ALTER TABLE public.hesaplar DROP CONSTRAINT IF EXISTS fk_musteri;
ALTER TABLE public.hesaplar ADD CONSTRAINT fk_musteri FOREIGN KEY(musteri_id) REFERENCES public.musteriler(musteri_id) ON DELETE RESTRICT;
ALTER TABLE public.risk_masasi ADD COLUMN IF NOT EXISTS islem_id integer REFERENCES public.islem_hareketleri(islem_id);
ALTER TABLE public.risk_masasi ADD COLUMN IF NOT EXISTS uyari_mi boolean NOT NULL DEFAULT false;
UPDATE public.risk_masasi SET uyari_mi = true WHERE supheli_olay LIKE '%Tutar Transferi:%';
CREATE OR REPLACE FUNCTION public.fn_islemtakip() RETURNS trigger LANGUAGE plpgsql SET search_path = public AS $$
BEGIN
    INSERT INTO public.risk_masasi (hesap_id, islem_id, supheli_olay, uyari_mi)
    VALUES (COALESCE(NEW.gonderen_hesap_id, NEW.alici_hesap_id), NEW.islem_id, 'Islem kaydi (bilgi).', false);
    RETURN NEW;
END;
$$;
CREATE OR REPLACE FUNCTION public.fn_supheliislemkontrol() RETURNS trigger LANGUAGE plpgsql SET search_path = public AS $$
BEGIN
    IF NEW.miktar > 50000 THEN
        INSERT INTO public.risk_masasi (hesap_id, islem_id, supheli_olay, uyari_mi)
        VALUES (COALESCE(NEW.gonderen_hesap_id, NEW.alici_hesap_id), NEW.islem_id, 'Yuksek Tutar Transferi: ' || NEW.miktar, true);
    END IF;
    RETURN NEW;
END;
$$;
CREATE OR REPLACE FUNCTION public.sp_genelistatistik() RETURNS TABLE(toplam_musteri integer, toplam_para numeric, toplam_islem integer, toplam_risk integer) LANGUAGE plpgsql SET search_path = public AS $$
BEGIN
    RETURN QUERY SELECT
        (SELECT COUNT(*)::integer FROM public.musteriler WHERE aktif_mi),
        (SELECT COALESCE(SUM(bakiye), 0) FROM public.hesaplar),
        (SELECT COUNT(*)::integer FROM public.islem_hareketleri),
        (SELECT COUNT(*)::integer FROM public.risk_masasi WHERE uyari_mi);
END;
$$;
CREATE OR REPLACE PROCEDURE public.sp_paratransferi(IN p_gonderen_id integer, IN p_alici_id integer, IN p_miktar numeric) LANGUAGE plpgsql SET search_path = public AS $$
DECLARE v_bakiye numeric; v_alici numeric; v_count integer;
BEGIN
    IF p_gonderen_id IS NULL OR p_alici_id IS NULL OR p_gonderen_id = p_alici_id OR p_miktar IS NULL OR p_miktar <= 0 OR p_miktar > 9999999999999.99 OR p_miktar <> round(p_miktar, 2) THEN
        RAISE EXCEPTION 'Gecersiz transfer';
    END IF;
    PERFORM hesap_id FROM public.hesaplar WHERE hesap_id IN (p_gonderen_id,p_alici_id) AND aktif_mi IS TRUE ORDER BY hesap_id FOR UPDATE;
    GET DIAGNOSTICS v_count = ROW_COUNT;
    IF v_count <> 2 THEN RAISE EXCEPTION 'Hesap eksik veya kapali'; END IF;
    SELECT COALESCE(bakiye,0) INTO v_bakiye FROM public.hesaplar WHERE hesap_id=p_gonderen_id;
    SELECT COALESCE(bakiye,0) INTO v_alici FROM public.hesaplar WHERE hesap_id=p_alici_id;
    IF v_bakiye < p_miktar OR v_alici + p_miktar > 9999999999999.99 THEN RAISE EXCEPTION 'Bakiye limiti'; END IF;
    UPDATE public.hesaplar SET bakiye=v_bakiye-p_miktar WHERE hesap_id=p_gonderen_id;
    UPDATE public.hesaplar SET bakiye=v_alici+p_miktar WHERE hesap_id=p_alici_id;
    INSERT INTO public.islem_hareketleri(gonderen_hesap_id,alici_hesap_id,miktar,aciklama) VALUES(p_gonderen_id,p_alici_id,p_miktar,'Para Transferi');
END;
$$;
DO $$ BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid='public.hesaplar'::regclass AND conname='ck_bakiye_nonnegative') THEN
        ALTER TABLE public.hesaplar ADD CONSTRAINT ck_bakiye_nonnegative CHECK (bakiye >= 0);
    END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid='public.islem_hareketleri'::regclass AND conname='ck_islem_positive') THEN
        ALTER TABLE public.islem_hareketleri ADD CONSTRAINT ck_islem_positive CHECK (miktar > 0 AND (gonderen_hesap_id IS NOT NULL OR alici_hesap_id IS NOT NULL) AND (gonderen_hesap_id IS NULL OR alici_hesap_id IS NULL OR gonderen_hesap_id <> alici_hesap_id));
    END IF;
END $$;
CREATE TABLE IF NOT EXISTS public.subeler (
    sube_id integer GENERATED BY DEFAULT AS IDENTITY PRIMARY KEY,
    sube_kodu varchar(12) NOT NULL UNIQUE,
    sube_adi varchar(80) NOT NULL,
    adres varchar(200) NOT NULL
);
INSERT INTO public.subeler(sube_kodu,sube_adi,adres) VALUES ('MERKEZ','Merkez Demo Subesi','Ankara (demo)') ON CONFLICT (sube_kodu) DO NOTHING;
ALTER TABLE public.hesaplar ADD COLUMN IF NOT EXISTS sube_id integer;
ALTER TABLE public.hesaplar ADD COLUMN IF NOT EXISTS hesap_adi varchar(50) NOT NULL DEFAULT 'Vadesiz Hesap';
UPDATE public.hesaplar SET sube_id=(SELECT sube_id FROM public.subeler WHERE sube_kodu='MERKEZ') WHERE sube_id IS NULL;
ALTER TABLE public.hesaplar ALTER COLUMN sube_id SET NOT NULL;
DO $$ BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid='public.hesaplar'::regclass AND conname='fk_hesap_sube') THEN
        ALTER TABLE public.hesaplar ADD CONSTRAINT fk_hesap_sube FOREIGN KEY(sube_id) REFERENCES public.subeler(sube_id) ON DELETE RESTRICT;
    END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid='public.risk_masasi'::regclass AND conname='fk_risk_hesap') THEN
        ALTER TABLE public.risk_masasi ADD CONSTRAINT fk_risk_hesap FOREIGN KEY(hesap_id) REFERENCES public.hesaplar(hesap_id) ON DELETE RESTRICT;
    END IF;
END $$;
CREATE INDEX IF NOT EXISTS ix_hesaplar_sube_id ON public.hesaplar(sube_id);
DROP PROCEDURE IF EXISTS public.sp_paratransferi(integer,integer,numeric);
CREATE OR REPLACE PROCEDURE public.sp_paratransferi(IN p_gonderen_id integer, IN p_alici_id integer, IN p_miktar numeric, IN p_aciklama text DEFAULT NULL) LANGUAGE plpgsql SET search_path = public AS $$
DECLARE v_bakiye numeric; v_alici numeric; v_count integer;
BEGIN
    IF p_gonderen_id IS NULL OR p_alici_id IS NULL OR p_gonderen_id = p_alici_id OR p_miktar IS NULL OR p_miktar <= 0 OR p_miktar > 9999999999999.99 OR p_miktar <> round(p_miktar, 2) OR length(p_aciklama) > 100 THEN
        RAISE EXCEPTION 'Gecersiz transfer';
    END IF;
    PERFORM hesap_id FROM public.hesaplar WHERE hesap_id IN (p_gonderen_id,p_alici_id) AND aktif_mi IS TRUE ORDER BY hesap_id FOR UPDATE;
    GET DIAGNOSTICS v_count = ROW_COUNT;
    IF v_count <> 2 THEN RAISE EXCEPTION 'Hesap eksik veya kapali'; END IF;
    SELECT COALESCE(bakiye,0) INTO v_bakiye FROM public.hesaplar WHERE hesap_id=p_gonderen_id;
    SELECT COALESCE(bakiye,0) INTO v_alici FROM public.hesaplar WHERE hesap_id=p_alici_id;
    IF v_bakiye < p_miktar OR v_alici + p_miktar > 9999999999999.99 THEN RAISE EXCEPTION 'Bakiye limiti'; END IF;
    UPDATE public.hesaplar SET bakiye=v_bakiye-p_miktar WHERE hesap_id=p_gonderen_id;
    UPDATE public.hesaplar SET bakiye=v_alici+p_miktar WHERE hesap_id=p_alici_id;
    INSERT INTO public.islem_hareketleri(gonderen_hesap_id,alici_hesap_id,miktar,aciklama,islem_tarihi)
    VALUES(p_gonderen_id,p_alici_id,p_miktar,COALESCE(NULLIF(btrim(p_aciklama),''),'Para Transferi'),timezone('UTC',CURRENT_TIMESTAMP));
END;
$$;

COMMIT;
