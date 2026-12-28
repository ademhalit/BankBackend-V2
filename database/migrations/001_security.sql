BEGIN;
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
COMMIT;
