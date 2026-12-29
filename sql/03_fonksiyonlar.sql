-- =====================================================================
--  Birİz - 03_fonksiyonlar.sql : Kullanıcı tanımlı fonksiyonlar (10 adet)
-- =====================================================================
--  1) fn_yas                     : doğum tarihinden yaş
--  2) fn_skt_kalan_gun           : son kullanma tarihine kalan gün
--  3) fn_aciliyet_skoru          : bir ihtiyaç talebinin 0-100 aciliyet puanı
--  4) fn_stok_miktari            : bir işletmedeki bir ürünün kullanılabilir stoğu
--  5) fn_isletme_dayanisma_puani : son 30 günde askı + bağış / (askı + bağış + fire)
--  6) fn_alan_doluluk_orani      : toplanma alanının doluluk yüzdesi
--  7) fn_isletme_yetkisi         : bağlanan kullanıcı bu işletmede işlem yapabilir mi?
--  8) fn_maskele_tc              : 12345678901 -> 123******01
--  9) fn_maskele_telefon         : 05321234567 -> 0532 *** ** 67
-- 10) fn_maskele_ad              : Mehmet      -> M*****
-- =====================================================================
USE biriz;

DROP FUNCTION IF EXISTS fn_yas;
DROP FUNCTION IF EXISTS fn_skt_kalan_gun;
DROP FUNCTION IF EXISTS fn_aciliyet_skoru;
DROP FUNCTION IF EXISTS fn_stok_miktari;
DROP FUNCTION IF EXISTS fn_isletme_dayanisma_puani;
DROP FUNCTION IF EXISTS fn_alan_doluluk_orani;
DROP FUNCTION IF EXISTS fn_isletme_yetkisi;
DROP FUNCTION IF EXISTS fn_maskele_tc;
DROP FUNCTION IF EXISTS fn_maskele_telefon;
DROP FUNCTION IF EXISTS fn_maskele_ad;

DELIMITER $$

CREATE FUNCTION fn_yas(p_dogum DATE)
RETURNS INT
NOT DETERMINISTIC NO SQL
BEGIN
    RETURN TIMESTAMPDIFF(YEAR, p_dogum, CURDATE());
END$$

CREATE FUNCTION fn_skt_kalan_gun(p_skt DATE)
RETURNS INT
NOT DETERMINISTIC NO SQL
BEGIN
    IF p_skt IS NULL THEN RETURN NULL; END IF;
    RETURN DATEDIFF(p_skt, CURDATE());
END$$

-- ---------------------------------------------------------------------
-- ACİLİYET SKORU (toplam 100)
--   Ürün kategorisi : en fazla 35 (ilaç 35, bebek 30, gıda 25 ...)
--   Yaş             : en fazla 15 (0-5 yaş ve 65+ : 15, 6-17 : 8)
--   Özel durum      : en fazla 15 (hamile / kronik hasta 15, engelli / yaralı 10)
--   Bekleme süresi  : en fazla 15 (her 12 saat +1)
--   Afet talebi     : 20 (afet modundaki talepler günlük taleplerin önüne geçer)
-- ---------------------------------------------------------------------
CREATE FUNCTION fn_aciliyet_skoru(p_talep_id INT UNSIGNED)
RETURNS TINYINT UNSIGNED
NOT DETERMINISTIC READS SQL DATA
BEGIN
    DECLARE v_kat INT DEFAULT 0;
    DECLARE v_yas INT DEFAULT 30;
    DECLARE v_oz  VARCHAR(20) DEFAULT 'YOK';
    DECLARE v_saat INT DEFAULT 0;
    DECLARE v_tur VARCHAR(10) DEFAULT 'GUNLUK';
    DECLARE v_skor INT DEFAULT 0;

    SELECT k.oncelik_puani, fn_yas(ku.dogum_tarihi), ku.ozel_durum,
           TIMESTAMPDIFF(HOUR, t.talep_tarihi, NOW()), t.talep_turu
      INTO v_kat, v_yas, v_oz, v_saat, v_tur
      FROM ihtiyac_talebi t
      JOIN kullanici     ku ON ku.kullanici_id = t.kullanici_id
      JOIN urun          u  ON u.urun_id       = t.urun_id
      JOIN urun_kategori k  ON k.kategori_id   = u.kategori_id
     WHERE t.talep_id = p_talep_id;

    SET v_skor = v_kat
        + CASE WHEN v_yas <= 5 OR v_yas >= 65 THEN 15 WHEN v_yas <= 17 THEN 8 ELSE 0 END
        + CASE v_oz WHEN 'HAMILE' THEN 15 WHEN 'KRONIK_HASTA' THEN 15
                    WHEN 'ENGELLI' THEN 10 WHEN 'YARALI' THEN 10 ELSE 0 END
        + LEAST(15, FLOOR(GREATEST(v_saat, 0) / 12))
        + CASE WHEN v_tur = 'AFET' THEN 20 ELSE 0 END;

    RETURN LEAST(v_skor, 100);
END$$

-- Kullanılabilir stok: SKT'si geçmemiş partilerin kalanı
CREATE FUNCTION fn_stok_miktari(p_isletme_id INT UNSIGNED, p_urun_id INT UNSIGNED)
RETURNS INT
NOT DETERMINISTIC READS SQL DATA
BEGIN
    DECLARE v INT;
    SELECT COALESCE(SUM(kalan_miktar), 0) INTO v
      FROM stok_parti
     WHERE isletme_id = p_isletme_id AND urun_id = p_urun_id
       AND kalan_miktar > 0
       AND (skt IS NULL OR skt >= CURDATE());
    RETURN v;
END$$

-- Dayanışma puanı: elden çıkan ürünlerin ne kadarı israf yerine paylaşıldı? (0-100)
CREATE FUNCTION fn_isletme_dayanisma_puani(p_isletme_id INT UNSIGNED)
RETURNS DECIMAL(5,1)
NOT DETERMINISTIC READS SQL DATA
BEGIN
    DECLARE v_pay INT DEFAULT 0;
    DECLARE v_fire INT DEFAULT 0;
    SELECT COALESCE(SUM(CASE WHEN h.hareket_turu IN ('ASKIYA','BAGIS') THEN h.miktar END), 0),
           COALESCE(SUM(CASE WHEN h.hareket_turu = 'FIRE' THEN h.miktar END), 0)
      INTO v_pay, v_fire
      FROM stok_hareketi h
      JOIN stok_parti p ON p.parti_id = h.parti_id
     WHERE p.isletme_id = p_isletme_id
       AND h.hareket_tarihi >= NOW() - INTERVAL 30 DAY;
    IF v_pay + v_fire = 0 THEN RETURN NULL; END IF;
    RETURN ROUND(100 * v_pay / (v_pay + v_fire), 1);
END$$

CREATE FUNCTION fn_alan_doluluk_orani(p_alan_id INT UNSIGNED)
RETURNS DECIMAL(5,2)
NOT DETERMINISTIC READS SQL DATA
BEGIN
    DECLARE v_kap INT;
    DECLARE v_mevcut INT;
    SELECT kapasite INTO v_kap FROM toplanma_alani WHERE alan_id = p_alan_id;
    SELECT COUNT(*) INTO v_mevcut FROM barinma WHERE alan_id = p_alan_id AND cikis_tarihi IS NULL;
    IF v_kap IS NULL OR v_kap = 0 THEN RETURN NULL; END IF;
    RETURN ROUND(v_mevcut * 100.0 / v_kap, 2);
END$$

-- ---------------------------------------------------------------------
-- Satır bazlı yetki: bağlanan MySQL kullanıcısı (USER()) bu işletmenin
-- hesabı mı ya da sistem yöneticisi mi? Stok prosedürleri bunu kontrol eder.
-- ---------------------------------------------------------------------
CREATE FUNCTION fn_isletme_yetkisi(p_isletme_id INT UNSIGNED)
RETURNS BOOLEAN
NOT DETERMINISTIC READS SQL DATA
BEGIN
    DECLARE v_kim VARCHAR(64) DEFAULT SUBSTRING_INDEX(USER(), '@', 1);
    IF v_kim IN ('root', 'sistem_yonetici', 'birizapp') THEN
        RETURN TRUE;
    END IF;
    RETURN EXISTS (SELECT 1 FROM isletme
                    WHERE isletme_id = p_isletme_id AND db_kullanici = v_kim);
END$$

CREATE FUNCTION fn_maskele_tc(p_tc CHAR(11))
RETURNS CHAR(11)
DETERMINISTIC NO SQL
BEGIN
    IF p_tc IS NULL THEN RETURN NULL; END IF;
    RETURN CONCAT(LEFT(p_tc, 3), '******', RIGHT(p_tc, 2));
END$$

CREATE FUNCTION fn_maskele_telefon(p_tel VARCHAR(15))
RETURNS VARCHAR(20)
DETERMINISTIC NO SQL
BEGIN
    IF p_tel IS NULL THEN RETURN NULL; END IF;
    RETURN CONCAT(LEFT(p_tel, 4), ' *** ** ', RIGHT(p_tel, 2));
END$$

CREATE FUNCTION fn_maskele_ad(p_ad VARCHAR(50))
RETURNS VARCHAR(50)
DETERMINISTIC NO SQL
BEGIN
    IF p_ad IS NULL OR CHAR_LENGTH(p_ad) = 0 THEN RETURN p_ad; END IF;
    RETURN CONCAT(LEFT(p_ad, 1), REPEAT('*', CHAR_LENGTH(p_ad) - 1));
END$$

DELIMITER ;

-- =====================================================================
--  TEST
-- =====================================================================
SELECT fn_maskele_tc('12345678901') AS tc, fn_maskele_telefon('05321234567') AS tel,
       fn_maskele_ad('Mehmet') AS ad, fn_skt_kalan_gun(CURDATE() + INTERVAL 2 DAY) AS skt_kalan;

SELECT isletme_id, isletme_adi, fn_isletme_dayanisma_puani(isletme_id) AS dayanisma_puani
  FROM isletme ORDER BY dayanisma_puani DESC LIMIT 5;

SELECT talep_id, talep_turu, fn_aciliyet_skoru(talep_id) AS aciliyet
  FROM ihtiyac_talebi WHERE durum = 'BEKLIYOR'
 ORDER BY aciliyet DESC LIMIT 5;
