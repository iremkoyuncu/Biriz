namespace Biriz.Web.Services;

/// <summary>Oturum anahtarları, uygulama rolleri ve demo hesapları.</summary>
public static class OturumBilgisi
{
    public const string Kullanici = "bz_kullanici";
    public const string Sifre = "bz_sifre";
    public const string Rol = "bz_rol";

    public const string Yonetici = "yonetici";
    public const string Isletme = "isletme";
    public const string Gonullu = "gonullu";
    public const string Koordinator = "koordinator";
    public const string Raporlama = "raporlama";
    public const string Uygulama = "uygulama";

    /// <summary>CURRENT_ROLE() çıktısından ("`rol_isletme`@`%`") uygulama rolünü çıkarır.</summary>
    public static string RolBul(string currentRole)
    {
        var r = currentRole.ToLowerInvariant();
        if (r.Contains("rol_isletme")) return Isletme;
        if (r.Contains("rol_gonullu")) return Gonullu;
        if (r.Contains("rol_afet_koordinator")) return Koordinator;
        if (r.Contains("rol_raporlama")) return Raporlama;
        if (r.Contains("rol_uygulama")) return Uygulama;
        return Yonetici;   // rol_yonetici ya da root
    }

    public static string RolAdi(string? rol) => rol switch
    {
        Yonetici => "Sistem Yöneticisi",
        Isletme => "İşletme",
        Gonullu => "Gönüllü",
        Koordinator => "Afet Koordinatörü",
        Raporlama => "Raporlama",
        Uygulama => "Vatandaş Ekranı",
        _ => "-",
    };

    public static string RolRengi(string? rol) => rol switch
    {
        Yonetici => "danger",
        Isletme => "success",
        Gonullu => "info",
        Koordinator => "warning",
        Raporlama => "secondary",
        _ => "light",
    };

    /// <summary>Rolün giriş sonrası açılış sayfası.</summary>
    public static (string Controller, string Action) Acilis(string? rol) => rol switch
    {
        Isletme => ("Market", "Index"),
        Gonullu => ("Gonullu", "Index"),
        Koordinator => ("Afet", "Index"),
        Uygulama => ("Askida", "Index"),
        _ => ("Panel", "Index"),
    };

    public static readonly (string Kullanici, string Sifre, string Aciklama)[] DemoHesaplar =
    {
        ("sistem_yonetici",  "Yonetici2026!",    "Sistem yöneticisi: tüm veriler açık"),
        ("bereket_market",   "Market2026!",      "Bereket Market: sadece kendi stoğu"),
        ("afet_koordinator", "Koordinator2026!", "Afet koordinatörü: kişisel veriler maskeli"),
        ("gonullu1",         "Gonullu2026!",     "Gönüllü: sadece kendi teslimatları"),
        ("rapor_kullanici",  "Rapor2026!",       "Raporlama: sadece toplu istatistik"),
        ("birizapp",         "App2026!",         "Vatandaş ekranı: askıdaki ürünler"),
    };
}
