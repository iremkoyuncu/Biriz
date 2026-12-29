"""Birİz test verisi üreteci -> sql/02_veriler.sql
Tüm kişiler, TC'ler, telefonlar ve işletmeler rastgele ve hayalidir.
Stok, askı, bağış ve teslimat miktarları birbiriyle tutarlı üretilir."""
import random, sys, string
random.seed(42)
out = []
w = out.append

def q(s):
    if s is None: return "NULL"
    s = str(s)
    if s.isascii(): return "'" + s.replace("'", "''") + "'"
    return "_utf8mb4 X'" + s.encode("utf-8").hex().upper() + "'"

def ago(m): return f"NOW() - INTERVAL {int(m)} MINUTE"
def day_off(d): return f"DATE_ADD(CURDATE(), INTERVAL {int(d)} DAY)"

def batch(table, cols, rows, size=500):
    for i in range(0, len(rows), size):
        w(f"INSERT INTO {table} ({', '.join(cols)}) VALUES")
        w(",\n".join("(" + ", ".join(r) + ")" for r in rows[i:i+size]) + ";")

used = set()
def uniq(gen):
    while True:
        v = gen()
        if v not in used:
            used.add(v); return v
def tc(): return uniq(lambda: str(random.randint(1, 9)) + "".join(random.choice(string.digits) for _ in range(10)))
def tel(): return "05" + random.choice(["30","32","33","35","36","42","43","44","50","52","53","55"]) + "".join(random.choice(string.digits) for _ in range(7))
def vkn(): return uniq(lambda: "".join(random.choice(string.digits) for _ in range(10)))
def kod(): return uniq(lambda: "".join(random.choice(string.ascii_uppercase + string.digits) for _ in range(6)))

ERKEK = ["Ahmet","Mehmet","Mustafa","Ali","Hüseyin","Hasan","İbrahim","Murat","Ömer","Yusuf","Emre","Burak","Can","Kerem","Eymen","Mert","Halil","Osman","Recep","Serkan","Kadir","Abdullah","Barış","Deniz","Onur"]
KADIN = ["Fatma","Ayşe","Emine","Hatice","Zeynep","Elif","Meryem","Şerife","Zehra","Sultan","Hanife","Merve","Esra","Büşra","Defne","Asel","Nehir","Özlem","Gül","Derya","Selin","Ecrin","Sevgi","Hacer","Leyla"]
SOYAD = ["Yılmaz","Kaya","Demir","Şahin","Çelik","Yıldız","Yıldırım","Öztürk","Aydın","Özdemir","Arslan","Doğan","Kılıç","Aslan","Çetin","Kara","Koç","Kurt","Özkan","Şimşek","Polat","Korkmaz","Karataş","Erdoğan","Güneş","Aksoy","Tekin","Bulut","Keskin","Uçar"]

w("-- =====================================================================")
w("--  Birİz - 02_veriler.sql : Test verileri")
w("--  Senaryo: Platform 90 gündür Manisa, İzmir, Malatya, Kastamonu ve")
w("--  Ankara'da kullanılıyor. 200 gün önce Kastamonu'da bir sel yaşandı")
w("--  (kapandı); 10 gün önce Malatya'da deprem oldu (afet modu AKTİF).")
w("--  Tarihler NOW()'a göre üretilir. Tüm kişi ve işletmeler HAYALİDİR.")
w("--  Türkçe karakterli metinler _utf8mb4 X'..' (hex) olarak yazılmıştır;")
w("--  dosya saf ASCII'dir, veritabanında normal görünür.")
w("-- =====================================================================")
w("USE biriz;")
w("SET autocommit = 0;")

# ---------------- il / ilce
iller = [(45, "Manisa"), (35, "İzmir"), (44, "Malatya"), (37, "Kastamonu"), (6, "Ankara")]
batch("il", ["il_id", "il_adi"], [[str(a), q(b)] for a, b in iller])
ilceler = {45: ["Yunusemre", "Şehzadeler", "Akhisar", "Turgutlu", "Salihli"],
           35: ["Karşıyaka", "Bornova", "Konak", "Buca", "Bayraklı"],
           44: ["Battalgazi", "Yeşilyurt", "Doğanşehir", "Akçadağ", "Darende"],
           37: ["Merkez", "Bozkurt", "Abana"],
           6: ["Çankaya", "Keçiören", "Yenimahalle", "Mamak"]}
ilce_rows, ilce_il = [], {}
for il, lst in ilceler.items():
    for ad in lst:
        ilce_rows.append([str(il), q(ad)]); ilce_il[len(ilce_rows)] = (il, ad)
batch("ilce", ["il_id", "ilce_adi"], ilce_rows)
il_ilceleri = {il: [i for i, (x, _) in ilce_il.items() if x == il] for il, _ in iller}
MALATYA, KASTAMONU = 44, 37

# ---------------- kategori / urun
kategoriler = [("İlaç", 35), ("Bebek", 30), ("Gıda", 25), ("Barınma", 20), ("Hijyen", 15), ("Giyim", 12)]
batch("urun_kategori", ["kategori_adi", "oncelik_puani"], [[q(a), str(b)] for a, b in kategoriler])
# (kategori, ad, birim, fiyat, skt_gun_araligi | None, satan işletme türleri)
U = [
 (1, "Ağrı Kesici", "PAKET", 45.0, (300, 700), "E"), (1, "Ateş Düşürücü Şurup", "ADET", 85.0, (200, 500), "E"),
 (1, "Antibiyotik", "PAKET", 120.0, (200, 500), "E"), (1, "Tansiyon İlacı", "PAKET", 95.0, (300, 700), "E"),
 (1, "İlk Yardım Seti", "ADET", 250.0, None, "EM"),
 (2, "Bebek Maması", "ADET", 310.0, (120, 365), "EM"), (2, "Bebek Bezi", "PAKET", 380.0, None, "EM"),
 (2, "Bebek Islak Mendil", "PAKET", 55.0, None, "EM"),
 (3, "Ekmek", "ADET", 15.0, (1, 2), "FM"), (3, "Simit", "ADET", 20.0, (1, 1), "F"), (3, "Pide", "ADET", 25.0, (1, 2), "F"),
 (3, "Süt", "LITRE", 42.0, (5, 10), "M"), (3, "Yoğurt", "KG", 95.0, (10, 20), "M"), (3, "Peynir", "KG", 320.0, (30, 90), "M"),
 (3, "Yumurta (15'li)", "PAKET", 135.0, (20, 30), "M"), (3, "Pirinç", "KG", 75.0, (300, 600), "M"),
 (3, "Makarna", "PAKET", 22.0, (300, 700), "M"), (3, "Mercimek", "KG", 65.0, (300, 600), "M"),
 (3, "Ayçiçek Yağı", "LITRE", 110.0, (300, 500), "M"), (3, "Konserve Gıda", "ADET", 60.0, (300, 700), "M"),
 (3, "İçme Suyu (5 L)", "ADET", 30.0, (200, 400), "M"), (3, "Kuru Gıda Kolisi", "KOLI", 850.0, (180, 365), "M"),
 (4, "Battaniye", "ADET", 450.0, None, ""), (4, "Çadır", "ADET", 3500.0, None, ""), (4, "Uyku Tulumu", "ADET", 900.0, None, ""),
 (5, "Sabun", "ADET", 25.0, None, "EM"), (5, "Diş Fırçası Seti", "ADET", 60.0, None, "EM"),
 (5, "Kadın Hijyen Ürünü", "PAKET", 70.0, None, "EM"), (5, "Hijyen Paketi", "PAKET", 180.0, None, "M"),
 (6, "Mont", "ADET", 1200.0, None, ""), (6, "Termal İçlik", "ADET", 350.0, None, ""), (6, "Çorap (3'lü)", "PAKET", 90.0, None, "M"),
]
urun_rows = []
for i, (k, ad, b, f, skt, _) in enumerate(U):
    urun_rows.append([str(k), q(ad), q("869" + f"{1000000000 + i * 7919:010d}"), q(b), f"{f:.2f}", "TRUE" if skt else "FALSE"])
batch("urun", ["kategori_id", "urun_adi", "barkod", "birim", "birim_fiyat", "skt_takibi"], urun_rows)
URUN = {i + 1: u for i, u in enumerate(U)}
N_URUN = len(U)
def satilan(tur):
    c = {"MARKET": "M", "FIRIN": "F", "ECZANE": "E"}[tur]
    return [i for i, u in URUN.items() if c in u[5]]

# ---------------- kullanıcılar
def kisi(ilce_id, yas=None):
    cins = random.choice("KE")
    if yas is None:
        yas = random.choices([random.randint(0, 5), random.randint(6, 17), random.randint(18, 64), random.randint(65, 90)], [8, 15, 62, 15])[0]
    oz = "YOK"; r = random.random()
    if cins == "K" and 18 <= yas <= 42 and r < 0.07: oz = "HAMILE"
    elif r < 0.11: oz = "KRONIK_HASTA"
    elif r < 0.14: oz = "ENGELLI"
    return cins, yas, oz

kul = []        # (id, ilce, yas, kayit_dk)
kul_rows = []
dagilim = {45: 1000, 35: 900, 44: 2400, 37: 300, 6: 400}
kid = 0
for il, n in dagilim.items():
    for _ in range(n):
        kid += 1
        ilce = random.choice(il_ilceleri[il])
        cins, yas, oz = kisi(ilce)
        ad = random.choice(KADIN if cins == "K" else ERKEK)
        kayit = random.randint(60 * 24 * 1, 60 * 24 * 300)
        eposta = q(f"kullanici{kid}@ornek.com") if yas >= 16 and random.random() < 0.6 else "NULL"
        kul_rows.append([q(tc()), q(ad), q(random.choice(SOYAD)), f"DATE_SUB(CURDATE(), INTERVAL {yas * 365 + random.randint(0, 364)} DAY)",
                         q(cins), q(tel()) if yas >= 14 and random.random() < 0.85 else "NULL", eposta, str(ilce), q(oz), ago(kayit)])
        kul.append((kid, ilce, yas, kayit))
batch("kullanici", ["tc_kimlik", "ad", "soyad", "dogum_tarihi", "cinsiyet", "telefon", "eposta", "ilce_id", "ozel_durum", "kayit_tarihi"], kul_rows)
kul_by_il = {il: [k for k in kul if ilce_il[k[1]][0] == il] for il, _ in iller}

# ---------------- işletmeler
ISIM = {"MARKET": ["Bereket Market", "Güven Market", "Mahalle Bakkalı", "Kardeşler Market", "Ucuzluk Market", "Taze Market", "Bizim Market", "Yeşil Market"],
        "FIRIN": ["Ekmek Teknesi Fırını", "Has Fırın", "Taş Fırın", "Köy Fırını"],
        "ECZANE": ["Şifa Eczanesi", "Hayat Eczanesi", "Sağlık Eczanesi", "Umut Eczanesi"]}
isl_rows, isletmeler = [], []
iid = 0
plan = {45: (12, 4, 3), 35: (12, 4, 2), 44: (8, 2, 2), 37: (4, 1, 1), 6: (4, 1, 0)}
for il, (m, f, e) in plan.items():
    for tur, n in (("MARKET", m), ("FIRIN", f), ("ECZANE", e)):
        for j in range(n):
            iid += 1
            ilce = random.choice(il_ilceleri[il])
            ilce_ad = ilce_il[ilce][1]
            base = ISIM[tur][(iid + j - 1) % len(ISIM[tur])]
            ad = base if iid == 1 else f"{ilce_ad} {base}"
            dbk = "bereket_market" if iid == 1 else None
            isl_rows.append([q(tur), q(ad), q(vkn()), str(ilce), q(f"{ilce_ad} merkez, {random.randint(1, 120)}. sokak no:{random.randint(1, 60)}"), q(tel()), q(dbk), ago(random.randint(60 * 24 * 90, 60 * 24 * 400))])
            isletmeler.append((iid, tur, il, ilce))
batch("isletme", ["isletme_turu", "isletme_adi", "vergi_no", "ilce_id", "adres", "telefon", "db_kullanici", "kayit_tarihi"], isl_rows)

# ---------------- afet olayları
AFET_KAST_BAS, AFET_KAST_BIT = 200 * 1440, 170 * 1440
AFET_MAL_BAS = 10 * 1440
w(f"INSERT INTO afet_olayi (afet_turu, afet_adi, il_id, baslangic, bitis, durum) VALUES "
  f"('SEL', {q('Kastamonu Sel Felaketi (senaryo)')}, 37, {ago(AFET_KAST_BAS)}, {ago(AFET_KAST_BIT)}, 'KAPANDI'), "
  f"('DEPREM', {q('Malatya Depremi (senaryo)')}, 44, {ago(AFET_MAL_BAS)}, NULL, 'AKTIF');")
ab = []
for i, ilce in enumerate(il_ilceleri[MALATYA]):
    ab.append(["2", str(ilce), q(["AGIR", "AGIR", "ORTA", "ORTA", "HAFIF"][i])])
for ilce in il_ilceleri[KASTAMONU][:2]:
    ab.append(["1", str(ilce), q("ORTA")])
batch("afet_bolge", ["afet_id", "ilce_id", "hasar_seviyesi"], ab)

# ---------------- toplanma alanları
TIP = ["Stadyumu Çadırkent", "Spor Salonu", "Parkı Çadırkent", "Konteyner Kenti", "Lisesi Bahçesi", "Fuar Alanı"]
alan_rows, alanlar = [], []
aid = 0
for il, adet in ((44, 3), (37, 1), (45, 1), (35, 1)):
    for ilce in il_ilceleri[il]:
        for k in range(adet):
            aid += 1
            kap = random.choice([150, 200, 250, 300]) if il == 44 else random.choice([200, 400])
            alan_rows.append([str(ilce), q(f"{ilce_il[ilce][1]} {TIP[(aid + k) % len(TIP)]}"), q(f"{ilce_il[ilce][1]} merkez, {k + 1}. bölge"), str(kap), q("AKTIF")])
            alanlar.append((aid, ilce, il, kap))
batch("toplanma_alani", ["ilce_id", "alan_adi", "adres", "kapasite", "durum"], alan_rows)

# ---------------- barınma (aktif afet: Malatya; kapanmış afet: Kastamonu)
bar_rows, barinan = [], []
mal_alan = [a for a in alanlar if a[2] == MALATYA]
slots_dolu, slots = [], []
for k, a in enumerate(mal_alan):
    if k % 5 == 2:
        slots_dolu += [a[0]] * a[3]          # bazı alanlar tamamen dolu
    else:
        slots += [a[0]] * int(a[3] * random.uniform(0.40, 0.80))
random.shuffle(slots)
slots = slots_dolu + slots
mal_kul = kul_by_il[MALATYA][:]
random.shuffle(mal_kul)
for slot, k in zip(slots, mal_kul):
    g = random.randint(30, AFET_MAL_BAS - 60)
    bar_rows.append(["2", str(k[0]), str(slot), ago(g), "NULL"])
    barinan.append((k, g))
kast_alan = [a for a in alanlar if a[2] == KASTAMONU and a[1] in il_ilceleri[KASTAMONU][:2]]
for k in random.sample(kul_by_il[KASTAMONU], 150):
    a = random.choice(kast_alan)
    g = random.randint(AFET_KAST_BIT + 1440, AFET_KAST_BAS - 60)
    bar_rows.append(["1", str(k[0]), str(a[0]), ago(g), ago(random.randint(AFET_KAST_BIT - 2000, AFET_KAST_BIT))])
batch("barinma", ["afet_id", "kullanici_id", "alan_id", "giris_tarihi", "cikis_tarihi"], bar_rows)

# ---------------- gönüllüler (1:1 kullanıcı)
UZM = ["SAGLIK", "SOFOR", "ASCI", "ARAMA_KURTARMA", "PSIKOLOG", "GENEL"]
gon_rows, gonulluler = [], []
adaylar = [k for k in kul if 18 <= k[2] <= 65]
for i, k in enumerate(random.sample(adaylar, 300)):
    u = random.choices(UZM, [15, 15, 10, 12, 8, 40])[0]
    gon_rows.append([str(k[0]), q(u), "FALSE" if random.random() < 0.07 else "TRUE", q("gonullu1" if i == 0 else None), ago(random.randint(1440, k[3]))])
    gonulluler.append((i + 1, u))
batch("gonullu", ["kullanici_id", "uzmanlik", "aktif", "db_kullanici", "kayit_tarihi"], gon_rows)

# ---------------- stok partileri + hareketler (+ askıda / işletme bağışı türetilir)
parti_rows, har_rows, askida, isl_bagis = [], [], [], []
pid = 0
for (iid_, tur, il, ilce) in isletmeler:
    urunler = satilan(tur)
    n_parti = {"MARKET": 70, "FIRIN": 60, "ECZANE": 45}[tur]
    for _ in range(n_parti):
        u = random.choice(urunler)
        k, ad, b, fiyat, sktr, _s = URUN[u]
        giris = random.randint(60, 60 * 24 * 90)
        if tur == "FIRIN": giris = random.randint(60, 60 * 24 * 20)
        miktar = random.choice([20, 30, 50, 80, 100]) if tur != "ECZANE" else random.choice([10, 20, 30])
        skt_gun = None
        if sktr:
            skt_gun = -(giris // 1440) + random.randint(*sktr)   # bugüne göre gün
        pid += 1
        kalan = miktar
        t = giris
        # çıkış hareketleri
        n_cikis = random.randint(1, 8)
        for _ in range(n_cikis):
            if kalan <= 0 or t <= 30: break
            t = random.randint(max(10, t - 60 * 24 * 10), t - 5) if t > 15 else t
            if skt_gun is not None and (-(t // 1440)) > skt_gun:   # SKT geçtikten sonra satış yok
                break
            tur_h = random.choices(["SATIS", "FIRE", "ASKIYA", "BAGIS"], [74, 8, 11, 7])[0]
            mk = max(1, min(kalan, int(miktar * random.uniform(0.05, 0.3))))
            if tur_h == "ASKIYA": mk = min(kalan, random.randint(1, 6))
            kalan -= mk
            har_rows.append([str(pid), q(tur_h), str(mk), ago(t), "NULL"])
            if tur_h == "ASKIYA":
                kaynak = "ISLETME" if random.random() < 0.2 else "KULLANICI"
                bag = None if kaynak == "ISLETME" else random.choice(kul_by_il[il])[0]
                askida.append([iid_, u, bag, kaynak, mk, t, skt_gun, il])
            elif tur_h == "BAGIS":
                afet = "2" if t < AFET_MAL_BAS and random.random() < 0.7 else "NULL"
                isl_bagis.append([iid_, u, afet, mk, skt_gun, t])
        # süresi geçmiş ve elde kalan bazı ürünler fire olarak yazılmış olsun
        if skt_gun is not None and skt_gun < 0 and kalan > 0 and random.random() < 0.7:
            t_f = max(5, -skt_gun * 1440 - 60)
            har_rows.append([str(pid), q("FIRE"), str(kalan), ago(min(t_f, giris - 1)), q("SKT gecti")])
            kalan = 0
        parti_rows.append([str(iid_), str(u), str(miktar), str(kalan), f"{fiyat * 0.75:.2f}", ago(giris), day_off(skt_gun) if skt_gun is not None else "NULL"])
        har_rows.insert(len(har_rows) - 0, [str(pid), q("GIRIS"), str(miktar), ago(giris), "NULL"])
# Demo işletmesi (Bereket Market): SKT'si 1-3 gün içinde dolacak birkaç parti olsun
skt_urunleri = [u for u in satilan("MARKET") if URUN[u][4]]
for gun, u in zip((1, 2, 3, 2), random.sample(skt_urunleri, 4)):
    pid += 1
    giris = 60 * 24 * random.randint(4, 8)
    satis = random.randint(4, 10)
    parti_rows.append(["1", str(u), "30", str(30 - satis), f"{URUN[u][3] * 0.75:.2f}", ago(giris), day_off(gun)])
    har_rows.append([str(pid), q("GIRIS"), "30", ago(giris), "NULL"])
    har_rows.append([str(pid), q("SATIS"), str(satis), ago(giris - 600), "NULL"])
batch("stok_parti", ["isletme_id", "urun_id", "miktar", "kalan_miktar", "alis_fiyati", "giris_tarihi", "skt"], parti_rows)
batch("stok_hareketi", ["parti_id", "hareket_turu", "miktar", "hareket_tarihi", "aciklama"], har_rows)

# ---------------- askıda ürünler ve teslimler
ask_rows, tes_rows = [], []
for i, (iid_, u, bag, kaynak, adet, t, skt_gun, il) in enumerate(askida, start=1):
    kalan = adet
    tt = t
    alicilar = kul_by_il[il]
    while kalan > 0 and tt > 20 and random.random() < 0.8:
        tt = random.randint(max(5, tt - 60 * 24 * 3), tt - 3) if tt > 8 else tt
        if skt_gun is not None and (-(tt // 1440)) > skt_gun: break
        a = min(kalan, random.randint(1, 2))
        kalan -= a
        tes_rows.append([str(i), str(random.choice(alicilar)[0]), str(a), q(kod()), ago(tt)])
    durum = "TUKENDI" if kalan == 0 else ("IPTAL" if skt_gun is not None and skt_gun < 0 else "ASKIDA")
    ask_rows.append([str(iid_), str(u), str(bag) if bag else "NULL", q(kaynak), str(adet), str(kalan), ago(t), day_off(skt_gun) if skt_gun is not None else "NULL", q(durum)])
batch("askida_urun", ["isletme_id", "urun_id", "bagisci_id", "kaynak", "adet", "kalan_adet", "birakma_tarihi", "son_gecerlilik", "durum"], ask_rows)
batch("askida_teslim", ["askida_id", "alici_id", "adet", "teslim_kodu", "teslim_tarihi"], tes_rows)

# ---------------- bağışlar: işletme (stoktan) + kullanıcı (barınma, giyim vb.)
bagislar = []   # [id, urun, afet(None/2), miktar, kalan, dk, satir]
for iid_, u, afet, mk, skt_gun, t in isl_bagis:
    bagislar.append({"urun": u, "afet": afet, "miktar": mk, "kalan": mk, "t": t, "kaynak": "ISLETME", "isl": iid_, "kul": None, "skt": skt_gun})
kul_urun = [23, 24, 25, 30, 31, 32, 7, 6, 21, 22, 5, 1, 2, 20, 26, 29]
for _ in range(900):
    u = random.choice(kul_urun)
    afet = "2" if random.random() < 0.75 else "NULL"
    t = random.randint(60, AFET_MAL_BAS - 60) if afet == "2" else random.randint(60, 60 * 24 * 90)
    mk = random.choice([5, 10, 20, 50, 100]) if URUN[u][0] in (3, 5) else random.choice([2, 5, 10, 20])
    sktr = URUN[u][4]
    skt = (-(t // 1440) + random.randint(*sktr)) if sktr else None
    bagislar.append({"urun": u, "afet": afet, "miktar": mk, "kalan": mk, "t": t, "kaynak": "KULLANICI", "isl": None, "kul": random.choice(kul)[0], "skt": skt})
random.shuffle(bagislar)
for i, b in enumerate(bagislar, start=1): b["id"] = i

# ---------------- ihtiyaç talepleri + eşleştirme simülasyonu
afet_urun = [1, 2, 3, 4, 5, 6, 7, 9, 21, 22, 23, 24, 25, 26, 28, 29, 30, 31, 20]
gunluk_urun = [6, 7, 9, 12, 13, 15, 16, 17, 18, 1, 2, 26, 32]
talepler = []
for _ in range(4500):
    k, g = random.choice(barinan)
    u = random.choice(afet_urun)
    talepler.append({"kul": k[0], "urun": u, "tur": "AFET", "afet": "2", "miktar": random.choice([1, 1, 2, 2, 3, 5]), "t": random.randint(10, max(11, g - 5))})
for _ in range(2500):
    k = random.choice(kul)
    talepler.append({"kul": k[0], "urun": random.choice(gunluk_urun), "tur": "GUNLUK", "afet": None, "miktar": random.choice([1, 2, 3, 5]), "t": random.randint(10, min(k[3] - 5, 60 * 24 * 80))})
for i, tl in enumerate(talepler, start=1):
    tl["id"] = i; tl["karsilanan"] = 0; tl["durum"] = "BEKLIYOR"
teslimatlar = []
for tl in sorted(talepler, key=lambda x: -x["t"]):
    if random.random() < 0.04: tl["durum"] = "IPTAL"; continue
    if tl["t"] < 300 and random.random() < 0.8: continue
    if random.random() < 0.2: continue
    ihtiyac = tl["miktar"]
    for b in bagislar:
        if ihtiyac == 0: break
        if b["urun"] != tl["urun"] or b["kalan"] <= 0 or b["t"] <= tl["t"]: continue
        if (tl["tur"] == "AFET") != (b["afet"] == "2"): continue
        if b["skt"] is not None and -(tl["t"] // 1440) > b["skt"]: continue
        ver = min(b["kalan"], ihtiyac)
        b["kalan"] -= ver; ihtiyac -= ver; tl["karsilanan"] += ver
        tm = random.randint(max(1, tl["t"] - 900), max(1, tl["t"] - 5)) if tl["t"] > 6 else 1
        durum = "YOLDA" if tm < 180 and random.random() < 0.6 else "TESLIM_EDILDI"
        g = random.randint(1, 300) if random.random() < 0.9 else None
        teslimatlar.append([tl["id"], b["id"], g, ver, tm, durum])
    if tl["karsilanan"] == tl["miktar"]: tl["durum"] = "KARSILANDI"
    elif tl["karsilanan"] > 0: tl["durum"] = "KISMI"

bag_rows = []
for b in bagislar:
    bag_rows.append([q(b["kaynak"]), str(b["isl"]) if b["isl"] else "NULL", str(b["kul"]) if b["kul"] else "NULL", str(b["urun"]), b["afet"],
                     str(b["miktar"]), str(b["kalan"]), day_off(b["skt"]) if b["skt"] is not None else "NULL", ago(b["t"])])
batch("bagis", ["kaynak_turu", "isletme_id", "kullanici_id", "urun_id", "afet_id", "miktar", "kalan_miktar", "skt", "bagis_tarihi"], bag_rows)
ACK = ["Çocuklar için", "Acil", "Yaşlı annem için", "Çadırda 6 kişiyiz", "İlaç bitti", None, None, None, None]
batch("ihtiyac_talebi", ["kullanici_id", "urun_id", "talep_turu", "afet_id", "miktar", "karsilanan_miktar", "durum", "talep_tarihi", "aciklama"],
      [[str(t["kul"]), str(t["urun"]), q(t["tur"]), t["afet"] or "NULL", str(t["miktar"]), str(t["karsilanan"]), q(t["durum"]), ago(t["t"]), q(random.choice(ACK))] for t in talepler])
batch("teslimat", ["talep_id", "bagis_id", "gonullu_id", "miktar", "teslimat_tarihi", "durum"],
      [[str(a), str(b), str(g) if g else "NULL", str(m), ago(tm), q(d)] for a, b, g, m, tm, d in teslimatlar])

# ---------------- görevler
TUR_MAP = {"SAGLIK": "SAGLIK", "SOFOR": "LOJISTIK", "ASCI": "YEMEK", "ARAMA_KURTARMA": "ARAMA_KURTARMA", "PSIKOLOG": "PSIKOSOSYAL", "GENEL": "DAGITIM"}
gor_rows = []
for _ in range(800):
    gid, uzm = random.choice(gonulluler)
    tur = TUR_MAP[uzm] if random.random() < 0.85 else random.choice(list(TUR_MAP.values()))
    if random.random() < 0.65:
        afet, alan = "2", str(random.choice(mal_alan)[0]); bas = random.randint(30, AFET_MAL_BAS - 30)
    else:
        afet, alan = "NULL", "NULL"; bas = random.randint(30, 60 * 24 * 90)
    r = random.random()
    if bas > 600 and r < 0.65: d = "TAMAMLANDI"; bit = ago(bas - random.randint(120, min(720, bas - 10)))
    elif r < 0.85: d = "DEVAM"; bit = "NULL"
    elif r < 0.95: d = "ATANDI"; bit = "NULL"
    else: d = "IPTAL"; bit = "NULL"
    gor_rows.append([str(gid), afet, alan, q(tur), ago(bas), bit, q(d)])
batch("gorev", ["gonullu_id", "afet_id", "alan_id", "gorev_turu", "baslangic", "bitis", "durum"], gor_rows)

w("COMMIT;")
w("SET autocommit = 1;")
w("""SELECT 'il' AS tablo, COUNT(*) AS kayit FROM il UNION ALL
SELECT 'ilce', COUNT(*) FROM ilce UNION ALL
SELECT 'kullanici', COUNT(*) FROM kullanici UNION ALL
SELECT 'isletme', COUNT(*) FROM isletme UNION ALL
SELECT 'gonullu', COUNT(*) FROM gonullu UNION ALL
SELECT 'urun_kategori', COUNT(*) FROM urun_kategori UNION ALL
SELECT 'urun', COUNT(*) FROM urun UNION ALL
SELECT 'stok_parti', COUNT(*) FROM stok_parti UNION ALL
SELECT 'stok_hareketi', COUNT(*) FROM stok_hareketi UNION ALL
SELECT 'askida_urun', COUNT(*) FROM askida_urun UNION ALL
SELECT 'askida_teslim', COUNT(*) FROM askida_teslim UNION ALL
SELECT 'afet_olayi', COUNT(*) FROM afet_olayi UNION ALL
SELECT 'afet_bolge', COUNT(*) FROM afet_bolge UNION ALL
SELECT 'toplanma_alani', COUNT(*) FROM toplanma_alani UNION ALL
SELECT 'barinma', COUNT(*) FROM barinma UNION ALL
SELECT 'ihtiyac_talebi', COUNT(*) FROM ihtiyac_talebi UNION ALL
SELECT 'bagis', COUNT(*) FROM bagis UNION ALL
SELECT 'teslimat', COUNT(*) FROM teslimat UNION ALL
SELECT 'gorev', COUNT(*) FROM gorev;""")
TR = str.maketrans("çğıöşüÇĞİÖŞÜ", "cgiosuCGIOSU")
out = [l.translate(TR) if l.startswith("--") else l for l in out]
open(sys.argv[1], "w", encoding="ascii").write("\n".join(out) + "\n")
