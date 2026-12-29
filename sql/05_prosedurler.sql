-- =====================================================================
--  Birİz - 05_prosedurler.sql : Stored procedure'lar (11 adet; +1 07'de)
-- =====================================================================
--  Günlük mod (stok ve dayanışma)
--   1) sp_stok_girisi          : yeni stok partisi + GIRIS hareketi
--   2) sp_satis_yap            : FEFO ile partilerden satış (TRANSACTION + CURSOR)
--   3) sp_askiya_birak         : stoktan ürünü askıya ayırır
--   4) sp_askidan_teslim_al    : askıdaki ürünü kodla teslim eder
--   5) sp_skt_bagisa_donustur  : SKT'si yaklaşan stoğu israf etmeden bağışa çevirir
--  Afet modu
--   6) sp_afet_modu_baslat     : ilde afet olayı açar, tüm ilçeleri bölgeye ekler
--   7) sp_afet_kapat           : afeti kapatır, barınma kayıtlarını sonlandırır
--   8) sp_barinma_kaydet       : afetzedeyi alana yerleştirir (doluysa aynı ilçede boş alan)
--   9) sp_talep_eslestir       : talebi bağışlarla eşleştirir (TRANSACTION + CURSOR)
--  10) sp_toplu_eslestir       : en acil N talebi sırayla eşleştirir
--  11) sp_gonullu_gorev_ata    : uzmanlığı uyan, en az yüklü gönüllüye görev
--
--  Stok prosedürleri fn_isletme_yetkisi() ile SATIR BAZLI yetki kontrolü yapar:
--  bir market hesabı başka marketin stoğunda işlem yapamaz.
-- =====================================================================
USE biriz;

DROP PROCEDURE IF EXISTS sp_stok_girisi;
DROP PROCEDURE IF EXISTS sp_satis_yap;
DROP PROCEDURE IF EXISTS sp_askiya_birak;
DROP PROCEDURE IF EXISTS sp_askidan_teslim_al;
DROP PROCEDURE IF EXISTS sp_skt_bagisa_donustur;
DROP PROCEDURE IF EXISTS sp_afet_modu_baslat;
DROP PROCEDURE IF EXISTS sp_afet_kapat;
DROP PROCEDURE IF EXISTS sp_barinma_kaydet;
DROP PROCEDURE IF EXISTS sp_talep_eslestir;
DROP PROCEDURE IF EXISTS sp_toplu_eslestir;
DROP PROCEDURE IF EXISTS sp_gonullu_gorev_ata;

DELIMITER $$

-- ---------------------------------------------------------------------
-- 1) STOK GİRİŞİ
-- ---------------------------------------------------------------------
CREATE PROCEDURE sp_stok_girisi(
    IN  p_isletme_id  INT UNSIGNED,
    IN  p_urun_id     INT UNSIGNED,
    IN  p_miktar      INT,
    IN  p_skt         DATE,
    IN  p_alis_fiyati DECIMAL(10,2),
    OUT p_parti_id    INT UNSIGNED
)
BEGIN
    DECLARE EXIT HANDLER FOR SQLEXCEPTION BEGIN ROLLBACK; RESIGNAL; END;

    IF NOT fn_isletme_yetkisi(p_isletme_id) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Bu isletmenin stogunda islem yetkiniz yok.';
    END IF;
    IF p_skt IS NOT NULL AND p_skt < CURDATE() THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Son kullanma tarihi gecmis urun stoga alinamaz.';
    END IF;

    START TRANSACTION;
    INSERT INTO stok_parti (isletme_id, urun_id, miktar, kalan_miktar, alis_fiyati, skt)
    VALUES (p_isletme_id, p_urun_id, p_miktar, p_miktar, p_alis_fiyati, p_skt);
    SET p_parti_id = LAST_INSERT_ID();
    INSERT INTO stok_hareketi (parti_id, hareket_turu, miktar) VALUES (p_parti_id, 'GIRIS', p_miktar);
    COMMIT;
END$$

-- ---------------------------------------------------------------------
-- 2) SATIŞ (FEFO: son kullanma tarihi en yakın parti önce satılır)
--    Yeterli stok yoksa hiçbir parti değişmez (ROLLBACK).
-- ---------------------------------------------------------------------
CREATE PROCEDURE sp_satis_yap(
    IN  p_isletme_id INT UNSIGNED,
    IN  p_urun_id    INT UNSIGNED,
    IN  p_miktar     INT,
    OUT p_satilan    INT
)
BEGIN
    DECLARE v_parti INT UNSIGNED;
    DECLARE v_kalan INT;
    DECLARE v_al    INT;
    DECLARE v_ihtiyac INT;
    DECLARE v_bitti BOOLEAN DEFAULT FALSE;

    DECLARE cur CURSOR FOR
        SELECT parti_id, kalan_miktar FROM stok_parti
         WHERE isletme_id = p_isletme_id AND urun_id = p_urun_id
           AND kalan_miktar > 0 AND (skt IS NULL OR skt >= CURDATE())
         ORDER BY skt IS NULL, skt, giris_tarihi
           FOR UPDATE;
    DECLARE CONTINUE HANDLER FOR NOT FOUND SET v_bitti = TRUE;
    DECLARE EXIT HANDLER FOR SQLEXCEPTION BEGIN ROLLBACK; RESIGNAL; END;

    IF NOT fn_isletme_yetkisi(p_isletme_id) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Bu isletmenin stogunda islem yetkiniz yok.';
    END IF;
    IF p_miktar <= 0 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Miktar sifirdan buyuk olmali.';
    END IF;

    SET p_satilan = 0, v_ihtiyac = p_miktar;
    START TRANSACTION;
    OPEN cur;
    dongu: LOOP
        IF v_ihtiyac = 0 THEN LEAVE dongu; END IF;
        FETCH cur INTO v_parti, v_kalan;
        IF v_bitti THEN LEAVE dongu; END IF;
        SET v_al = LEAST(v_kalan, v_ihtiyac);
        UPDATE stok_parti SET kalan_miktar = kalan_miktar - v_al WHERE parti_id = v_parti;
        INSERT INTO stok_hareketi (parti_id, hareket_turu, miktar) VALUES (v_parti, 'SATIS', v_al);
        SET v_ihtiyac = v_ihtiyac - v_al, p_satilan = p_satilan + v_al;
    END LOOP;
    CLOSE cur;

    IF v_ihtiyac > 0 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Yetersiz stok: satis yapilmadi.';
    END IF;
    COMMIT;
END$$

-- ---------------------------------------------------------------------
-- 3) ASKIYA BIRAK: stoktan FEFO ile düşer, askıda kaydı açar.
--    p_bagisci_id NULL ise ürünü işletmenin kendisi askıya bırakmıştır.
-- ---------------------------------------------------------------------
CREATE PROCEDURE sp_askiya_birak(
    IN  p_isletme_id INT UNSIGNED,
    IN  p_urun_id    INT UNSIGNED,
    IN  p_adet       INT,
    IN  p_bagisci_id INT UNSIGNED,
    OUT p_askida_id  INT UNSIGNED
)
BEGIN
    DECLARE v_parti INT UNSIGNED;
    DECLARE v_kalan INT;
    DECLARE v_skt   DATE;
    DECLARE v_min_skt DATE DEFAULT NULL;
    DECLARE v_al    INT;
    DECLARE v_ihtiyac INT;
    DECLARE v_bitti BOOLEAN DEFAULT FALSE;

    DECLARE cur CURSOR FOR
        SELECT parti_id, kalan_miktar, skt FROM stok_parti
         WHERE isletme_id = p_isletme_id AND urun_id = p_urun_id
           AND kalan_miktar > 0 AND (skt IS NULL OR skt >= CURDATE())
         ORDER BY skt IS NULL, skt, giris_tarihi
           FOR UPDATE;
    DECLARE CONTINUE HANDLER FOR NOT FOUND SET v_bitti = TRUE;
    DECLARE EXIT HANDLER FOR SQLEXCEPTION BEGIN ROLLBACK; RESIGNAL; END;

    IF NOT fn_isletme_yetkisi(p_isletme_id) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Bu isletmenin stogunda islem yetkiniz yok.';
    END IF;

    SET v_ihtiyac = p_adet;
    START TRANSACTION;
    OPEN cur;
    dongu: LOOP
        IF v_ihtiyac = 0 THEN LEAVE dongu; END IF;
        FETCH cur INTO v_parti, v_kalan, v_skt;
        IF v_bitti THEN LEAVE dongu; END IF;
        SET v_al = LEAST(v_kalan, v_ihtiyac);
        UPDATE stok_parti SET kalan_miktar = kalan_miktar - v_al WHERE parti_id = v_parti;
        INSERT INTO stok_hareketi (parti_id, hareket_turu, miktar, aciklama)
        VALUES (v_parti, 'ASKIYA', v_al, 'Askiya birakildi');
        IF v_skt IS NOT NULL AND (v_min_skt IS NULL OR v_skt < v_min_skt) THEN
            SET v_min_skt = v_skt;
        END IF;
        SET v_ihtiyac = v_ihtiyac - v_al;
    END LOOP;
    CLOSE cur;

    IF v_ihtiyac > 0 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Yetersiz stok: urun askiya birakilamadi.';
    END IF;

    INSERT INTO askida_urun (isletme_id, urun_id, bagisci_id, kaynak, adet, kalan_adet, son_gecerlilik)
    VALUES (p_isletme_id, p_urun_id, p_bagisci_id,
            IF(p_bagisci_id IS NULL, 'ISLETME', 'KULLANICI'), p_adet, p_adet, v_min_skt);
    SET p_askida_id = LAST_INSERT_ID();
    COMMIT;
END$$

-- ---------------------------------------------------------------------
-- 4) ASKIDAN TESLİM AL: tek kullanımlık 6 haneli teslim kodu üretir
-- ---------------------------------------------------------------------
CREATE PROCEDURE sp_askidan_teslim_al(
    IN  p_askida_id INT UNSIGNED,
    IN  p_alici_id  INT UNSIGNED,
    IN  p_adet      INT,
    OUT p_kod       CHAR(6)
)
BEGIN
    DECLARE v_kalan INT;
    DECLARE v_durum VARCHAR(10);
    DECLARE v_skt   DATE;
    DECLARE v_isletme INT UNSIGNED;
    DECLARE EXIT HANDLER FOR SQLEXCEPTION BEGIN ROLLBACK; RESIGNAL; END;

    START TRANSACTION;
    SELECT kalan_adet, durum, son_gecerlilik, isletme_id
      INTO v_kalan, v_durum, v_skt, v_isletme
      FROM askida_urun WHERE askida_id = p_askida_id FOR UPDATE;

    IF v_durum IS NULL THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Askida kaydi bulunamadi.';
    END IF;
    IF NOT fn_isletme_yetkisi(v_isletme) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Bu isletmenin askisinda islem yetkiniz yok.';
    END IF;
    IF v_durum <> 'ASKIDA' OR v_kalan < p_adet THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Askida yeterli urun yok.';
    END IF;
    IF v_skt IS NOT NULL AND v_skt < CURDATE() THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Urunun son kullanma tarihi gecmis.';
    END IF;

    kod: LOOP
        SET p_kod = UPPER(LEFT(REPLACE(UUID(), '-', ''), 6));
        IF NOT EXISTS (SELECT 1 FROM askida_teslim WHERE teslim_kodu = p_kod) THEN
            LEAVE kod;
        END IF;
    END LOOP;

    INSERT INTO askida_teslim (askida_id, alici_id, adet, teslim_kodu)
    VALUES (p_askida_id, p_alici_id, p_adet, p_kod);

    UPDATE askida_urun
       SET kalan_adet = kalan_adet - p_adet,
           durum = IF(kalan_adet = 0, 'TUKENDI', durum)
     WHERE askida_id = p_askida_id;
    COMMIT;
END$$

-- ---------------------------------------------------------------------
-- 5) SKT'si YAKLAŞAN STOĞU BAĞIŞA DÖNÜŞTÜR
--    İşletmenin ilinde aktif afet varsa bağış o afete, yoksa günlük
--    dayanışmaya yazılır. Dönüştürülen birim sayısını döndürür.
-- ---------------------------------------------------------------------
CREATE PROCEDURE sp_skt_bagisa_donustur(
    IN  p_isletme_id INT UNSIGNED,
    IN  p_gun        INT,
    OUT p_donusen    INT
)
BEGIN
    DECLARE v_parti INT UNSIGNED;
    DECLARE v_urun  INT UNSIGNED;
    DECLARE v_kalan INT;
    DECLARE v_skt   DATE;
    DECLARE v_afet  INT UNSIGNED DEFAULT NULL;
    DECLARE v_bitti BOOLEAN DEFAULT FALSE;

    DECLARE cur CURSOR FOR
        SELECT parti_id, urun_id, kalan_miktar, skt FROM stok_parti
         WHERE isletme_id = p_isletme_id AND kalan_miktar > 0
           AND skt BETWEEN CURDATE() AND CURDATE() + INTERVAL p_gun DAY
           FOR UPDATE;
    DECLARE CONTINUE HANDLER FOR NOT FOUND SET v_bitti = TRUE;
    DECLARE EXIT HANDLER FOR SQLEXCEPTION BEGIN ROLLBACK; RESIGNAL; END;

    IF NOT fn_isletme_yetkisi(p_isletme_id) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Bu isletmenin stogunda islem yetkiniz yok.';
    END IF;

    SELECT a.afet_id INTO v_afet
      FROM afet_olayi a
      JOIN ilce ic ON ic.il_id = a.il_id
      JOIN isletme i ON i.ilce_id = ic.ilce_id
     WHERE i.isletme_id = p_isletme_id AND a.durum = 'AKTIF'
     ORDER BY a.baslangic DESC LIMIT 1;
    SET v_bitti = FALSE;

    SET p_donusen = 0;
    START TRANSACTION;
    OPEN cur;
    dongu: LOOP
        FETCH cur INTO v_parti, v_urun, v_kalan, v_skt;
        IF v_bitti THEN LEAVE dongu; END IF;
        UPDATE stok_parti SET kalan_miktar = 0 WHERE parti_id = v_parti;
        INSERT INTO stok_hareketi (parti_id, hareket_turu, miktar, aciklama)
        VALUES (v_parti, 'BAGIS', v_kalan, 'SKT yaklasti, bagisa donusturuldu');
        INSERT INTO bagis (kaynak_turu, isletme_id, urun_id, afet_id, miktar, kalan_miktar, skt)
        VALUES ('ISLETME', p_isletme_id, v_urun, v_afet, v_kalan, v_kalan, v_skt);
        SET p_donusen = p_donusen + v_kalan;
    END LOOP;
    CLOSE cur;
    COMMIT;
END$$

-- ---------------------------------------------------------------------
-- 6) AFET MODU BAŞLAT: ildeki tüm ilçeler afet bölgesine eklenir
-- ---------------------------------------------------------------------
CREATE PROCEDURE sp_afet_modu_baslat(
    IN  p_tur     VARCHAR(10),
    IN  p_ad      VARCHAR(120),
    IN  p_il_id   SMALLINT UNSIGNED,
    OUT p_afet_id INT UNSIGNED
)
BEGIN
    DECLARE EXIT HANDLER FOR SQLEXCEPTION BEGIN ROLLBACK; RESIGNAL; END;

    IF EXISTS (SELECT 1 FROM afet_olayi WHERE il_id = p_il_id AND durum = 'AKTIF') THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Bu ilde zaten aktif bir afet var.';
    END IF;

    START TRANSACTION;
    INSERT INTO afet_olayi (afet_turu, afet_adi, il_id, baslangic, durum)
    VALUES (p_tur, p_ad, p_il_id, NOW(), 'AKTIF');
    SET p_afet_id = LAST_INSERT_ID();

    INSERT INTO afet_bolge (afet_id, ilce_id, hasar_seviyesi)
    SELECT p_afet_id, ilce_id, 'ORTA' FROM ilce WHERE il_id = p_il_id;
    COMMIT;
END$$

-- ---------------------------------------------------------------------
-- 7) AFET KAPAT
-- ---------------------------------------------------------------------
CREATE PROCEDURE sp_afet_kapat(IN p_afet_id INT UNSIGNED)
BEGIN
    DECLARE EXIT HANDLER FOR SQLEXCEPTION BEGIN ROLLBACK; RESIGNAL; END;

    IF NOT EXISTS (SELECT 1 FROM afet_olayi WHERE afet_id = p_afet_id AND durum = 'AKTIF') THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Aktif afet bulunamadi.';
    END IF;
    START TRANSACTION;
    UPDATE barinma SET cikis_tarihi = NOW() WHERE afet_id = p_afet_id AND cikis_tarihi IS NULL;
    UPDATE afet_olayi SET durum = 'KAPANDI', bitis = NOW() WHERE afet_id = p_afet_id;
    COMMIT;
END$$

-- ---------------------------------------------------------------------
-- 8) BARINMA KAYDI: seçilen alan doluysa aynı ilçedeki en boş alana yönlendirir
-- ---------------------------------------------------------------------
CREATE PROCEDURE sp_barinma_kaydet(
    IN  p_afet_id      INT UNSIGNED,
    IN  p_kullanici_id INT UNSIGNED,
    IN  p_alan_id      INT UNSIGNED,
    OUT p_mesaj        VARCHAR(255)
)
BEGIN
    DECLARE v_hedef INT UNSIGNED DEFAULT NULL;
    DECLARE v_ilce  INT UNSIGNED;
    DECLARE v_ad    VARCHAR(100);

    IF p_kullanici_id IS NULL OR NOT EXISTS (SELECT 1 FROM kullanici WHERE kullanici_id = p_kullanici_id) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Kullanici bulunamadi.';
    END IF;
    IF NOT EXISTS (SELECT 1 FROM afet_olayi WHERE afet_id = p_afet_id AND durum = 'AKTIF') THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Aktif afet bulunamadi.';
    END IF;
    IF EXISTS (SELECT 1 FROM barinma WHERE afet_id = p_afet_id AND kullanici_id = p_kullanici_id) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Kisi bu afette zaten kayitli.';
    END IF;

    SELECT ilce_id INTO v_ilce FROM toplanma_alani WHERE alan_id = p_alan_id;

    SELECT ta.alan_id INTO v_hedef FROM toplanma_alani ta
     WHERE ta.alan_id = p_alan_id AND ta.durum = 'AKTIF'
       AND ta.kapasite > (SELECT COUNT(*) FROM barinma b WHERE b.alan_id = ta.alan_id AND b.cikis_tarihi IS NULL);

    IF v_hedef IS NULL THEN
        SELECT ta.alan_id INTO v_hedef FROM toplanma_alani ta
         WHERE ta.ilce_id = v_ilce AND ta.durum = 'AKTIF'
           AND ta.kapasite > (SELECT COUNT(*) FROM barinma b WHERE b.alan_id = ta.alan_id AND b.cikis_tarihi IS NULL)
         ORDER BY fn_alan_doluluk_orani(ta.alan_id) LIMIT 1;
        IF v_hedef IS NULL THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Ilcedeki tum toplanma alanlari dolu.';
        END IF;
    END IF;

    INSERT INTO barinma (afet_id, kullanici_id, alan_id) VALUES (p_afet_id, p_kullanici_id, v_hedef);
    SELECT alan_adi INTO v_ad FROM toplanma_alani WHERE alan_id = v_hedef;
    SET p_mesaj = IF(v_hedef = p_alan_id, CONCAT('Kayit yapildi: ', v_ad),
                     CONCAT('Secilen alan dolu; kisi ', v_ad, ' alanina yonlendirildi.'));
END$$

-- ---------------------------------------------------------------------
-- 9) TALEP EŞLEŞTİR
--    Afet talebi önce o afete yapılmış bağışlardan, sonra genel bağışlardan;
--    günlük talep sadece genel bağışlardan karşılanır. FEFO sırası, tarihi
--    geçmiş bağış verilmez. Tek transaction, hata olursa ROLLBACK.
-- ---------------------------------------------------------------------
CREATE PROCEDURE sp_talep_eslestir(
    IN  p_talep_id INT UNSIGNED,
    OUT p_verilen  INT
)
BEGIN
    DECLARE v_urun  INT UNSIGNED;
    DECLARE v_eksik INT;
    DECLARE v_durum VARCHAR(15);
    DECLARE v_tur   VARCHAR(10);
    DECLARE v_afet  INT UNSIGNED;
    DECLARE v_bagis INT UNSIGNED;
    DECLARE v_kalan INT;
    DECLARE v_ver   INT;
    DECLARE v_bitti BOOLEAN DEFAULT FALSE;

    DECLARE cur CURSOR FOR
        SELECT bagis_id, kalan_miktar FROM bagis
         WHERE urun_id = v_urun AND kalan_miktar > 0
           AND (skt IS NULL OR skt >= CURDATE())
           AND ((v_tur = 'AFET' AND (afet_id = v_afet OR afet_id IS NULL))
             OR (v_tur = 'GUNLUK' AND afet_id IS NULL))
         ORDER BY (afet_id <=> v_afet) DESC, skt IS NULL, skt, bagis_tarihi
           FOR UPDATE;
    DECLARE CONTINUE HANDLER FOR NOT FOUND SET v_bitti = TRUE;
    DECLARE EXIT HANDLER FOR SQLEXCEPTION BEGIN ROLLBACK; RESIGNAL; END;

    SET p_verilen = 0;
    START TRANSACTION;
    SELECT urun_id, miktar - karsilanan_miktar, durum, talep_turu, afet_id
      INTO v_urun, v_eksik, v_durum, v_tur, v_afet
      FROM ihtiyac_talebi WHERE talep_id = p_talep_id FOR UPDATE;

    IF v_urun IS NULL THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Talep bulunamadi.';
    END IF;
    IF v_durum NOT IN ('BEKLIYOR', 'KISMI') THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Sadece BEKLIYOR veya KISMI talepler eslestirilebilir.';
    END IF;

    SET v_bitti = FALSE;
    OPEN cur;
    dongu: LOOP
        IF v_eksik <= 0 THEN LEAVE dongu; END IF;
        FETCH cur INTO v_bagis, v_kalan;
        IF v_bitti THEN LEAVE dongu; END IF;
        SET v_ver = LEAST(v_kalan, v_eksik);
        INSERT INTO teslimat (talep_id, bagis_id, miktar, durum) VALUES (p_talep_id, v_bagis, v_ver, 'YOLDA');
        UPDATE bagis SET kalan_miktar = kalan_miktar - v_ver WHERE bagis_id = v_bagis;
        SET v_eksik = v_eksik - v_ver, p_verilen = p_verilen + v_ver;
    END LOOP;
    CLOSE cur;

    UPDATE ihtiyac_talebi
       SET karsilanan_miktar = karsilanan_miktar + p_verilen,
           durum = CASE WHEN karsilanan_miktar >= miktar THEN 'KARSILANDI'
                        WHEN karsilanan_miktar > 0 THEN 'KISMI' ELSE durum END
     WHERE talep_id = p_talep_id;
    COMMIT;
END$$

-- ---------------------------------------------------------------------
-- 10) TOPLU EŞLEŞTİR: en acil p_adet talep (afet talepleri skor gereği önde)
-- ---------------------------------------------------------------------
CREATE PROCEDURE sp_toplu_eslestir(
    IN  p_adet           INT,
    OUT p_islenen        INT,
    OUT p_karsilanan     INT,
    OUT p_toplam_verilen INT
)
BEGIN
    DECLARE v_talep INT UNSIGNED;
    DECLARE v_ver   INT;
    DECLARE v_bitti BOOLEAN DEFAULT FALSE;
    DECLARE cur CURSOR FOR
        SELECT talep_id FROM v_acil_talepler
         ORDER BY aciliyet_skoru DESC, bekleme_saat DESC
         LIMIT p_adet;
    DECLARE CONTINUE HANDLER FOR NOT FOUND SET v_bitti = TRUE;

    SET p_islenen = 0, p_karsilanan = 0, p_toplam_verilen = 0;
    OPEN cur;
    dongu: LOOP
        FETCH cur INTO v_talep;
        IF v_bitti THEN LEAVE dongu; END IF;
        CALL sp_talep_eslestir(v_talep, v_ver);
        SET v_bitti = FALSE;
        SET p_islenen = p_islenen + 1, p_toplam_verilen = p_toplam_verilen + v_ver;
        IF v_ver > 0 THEN SET p_karsilanan = p_karsilanan + 1; END IF;
    END LOOP;
    CLOSE cur;
END$$

-- ---------------------------------------------------------------------
-- 11) GÖNÜLLÜ GÖREV ATA
--     Sağlık, arama-kurtarma, psikososyal görevlere sadece o uzmanlık;
--     dağıtım, yemek, lojistikte uzman yoksa GENEL gönüllü atanabilir.
-- ---------------------------------------------------------------------
CREATE PROCEDURE sp_gonullu_gorev_ata(
    IN  p_afet_id    INT UNSIGNED,
    IN  p_alan_id    INT UNSIGNED,
    IN  p_gorev_turu VARCHAR(20),
    OUT p_gonullu_id INT UNSIGNED,
    OUT p_gorev_id   INT UNSIGNED
)
BEGIN
    DECLARE v_uzm VARCHAR(20);
    DECLARE v_genel BOOLEAN;
    SET p_gonullu_id = NULL, p_gorev_id = NULL;

    SET v_uzm = CASE p_gorev_turu
        WHEN 'SAGLIK' THEN 'SAGLIK' WHEN 'ARAMA_KURTARMA' THEN 'ARAMA_KURTARMA'
        WHEN 'PSIKOSOSYAL' THEN 'PSIKOLOG' WHEN 'LOJISTIK' THEN 'SOFOR'
        WHEN 'YEMEK' THEN 'ASCI' WHEN 'DAGITIM' THEN 'GENEL' END;
    IF v_uzm IS NULL THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Gecersiz gorev turu.';
    END IF;
    IF p_afet_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM afet_olayi WHERE afet_id = p_afet_id AND durum = 'AKTIF') THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Gorev sadece aktif bir afete atanabilir.';
    END IF;
    SET v_genel = p_gorev_turu IN ('DAGITIM', 'YEMEK', 'LOJISTIK');

    SELECT g.gonullu_id INTO p_gonullu_id
      FROM gonullu g
      LEFT JOIN gorev gr ON gr.gonullu_id = g.gonullu_id AND gr.durum IN ('ATANDI', 'DEVAM')
     WHERE g.aktif AND (g.uzmanlik = v_uzm OR (v_genel AND g.uzmanlik = 'GENEL'))
     GROUP BY g.gonullu_id, g.uzmanlik
     ORDER BY (g.uzmanlik = v_uzm) DESC, COUNT(gr.gorev_id), g.gonullu_id
     LIMIT 1;

    IF p_gonullu_id IS NULL THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Uygun aktif gonullu bulunamadi.';
    END IF;

    INSERT INTO gorev (gonullu_id, afet_id, alan_id, gorev_turu, durum)
    VALUES (p_gonullu_id, p_afet_id, p_alan_id, p_gorev_turu, 'ATANDI');
    SET p_gorev_id = LAST_INSERT_ID();
END$$

DELIMITER ;

-- =====================================================================
--  TEST / DEMO
-- =====================================================================
-- (a) Bereket Market'e (1 numaralı işletme) süt girişi, sonra satış
CALL sp_stok_girisi(1, 12, 40, CURDATE() + INTERVAL 7 DAY, 31.50, @parti);
CALL sp_satis_yap(1, 12, 5, @satilan);
SELECT @parti AS yeni_parti, @satilan AS satilan, fn_stok_miktari(1, 12) AS sut_stogu;

-- (b) Bir kullanıcı 2 süt askıya bırakır, ihtiyaç sahibi kodla teslim alır
CALL sp_askiya_birak(1, 12, 2, 10, @askida);
CALL sp_askidan_teslim_al(@askida, 25, 1, @kod);
SELECT @askida AS askida_id, @kod AS teslim_kodu;
SELECT askida_id, adet, kalan_adet, durum FROM askida_urun WHERE askida_id = @askida;

-- (c) 2 numaralı işletmenin SKT'si 3 gün içinde dolacak stoğunu bağışa dönüştür
CALL sp_skt_bagisa_donustur(2, 3, @donusen);
SELECT @donusen AS bagisa_donusen_birim;

-- (d) En acil talebi eşleştir, sonra 20 talebi toplu eşleştir
SET @talep := (SELECT talep_id FROM v_acil_talepler ORDER BY aciliyet_skoru DESC, bekleme_saat DESC LIMIT 1);
CALL sp_talep_eslestir(@talep, @verilen);
SELECT @talep AS talep_id, @verilen AS verilen;
CALL sp_toplu_eslestir(20, @i, @k, @t);
SELECT @i AS islenen, @k AS eslesen, @t AS toplam_birim;

-- (e) Aktif afete (Malatya) sağlık görevi
CALL sp_gonullu_gorev_ata(2, NULL, 'SAGLIK', @gon, @gor);
SELECT @gon AS gonullu, @gor AS gorev;

-- (f) Dolu alana barınma kaydı -> aynı ilçede boş alana yönlendirme
SET @dolu := (SELECT alan_id FROM v_alan_doluluk ORDER BY doluluk_yuzde DESC LIMIT 1);
SET @kisi := (SELECT k.kullanici_id FROM kullanici k JOIN ilce ic ON ic.ilce_id = k.ilce_id
               WHERE ic.il_id = 44 AND k.kullanici_id NOT IN (SELECT kullanici_id FROM barinma WHERE afet_id = 2) LIMIT 1);
CALL sp_barinma_kaydet(2, @kisi, @dolu, @mesaj);
SELECT @mesaj AS mesaj;
