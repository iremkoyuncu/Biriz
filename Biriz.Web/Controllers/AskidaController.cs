using Biriz.Web.Services;
using Microsoft.AspNetCore.Mvc;

namespace Biriz.Web.Controllers;

/// <summary>Askıdaki ürünler: herkes görebilir, bırakanın kimliği gösterilmez.</summary>
public class AskidaController : TemelController
{
    public AskidaController(Veritabani vt) : base(vt) { }

    public async Task<IActionResult> Index(string? il)
    {
        ViewBag.Il = il;
        ViewBag.Iller = await Vt.SecAsync("SELECT DISTINCT il_adi FROM v_askidaki_urunler ORDER BY il_adi");
        ViewBag.Liste = await Vt.SecAsync(@"
            SELECT askida_id, il_adi, ilce_adi, isletme_adi, urun_adi, kalan_adet, son_gecerlilik, kaynak, birakma_tarihi
              FROM v_askidaki_urunler
             WHERE (@il IS NULL OR il_adi = @il)
             ORDER BY son_gecerlilik IS NULL, son_gecerlilik, birakma_tarihi
             LIMIT 200", ("il", string.IsNullOrEmpty(il) ? null : il));
        return View();
    }

    [HttpPost]
    public async Task<IActionResult> TeslimAl(uint askida, uint alici, int adet, string? il)
    {
        var s = await Vt.ProsedurAsync("sp_askidan_teslim_al", new[] { "kod" },
            ("askida", askida), ("alici", alici), ("adet", adet));
        Bildir(s, $"Teslim kodunuz: {s.Cikti.GetValueOrDefault("kod")}. İşletmede bu kodu gösterin.");
        return RedirectToAction(nameof(Index), new { il });
    }
}
