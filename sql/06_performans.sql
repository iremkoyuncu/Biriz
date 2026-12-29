-- =====================================================================
--  Birİz - 06_performans.sql : Sorgu performansı stratejileri
-- =====================================================================
--  Stratejiler:
--   1) Doğru veri tipleri       : CHAR(11) TC, CHAR(13) barkod, ENUM durumlar, UNSIGNED anahtarlar
--   2) Otomatik indexler        : PK, FK ve UNIQUE kolonlar
--   3) Bileşik (composite) index: filtre + sıralama kolonları birlikte (FEFO sorgusu)
--   4) Kapsayan (covering) index: sorgu tabloya gitmeden index'ten cevaplanır
--   5) Sargable sorgu           : index'li kolonu fonksiyon içine almamak
--   6) ANALYZE TABLE            : optimizer istatistikleri
--   7) EXPLAIN / EXPLAIN ANALYZE: önce / sonra ölçümü
--
--  EXPLAIN okuma: type=ALL tam tarama (kötü), ref/range index (iyi),
--  rows = taranacak satır tahmini, Using filesort = ayrıca sıralama,
--  Using index = covering index (tabloya gidilmedi).
-- =====================================================================
USE biriz;

DROP PROCEDURE IF EXISTS _index_sil;
DROP PROCEDURE IF EXISTS _index_ekle_yoksa;
DELIMITER $$
CREATE PROCEDURE _index_sil(IN p_tablo VARCHAR(64), IN p_index VARCHAR(64))
BEGIN
    IF EXISTS (SELECT 1 FROM information_schema.statistics
                WHERE table_schema = DATABASE() AND table_name = p_tablo AND index_name = p_index) THEN
        SET @sql = CONCAT('DROP INDEX ', p_index, ' ON ', p_tablo);
        PREPARE st FROM @sql; EXECUTE st; DEALLOCATE PREPARE st;
    END IF;
END$$
-- Bileşik index'in ilk kolonu FK ise MySQL, FK için açtığı tek kolonlu index'i kaldırır;
-- bileşik index silinmeden önce FK index'i geri eklenir (script tekrar çalıştırılabilsin).
CREATE PROCEDURE _index_ekle_yoksa(IN p_tablo VARCHAR(64), IN p_index VARCHAR(64), IN p_kolon VARCHAR(64))
BEGIN
    IF NOT EXISTS (SELECT 1 FROM information_schema.statistics
                    WHERE table_schema = DATABASE() AND table_name = p_tablo AND index_name = p_index) THEN
        SET @sql = CONCAT('CREATE INDEX ', p_index, ' ON ', p_tablo, ' (', p_kolon, ')');
        PREPARE st FROM @sql; EXECUTE st; DEALLOCATE PREPARE st;
    END IF;
END$$
DELIMITER ;

CALL _index_ekle_yoksa('stok_parti', 'fk_parti_isletme', 'isletme_id');
CALL _index_ekle_yoksa('barinma',    'fk_barinma_alan',  'alan_id');
CALL _index_sil('stok_parti',     'idx_parti_fefo');
CALL _index_sil('stok_parti',     'idx_parti_skt');
CALL _index_sil('stok_hareketi',  'idx_hareket_tur_tarih');
CALL _index_sil('ihtiyac_talebi', 'idx_talep_durum_tarih');
CALL _index_sil('kullanici',      'idx_kullanici_soyad_ad');
CALL _index_sil('barinma',        'idx_barinma_alan_cikis');
ANALYZE TABLE stok_parti, stok_hareketi, ihtiyac_talebi, kullanici, barinma;

-- =====================================================================
--  BÖLÜM A : INDEX OLMADAN
-- =====================================================================
-- A1) FEFO: bir işletmenin bir ürününün partileri, SKT sırasıyla (satış / askı prosedürleri)
EXPLAIN SELECT parti_id, kalan_miktar FROM stok_parti
 WHERE isletme_id = 1 AND urun_id = 12 AND kalan_miktar > 0 ORDER BY skt;

-- A2) SKT'si 3 gün içinde dolacak stoklar (v_skt_yaklasan)
EXPLAIN SELECT parti_id, isletme_id, urun_id, kalan_miktar FROM stok_parti
 WHERE skt BETWEEN CURDATE() AND CURDATE() + INTERVAL 3 DAY AND kalan_miktar > 0;

-- A3) Son 30 günün fire toplamı (dayanışma puanı)
EXPLAIN SELECT SUM(miktar) FROM stok_hareketi
 WHERE hareket_turu = 'FIRE' AND hareket_tarihi >= NOW() - INTERVAL 30 DAY;

-- A4) Bekleyen talepler, en eskiden yeniye
EXPLAIN SELECT talep_id, urun_id, miktar FROM ihtiyac_talebi
 WHERE durum = 'BEKLIYOR' ORDER BY talep_tarihi LIMIT 50;

-- A5) İsimle kullanıcı arama
EXPLAIN SELECT kullanici_id, ad, soyad FROM kullanici WHERE soyad = 'Kaya' AND ad = 'Ahmet';

-- A6) Bir toplanma alanında şu an barınan kişi sayısı (kapasite trigger'ı)
EXPLAIN SELECT COUNT(*) FROM barinma WHERE alan_id = 3 AND cikis_tarihi IS NULL;

EXPLAIN ANALYZE SELECT SUM(miktar) FROM stok_hareketi
 WHERE hareket_turu = 'FIRE' AND hareket_tarihi >= NOW() - INTERVAL 30 DAY;

-- =====================================================================
--  BÖLÜM B : INDEXLER
-- =====================================================================
CREATE INDEX idx_parti_fefo          ON stok_parti (isletme_id, urun_id, skt);      -- filtre + sıralama
CREATE INDEX idx_parti_skt           ON stok_parti (skt);
CREATE INDEX idx_hareket_tur_tarih   ON stok_hareketi (hareket_turu, hareket_tarihi, miktar);  -- covering
CREATE INDEX idx_talep_durum_tarih   ON ihtiyac_talebi (durum, talep_tarihi);
CREATE INDEX idx_kullanici_soyad_ad  ON kullanici (soyad, ad);
CREATE INDEX idx_barinma_alan_cikis  ON barinma (alan_id, cikis_tarihi);           -- covering
ANALYZE TABLE stok_parti, stok_hareketi, ihtiyac_talebi, kullanici, barinma;

-- =====================================================================
--  BÖLÜM C : INDEX İLE (aynı sorgular)
-- =====================================================================
EXPLAIN SELECT parti_id, kalan_miktar FROM stok_parti
 WHERE isletme_id = 1 AND urun_id = 12 AND kalan_miktar > 0 ORDER BY skt;
EXPLAIN SELECT parti_id, isletme_id, urun_id, kalan_miktar FROM stok_parti
 WHERE skt BETWEEN CURDATE() AND CURDATE() + INTERVAL 3 DAY AND kalan_miktar > 0;
EXPLAIN SELECT SUM(miktar) FROM stok_hareketi
 WHERE hareket_turu = 'FIRE' AND hareket_tarihi >= NOW() - INTERVAL 30 DAY;
EXPLAIN SELECT talep_id, urun_id, miktar FROM ihtiyac_talebi
 WHERE durum = 'BEKLIYOR' ORDER BY talep_tarihi LIMIT 50;
EXPLAIN SELECT kullanici_id, ad, soyad FROM kullanici WHERE soyad = 'Kaya' AND ad = 'Ahmet';
EXPLAIN SELECT COUNT(*) FROM barinma WHERE alan_id = 3 AND cikis_tarihi IS NULL;

EXPLAIN ANALYZE SELECT SUM(miktar) FROM stok_hareketi
 WHERE hareket_turu = 'FIRE' AND hareket_tarihi >= NOW() - INTERVAL 30 DAY;

-- =====================================================================
--  BÖLÜM D : SARGABLE SORGU - "Bugünkü satışlar"
-- =====================================================================
-- KÖTÜ: tarih kolonu DATE() içinde -> index'in tarih kısmı kullanılamaz
EXPLAIN SELECT SUM(miktar) FROM stok_hareketi
 WHERE hareket_turu = 'SATIS' AND DATE(hareket_tarihi) = CURDATE();
-- İYİ: aynı koşul aralık olarak
EXPLAIN SELECT SUM(miktar) FROM stok_hareketi
 WHERE hareket_turu = 'SATIS' AND hareket_tarihi >= CURDATE() AND hareket_tarihi < CURDATE() + INTERVAL 1 DAY;

-- Özet: tüm indexler
SELECT table_name, index_name, GROUP_CONCAT(column_name ORDER BY seq_in_index) AS kolonlar,
       IF(non_unique = 0, 'UNIQUE', '') AS tekil
  FROM information_schema.statistics
 WHERE table_schema = 'biriz'
 GROUP BY table_name, index_name, non_unique
 ORDER BY table_name, index_name;

DROP PROCEDURE IF EXISTS _index_sil;
DROP PROCEDURE IF EXISTS _index_ekle_yoksa;
