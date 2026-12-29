using Biriz.Web.Services;
using Microsoft.AspNetCore.Mvc;

namespace Biriz.Web.Controllers;

public class HesapController : Controller
{
    private readonly Veritabani _vt;

    public HesapController(Veritabani vt) => _vt = vt;

    [HttpGet]
    public IActionResult Giris() => View();

    [HttpPost]
    public async Task<IActionResult> Giris(string kullanici, string sifre)
    {
        kullanici = (kullanici ?? "").Trim();
        if (kullanici.Length == 0)
        {
            ViewBag.Hata = "Kullanıcı adı boş olamaz.";
            return View();
        }

        var (tamam, rol, hata) = await _vt.GirisAsync(kullanici, sifre ?? "");
        if (!tamam)
        {
            ViewBag.Hata = hata;
            ViewBag.KullaniciAdi = kullanici;
            return View();
        }

        HttpContext.Session.SetString(OturumBilgisi.Kullanici, kullanici);
        HttpContext.Session.SetString(OturumBilgisi.Sifre, sifre ?? "");
        HttpContext.Session.SetString(OturumBilgisi.Rol, rol!);

        var (c, a) = OturumBilgisi.Acilis(rol);
        return RedirectToAction(a, c);
    }

    [HttpPost]
    public IActionResult Cikis()
    {
        HttpContext.Session.Clear();
        return RedirectToAction(nameof(Giris));
    }
}
