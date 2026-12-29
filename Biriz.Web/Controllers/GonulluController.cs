using Biriz.Web.Services;
using Microsoft.AspNetCore.Mvc;

namespace Biriz.Web.Controllers;

/// <summary>Gönüllü ekranı: sadece kendi teslimat ve görevleri (satır bazlı view'lar).</summary>
public class GonulluController : TemelController
{
    public GonulluController(Veritabani vt) : base(vt) { }

    public async Task<IActionResult> Index()
    {
        ViewBag.Teslimatlar = await Vt.SecAsync("SELECT * FROM v_teslimatlarim ORDER BY durum = 'YOLDA' DESC, teslimat_tarihi DESC");
        ViewBag.Gorevler = await Vt.SecAsync("SELECT * FROM v_gorevlerim ORDER BY baslangic DESC");
        return View();
    }

    [HttpPost]
    public async Task<IActionResult> Tamamla(uint id)
    {
        var s = await Vt.ProsedurAsync("sp_teslimatimi_tamamla", Array.Empty<string>(), ("id", id));
        Bildir(s, $"Teslimat {id} teslim edildi olarak işaretlendi.");
        return RedirectToAction(nameof(Index));
    }
}
