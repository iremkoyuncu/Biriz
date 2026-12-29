using Biriz.Web.Services;
using Microsoft.AspNetCore.Mvc;

namespace Biriz.Web.Controllers;

/// <summary>İhtiyaç talepleri: aciliyet sırası, eşleştirme, yeni talep.</summary>
public class TaleplerController : TemelController
{
    public TaleplerController(Veritabani vt) : base(vt) { }

    public async Task<IActionResult> Index(string? tur)
    {
        tur = tur is "AFET" or "GUNLUK" ? tur : null;
        ViewBag.Tur = tur;
        ViewBag.Talepler = await Vt.SecAsync(@"
            SELECT talep_id, aciliyet_skoru, talep_turu, il_adi, ilce_adi, urun_adi, kategori_adi,
                   eksik_miktar, birim, durum, bekleme_saat, ozel_durum
              FROM v_acil_talepler
             WHERE (@t IS NULL OR talep_turu = @t)
             ORDER BY aciliyet_skoru DESC, bekleme_saat DESC
             LIMIT 100", ("t", tur));
        ViewBag.Urunler = await Vt.SecAsync("SELECT urun_id, urun_adi FROM urun ORDER BY urun_adi");
        ViewBag.Afetler = await Vt.SecAsync("SELECT afet_id, afet_adi FROM v_aktif_afetler");
        return View();
    }

    [HttpPost]
    public async Task<IActionResult> Eslestir(uint id, string? tur)
    {
        var s = await Vt.ProsedurAsync("sp_talep_eslestir", new[] { "verilen" }, ("talep", id));
        if (s.Tamam && Convert.ToInt32(s.Cikti.GetValueOrDefault("verilen") ?? 0) == 0)
            Bildir($"Talep {id} için şu an uygun bağış yok.", "info");
        else
            Bildir(s, $"Talep {id}: {s.Cikti.GetValueOrDefault("verilen")} birim bağış eşleştirildi, teslimat oluşturuldu.");
        return RedirectToAction(nameof(Index), new { tur });
    }

    [HttpPost]
    public async Task<IActionResult> TopluEslestir(int adet, string? tur)
    {
        var s = await Vt.ProsedurAsync("sp_toplu_eslestir", new[] { "islenen", "eslesen", "toplam" }, ("adet", adet));
        Bildir(s, $"En acil {s.Cikti.GetValueOrDefault("islenen")} talep işlendi: {s.Cikti.GetValueOrDefault("eslesen")} tanesine " +
                  $"toplam {s.Cikti.GetValueOrDefault("toplam")} birim bağış verildi.");
        return RedirectToAction(nameof(Index), new { tur });
    }

    [HttpPost]
    public async Task<IActionResult> Yeni(uint kullanici, uint urun, int miktar, uint? afet, string? aciklama)
    {
        // Koordinatörün bu tabloda sadece bu kolonlara INSERT yetkisi var (kolon bazlı yetki)
        var s = await Vt.CalistirAsync(@"
            INSERT INTO ihtiyac_talebi (kullanici_id, urun_id, miktar, talep_turu, afet_id, aciklama)
            VALUES (@k, @u, @m, @tur, @a, @acik)",
            ("k", kullanici), ("u", urun), ("m", miktar), ("tur", afet == null ? "GUNLUK" : "AFET"),
            ("a", afet), ("acik", string.IsNullOrWhiteSpace(aciklama) ? null : aciklama));
        Bildir(s, $"Talep kaydedildi (no {s.Cikti.GetValueOrDefault("son_id")}).");
        return RedirectToAction(nameof(Index));
    }
}
