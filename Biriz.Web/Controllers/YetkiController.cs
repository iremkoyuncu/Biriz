using Biriz.Web.Services;
using Microsoft.AspNetCore.Mvc;

namespace Biriz.Web.Controllers;

public class YetkiDenemesi
{
    public string Baslik { get; set; } = "";
    public string Sql { get; set; } = "";
    public bool Izin { get; set; }
    public string? Mesaj { get; set; }
    public Tablo? Ornek { get; set; }
}

/// <summary>
/// "Ne görebiliyorum?": aynı sorgular giriş yapan hesapla gerçekten çalıştırılır,
/// izin/ret kararını MySQL verir. Değiştirme denemeleri WHERE 1 = 0 ile yapılır:
/// yetki kontrol edilir ama hiçbir satır değişmez. Prosedür denemeleri bilerek
/// yetkisiz bir işletme (2 numara) üzerinde ve sıfır/negatif miktarla yapılır.
/// </summary>
public class YetkiController : TemelController
{
    public YetkiController(Veritabani vt) : base(vt) { }

    private static readonly (string Baslik, string Sql, bool Okuma)[] Denemeler =
    {
        ("Kullanıcı tablosu (tüm kolonlar)",        "SELECT * FROM kullanici LIMIT 1", true),
        ("Kullanıcı TC kimlik kolonu",              "SELECT kullanici_id, tc_kimlik FROM kullanici LIMIT 1", true),
        ("Kullanıcı zararsız kolonlar",             "SELECT kullanici_id, cinsiyet, ozel_durum FROM kullanici LIMIT 1", true),
        ("Maskeli kullanıcı görünümü",              "SELECT * FROM v_kullanici_maskeli LIMIT 1", true),
        ("Tüm işletmelerin stoğu (ham tablo)",      "SELECT * FROM stok_parti LIMIT 1", true),
        ("Kendi stoğum (satır bazlı)",              "SELECT * FROM v_stoklarim LIMIT 1", true),
        ("Askıdaki ürünler (bağışçı gizli)",        "SELECT * FROM v_askidaki_urunler LIMIT 1", true),
        ("İlçe dayanışma istatistiği",              "SELECT * FROM v_ilce_dayanisma LIMIT 1", true),
        ("Kendi teslimatlarım (satır bazlı)",       "SELECT * FROM v_teslimatlarim LIMIT 1", true),
        ("Stok hareketi silme",                     "DELETE FROM stok_hareketi WHERE 1 = 0", false),
        ("Bağış miktarını elle değiştirme",         "UPDATE bagis SET kalan_miktar = kalan_miktar WHERE 1 = 0", false),
        ("Talep durumunu elle değiştirme",          "UPDATE ihtiyac_talebi SET durum = durum WHERE 1 = 0", false),
        ("Başka işletmede satış (2 numara)",        "CALL sp_satis_yap(2, 1, 0, @s)", false),
    };

    public async Task<IActionResult> Index()
    {
        var liste = new List<YetkiDenemesi>();
        foreach (var (baslik, sql, okuma) in Denemeler)
        {
            var d = new YetkiDenemesi { Baslik = baslik, Sql = sql };
            if (okuma)
            {
                var t = await Vt.SecAsync(sql);
                d.Izin = t.Tamam;
                d.Mesaj = t.Hata;
                d.Ornek = t.Tamam ? t : null;
            }
            else
            {
                var s = await Vt.CalistirAsync(sql);
                // Prosedür denemesinde "miktar sıfırdan büyük olmalı" hatası = yetki kontrolünü geçti demektir
                d.Izin = s.Tamam || (s.Hata?.Contains("Miktar sifirdan") ?? false);
                d.Mesaj = s.Hata;
            }
            liste.Add(d);
        }
        ViewBag.Yetkiler = await Vt.SecAsync("SHOW GRANTS");
        return View(liste);
    }
}
