-- =====================================================================
--  Birİz - 07_yetkilendirme.sql : Roller, kullanıcılar, maskeleme
--  01-06 arası scriptler önce çalıştırılmış olmalı. root ile çalıştırın.
-- =====================================================================
--  Yaklaşım (MySQL Community'de hazır "data masking" özelliği yoktur):
--   1) ROL TABANLI YETKİ : her iş rolü için bir MySQL ROLE, kullanıcılar role bağlanır
--   2) VIEW İLE MASKELEME: kişisel veriye sadece maskeli view üzerinden erişilir
--   3) KOLON BAZLI YETKİ : koordinatör kullanici tablosunda sadece zararsız kolonları görür
--   4) SATIR BAZLI YETKİ : market sadece KENDİ stoğunu, gönüllü sadece KENDİ işini görür
--                          (USER() ile; prosedürlerde fn_isletme_yetkisi ile)
--   5) EN AZ YETKİ       : uygulama kullanıcısı tablolara yazamaz, sadece prosedür çalıştırır
--
--   Rol                    Kullanıcı          Şifre             Ne görür / ne yapar
--   rol_yonetici           sistem_yonetici    Yonetici2026!     her şey, açık veri
--   rol_isletme            bereket_market     Market2026!       kendi stoğu, satış, askı, bağış
--   rol_gonullu            gonullu1           Gonullu2026!      sadece kendi teslimat ve görevleri
--   rol_afet_koordinator   afet_koordinator   Koordinator2026!  afet modu, barınma, eşleştirme (maskeli)
--   rol_raporlama          rapor_kullanici    Rapor2026!        sadece toplu istatistik
--   rol_uygulama           birizapp           App2026!          vatandaş ekranı: view okur + prosedür
-- =====================================================================
USE biriz;

-- Demo: 1 numaralı gönüllüye (gonullu1) yolda olan 5 teslimat ver
-- (zaten yolda teslimatı varsa tekrar verilmez; script tekrar çalıştırılabilir)
UPDATE teslimat SET gonullu_id = 1
 WHERE teslimat_id IN (SELECT id FROM (SELECT teslimat_id AS id FROM teslimat
                                        WHERE durum = 'YOLDA' AND gonullu_id IS NULL
                                        ORDER BY teslimat_id LIMIT 5) x)
   AND (SELECT c FROM (SELECT COUNT(*) AS c FROM teslimat
                        WHERE gonullu_id = 1 AND durum = 'YOLDA') y) = 0;

-- ---------------------------------------------------------------------
-- 1) SATIR BAZLI VIEW'LAR  (USER() = bağlanan kullanıcı; view DEFINER ile
--    çalışsa da USER() değişmez, bu yüzden her kullanıcı farklı satır görür)
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW v_isletmem AS
SELECT i.isletme_id, i.isletme_adi, i.isletme_turu, il.il_adi, ic.ilce_adi, i.adres,
       fn_isletme_dayanisma_puani(i.isletme_id) AS dayanisma_puani
  FROM isletme i
  JOIN ilce ic ON ic.ilce_id = i.ilce_id
  JOIN il      ON il.il_id   = ic.il_id
 WHERE i.db_kullanici = SUBSTRING_INDEX(USER(), '@', 1);

CREATE OR REPLACE VIEW v_stoklarim AS
SELECT s.* FROM v_isletme_stok s
  JOIN isletme i ON i.isletme_id = s.isletme_id
 WHERE i.db_kullanici = SUBSTRING_INDEX(USER(), '@', 1);

CREATE OR REPLACE VIEW v_skt_yaklasanlarim AS
SELECT s.* FROM v_skt_yaklasan s
  JOIN isletme i ON i.isletme_id = s.isletme_id
 WHERE i.db_kullanici = SUBSTRING_INDEX(USER(), '@', 1);

CREATE OR REPLACE VIEW v_askilarim AS
SELECT a.askida_id, u.urun_adi, a.kaynak, a.adet, a.kalan_adet, a.durum,
       a.birakma_tarihi, a.son_gecerlilik
  FROM askida_urun a
  JOIN isletme i ON i.isletme_id = a.isletme_id
  JOIN urun    u ON u.urun_id    = a.urun_id
 WHERE i.db_kullanici = SUBSTRING_INDEX(USER(), '@', 1);

CREATE OR REPLACE VIEW v_teslimatlarim AS
SELECT t.teslimat_id, t.durum, it.talep_turu, u.urun_adi, t.miktar, u.birim,
       CONCAT(fn_maskele_ad(k.ad), ' ', fn_maskele_ad(k.soyad)) AS alici,
       ic.ilce_adi, t.teslimat_tarihi
  FROM teslimat t
  JOIN gonullu        g  ON g.gonullu_id   = t.gonullu_id
  JOIN ihtiyac_talebi it ON it.talep_id    = t.talep_id
  JOIN kullanici      k  ON k.kullanici_id = it.kullanici_id
  JOIN ilce           ic ON ic.ilce_id     = k.ilce_id
  JOIN urun           u  ON u.urun_id      = it.urun_id
 WHERE g.db_kullanici = SUBSTRING_INDEX(USER(), '@', 1);

CREATE OR REPLACE VIEW v_gorevlerim AS
SELECT gr.gorev_id, gr.gorev_turu, gr.durum, a.afet_adi, ta.alan_adi, gr.baslangic, gr.bitis
  FROM gorev gr
  JOIN gonullu g              ON g.gonullu_id = gr.gonullu_id
  LEFT JOIN afet_olayi a      ON a.afet_id    = gr.afet_id
  LEFT JOIN toplanma_alani ta ON ta.alan_id   = gr.alan_id
 WHERE g.db_kullanici = SUBSTRING_INDEX(USER(), '@', 1);

-- Gönüllü sadece KENDİ teslimatını tamamlayabilir (başkasının ID'sini veremez)
DROP PROCEDURE IF EXISTS sp_teslimatimi_tamamla;
DELIMITER $$
CREATE PROCEDURE sp_teslimatimi_tamamla(IN p_teslimat_id INT UNSIGNED)
BEGIN
    DECLARE v_gonullu INT UNSIGNED;
    SELECT gonullu_id INTO v_gonullu FROM gonullu
     WHERE db_kullanici = SUBSTRING_INDEX(USER(), '@', 1);
    IF v_gonullu IS NULL THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Bu kullanici bir gonullu hesabina bagli degil.';
    END IF;
    IF NOT EXISTS (SELECT 1 FROM teslimat WHERE teslimat_id = p_teslimat_id AND gonullu_id = v_gonullu) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Bu teslimat size ait degil.';
    END IF;
    UPDATE teslimat SET durum = 'TESLIM_EDILDI', teslimat_tarihi = NOW()
     WHERE teslimat_id = p_teslimat_id AND durum = 'YOLDA';
    IF ROW_COUNT() = 0 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Teslimat zaten tamamlanmis veya iptal.';
    END IF;
END$$
DELIMITER ;

-- ---------------------------------------------------------------------
-- 2) Eski kullanıcı / rolleri temizle (script tekrar çalıştırılabilsin)
-- ---------------------------------------------------------------------
DROP USER IF EXISTS 'sistem_yonetici'@'localhost', 'bereket_market'@'localhost',
                    'gonullu1'@'localhost', 'afet_koordinator'@'localhost',
                    'rapor_kullanici'@'localhost', 'birizapp'@'localhost';
DROP ROLE IF EXISTS 'rol_yonetici', 'rol_isletme', 'rol_gonullu',
                    'rol_afet_koordinator', 'rol_raporlama', 'rol_uygulama';

-- ---------------------------------------------------------------------
-- 3) ROLLER
-- ---------------------------------------------------------------------
CREATE ROLE 'rol_yonetici', 'rol_isletme', 'rol_gonullu',
            'rol_afet_koordinator', 'rol_raporlama', 'rol_uygulama';

-- 3a) YÖNETİCİ: veritabanında her şey (şema değiştiremez)
GRANT SELECT, INSERT, UPDATE, DELETE, EXECUTE, SHOW VIEW ON biriz.* TO 'rol_yonetici';

-- 3b) İŞLETME (market, fırın, eczane): sadece KENDİ verisi
GRANT SELECT ON biriz.v_isletmem          TO 'rol_isletme';
GRANT SELECT ON biriz.v_stoklarim         TO 'rol_isletme';
GRANT SELECT ON biriz.v_skt_yaklasanlarim TO 'rol_isletme';
GRANT SELECT ON biriz.v_askilarim         TO 'rol_isletme';
GRANT SELECT ON biriz.v_askidaki_urunler  TO 'rol_isletme';   -- herkese açık bilgi
GRANT SELECT ON biriz.v_aktif_afetler     TO 'rol_isletme';   -- afet modu uyarısı için
GRANT SELECT ON biriz.urun                TO 'rol_isletme';
GRANT SELECT ON biriz.urun_kategori       TO 'rol_isletme';
GRANT EXECUTE ON PROCEDURE biriz.sp_stok_girisi         TO 'rol_isletme';
GRANT EXECUTE ON PROCEDURE biriz.sp_satis_yap           TO 'rol_isletme';
GRANT EXECUTE ON PROCEDURE biriz.sp_askiya_birak        TO 'rol_isletme';
GRANT EXECUTE ON PROCEDURE biriz.sp_askidan_teslim_al   TO 'rol_isletme';
GRANT EXECUTE ON PROCEDURE biriz.sp_skt_bagisa_donustur TO 'rol_isletme';

-- 3c) GÖNÜLLÜ: sadece kendi kayıtları + kendi teslimatını kapatma
GRANT SELECT  ON biriz.v_teslimatlarim                  TO 'rol_gonullu';
GRANT SELECT  ON biriz.v_gorevlerim                     TO 'rol_gonullu';
GRANT EXECUTE ON PROCEDURE biriz.sp_teslimatimi_tamamla TO 'rol_gonullu';
GRANT SELECT  ON biriz.v_aktif_afetler                  TO 'rol_gonullu';

-- 3d) AFET KOORDİNATÖRÜ: afet modunu yönetir, kişileri MASKELİ görür
GRANT SELECT ON biriz.v_aktif_afetler     TO 'rol_afet_koordinator';
GRANT SELECT ON biriz.v_alan_doluluk      TO 'rol_afet_koordinator';
GRANT SELECT ON biriz.v_acil_talepler     TO 'rol_afet_koordinator';
GRANT SELECT ON biriz.v_kullanici_maskeli TO 'rol_afet_koordinator';
GRANT SELECT ON biriz.v_ilce_dayanisma    TO 'rol_afet_koordinator';
GRANT SELECT ON biriz.v_isletme_dayanisma TO 'rol_afet_koordinator';
GRANT SELECT ON biriz.v_askidaki_urunler  TO 'rol_afet_koordinator';
GRANT SELECT ON biriz.v_afet_bagislari    TO 'rol_afet_koordinator';
GRANT SELECT ON biriz.il                  TO 'rol_afet_koordinator';
GRANT SELECT ON biriz.ilce                TO 'rol_afet_koordinator';
GRANT SELECT ON biriz.afet_olayi          TO 'rol_afet_koordinator';
GRANT SELECT ON biriz.toplanma_alani      TO 'rol_afet_koordinator';
GRANT SELECT ON biriz.urun                TO 'rol_afet_koordinator';
--   KOLON BAZLI: TC, ad, soyad, telefon, e-posta, doğum tarihi GÖRÜNMEZ
GRANT SELECT (kullanici_id, cinsiyet, ilce_id, ozel_durum, kayit_tarihi)
   ON biriz.kullanici TO 'rol_afet_koordinator';
--   KOLON BAZLI: talep girebilir ama durum / karşılanan miktarı değiştiremez
GRANT SELECT ON biriz.ihtiyac_talebi TO 'rol_afet_koordinator';
GRANT INSERT (kullanici_id, urun_id, miktar, talep_turu, afet_id, aciklama)
   ON biriz.ihtiyac_talebi TO 'rol_afet_koordinator';
GRANT EXECUTE ON PROCEDURE biriz.sp_afet_modu_baslat  TO 'rol_afet_koordinator';
GRANT EXECUTE ON PROCEDURE biriz.sp_afet_kapat        TO 'rol_afet_koordinator';
GRANT EXECUTE ON PROCEDURE biriz.sp_barinma_kaydet    TO 'rol_afet_koordinator';
GRANT EXECUTE ON PROCEDURE biriz.sp_talep_eslestir    TO 'rol_afet_koordinator';
GRANT EXECUTE ON PROCEDURE biriz.sp_toplu_eslestir    TO 'rol_afet_koordinator';
GRANT EXECUTE ON PROCEDURE biriz.sp_gonullu_gorev_ata TO 'rol_afet_koordinator';

-- 3e) RAPORLAMA (belediye, basın, bağışçılar): sadece toplu istatistik
GRANT SELECT ON biriz.v_isletme_dayanisma TO 'rol_raporlama';
GRANT SELECT ON biriz.v_ilce_dayanisma    TO 'rol_raporlama';
GRANT SELECT ON biriz.v_aktif_afetler     TO 'rol_raporlama';
GRANT SELECT ON biriz.v_alan_doluluk      TO 'rol_raporlama';
GRANT SELECT ON biriz.v_afet_bagislari    TO 'rol_raporlama';

-- 3f) UYGULAMA (vatandaş ekranı): view okur, değişikliği sadece PROSEDÜRLE yapar.
--     Tablolara doğrudan INSERT/UPDATE/DELETE yok -> SQL injection olsa bile tablo silinemez.
GRANT SELECT  ON biriz.v_askidaki_urunler  TO 'rol_uygulama';
GRANT SELECT  ON biriz.v_isletme_dayanisma TO 'rol_uygulama';
GRANT SELECT  ON biriz.v_ilce_dayanisma    TO 'rol_uygulama';
GRANT SELECT  ON biriz.v_aktif_afetler     TO 'rol_uygulama';
GRANT SELECT  ON biriz.v_alan_doluluk      TO 'rol_uygulama';
GRANT SELECT  ON biriz.urun                TO 'rol_uygulama';
GRANT SELECT  ON biriz.il                  TO 'rol_uygulama';
GRANT SELECT  ON biriz.ilce                TO 'rol_uygulama';
GRANT EXECUTE ON PROCEDURE biriz.sp_askidan_teslim_al TO 'rol_uygulama';

-- ---------------------------------------------------------------------
-- 4) KULLANICILAR
-- ---------------------------------------------------------------------
CREATE USER 'sistem_yonetici'@'localhost'  IDENTIFIED BY 'Yonetici2026!';
CREATE USER 'bereket_market'@'localhost'   IDENTIFIED BY 'Market2026!';
CREATE USER 'gonullu1'@'localhost'         IDENTIFIED BY 'Gonullu2026!';
CREATE USER 'afet_koordinator'@'localhost' IDENTIFIED BY 'Koordinator2026!';
CREATE USER 'rapor_kullanici'@'localhost'  IDENTIFIED BY 'Rapor2026!';
CREATE USER 'birizapp'@'localhost'         IDENTIFIED BY 'App2026!';

GRANT 'rol_yonetici'         TO 'sistem_yonetici'@'localhost';
GRANT 'rol_isletme'          TO 'bereket_market'@'localhost';
GRANT 'rol_gonullu'          TO 'gonullu1'@'localhost';
GRANT 'rol_afet_koordinator' TO 'afet_koordinator'@'localhost';
GRANT 'rol_raporlama'        TO 'rapor_kullanici'@'localhost';
GRANT 'rol_uygulama'         TO 'birizapp'@'localhost';

SET DEFAULT ROLE ALL TO 'sistem_yonetici'@'localhost', 'bereket_market'@'localhost',
    'gonullu1'@'localhost', 'afet_koordinator'@'localhost',
    'rapor_kullanici'@'localhost', 'birizapp'@'localhost';

FLUSH PRIVILEGES;

-- ---------------------------------------------------------------------
-- 5) KONTROL
-- ---------------------------------------------------------------------
SHOW GRANTS FOR 'bereket_market'@'localhost'   USING 'rol_isletme';
SHOW GRANTS FOR 'afet_koordinator'@'localhost' USING 'rol_afet_koordinator';

-- =====================================================================
--  SUNUM DEMOSU (Workbench'te her kullanıcı için ayrı bağlantı açın)
-- =====================================================================
--  bereket_market ile:
--     SELECT * FROM biriz.v_stoklarim;              -> sadece Bereket Market'in stoğu
--     SELECT * FROM biriz.stok_parti;               -> HATA (tabloya yetki yok)
--     CALL biriz.sp_satis_yap(1, 12, 2, @s);        -> ÇALIŞIR (kendi işletmesi)
--     CALL biriz.sp_satis_yap(2, 12, 2, @s);        -> HATA: yetkiniz yok (başka market)
--
--  afet_koordinator ile:
--     SELECT * FROM biriz.kullanici;                -> HATA (TC, ad... yetkisi yok)
--     SELECT kullanici_id, ozel_durum FROM biriz.kullanici;   -> ÇALIŞIR (kolon bazlı)
--     SELECT * FROM biriz.v_kullanici_maskeli;      -> ÇALIŞIR, veriler MASKELİ
--
--  sistem_yonetici ile:
--     SELECT * FROM biriz.kullanici;                -> ÇALIŞIR, veriler AÇIK
--
--  gonullu1 ile:
--     SELECT * FROM biriz.v_teslimatlarim;          -> sadece KENDİ teslimatları
--     CALL biriz.sp_teslimatimi_tamamla(<kendi id>);-> ÇALIŞIR
--     CALL biriz.sp_teslimatimi_tamamla(1);         -> HATA: size ait değil
--
--  rapor_kullanici ile:
--     SELECT * FROM biriz.v_ilce_dayanisma;         -> ÇALIŞIR
--     SELECT * FROM biriz.v_kullanici_maskeli;      -> HATA (kişi verisi yok)
-- =====================================================================
