-- =====================================================================
--  Birİz - Dayanışma ve Stok Yönetim Platformu
--  01_tablolar.sql : Veritabanı, tablolar, kısıtlar (constraint), trigger'lar
--  MySQL 8.0
-- =====================================================================
--  Birİz iki modda çalışır:
--   * Günlük mod : İşletmeler (market, fırın, eczane) stoklarını yönetir,
--                  kullanıcılar ürünleri "askıya" bırakır, ihtiyaç sahipleri
--                  kimlikleri gizli kalarak teslim alır, SKT'si yaklaşan
--                  ürünler israf edilmeden bağışa dönüşür.
--   * Afet modu  : Bir ilde afet olayı başlatılınca toplanma alanları,
--                  aciliyet skoruna göre ihtiyaç eşleştirme ve gönüllü
--                  görevleri devreye girer; işletme stokları afet bölgesine
--                  bağış olarak yönlendirilebilir.
--
--  Kısıt türleri: PRIMARY KEY, FOREIGN KEY, UNIQUE, CHECK, NOT NULL/DEFAULT
--  + TRIGGER (CHECK ile yazılamayan iş kuralları)
--
--  Not: MySQL, CHECK içinde kullanılan kolonlardaki yabancı anahtarlarda
--  ON UPDATE / ON DELETE eylemine izin vermez. Bu kolonlarda FK varsayılan
--  (RESTRICT) davranışla tanımlanmıştır.
-- =====================================================================

DROP DATABASE IF EXISTS biriz;
CREATE DATABASE biriz
  CHARACTER SET utf8mb4
  COLLATE utf8mb4_turkish_ci;
USE biriz;

-- =====================================================================
--  KONUM
-- =====================================================================
CREATE TABLE il (
    il_id   SMALLINT UNSIGNED NOT NULL,            -- plaka kodu
    il_adi  VARCHAR(50)       NOT NULL,
    CONSTRAINT pk_il        PRIMARY KEY (il_id),
    CONSTRAINT uq_il_adi    UNIQUE (il_adi),
    CONSTRAINT ck_il_plaka  CHECK (il_id BETWEEN 1 AND 81)
) ENGINE=InnoDB;

CREATE TABLE ilce (
    ilce_id   INT UNSIGNED      NOT NULL AUTO_INCREMENT,
    il_id     SMALLINT UNSIGNED NOT NULL,
    ilce_adi  VARCHAR(50)       NOT NULL,
    CONSTRAINT pk_ilce     PRIMARY KEY (ilce_id),
    CONSTRAINT uq_ilce_il  UNIQUE (il_id, ilce_adi),
    CONSTRAINT fk_ilce_il  FOREIGN KEY (il_id) REFERENCES il(il_id)
        ON UPDATE CASCADE ON DELETE RESTRICT
) ENGINE=InnoDB;

-- =====================================================================
--  KİŞİLER VE İŞLETMELER
-- =====================================================================
CREATE TABLE kullanici (
    kullanici_id  INT UNSIGNED  NOT NULL AUTO_INCREMENT,
    tc_kimlik     CHAR(11)      NOT NULL,
    ad            VARCHAR(50)   NOT NULL,
    soyad         VARCHAR(50)   NOT NULL,
    dogum_tarihi  DATE          NOT NULL,
    cinsiyet      ENUM('K','E') NOT NULL,
    telefon       VARCHAR(15)   NULL,
    eposta        VARCHAR(100)  NULL,
    ilce_id       INT UNSIGNED  NOT NULL,
    ozel_durum    ENUM('YOK','HAMILE','ENGELLI','KRONIK_HASTA','YARALI')
                  NOT NULL DEFAULT 'YOK',
    kayit_tarihi  DATETIME      NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT pk_kullanici       PRIMARY KEY (kullanici_id),
    CONSTRAINT uq_kullanici_tc    UNIQUE (tc_kimlik),
    CONSTRAINT uq_kullanici_eposta UNIQUE (eposta),
    CONSTRAINT fk_kullanici_ilce  FOREIGN KEY (ilce_id) REFERENCES ilce(ilce_id)
        ON UPDATE CASCADE ON DELETE RESTRICT,
    CONSTRAINT ck_kullanici_tc    CHECK (tc_kimlik REGEXP '^[1-9][0-9]{10}$'),
    CONSTRAINT ck_kullanici_tel   CHECK (telefon IS NULL OR telefon REGEXP '^0[0-9]{10}$'),
    CONSTRAINT ck_kullanici_eposta CHECK (eposta IS NULL OR eposta LIKE '%_@_%._%')
) ENGINE=InnoDB;

CREATE TABLE isletme (
    isletme_id    INT UNSIGNED  NOT NULL AUTO_INCREMENT,
    isletme_turu  ENUM('MARKET','FIRIN','ECZANE') NOT NULL,
    isletme_adi   VARCHAR(120)  NOT NULL,
    vergi_no      CHAR(10)      NOT NULL,
    ilce_id       INT UNSIGNED  NOT NULL,
    adres         VARCHAR(255)  NOT NULL,
    telefon       VARCHAR(15)   NOT NULL,
    db_kullanici  VARCHAR(32)   NULL,        -- satır bazlı yetki: işletmenin MySQL hesabı
    aktif         BOOLEAN       NOT NULL DEFAULT TRUE,
    kayit_tarihi  DATETIME      NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT pk_isletme            PRIMARY KEY (isletme_id),
    CONSTRAINT uq_isletme_vergi      UNIQUE (vergi_no),
    CONSTRAINT uq_isletme_dbkullanici UNIQUE (db_kullanici),
    CONSTRAINT fk_isletme_ilce       FOREIGN KEY (ilce_id) REFERENCES ilce(ilce_id)
        ON UPDATE CASCADE ON DELETE RESTRICT,
    CONSTRAINT ck_isletme_vergi      CHECK (vergi_no REGEXP '^[0-9]{10}$'),
    CONSTRAINT ck_isletme_tel        CHECK (telefon REGEXP '^0[0-9]{10}$')
) ENGINE=InnoDB;

CREATE TABLE gonullu (
    gonullu_id    INT UNSIGNED NOT NULL AUTO_INCREMENT,
    kullanici_id  INT UNSIGNED NOT NULL,       -- her gönüllü aynı zamanda bir kullanıcıdır (1:1)
    uzmanlik      ENUM('SAGLIK','SOFOR','ASCI','ARAMA_KURTARMA','PSIKOLOG','GENEL')
                  NOT NULL DEFAULT 'GENEL',
    aktif         BOOLEAN      NOT NULL DEFAULT TRUE,
    db_kullanici  VARCHAR(32)  NULL,           -- satır bazlı yetki: gönüllünün MySQL hesabı
    kayit_tarihi  DATETIME     NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT pk_gonullu             PRIMARY KEY (gonullu_id),
    CONSTRAINT uq_gonullu_kullanici   UNIQUE (kullanici_id),
    CONSTRAINT uq_gonullu_dbkullanici UNIQUE (db_kullanici),
    CONSTRAINT fk_gonullu_kullanici   FOREIGN KEY (kullanici_id) REFERENCES kullanici(kullanici_id)
        ON UPDATE CASCADE ON DELETE CASCADE
) ENGINE=InnoDB;

-- =====================================================================
--  ÜRÜN VE STOK
-- =====================================================================
CREATE TABLE urun_kategori (
    kategori_id    TINYINT UNSIGNED NOT NULL AUTO_INCREMENT,
    kategori_adi   VARCHAR(50)      NOT NULL,
    oncelik_puani  TINYINT UNSIGNED NOT NULL,   -- aciliyet skorunda kullanılır (en fazla 35)
    CONSTRAINT pk_kategori      PRIMARY KEY (kategori_id),
    CONSTRAINT uq_kategori_adi  UNIQUE (kategori_adi),
    CONSTRAINT ck_kategori_puan CHECK (oncelik_puani BETWEEN 1 AND 35)
) ENGINE=InnoDB;

CREATE TABLE urun (
    urun_id      INT UNSIGNED     NOT NULL AUTO_INCREMENT,
    kategori_id  TINYINT UNSIGNED NOT NULL,
    urun_adi     VARCHAR(100)     NOT NULL,
    barkod       CHAR(13)         NOT NULL,
    birim        ENUM('ADET','PAKET','KOLI','LITRE','KG') NOT NULL DEFAULT 'ADET',
    birim_fiyat  DECIMAL(10,2)    NOT NULL,
    skt_takibi   BOOLEAN          NOT NULL DEFAULT TRUE,   -- son kullanma tarihi olan ürün mü?
    CONSTRAINT pk_urun          PRIMARY KEY (urun_id),
    CONSTRAINT uq_urun_adi      UNIQUE (urun_adi),
    CONSTRAINT uq_urun_barkod   UNIQUE (barkod),
    CONSTRAINT fk_urun_kategori FOREIGN KEY (kategori_id) REFERENCES urun_kategori(kategori_id)
        ON UPDATE CASCADE ON DELETE RESTRICT,
    CONSTRAINT ck_urun_barkod   CHECK (barkod REGEXP '^[0-9]{13}$'),
    CONSTRAINT ck_urun_fiyat    CHECK (birim_fiyat > 0)
) ENGINE=InnoDB;

-- Her stok girişi bir "parti"dir; aynı ürünün farklı SKT'li partileri ayrı tutulur (FEFO için)
CREATE TABLE stok_parti (
    parti_id      INT UNSIGNED  NOT NULL AUTO_INCREMENT,
    isletme_id    INT UNSIGNED  NOT NULL,
    urun_id       INT UNSIGNED  NOT NULL,
    miktar        INT UNSIGNED  NOT NULL,
    kalan_miktar  INT UNSIGNED  NOT NULL,
    alis_fiyati   DECIMAL(10,2) NOT NULL,
    giris_tarihi  DATETIME      NOT NULL DEFAULT CURRENT_TIMESTAMP,
    skt           DATE          NULL,
    CONSTRAINT pk_parti          PRIMARY KEY (parti_id),
    CONSTRAINT fk_parti_isletme  FOREIGN KEY (isletme_id) REFERENCES isletme(isletme_id)
        ON UPDATE CASCADE ON DELETE RESTRICT,
    CONSTRAINT fk_parti_urun     FOREIGN KEY (urun_id) REFERENCES urun(urun_id)
        ON UPDATE CASCADE ON DELETE RESTRICT,
    CONSTRAINT ck_parti_miktar   CHECK (miktar > 0),
    CONSTRAINT ck_parti_kalan    CHECK (kalan_miktar <= miktar),     -- stok negatif ya da fazla olamaz
    CONSTRAINT ck_parti_fiyat    CHECK (alis_fiyati > 0)
) ENGINE=InnoDB;

-- Stok defteri: her giriş / çıkış bir harekettir
CREATE TABLE stok_hareketi (
    hareket_id     INT UNSIGNED NOT NULL AUTO_INCREMENT,
    parti_id       INT UNSIGNED NOT NULL,
    hareket_turu   ENUM('GIRIS','SATIS','FIRE','ASKIYA','BAGIS') NOT NULL,
    miktar         INT UNSIGNED NOT NULL,
    hareket_tarihi DATETIME     NOT NULL DEFAULT CURRENT_TIMESTAMP,
    aciklama       VARCHAR(255) NULL,
    CONSTRAINT pk_hareket        PRIMARY KEY (hareket_id),
    CONSTRAINT fk_hareket_parti  FOREIGN KEY (parti_id) REFERENCES stok_parti(parti_id)
        ON UPDATE CASCADE ON DELETE CASCADE,
    CONSTRAINT ck_hareket_miktar CHECK (miktar > 0)
) ENGINE=InnoDB;

-- =====================================================================
--  ASKIDA ÜRÜN ("veren el alan eli görmez")
-- =====================================================================
CREATE TABLE askida_urun (
    askida_id       INT UNSIGNED NOT NULL AUTO_INCREMENT,
    isletme_id      INT UNSIGNED NOT NULL,
    urun_id         INT UNSIGNED NOT NULL,
    bagisci_id      INT UNSIGNED NULL,          -- NULL = işletmenin kendisi ya da anonim
    kaynak          ENUM('KULLANICI','ISLETME') NOT NULL,
    adet            INT UNSIGNED NOT NULL,
    kalan_adet      INT UNSIGNED NOT NULL,
    birakma_tarihi  DATETIME     NOT NULL DEFAULT CURRENT_TIMESTAMP,
    son_gecerlilik  DATE         NULL,          -- ürünün SKT'si
    durum           ENUM('ASKIDA','TUKENDI','IPTAL') NOT NULL DEFAULT 'ASKIDA',
    CONSTRAINT pk_askida          PRIMARY KEY (askida_id),
    CONSTRAINT fk_askida_isletme  FOREIGN KEY (isletme_id) REFERENCES isletme(isletme_id),
    CONSTRAINT fk_askida_urun     FOREIGN KEY (urun_id) REFERENCES urun(urun_id),
    CONSTRAINT fk_askida_bagisci  FOREIGN KEY (bagisci_id) REFERENCES kullanici(kullanici_id),
    CONSTRAINT ck_askida_adet     CHECK (adet > 0),
    CONSTRAINT ck_askida_kalan    CHECK (kalan_adet <= adet),
    CONSTRAINT ck_askida_kaynak   CHECK (kaynak = 'ISLETME' OR bagisci_id IS NOT NULL)
) ENGINE=InnoDB;

CREATE TABLE askida_teslim (
    teslim_id      INT UNSIGNED NOT NULL AUTO_INCREMENT,
    askida_id      INT UNSIGNED NOT NULL,
    alici_id       INT UNSIGNED NOT NULL,
    adet           INT UNSIGNED NOT NULL,
    teslim_kodu    CHAR(6)      NOT NULL,
    teslim_tarihi  DATETIME     NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT pk_askida_teslim   PRIMARY KEY (teslim_id),
    CONSTRAINT uq_teslim_kodu     UNIQUE (teslim_kodu),
    CONSTRAINT fk_teslim_askida   FOREIGN KEY (askida_id) REFERENCES askida_urun(askida_id)
        ON UPDATE CASCADE ON DELETE CASCADE,
    CONSTRAINT fk_teslim_alici    FOREIGN KEY (alici_id) REFERENCES kullanici(kullanici_id)
        ON UPDATE CASCADE ON DELETE RESTRICT,
    CONSTRAINT ck_teslim_adet     CHECK (adet > 0),
    CONSTRAINT ck_teslim_kod      CHECK (teslim_kodu REGEXP '^[A-Z0-9]{6}$')
) ENGINE=InnoDB;

-- =====================================================================
--  AFET
-- =====================================================================
CREATE TABLE afet_olayi (
    afet_id     INT UNSIGNED      NOT NULL AUTO_INCREMENT,
    afet_turu   ENUM('DEPREM','SEL','YANGIN','HEYELAN') NOT NULL,
    afet_adi    VARCHAR(120)      NOT NULL,
    il_id       SMALLINT UNSIGNED NOT NULL,
    baslangic   DATETIME          NOT NULL,
    bitis       DATETIME          NULL,
    durum       ENUM('AKTIF','KAPANDI') NOT NULL DEFAULT 'AKTIF',
    CONSTRAINT pk_afet        PRIMARY KEY (afet_id),
    CONSTRAINT fk_afet_il     FOREIGN KEY (il_id) REFERENCES il(il_id)
        ON UPDATE CASCADE ON DELETE RESTRICT,
    CONSTRAINT ck_afet_tarih  CHECK (bitis IS NULL OR bitis >= baslangic),
    CONSTRAINT ck_afet_durum  CHECK ((durum = 'AKTIF' AND bitis IS NULL) OR (durum = 'KAPANDI' AND bitis IS NOT NULL))
) ENGINE=InnoDB;

-- Bir afet birden çok ilçeyi, bir ilçe zamanla birden çok afeti etkileyebilir (çoka-çok)
CREATE TABLE afet_bolge (
    afet_id    INT UNSIGNED NOT NULL,
    ilce_id    INT UNSIGNED NOT NULL,
    hasar_seviyesi ENUM('HAFIF','ORTA','AGIR') NOT NULL DEFAULT 'ORTA',
    CONSTRAINT pk_afet_bolge       PRIMARY KEY (afet_id, ilce_id),     -- bileşik anahtar
    CONSTRAINT fk_afet_bolge_afet  FOREIGN KEY (afet_id) REFERENCES afet_olayi(afet_id)
        ON UPDATE CASCADE ON DELETE CASCADE,
    CONSTRAINT fk_afet_bolge_ilce  FOREIGN KEY (ilce_id) REFERENCES ilce(ilce_id)
        ON UPDATE CASCADE ON DELETE RESTRICT
) ENGINE=InnoDB;

CREATE TABLE toplanma_alani (
    alan_id   INT UNSIGNED  NOT NULL AUTO_INCREMENT,
    ilce_id   INT UNSIGNED  NOT NULL,
    alan_adi  VARCHAR(100)  NOT NULL,
    adres     VARCHAR(255)  NOT NULL,
    kapasite  INT UNSIGNED  NOT NULL,
    durum     ENUM('AKTIF','KAPALI') NOT NULL DEFAULT 'AKTIF',
    CONSTRAINT pk_alan          PRIMARY KEY (alan_id),
    CONSTRAINT uq_alan_ilce_ad  UNIQUE (ilce_id, alan_adi),
    CONSTRAINT fk_alan_ilce     FOREIGN KEY (ilce_id) REFERENCES ilce(ilce_id)
        ON UPDATE CASCADE ON DELETE RESTRICT,
    CONSTRAINT ck_alan_kapasite CHECK (kapasite > 0)
) ENGINE=InnoDB;

-- Afet sırasında bir kullanıcının hangi toplanma alanında barındığı
CREATE TABLE barinma (
    barinma_id    INT UNSIGNED NOT NULL AUTO_INCREMENT,
    afet_id       INT UNSIGNED NOT NULL,
    kullanici_id  INT UNSIGNED NOT NULL,
    alan_id       INT UNSIGNED NOT NULL,
    giris_tarihi  DATETIME     NOT NULL DEFAULT CURRENT_TIMESTAMP,
    cikis_tarihi  DATETIME     NULL,
    CONSTRAINT pk_barinma            PRIMARY KEY (barinma_id),
    CONSTRAINT uq_barinma_kisi_afet  UNIQUE (afet_id, kullanici_id),   -- bir afette bir kayıt
    CONSTRAINT fk_barinma_afet       FOREIGN KEY (afet_id) REFERENCES afet_olayi(afet_id)
        ON UPDATE CASCADE ON DELETE CASCADE,
    CONSTRAINT fk_barinma_kullanici  FOREIGN KEY (kullanici_id) REFERENCES kullanici(kullanici_id)
        ON UPDATE CASCADE ON DELETE CASCADE,
    CONSTRAINT fk_barinma_alan       FOREIGN KEY (alan_id) REFERENCES toplanma_alani(alan_id)
        ON UPDATE CASCADE ON DELETE RESTRICT,
    CONSTRAINT ck_barinma_tarih      CHECK (cikis_tarihi IS NULL OR cikis_tarihi >= giris_tarihi)
) ENGINE=InnoDB;

-- =====================================================================
--  İHTİYAÇ, BAĞIŞ, TESLİMAT, GÖREV
-- =====================================================================
CREATE TABLE ihtiyac_talebi (
    talep_id           INT UNSIGNED NOT NULL AUTO_INCREMENT,
    kullanici_id       INT UNSIGNED NOT NULL,
    urun_id            INT UNSIGNED NOT NULL,
    talep_turu         ENUM('GUNLUK','AFET') NOT NULL DEFAULT 'GUNLUK',
    afet_id            INT UNSIGNED NULL,
    miktar             INT UNSIGNED NOT NULL,
    karsilanan_miktar  INT UNSIGNED NOT NULL DEFAULT 0,
    durum              ENUM('BEKLIYOR','KISMI','KARSILANDI','IPTAL') NOT NULL DEFAULT 'BEKLIYOR',
    talep_tarihi       DATETIME     NOT NULL DEFAULT CURRENT_TIMESTAMP,
    aciklama           VARCHAR(255) NULL,
    CONSTRAINT pk_talep            PRIMARY KEY (talep_id),
    CONSTRAINT fk_talep_kullanici  FOREIGN KEY (kullanici_id) REFERENCES kullanici(kullanici_id)
        ON UPDATE CASCADE ON DELETE CASCADE,
    CONSTRAINT fk_talep_urun       FOREIGN KEY (urun_id) REFERENCES urun(urun_id)
        ON UPDATE CASCADE ON DELETE RESTRICT,
    CONSTRAINT fk_talep_afet       FOREIGN KEY (afet_id) REFERENCES afet_olayi(afet_id),
    CONSTRAINT ck_talep_miktar     CHECK (miktar > 0),
    CONSTRAINT ck_talep_karsilanan CHECK (karsilanan_miktar <= miktar),
    CONSTRAINT ck_talep_tur        CHECK ((talep_turu = 'AFET' AND afet_id IS NOT NULL)
                                       OR (talep_turu = 'GUNLUK' AND afet_id IS NULL))
) ENGINE=InnoDB;

CREATE TABLE bagis (
    bagis_id      INT UNSIGNED NOT NULL AUTO_INCREMENT,
    kaynak_turu   ENUM('ISLETME','KULLANICI') NOT NULL,
    isletme_id    INT UNSIGNED NULL,
    kullanici_id  INT UNSIGNED NULL,
    urun_id       INT UNSIGNED NOT NULL,
    afet_id       INT UNSIGNED NULL,       -- dolu ise bağış o afet bölgesi içindir
    miktar        INT UNSIGNED NOT NULL,
    kalan_miktar  INT UNSIGNED NOT NULL,
    skt           DATE         NULL,
    bagis_tarihi  DATETIME     NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT pk_bagis           PRIMARY KEY (bagis_id),
    CONSTRAINT fk_bagis_isletme   FOREIGN KEY (isletme_id) REFERENCES isletme(isletme_id),
    CONSTRAINT fk_bagis_kullanici FOREIGN KEY (kullanici_id) REFERENCES kullanici(kullanici_id),
    CONSTRAINT fk_bagis_urun      FOREIGN KEY (urun_id) REFERENCES urun(urun_id)
        ON UPDATE CASCADE ON DELETE RESTRICT,
    CONSTRAINT fk_bagis_afet      FOREIGN KEY (afet_id) REFERENCES afet_olayi(afet_id)
        ON UPDATE CASCADE ON DELETE SET NULL,
    CONSTRAINT ck_bagis_miktar    CHECK (miktar > 0),
    CONSTRAINT ck_bagis_kalan     CHECK (kalan_miktar <= miktar),
    CONSTRAINT ck_bagis_kaynak    CHECK ((kaynak_turu = 'ISLETME'   AND isletme_id IS NOT NULL AND kullanici_id IS NULL)
                                      OR (kaynak_turu = 'KULLANICI' AND kullanici_id IS NOT NULL AND isletme_id IS NULL))
) ENGINE=InnoDB;

CREATE TABLE teslimat (
    teslimat_id      INT UNSIGNED NOT NULL AUTO_INCREMENT,
    talep_id         INT UNSIGNED NOT NULL,
    bagis_id         INT UNSIGNED NOT NULL,
    gonullu_id       INT UNSIGNED NULL,
    miktar           INT UNSIGNED NOT NULL,
    teslimat_tarihi  DATETIME     NOT NULL DEFAULT CURRENT_TIMESTAMP,
    durum            ENUM('YOLDA','TESLIM_EDILDI','IPTAL') NOT NULL DEFAULT 'YOLDA',
    CONSTRAINT pk_teslimat          PRIMARY KEY (teslimat_id),
    CONSTRAINT fk_teslimat_talep    FOREIGN KEY (talep_id) REFERENCES ihtiyac_talebi(talep_id)
        ON UPDATE CASCADE ON DELETE CASCADE,
    CONSTRAINT fk_teslimat_bagis    FOREIGN KEY (bagis_id) REFERENCES bagis(bagis_id)
        ON UPDATE CASCADE ON DELETE RESTRICT,
    CONSTRAINT fk_teslimat_gonullu  FOREIGN KEY (gonullu_id) REFERENCES gonullu(gonullu_id)
        ON UPDATE CASCADE ON DELETE SET NULL,
    CONSTRAINT ck_teslimat_miktar   CHECK (miktar > 0)
) ENGINE=InnoDB;

CREATE TABLE gorev (
    gorev_id    INT UNSIGNED NOT NULL AUTO_INCREMENT,
    gonullu_id  INT UNSIGNED NOT NULL,
    afet_id     INT UNSIGNED NULL,       -- NULL = günlük dayanışma görevi
    alan_id     INT UNSIGNED NULL,
    gorev_turu  ENUM('DAGITIM','SAGLIK','LOJISTIK','YEMEK','ARAMA_KURTARMA','PSIKOSOSYAL') NOT NULL,
    baslangic   DATETIME     NOT NULL DEFAULT CURRENT_TIMESTAMP,
    bitis       DATETIME     NULL,
    durum       ENUM('ATANDI','DEVAM','TAMAMLANDI','IPTAL') NOT NULL DEFAULT 'ATANDI',
    CONSTRAINT pk_gorev          PRIMARY KEY (gorev_id),
    CONSTRAINT fk_gorev_gonullu  FOREIGN KEY (gonullu_id) REFERENCES gonullu(gonullu_id)
        ON UPDATE CASCADE ON DELETE RESTRICT,
    CONSTRAINT fk_gorev_afet     FOREIGN KEY (afet_id) REFERENCES afet_olayi(afet_id)
        ON UPDATE CASCADE ON DELETE SET NULL,
    CONSTRAINT fk_gorev_alan     FOREIGN KEY (alan_id) REFERENCES toplanma_alani(alan_id)
        ON UPDATE CASCADE ON DELETE SET NULL,
    CONSTRAINT ck_gorev_tarih    CHECK (bitis IS NULL OR bitis >= baslangic)
) ENGINE=InnoDB;


-- =====================================================================
--  TRIGGER'LAR
-- =====================================================================
DELIMITER $$

-- Stok partisi girilirken kalan miktar verilmezse toplam miktara eşitlenir
CREATE TRIGGER trg_parti_kalan_varsayilan
BEFORE INSERT ON stok_parti
FOR EACH ROW
BEGIN
    IF NEW.kalan_miktar IS NULL THEN
        SET NEW.kalan_miktar = NEW.miktar;
    END IF;
END$$

-- SKT takibi olan ürün SKT'siz stoğa giremez
CREATE TRIGGER trg_parti_skt_kontrol
BEFORE INSERT ON stok_parti
FOR EACH ROW
BEGIN
    DECLARE v_takip BOOLEAN;
    SELECT skt_takibi INTO v_takip FROM urun WHERE urun_id = NEW.urun_id;
    IF v_takip AND NEW.skt IS NULL THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Bu urun icin son kullanma tarihi zorunludur.';
    END IF;
END$$

-- SKT'si geçmiş ürün askıya bırakılamaz (bırakıldığı anda geçerli olmalı)
CREATE TRIGGER trg_askida_skt_kontrol
BEFORE INSERT ON askida_urun
FOR EACH ROW
BEGIN
    IF NEW.kalan_adet IS NULL THEN
        SET NEW.kalan_adet = NEW.adet;
    END IF;
    IF NEW.son_gecerlilik IS NOT NULL AND NEW.son_gecerlilik < DATE(NEW.birakma_tarihi) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Son kullanma tarihi gecmis urun askiya birakilamaz.';
    END IF;
END$$

-- Bağış kalan miktarı verilmezse toplam miktara eşitlenir
CREATE TRIGGER trg_bagis_kalan_varsayilan
BEFORE INSERT ON bagis
FOR EACH ROW
BEGIN
    IF NEW.kalan_miktar IS NULL THEN
        SET NEW.kalan_miktar = NEW.miktar;
    END IF;
END$$

-- Barınma kaydında alan kapasitesi ve alanın afet bölgesinde olması kontrol edilir
CREATE TRIGGER trg_barinma_kontrol
BEFORE INSERT ON barinma
FOR EACH ROW
BEGIN
    DECLARE v_kapasite INT;
    DECLARE v_alan_durum VARCHAR(10);
    DECLARE v_mevcut INT;
    DECLARE v_bolgede INT;

    SELECT kapasite, durum INTO v_kapasite, v_alan_durum
      FROM toplanma_alani WHERE alan_id = NEW.alan_id;

    SELECT COUNT(*) INTO v_bolgede
      FROM afet_bolge ab
      JOIN toplanma_alani ta ON ta.ilce_id = ab.ilce_id
     WHERE ab.afet_id = NEW.afet_id AND ta.alan_id = NEW.alan_id;

    SELECT COUNT(*) INTO v_mevcut
      FROM barinma WHERE alan_id = NEW.alan_id AND cikis_tarihi IS NULL;

    IF v_alan_durum = 'KAPALI' THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Toplanma alani kapali.';
    END IF;
    IF v_bolgede = 0 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Toplanma alani bu afetin bolgesinde degil.';
    END IF;
    IF v_mevcut >= v_kapasite THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Toplanma alani kapasitesi dolu!';
    END IF;
END$$

DELIMITER ;

SHOW TABLES;
