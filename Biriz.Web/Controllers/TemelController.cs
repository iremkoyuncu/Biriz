using Biriz.Web.Services;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.Filters;

namespace Biriz.Web.Controllers;

/// <summary>Giriş gerektiren tüm sayfaların ortak atası.</summary>
public abstract class TemelController : Controller
{
    protected readonly Veritabani Vt;

    protected TemelController(Veritabani vt) => Vt = vt;

    protected string? Rol => HttpContext.Session.GetString(OturumBilgisi.Rol);

    protected bool RolMu(params string[] roller) => Rol != null && roller.Contains(Rol);

    public override async Task OnActionExecutionAsync(ActionExecutingContext context, ActionExecutionDelegate next)
    {
        if (HttpContext.Session.GetString(OturumBilgisi.Kullanici) == null)
        {
            context.Result = RedirectToAction("Giris", "Hesap");
            return;
        }
        ViewBag.Kullanici = HttpContext.Session.GetString(OturumBilgisi.Kullanici);
        ViewBag.Rol = Rol;

        // Afet modu uyarısı: aktif afet varsa her sayfanın üstünde gösterilir.
        // v_aktif_afetler'i görme yetkisi olmayan rolde sorgu sessizce boş döner.
        var afet = await Vt.SecAsync("SELECT afet_adi, il_adi, gecen_gun FROM v_aktif_afetler ORDER BY afet_id");
        if (afet.Tamam && afet.Satirlar.Count > 0)
            ViewBag.AktifAfetler = afet;

        await next();
    }

    protected void Bildir(string mesaj, string tur = "success")
    {
        TempData["Bildirim"] = mesaj;
        TempData["BildirimTuru"] = tur;
    }

    protected void Bildir(Sonuc s, string basarili)
    {
        if (s.Tamam) Bildir(basarili);
        else Bildir(s.Hata ?? "Bilinmeyen hata", s.YetkiYok ? "warning" : "danger");
    }
}
