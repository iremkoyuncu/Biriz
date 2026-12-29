using System.Globalization;

namespace Biriz.Web.Services;

/// <summary>Tablo başlıkları, rozet renkleri ve sayı/tarih biçimleri.</summary>
public static class Bicim
{
    public static readonly CultureInfo Tr = new("tr-TR");

    private static readonly Dictionary<string, string> Adlar = new()
    {
        ["isletme_id"] = "No", ["isletme_adi"] = "İşletme", ["isletme_turu"] = "Tür", ["urun_id"] = "Ürün No",
        ["urun_adi"] = "Ürün", ["kategori_adi"] = "Kategori", ["birim"] = "Birim", ["stok"] = "Stok",
        ["en_yakin_skt"] = "En Yakın SKT", ["skt_kalan_gun"] = "SKT'ye Gün", ["stok_durumu"] = "Durum",
        ["parti_id"] = "Parti", ["kalan_miktar"] = "Kalan", ["skt"] = "SKT", ["kalan_gun"] = "Kalan Gün",
        ["askida_id"] = "Askı No", ["il_adi"] = "İl", ["ilce_adi"] = "İlçe", ["kalan_adet"] = "Kalan",
        ["adet"] = "Adet", ["son_gecerlilik"] = "Son Geçerlilik", ["kaynak"] = "Bırakan",
        ["birakma_tarihi"] = "Bırakılma", ["satis"] = "Satış", ["askiya"] = "Askıya", ["bagis"] = "Bağış",
        ["fire"] = "Fire", ["dayanisma_puani"] = "Dayanışma Puanı", ["isletme_sayisi"] = "İşletme",
        ["askiya_birakilan"] = "Askıya Bırakılan", ["askidan_teslim"] = "Askıdan Teslim",
        ["gunluk_talep"] = "Günlük Talep", ["karsilanma_orani"] = "Karşılanma %", ["afet_id"] = "Afet",
        ["afet_turu"] = "Afet Türü", ["afet_adi"] = "Afet", ["gecen_gun"] = "Geçen Gün",
        ["etkilenen_ilce"] = "Etkilenen İlçe", ["barinan_kisi"] = "Barınan", ["bekleyen_talep"] = "Bekleyen Talep",
        ["karsilanan_talep"] = "Karşılanan", ["bagis_stogu"] = "Bağış Stoğu", ["alan_id"] = "Alan",
        ["alan_adi"] = "Toplanma Alanı", ["kapasite"] = "Kapasite", ["mevcut_kisi"] = "Mevcut",
        ["bos_yer"] = "Boş", ["doluluk_yuzde"] = "Doluluk", ["doluluk_durumu"] = "Durum",
        ["talep_id"] = "Talep", ["aciliyet_skoru"] = "Aciliyet", ["talep_turu"] = "Tür",
        ["eksik_miktar"] = "Eksik", ["durum"] = "Durum", ["bekleme_saat"] = "Bekleme (sa)",
        ["ozel_durum"] = "Özel Durum", ["ozel_durum_var"] = "Özel Durum", ["kullanici_id"] = "No",
        ["ad"] = "Ad", ["soyad"] = "Soyad", ["tc_kimlik"] = "TC Kimlik", ["telefon"] = "Telefon",
        ["yas"] = "Yaş", ["cinsiyet"] = "Cins.", ["teslimat_id"] = "Teslimat", ["miktar"] = "Miktar",
        ["alici"] = "Alıcı", ["teslimat_tarihi"] = "Tarih", ["gorev_id"] = "Görev", ["gorev_turu"] = "Görev",
        ["baslangic"] = "Başlangıç", ["bitis"] = "Bitiş", ["adres"] = "Adres", ["eposta"] = "E-posta",
        ["dogum_tarihi"] = "Doğum Tarihi", ["bagisci"] = "Bağışçı", ["dagitilan"] = "Dağıtılan", ["bagis_tarihi"] = "Tarih",
    };

    public static string Baslik(string kolon) =>
        Adlar.TryGetValue(kolon, out var a) ? a : Tr.TextInfo.ToTitleCase(kolon.Replace('_', ' '));

    /// <summary>Durum gibi kolonlar rozet olarak çizilir; değilse null döner.</summary>
    public static string? Rozet(string kolon, object? deger)
    {
        var d = deger?.ToString() ?? "";
        return kolon switch
        {
            "durum" => d switch
            {
                "BEKLIYOR" or "ATANDI" => "danger",
                "KISMI" or "YOLDA" or "DEVAM" => "warning",
                "KARSILANDI" or "TESLIM_EDILDI" or "TAMAMLANDI" or "ASKIDA" => "success",
                _ => "secondary",
            },
            "stok_durumu" => d switch { "KRITIK" => "danger", "AZ" => "warning", _ => "success" },
            "doluluk_durumu" => d switch { "DOLU" => "danger", "YOGUN" => "warning", _ => "success" },
            "talep_turu" => d == "AFET" ? "danger" : "primary",
            "kaynak" => d == "ISLETME" ? "success" : "info",
            "ozel_durum" => d == "YOK" ? null : "info",
            "ozel_durum_var" => d == "EVET" ? "info" : null,
            "skt_kalan_gun" or "kalan_gun" => int.TryParse(d, out var g) ? (g <= 3 ? "danger" : g <= 7 ? "warning" : null) : null,
            "aciliyet_skoru" => int.TryParse(d, out var p) ? (p >= 80 ? "danger" : p >= 60 ? "warning" : "secondary") : null,
            _ => null,
        };
    }

    public static string Yaz(object? v) => v switch
    {
        null => "—",
        DateTime t when t.TimeOfDay == TimeSpan.Zero => t.ToString("dd.MM.yyyy", Tr),
        DateTime t => t.ToString("dd.MM.yyyy HH:mm", Tr),
        DateOnly t => t.ToString("dd.MM.yyyy", Tr),
        decimal m => m.ToString("0.##", Tr),
        double m => m.ToString("0.##", Tr),
        float m => m.ToString("0.##", Tr),
        bool b => b ? "Evet" : "Hayır",
        int or long or uint or ulong or short or ushort or sbyte or byte => Convert.ToInt64(v).ToString("N0", Tr),
        _ => v.ToString()!.Replace('_', ' '),
    };

    public static decimal Sayi(object? v) => v == null ? 0 : Convert.ToDecimal(v, CultureInfo.InvariantCulture);
}
