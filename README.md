# Birİz: Mahalle Dayanışma ve Afet Destek Platformu

Birİz, mahalledeki marketlerin, fırınların ve eczanelerin her gün kullandığı bir **stok ve dayanışma** sistemidir. Afet olduğunda aynı sistem **afet moduna** geçer. Afet için ayrı bir sistem kurulmaz: aynı işletmeler, aynı stok ve aynı gönüllüler afet bölgesine yönlendirilir.

*Veritabanı Yönetim Sistemleri dersi dönem projesi · MySQL 8.0 · ASP.NET Core 8 MVC*

## Sistem ne yapar?

| Normal günler | Afet modu |
|---|---|
| İşletme stoğunu parti ve son kullanma tarihiyle (SKT) takip eder | Bir ilde afet başlatılır, ildeki tüm ilçeler afet bölgesine alınır |
| Satış FEFO sırasıyla yapılır: SKT'si en yakın parti önce satılır | Afetzedeler toplanma alanlarına yerleştirilir; dolu alandan boş alana yönlendirme yapılır |
| **Askıda ürün:** komşu ya da işletme bir ürünü ihtiyaç sahibi için askıya bırakır | Afet talepleri aciliyet skorunda +20 puan alır ve önce eşleştirilir |
| SKT'si yaklaşan ürün çöpe gitmez, bağışa dönüştürülür | O ildeki işletmelerin SKT bağışları otomatik olarak afete yazılır |
| İhtiyaç talepleri bağışlarla eşleştirilir | Gönüllüler uzmanlıklarına göre görevlendirilir |
| İşletmeler bir dayanışma puanı alır | Afet kapatılınca sistem günlük moda döner |

## Hocanın isterleri ve karşılandığı yerler

| # | İster | Karşılandığı yer |
|---|---|---|
| 1 | En az 6 varlık | **19 tablo** · `sql/01_tablolar.sql` |
| 2 | Normalize ER modeli | 3NF; çoka-çok ilişki `afet_bolge` ile çözüldü · `docs/er_diyagrami.png` |
| 3 | Anahtar ve veri bütünlüğü stratejisi | Surrogate PK (AUTO_INCREMENT) + doğal anahtarlarda UNIQUE (TC, VKN, barkod, teslim kodu); 33 FK (ON DELETE RESTRICT / CASCADE); transaction + `SELECT … FOR UPDATE` |
| 4 | En az 5 kısıt, en az 3 tür | **30 CHECK, 33 FOREIGN KEY, 14 UNIQUE, 19 PRIMARY KEY**, 109 NOT NULL, 27 DEFAULT ve 5 trigger |
| 5 | Sorgu performansı stratejileri | Bileşik ve kapsayan index, sargable sorgu, ANALYZE TABLE, EXPLAIN / EXPLAIN ANALYZE ile önce/sonra ölçümü · `sql/06_performans.sql` |
| 6 | En az 2 stored procedure | **12 prosedür** · `sql/05_prosedurler.sql`, `sql/07_yetkilendirme.sql` |
| 7 | En az 5 view | **16 view** (10 genel + 6 satır bazlı) · `sql/04_viewler.sql`, `sql/07_yetkilendirme.sql` |
| 8 | En az 2 kullanıcı tanımlı fonksiyon | **10 fonksiyon** · `sql/03_fonksiyonlar.sql` |
| 9 | Yetkilendirme ve maskeleme | 6 rol, 6 kullanıcı; kolon bazlı ve satır bazlı yetki; maskeli view · `sql/07_yetkilendirme.sql` |
| 10 | Ön yüz | `Biriz.Web` (ASP.NET Core MVC): her kullanıcı MySQL'e kendi hesabıyla bağlanır |

## Veritabanı nesneleri

**Tablolar (19):** il, ilce, kullanici, isletme, gonullu, urun_kategori, urun, stok_parti, stok_hareketi, askida_urun, askida_teslim, afet_olayi, afet_bolge, toplanma_alani, barinma, ihtiyac_talebi, bagis, teslimat, gorev

**Fonksiyonlar (10):**

| Fonksiyon | Görevi |
|---|---|
| `fn_aciliyet_skoru` | 0–100 arası skor: ürün önceliği + yaş + özel durum + bekleme süresi, afet talebine +20 |
| `fn_isletme_dayanisma_puani` | Son 30 günde (askı + bağış) / (askı + bağış + fire) |
| `fn_stok_miktari`, `fn_skt_kalan_gun` | Geçerli stok miktarı, SKT'ye kalan gün |
| `fn_alan_doluluk_orani`, `fn_yas` | Toplanma alanının doluluk yüzdesi, yaş |
| `fn_isletme_yetkisi` | Bağlı MySQL kullanıcısı bu işletmede işlem yapabilir mi? (satır bazlı yetki) |
| `fn_maskele_tc`, `fn_maskele_telefon`, `fn_maskele_ad` | Maskeleme: `123******01`, `0532 *** ** 67`, `M*****` |

**Prosedürler (12):** sp_stok_girisi, sp_satis_yap (FEFO, cursor, transaction), sp_askiya_birak, sp_askidan_teslim_al (6 haneli teslim kodu), sp_skt_bagisa_donustur, sp_afet_modu_baslat, sp_afet_kapat, sp_barinma_kaydet, sp_talep_eslestir (cursor, `FOR UPDATE`, rollback), sp_toplu_eslestir, sp_gonullu_gorev_ata, sp_teslimatimi_tamamla

**View'lar (16):** v_isletme_stok, v_skt_yaklasan, v_askidaki_urunler (bağışçı gizli), v_isletme_dayanisma, v_ilce_dayanisma, v_aktif_afetler, v_alan_doluluk, v_acil_talepler, v_afet_bagislari (afete hangi işletmeden ne geldi), v_kullanici_maskeli; satır bazlı olanlar: v_isletmem, v_stoklarim, v_skt_yaklasanlarim, v_askilarim, v_teslimatlarim, v_gorevlerim

**Trigger'lar (5):** SKT takibi gereken ürünü tarihsiz stoğa almama, kalan miktar için varsayılan değer, toplanma alanı kapasite ve bölge kontrolü

## Yetkilendirme

| Rol | Kullanıcı | Şifre | Ne görür, ne yapar |
|---|---|---|---|
| rol_yonetici | sistem_yonetici | Yonetici2026! | Her şeyi görür, veriler açık |
| rol_isletme | bereket_market | Market2026! | Sadece kendi stoğu: satış, askı, bağış |
| rol_afet_koordinator | afet_koordinator | Koordinator2026! | Afet modunu yönetir, kişileri maskeli görür |
| rol_gonullu | gonullu1 | Gonullu2026! | Sadece kendi teslimat ve görevleri |
| rol_raporlama | rapor_kullanici | Rapor2026! | Sadece toplu istatistik |
| rol_uygulama | birizapp | App2026! | Vatandaş ekranı: askıdaki ürünler |

- **Kolon bazlı:** koordinatör `kullanici` tablosunda TC, ad, telefon ve e-postayı göremez. Talep girebilir ama talebin durumunu değiştiremez.
- **Satır bazlı:** `bereket_market` başka bir marketin stoğunu ne görebilir ne değiştirebilir. Bunu view'larda `USER()`, prosedürlerde `fn_isletme_yetkisi` sağlar.
- **En az yetki:** uygulama hesabı tablolara yazamaz, sadece prosedür çalıştırır.

## Kurulum

1. MySQL 8.0 kurulu olmalı. Scriptleri **sırayla** komut satırından yükleyin. Workbench'in "Run SQL Script" özelliği Windows'ta büyük dosyalarda hata verebiliyor:

   ```bat
   cd Biriz\sql
   "C:\Program Files\MySQL\MySQL Server 8.0\bin\mysql.exe" -u root -p < 01_tablolar.sql
   "C:\Program Files\MySQL\MySQL Server 8.0\bin\mysql.exe" -u root -p < 02_veriler.sql
   "C:\Program Files\MySQL\MySQL Server 8.0\bin\mysql.exe" -u root -p < 03_fonksiyonlar.sql
   "C:\Program Files\MySQL\MySQL Server 8.0\bin\mysql.exe" -u root -p < 04_viewler.sql
   "C:\Program Files\MySQL\MySQL Server 8.0\bin\mysql.exe" -u root -p < 05_prosedurler.sql
   "C:\Program Files\MySQL\MySQL Server 8.0\bin\mysql.exe" -u root -p < 06_performans.sql
   "C:\Program Files\MySQL\MySQL Server 8.0\bin\mysql.exe" -u root -p < 07_yetkilendirme.sql
   ```

   Her script tekrar çalıştırılabilir. Veriyi sıfırlamak için 01'den başlayın.

2. `Biriz.Web\Biriz.Web.csproj` dosyasını Visual Studio 2022 ile açın ve **F5**'e basın. MySqlConnector paketi otomatik iner. Uygulama `http://localhost:5090` adresinde açılır.
3. Giriş ekranındaki demo hesaplarından birine tıklayın.

## Örnek veri

`gen/gen_veriler.py` tekrarlanabilir senaryo verisi üretir (seed sabit). Senaryoda 5 il ve 22 ilçe, 5.000 kullanıcı, 60 işletme, 300 gönüllü, 32 ürün, yaklaşık 3.900 stok partisi, 17.000 stok hareketi, 7.000 ihtiyaç talebi ve 4.000 teslimat vardır. Biri kapanmış (Kastamonu seli), biri aktif (Malatya depremi) iki afet tanımlıdır. Toplamda yaklaşık 40 bin satır bulunur.

## Klasör yapısı

```
Biriz/
├── sql/          01–07 kurulum scriptleri
├── gen/          örnek veri üreticisi (Python)
├── Biriz.Web/    ASP.NET Core MVC ön yüz
└── docs/         ER diyagramı
```
