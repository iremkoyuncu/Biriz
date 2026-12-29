using Biriz.Web.Services;
using Microsoft.AspNetCore.Mvc;

namespace Biriz.Web.Controllers;

/// <summary>Afet modu: afeti başlat/kapat, barınma, toplanma alanları, gönüllü görevi.</summary>
public class AfetController : TemelController
{
    public AfetController(Veritabani vt) : base(vt) { }

    public async Task<IActionResult> Index(uint? afet)
    {
        var afetler = await Vt.SecAsync("SELECT * FROM v_aktif_afetler ORDER BY afet_id");
        ViewBag.Afetler = afetler;
        if (afet == null && afetler.Tamam && afetler.Satirlar.Count > 0)
            afet = Convert.ToUInt32(afetler.Hucre(0, "afet_id"));
        ViewBag.AfetId = afet;

        ViewBag.Alanlar = await Vt.SecAsync(@"
            SELECT alan_id, ilce_adi, alan_adi, kapasite, mevcut_kisi, bos_yer, doluluk_yuzde, doluluk_durumu
              FROM v_alan_doluluk WHERE afet_id = @a ORDER BY doluluk_yuzde DESC", ("a", afet));
        ViewBag.Bagislar = await Vt.SecAsync(@"
            SELECT bagis_tarihi, bagisci, urun_adi, miktar, dagitilan, kalan_miktar, birim, skt
              FROM v_afet_bagislari WHERE afet_id = @a ORDER BY bagis_tarihi DESC LIMIT 50", ("a", afet));
        ViewBag.Iller = await Vt.SecAsync("SELECT il_id, il_adi FROM il ORDER BY il_adi");
        return View();
    }

    [HttpPost]
    public async Task<IActionResult> Baslat(string tur, string ad, uint il)
    {
        var s = await Vt.ProsedurAsync("sp_afet_modu_baslat", new[] { "afet" }, ("tur", tur), ("ad", ad), ("il", il));
        Bildir(s, $"AFET MODU BAŞLADI (afet no {s.Cikti.GetValueOrDefault("afet")}). İldeki tüm ilçeler afet bölgesine alındı; " +
                  "bu ildeki işletmelerin SKT bağışları artık afete yönlenir.");
        return RedirectToAction(nameof(Index), new { afet = s.Cikti.GetValueOrDefault("afet") });
    }

    [HttpPost]
    public async Task<IActionResult> Kapat(uint afet)
    {
        var s = await Vt.ProsedurAsync("sp_afet_kapat", Array.Empty<string>(), ("afet", afet));
        Bildir(s, "Afet kapatıldı, barınma kayıtları sonlandırıldı. Sistem günlük dayanışma moduna döndü.");
        return RedirectToAction(nameof(Index));
    }

    [HttpPost]
    public async Task<IActionResult> Barinma(uint afet, uint kullanici, uint alan)
    {
        var s = await Vt.ProsedurAsync("sp_barinma_kaydet", new[] { "mesaj" },
            ("afet", afet), ("kullanici", kullanici), ("alan", alan));
        Bildir(s, s.Cikti.GetValueOrDefault("mesaj")?.ToString() ?? "Kayıt yapıldı.");
        return RedirectToAction(nameof(Index), new { afet });
    }

    [HttpPost]
    public async Task<IActionResult> GorevAta(uint afet, uint? alan, string gorevTuru)
    {
        var s = await Vt.ProsedurAsync("sp_gonullu_gorev_ata", new[] { "gonullu", "gorev" },
            ("afet", afet), ("alan", alan), ("tur", gorevTuru));
        Bildir(s, $"Görev {s.Cikti.GetValueOrDefault("gorev")} oluşturuldu, gönüllü {s.Cikti.GetValueOrDefault("gonullu")} atandı (uzmanlığı uyan, en az yüklü).");
        return RedirectToAction(nameof(Index), new { afet });
    }
}
