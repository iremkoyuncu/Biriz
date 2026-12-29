using Biriz.Web.Services;
using Microsoft.AspNetCore.Mvc;

namespace Biriz.Web.Controllers;

/// <summary>
/// Kullanıcı listesi. Herkes maskeli view'ı ister; "açık veri" sekmesi ham tabloyu ister
/// ve bunu sadece yönetici görebilir. Karar uygulamada değil, MySQL'dedir.
/// </summary>
public class KullanicilarController : TemelController
{
    public KullanicilarController(Veritabani vt) : base(vt) { }

    public async Task<IActionResult> Index(string? ara, bool acik = false)
    {
        ViewBag.Ara = ara;
        ViewBag.Acik = acik;
        var desen = string.IsNullOrWhiteSpace(ara) ? null : "%" + ara.Trim() + "%";

        ViewBag.Liste = acik
            ? await Vt.SecAsync(@"
                SELECT k.kullanici_id, k.ad, k.soyad, k.tc_kimlik, k.telefon, k.eposta, fn_yas(k.dogum_tarihi) AS yas,
                       k.cinsiyet, k.ozel_durum, ic.ilce_adi
                  FROM kullanici k JOIN ilce ic ON ic.ilce_id = k.ilce_id
                 WHERE (@d IS NULL OR ic.ilce_adi LIKE @d OR k.soyad LIKE @d)
                 ORDER BY k.kullanici_id LIMIT 100", ("d", desen))
            : await Vt.SecAsync(@"
                SELECT * FROM v_kullanici_maskeli
                 WHERE (@d IS NULL OR ilce_adi LIKE @d OR il_adi LIKE @d)
                 ORDER BY kullanici_id LIMIT 100", ("d", desen));
        return View();
    }
}
