-- =====================================================================
--  Birİz - 04_viewler.sql : View'lar (10 adet; +6 satır bazlı view 07'de)
-- =====================================================================
--  Günlük mod
--   1) v_isletme_stok        : işletme x ürün kullanılabilir stok, en yakın SKT
--   2) v_skt_yaklasan        : SKT'sine 3 gün veya daha az kalan stoklar
--   3) v_askidaki_urunler    : şu an askıda bekleyen ürünler (bağışçı gizli)
--   4) v_isletme_dayanisma   : işletme başına son 30 gün askı / bağış / fire
--   5) v_ilce_dayanisma      : ilçe bazında askı, teslim, talep karşılanma
--  Afet modu
--   6) v_aktif_afetler       : aktif afetlerin özet durumu
--   7) v_alan_doluluk        : aktif afet bölgelerindeki toplanma alanları
--   8) v_acil_talepler       : bekleyen talepler, aciliyet skoruna göre
--  10) v_afet_bagislari      : her afete hangi işletme / kişiden ne bağış geldi
--  Maskeleme
--   9) v_kullanici_maskeli   : kişisel veriler maskeli kullanıcı listesi
-- =====================================================================
USE biriz;

-- 1) İşletme stok durumu
CREATE OR REPLACE VIEW v_isletme_stok AS
SELECT i.isletme_id,
       i.isletme_adi,
       i.isletme_turu,
       u.urun_id,
       u.urun_adi,
       k.kategori_adi,
       u.birim,
       SUM(p.kalan_miktar)                         AS stok,
       MIN(p.skt)                                  AS en_yakin_skt,
       fn_skt_kalan_gun(MIN(p.skt))                AS skt_kalan_gun,
       CASE WHEN SUM(p.kalan_miktar) < 10 THEN 'KRITIK'
            WHEN SUM(p.kalan_miktar) < 30 THEN 'AZ'
            ELSE 'YETERLI' END                     AS stok_durumu
  FROM stok_parti p
  JOIN isletme       i ON i.isletme_id  = p.isletme_id
  JOIN urun          u ON u.urun_id     = p.urun_id
  JOIN urun_kategori k ON k.kategori_id = u.kategori_id
 WHERE p.kalan_miktar > 0
   AND (p.skt IS NULL OR p.skt >= CURDATE())
 GROUP BY i.isletme_id, i.isletme_adi, i.isletme_turu, u.urun_id, u.urun_adi, k.kategori_adi, u.birim;

-- 2) SKT'si yaklaşan stoklar (israf olmadan askıya / bağışa dönüştürülebilir)
CREATE OR REPLACE VIEW v_skt_yaklasan AS
SELECT p.parti_id,
       i.isletme_id,
       i.isletme_adi,
       u.urun_adi,
       p.kalan_miktar,
       u.birim,
       p.skt,
       fn_skt_kalan_gun(p.skt)                     AS kalan_gun
  FROM stok_parti p
  JOIN isletme i ON i.isletme_id = p.isletme_id
  JOIN urun    u ON u.urun_id    = p.urun_id
 WHERE p.kalan_miktar > 0
   AND p.skt BETWEEN CURDATE() AND CURDATE() + INTERVAL 3 DAY;

-- 3) Askıdaki ürünler: kim bıraktığı GÖSTERİLMEZ ("veren el alan eli görmez")
CREATE OR REPLACE VIEW v_askidaki_urunler AS
SELECT a.askida_id,
       il.il_adi,
       ic.ilce_adi,
       i.isletme_adi,
       i.isletme_turu,
       u.urun_adi,
       a.kalan_adet,
       a.son_gecerlilik,
       a.kaynak,
       a.birakma_tarihi
  FROM askida_urun a
  JOIN isletme i  ON i.isletme_id = a.isletme_id
  JOIN ilce    ic ON ic.ilce_id   = i.ilce_id
  JOIN il         ON il.il_id     = ic.il_id
  JOIN urun    u  ON u.urun_id    = a.urun_id
 WHERE a.durum = 'ASKIDA'
   AND a.kalan_adet > 0
   AND (a.son_gecerlilik IS NULL OR a.son_gecerlilik >= CURDATE());

-- 4) İşletme dayanışma karnesi (son 30 gün)
CREATE OR REPLACE VIEW v_isletme_dayanisma AS
SELECT i.isletme_id,
       i.isletme_adi,
       i.isletme_turu,
       ic.ilce_adi,
       COALESCE(SUM(CASE WHEN h.hareket_turu = 'SATIS'  THEN h.miktar END), 0) AS satis,
       COALESCE(SUM(CASE WHEN h.hareket_turu = 'ASKIYA' THEN h.miktar END), 0) AS askiya,
       COALESCE(SUM(CASE WHEN h.hareket_turu = 'BAGIS'  THEN h.miktar END), 0) AS bagis,
       COALESCE(SUM(CASE WHEN h.hareket_turu = 'FIRE'   THEN h.miktar END), 0) AS fire,
       fn_isletme_dayanisma_puani(i.isletme_id)                                AS dayanisma_puani
  FROM isletme i
  JOIN ilce ic ON ic.ilce_id = i.ilce_id
  LEFT JOIN stok_parti p    ON p.isletme_id = i.isletme_id
  LEFT JOIN stok_hareketi h ON h.parti_id = p.parti_id
                           AND h.hareket_tarihi >= NOW() - INTERVAL 30 DAY
 GROUP BY i.isletme_id, i.isletme_adi, i.isletme_turu, ic.ilce_adi;

-- 5) İlçe bazında dayanışma
CREATE OR REPLACE VIEW v_ilce_dayanisma AS
SELECT il.il_adi,
       ic.ilce_adi,
       (SELECT COUNT(*) FROM isletme i WHERE i.ilce_id = ic.ilce_id)                      AS isletme_sayisi,
       (SELECT COALESCE(SUM(a.adet), 0) FROM askida_urun a
          JOIN isletme i ON i.isletme_id = a.isletme_id WHERE i.ilce_id = ic.ilce_id)     AS askiya_birakilan,
       (SELECT COALESCE(SUM(t.adet), 0) FROM askida_teslim t
          JOIN askida_urun a ON a.askida_id = t.askida_id
          JOIN isletme i ON i.isletme_id = a.isletme_id WHERE i.ilce_id = ic.ilce_id)     AS askidan_teslim,
       (SELECT COUNT(*) FROM ihtiyac_talebi t
          JOIN kullanici k ON k.kullanici_id = t.kullanici_id
         WHERE k.ilce_id = ic.ilce_id AND t.talep_turu = 'GUNLUK')                         AS gunluk_talep,
       (SELECT ROUND(100 * SUM(t.durum = 'KARSILANDI') / NULLIF(SUM(t.durum <> 'IPTAL'), 0), 1)
          FROM ihtiyac_talebi t JOIN kullanici k ON k.kullanici_id = t.kullanici_id
         WHERE k.ilce_id = ic.ilce_id AND t.talep_turu = 'GUNLUK')                         AS karsilanma_orani
  FROM ilce ic
  JOIN il ON il.il_id = ic.il_id;

-- 6) Aktif afetler
CREATE OR REPLACE VIEW v_aktif_afetler AS
SELECT a.afet_id,
       a.afet_turu,
       a.afet_adi,
       il.il_adi,
       TIMESTAMPDIFF(DAY, a.baslangic, NOW())                                              AS gecen_gun,
       (SELECT COUNT(*) FROM afet_bolge b WHERE b.afet_id = a.afet_id)                     AS etkilenen_ilce,
       (SELECT COUNT(*) FROM barinma br WHERE br.afet_id = a.afet_id AND br.cikis_tarihi IS NULL) AS barinan_kisi,
       (SELECT COUNT(*) FROM ihtiyac_talebi t WHERE t.afet_id = a.afet_id
           AND t.durum IN ('BEKLIYOR','KISMI'))                                            AS bekleyen_talep,
       (SELECT COUNT(*) FROM ihtiyac_talebi t WHERE t.afet_id = a.afet_id
           AND t.durum = 'KARSILANDI')                                                     AS karsilanan_talep,
       (SELECT COALESCE(SUM(b.kalan_miktar), 0) FROM bagis b WHERE b.afet_id = a.afet_id)  AS bagis_stogu
  FROM afet_olayi a
  JOIN il ON il.il_id = a.il_id
 WHERE a.durum = 'AKTIF';

-- 7) Aktif afet bölgelerindeki toplanma alanları
CREATE OR REPLACE VIEW v_alan_doluluk AS
SELECT a.afet_id,
       ta.alan_id,
       ic.ilce_adi,
       ta.alan_adi,
       ta.kapasite,
       COUNT(br.barinma_id)                        AS mevcut_kisi,
       ta.kapasite - COUNT(br.barinma_id)          AS bos_yer,
       fn_alan_doluluk_orani(ta.alan_id)           AS doluluk_yuzde,
       CASE WHEN ta.durum = 'KAPALI'                        THEN 'KAPALI'
            WHEN COUNT(br.barinma_id) >= ta.kapasite        THEN 'DOLU'
            WHEN COUNT(br.barinma_id) >= ta.kapasite * 0.9  THEN 'KRITIK'
            WHEN COUNT(br.barinma_id) >= ta.kapasite * 0.7  THEN 'YOGUN'
            ELSE 'MUSAIT' END                      AS doluluk_durumu
  FROM afet_olayi a
  JOIN afet_bolge     ab ON ab.afet_id  = a.afet_id
  JOIN toplanma_alani ta ON ta.ilce_id  = ab.ilce_id
  JOIN ilce           ic ON ic.ilce_id  = ta.ilce_id
  LEFT JOIN barinma   br ON br.alan_id  = ta.alan_id
                        AND br.afet_id  = a.afet_id
                        AND br.cikis_tarihi IS NULL
 WHERE a.durum = 'AKTIF'
 GROUP BY a.afet_id, ta.alan_id, ic.ilce_adi, ta.alan_adi, ta.kapasite, ta.durum;

-- 8) Acil talepler (günlük + afet, aciliyet skoruyla; kişisel veri yok)
CREATE OR REPLACE VIEW v_acil_talepler AS
SELECT t.talep_id,
       fn_aciliyet_skoru(t.talep_id)               AS aciliyet_skoru,
       t.talep_turu,
       il.il_adi,
       ic.ilce_adi,
       u.urun_adi,
       kt.kategori_adi,
       t.miktar - t.karsilanan_miktar              AS eksik_miktar,
       u.birim,
       t.durum,
       TIMESTAMPDIFF(HOUR, t.talep_tarihi, NOW())  AS bekleme_saat,
       k.ozel_durum
  FROM ihtiyac_talebi t
  JOIN kullanici     k  ON k.kullanici_id = t.kullanici_id
  JOIN ilce          ic ON ic.ilce_id     = k.ilce_id
  JOIN il               ON il.il_id       = ic.il_id
  JOIN urun          u  ON u.urun_id      = t.urun_id
  JOIN urun_kategori kt ON kt.kategori_id = u.kategori_id
 WHERE t.durum IN ('BEKLIYOR', 'KISMI');

-- 9) Maskeli kullanıcı listesi (işletme çalışanı ve saha ekipleri bunu görür)
CREATE OR REPLACE VIEW v_kullanici_maskeli AS
SELECT k.kullanici_id,
       fn_maskele_ad(k.ad)                         AS ad,
       fn_maskele_ad(k.soyad)                      AS soyad,
       fn_maskele_tc(k.tc_kimlik)                  AS tc_kimlik,
       fn_maskele_telefon(k.telefon)               AS telefon,
       fn_yas(k.dogum_tarihi)                      AS yas,
       k.cinsiyet,
       CASE WHEN k.ozel_durum = 'YOK' THEN 'HAYIR' ELSE 'EVET' END AS ozel_durum_var,
       il.il_adi,
       ic.ilce_adi
  FROM kullanici k
  JOIN ilce ic ON ic.ilce_id = k.ilce_id
  JOIN il      ON il.il_id   = ic.il_id;

-- 10) Afete gelen bağışlar: hangi işletmeden (ya da bireysel) ne geldi, ne kadarı dağıtıldı.
--     Bireysel bağışçının kimliği gösterilmez.
CREATE OR REPLACE VIEW v_afet_bagislari AS
SELECT b.bagis_id,
       b.afet_id,
       a.afet_adi,
       b.bagis_tarihi,
       CASE WHEN b.kaynak_turu = 'ISLETME' THEN i.isletme_adi ELSE 'Bireysel bağışçı' END AS bagisci,
       u.urun_adi,
       b.miktar,
       b.miktar - b.kalan_miktar                   AS dagitilan,
       b.kalan_miktar,
       u.birim,
       b.skt
  FROM bagis b
  JOIN afet_olayi   a ON a.afet_id    = b.afet_id
  JOIN urun         u ON u.urun_id    = b.urun_id
  LEFT JOIN isletme i ON i.isletme_id = b.isletme_id;

-- =====================================================================
--  TEST
-- =====================================================================
SELECT * FROM v_isletme_stok       WHERE stok_durumu = 'KRITIK' LIMIT 5;
SELECT * FROM v_skt_yaklasan       ORDER BY kalan_gun LIMIT 5;
SELECT * FROM v_askidaki_urunler   LIMIT 5;
SELECT * FROM v_isletme_dayanisma  ORDER BY dayanisma_puani DESC LIMIT 5;
SELECT * FROM v_ilce_dayanisma     ORDER BY askiya_birakilan DESC LIMIT 5;
SELECT * FROM v_aktif_afetler;
SELECT * FROM v_alan_doluluk       ORDER BY doluluk_yuzde DESC LIMIT 5;
SELECT * FROM v_acil_talepler      ORDER BY aciliyet_skoru DESC, bekleme_saat DESC LIMIT 5;
SELECT * FROM v_kullanici_maskeli  LIMIT 5;
SELECT * FROM v_afet_bagislari     ORDER BY bagis_tarihi DESC LIMIT 5;
