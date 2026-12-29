using MySqlConnector;

namespace Biriz.Web.Services;

/// <summary>SELECT sonucu: kolon adları ve satırlar (ya da hata mesajı).</summary>
public class Tablo
{
    public List<string> Kolonlar { get; } = new();
    public List<object?[]> Satirlar { get; } = new();
    public string? Hata { get; set; }
    public bool YetkiYok { get; set; }
    public bool Tamam => Hata == null;

    public object? Hucre(int satir, string kolon)
    {
        int i = Kolonlar.IndexOf(kolon);
        return i < 0 || satir >= Satirlar.Count ? null : Satirlar[satir][i];
    }
}

/// <summary>INSERT / UPDATE / CALL sonucu.</summary>
public class Sonuc
{
    public bool Tamam { get; set; }
    public string? Hata { get; set; }
    public bool YetkiYok { get; set; }
    public Dictionary<string, object?> Cikti { get; } = new();
}

/// <summary>
/// Birİz veritabanı erişimi.
/// Uygulamanın tek bir "süper kullanıcısı" yoktur: her istek, giriş yapan kişinin
/// KENDİ MySQL hesabıyla açılır. Kim neyi görür, hangi satırı değiştirir, hangi veri
/// maskelenir; bunların hepsine veritabanı karar verir (07_yetkilendirme.sql).
/// Tüm sorgular parametreli çalışır (SQL injection'a karşı).
/// </summary>
public class Veritabani
{
    // 1044/1045 erişim reddi, 1142 tablo, 1143 kolon, 1370 rutin yetkisi
    private static readonly HashSet<int> YetkiKodlari = new() { 1044, 1045, 1142, 1143, 1227, 1370 };

    private readonly IHttpContextAccessor _ctx;
    private readonly IConfiguration _ayar;

    public Veritabani(IHttpContextAccessor ctx, IConfiguration ayar)
    {
        _ctx = ctx;
        _ayar = ayar;
    }

    private string BaglantiMetni(string kullanici, string sifre) => new MySqlConnectionStringBuilder
    {
        Server = _ayar["MySql:Server"] ?? "localhost",
        Port = uint.Parse(_ayar["MySql:Port"] ?? "3306"),
        Database = _ayar["MySql:Database"] ?? "biriz",
        UserID = kullanici,
        Password = sifre,
        CharacterSet = "utf8mb4",
        AllowUserVariables = true,    // CALL sp(..., @o_cikti) için
        ConnectionTimeout = 5,
    }.ConnectionString;

    private MySqlConnection Ac()
    {
        var s = _ctx.HttpContext!.Session;
        var k = s.GetString(OturumBilgisi.Kullanici) ?? throw new InvalidOperationException("Oturum açılmamış.");
        return new MySqlConnection(BaglantiMetni(k, s.GetString(OturumBilgisi.Sifre) ?? ""));
    }

    private static (string Mesaj, bool Yetki) Cevir(MySqlException ex)
    {
        bool yetki = YetkiKodlari.Contains(ex.Number);
        return (yetki ? "Veritabanı bu işleme izin vermedi: " + ex.Message : ex.Message, yetki);
    }

    private static void Bagla(MySqlCommand k, IEnumerable<(string Ad, object? Deger)> p)
    {
        foreach (var (ad, deger) in p)
            k.Parameters.AddWithValue("@" + ad, deger ?? DBNull.Value);
    }

    public async Task<Tablo> SecAsync(string sql, params (string Ad, object? Deger)[] p)
    {
        var t = new Tablo();
        try
        {
            await using var con = Ac();
            await con.OpenAsync();
            await using var k = new MySqlCommand(sql, con);
            Bagla(k, p);
            await using var r = await k.ExecuteReaderAsync();
            for (int i = 0; i < r.FieldCount; i++) t.Kolonlar.Add(r.GetName(i));
            while (await r.ReadAsync())
            {
                var satir = new object?[r.FieldCount];
                for (int i = 0; i < r.FieldCount; i++) satir[i] = r.IsDBNull(i) ? null : r.GetValue(i);
                t.Satirlar.Add(satir);
            }
        }
        catch (MySqlException ex)
        {
            (t.Hata, t.YetkiYok) = Cevir(ex);
        }
        return t;
    }

    public async Task<object?> TekDegerAsync(string sql, params (string Ad, object? Deger)[] p)
    {
        var t = await SecAsync(sql, p);
        return t.Tamam && t.Satirlar.Count > 0 ? t.Satirlar[0][0] : null;
    }

    public async Task<Sonuc> CalistirAsync(string sql, params (string Ad, object? Deger)[] p)
    {
        var s = new Sonuc();
        try
        {
            await using var con = Ac();
            await con.OpenAsync();
            await using var k = new MySqlCommand(sql, con);
            Bagla(k, p);
            s.Cikti["etkilenen"] = await k.ExecuteNonQueryAsync();
            s.Cikti["son_id"] = k.LastInsertedId;
            s.Tamam = true;
        }
        catch (MySqlException ex)
        {
            (s.Hata, s.YetkiYok) = Cevir(ex);
        }
        return s;
    }

    /// <summary>
    /// Stored procedure çağırır. Prosedürlerimizde önce IN, sonra OUT parametreleri gelir:
    /// CALL sp(@a, @b, @o_x, @o_y); ardından SELECT @o_x, @o_y aynı bağlantıda okunur.
    /// </summary>
    public async Task<Sonuc> ProsedurAsync(string ad, string[] ciktilar, params (string Ad, object? Deger)[] girdiler)
    {
        var s = new Sonuc();
        var arg = girdiler.Select(g => "@" + g.Ad).Concat(ciktilar.Select(c => "@o_" + c));
        try
        {
            await using var con = Ac();
            await con.OpenAsync();
            await using (var k = new MySqlCommand($"CALL {ad}({string.Join(", ", arg)})", con))
            {
                Bagla(k, girdiler);
                await k.ExecuteNonQueryAsync();
            }
            if (ciktilar.Length > 0)
            {
                var sql = "SELECT " + string.Join(", ", ciktilar.Select(c => $"@o_{c} AS {c}"));
                await using var k2 = new MySqlCommand(sql, con);
                await using var r = await k2.ExecuteReaderAsync();
                if (await r.ReadAsync())
                    for (int i = 0; i < r.FieldCount; i++)
                        s.Cikti[r.GetName(i)] = r.IsDBNull(i) ? null : r.GetValue(i);
            }
            s.Tamam = true;
        }
        catch (MySqlException ex)
        {
            (s.Hata, s.YetkiYok) = Cevir(ex);
        }
        return s;
    }

    /// <summary>Girişte bağlanmayı dener ve kullanıcının aktif MySQL rolünü bulur.</summary>
    public async Task<(bool Tamam, string? Rol, string? Hata)> GirisAsync(string kullanici, string sifre)
    {
        try
        {
            await using var con = new MySqlConnection(BaglantiMetni(kullanici, sifre));
            await con.OpenAsync();
            await using var k = new MySqlCommand("SELECT CURRENT_ROLE()", con);
            var rol = (await k.ExecuteScalarAsync())?.ToString() ?? "NONE";
            return (true, OturumBilgisi.RolBul(rol), null);
        }
        catch (MySqlException ex)
        {
            return (false, null, ex.Number == 1045
                ? "Kullanıcı adı veya şifre hatalı."
                : "Veritabanına bağlanılamadı: " + ex.Message);
        }
    }
}
