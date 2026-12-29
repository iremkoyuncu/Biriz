using Biriz.Web.Services;
using Microsoft.AspNetCore.Mvc;

namespace Biriz.Web.Controllers;

/// <summary>
/// İşletme paneli: stok, satış, askıya bırakma, SKT'si yaklaşanı bağışa çevirme.
/// İşletme hesabı satır bazlı view'lardan (v_stoklarim ...) sadece kendi verisini görür;
/// yönetici ise istediği işletmeyi seçerek genel view'lardan bakar.
/// Prosedürler fn_isletme_yetkisi ile başka işletmenin stoğuna dokunmayı engeller.
/// </summary>
public class MarketController : TemelController
{
    public MarketController(Veritabani vt) : base(vt) { }

    private async Task<uint?> IsletmeIdAsync(uint? secilen)
    {
        if (RolMu(OturumBilgisi.Isletme))
        {
            var id = await Vt.TekDegerAsync("SELECT isletme_id FROM v_isletmem");
            return id == null ? null : Convert.ToUInt32(id);
        }
        return secilen ?? 1;
    }

    public async Task<IActionResult> Index(uint? isletme)
    {
        var id = await IsletmeIdAsync(isletme);
        ViewBag.IsletmeId = id;
        bool kendi = RolMu(OturumBilgisi.Isletme);

        if (kendi)
        {
            ViewBag.Isletme = await Vt.SecAsync("SELECT * FROM v_isletmem");
            ViewBag.Stok = await Vt.SecAsync("SELECT urun_id, urun_adi, kategori_adi, stok, birim, en_yakin_skt, skt_kalan_gun, stok_durumu FROM v_stoklarim ORDER BY urun_adi");
            ViewBag.Skt = await Vt.SecAsync("SELECT parti_id, urun_adi, kalan_miktar, birim, skt, kalan_gun FROM v_skt_yaklasanlarim ORDER BY skt");
            ViewBag.Askilar = await Vt.SecAsync("SELECT askida_id, urun_adi, kaynak, adet, kalan_adet, durum, birakma_tarihi, son_gecerlilik FROM v_askilarim WHERE durum = 'ASKIDA' ORDER BY birakma_tarihi DESC");
        }
        else
        {
            ViewBag.Isletmeler = await Vt.SecAsync("SELECT isletme_id, isletme_adi FROM isletme ORDER BY isletme_id");
            ViewBag.Isletme = await Vt.SecAsync(@"
                SELECT i.isletme_id, i.isletme_adi, i.isletme_turu, il.il_adi, ic.ilce_adi, i.adres,
                       fn_isletme_dayanisma_puani(i.isletme_id) AS dayanisma_puani
                  FROM isletme i JOIN ilce ic ON ic.ilce_id = i.ilce_id JOIN il ON il.il_id = ic.il_id
                 WHERE i.isletme_id = @id", ("id", id));
            ViewBag.Stok = await Vt.SecAsync("SELECT urun_id, urun_adi, kategori_adi, stok, birim, en_yakin_skt, skt_kalan_gun, stok_durumu FROM v_isletme_stok WHERE isletme_id = @id ORDER BY urun_adi", ("id", id));
            ViewBag.Skt = await Vt.SecAsync("SELECT parti_id, urun_adi, kalan_miktar, birim, skt, kalan_gun FROM v_skt_yaklasan WHERE isletme_id = @id ORDER BY skt", ("id", id));
            ViewBag.Askilar = await Vt.SecAsync(@"
                SELECT a.askida_id, u.urun_adi, a.kaynak, a.adet, a.kalan_adet, a.durum, a.birakma_tarihi, a.son_gecerlilik
                  FROM askida_urun a JOIN urun u ON u.urun_id = a.urun_id
                 WHERE a.isletme_id = @id AND a.durum = 'ASKIDA' ORDER BY a.birakma_tarihi DESC", ("id", id));
        }
        ViewBag.Urunler = await Vt.SecAsync("SELECT urun_id, urun_adi, birim, skt_takibi FROM urun ORDER BY urun_adi");
        return View();
    }

    [HttpPost]
    public async Task<IActionResult> StokGirisi(uint isletme, uint urun, int miktar, DateTime? skt, decimal alisFiyati)
    {
        var s = await Vt.ProsedurAsync("sp_stok_girisi", new[] { "parti" },
            ("isletme", isletme), ("urun", urun), ("miktar", miktar), ("skt", skt?.Date), ("fiyat", alisFiyati));
        Bildir(s, $"Stok girişi yapıldı. Yeni parti no: {s.Cikti.GetValueOrDefault("parti")}");
        return RedirectToAction(nameof(Index), new { isletme });
    }

    [HttpPost]
    public async Task<IActionResult> Satis(uint isletme, uint urun, int miktar)
    {
        var s = await Vt.ProsedurAsync("sp_satis_yap", new[] { "satilan" },
            ("isletme", isletme), ("urun", urun), ("miktar", miktar));
        Bildir(s, $"Satış tamamlandı: {s.Cikti.GetValueOrDefault("satilan")} birim (SKT'si en yakın partiden düşüldü).");
        return RedirectToAction(nameof(Index), new { isletme });
    }

    [HttpPost]
    public async Task<IActionResult> AskiyaBirak(uint isletme, uint urun, int adet, uint? bagisci)
    {
        var s = await Vt.ProsedurAsync("sp_askiya_birak", new[] { "askida" },
            ("isletme", isletme), ("urun", urun), ("adet", adet), ("bagisci", bagisci));
        Bildir(s, $"Ürün askıya bırakıldı (askı no {s.Cikti.GetValueOrDefault("askida")}).");
        return RedirectToAction(nameof(Index), new { isletme });
    }

    [HttpPost]
    public async Task<IActionResult> AskidanVer(uint isletme, uint askida, uint alici, int adet)
    {
        var s = await Vt.ProsedurAsync("sp_askidan_teslim_al", new[] { "kod" },
            ("askida", askida), ("alici", alici), ("adet", adet));
        Bildir(s, $"Teslim edildi. Teslim kodu: {s.Cikti.GetValueOrDefault("kod")}");
        return RedirectToAction(nameof(Index), new { isletme });
    }

    [HttpPost]
    public async Task<IActionResult> BagisaDonustur(uint isletme, int gun)
    {
        var s = await Vt.ProsedurAsync("sp_skt_bagisa_donustur", new[] { "donusen" },
            ("isletme", isletme), ("gun", gun));
        Bildir(s, $"{s.Cikti.GetValueOrDefault("donusen")} birim ürün çöpe gitmek yerine bağışa dönüştürüldü.");
        return RedirectToAction(nameof(Index), new { isletme });
    }
}
