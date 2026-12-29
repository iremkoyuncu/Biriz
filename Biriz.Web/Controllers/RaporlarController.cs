using Biriz.Web.Services;
using Microsoft.AspNetCore.Mvc;

namespace Biriz.Web.Controllers;

/// <summary>Toplu istatistikler: kişisel veri içermez.</summary>
public class RaporlarController : TemelController
{
    public RaporlarController(Veritabani vt) : base(vt) { }

    public async Task<IActionResult> Index()
    {
        ViewBag.Ilceler = await Vt.SecAsync("SELECT * FROM v_ilce_dayanisma ORDER BY il_adi, ilce_adi");
        ViewBag.Isletmeler = await Vt.SecAsync(@"
            SELECT isletme_adi, isletme_turu, ilce_adi, satis, askiya, bagis, fire, dayanisma_puani
              FROM v_isletme_dayanisma ORDER BY dayanisma_puani DESC LIMIT 20");
        ViewBag.Afetler = await Vt.SecAsync("SELECT * FROM v_aktif_afetler");
        ViewBag.Alanlar = await Vt.SecAsync(@"
            SELECT ilce_adi, alan_adi, kapasite, mevcut_kisi, doluluk_yuzde, doluluk_durumu
              FROM v_alan_doluluk ORDER BY doluluk_yuzde DESC");
        return View();
    }
}
