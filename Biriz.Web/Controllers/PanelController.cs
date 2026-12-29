using Biriz.Web.Services;
using Microsoft.AspNetCore.Mvc;

namespace Biriz.Web.Controllers;

/// <summary>Genel bakış: günlük dayanışma + afet modu özetleri.</summary>
public class PanelController : TemelController
{
    public PanelController(Veritabani vt) : base(vt) { }

    public async Task<IActionResult> Index()
    {
        if (RolMu(OturumBilgisi.Isletme, OturumBilgisi.Gonullu))
        {
            var (c, a) = OturumBilgisi.Acilis(Rol);
            return RedirectToAction(a, c);
        }

        ViewBag.Ozet = await Vt.SecAsync(@"
            SELECT SUM(isletme_sayisi)   AS isletme,
                   SUM(askiya_birakilan) AS askiya,
                   SUM(askidan_teslim)   AS teslim,
                   ROUND(AVG(karsilanma_orani), 1) AS oran
              FROM v_ilce_dayanisma");
        ViewBag.Afetler = await Vt.SecAsync("SELECT * FROM v_aktif_afetler");
        ViewBag.EnDayanismaci = await Vt.SecAsync(@"
            SELECT isletme_adi, isletme_turu, ilce_adi, askiya, bagis, fire, dayanisma_puani
              FROM v_isletme_dayanisma ORDER BY dayanisma_puani DESC LIMIT 8");
        ViewBag.Ilceler = await Vt.SecAsync(@"
            SELECT il_adi, ilce_adi, isletme_sayisi, askiya_birakilan, askidan_teslim, karsilanma_orani
              FROM v_ilce_dayanisma ORDER BY askiya_birakilan DESC LIMIT 10");
        return View();
    }

    public IActionResult Hata() => View();
}
