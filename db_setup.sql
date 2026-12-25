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
COMMIT;
