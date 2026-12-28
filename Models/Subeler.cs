namespace BankBackend.Models;
public class Subeler
{
    public int SubeId { get; set; }
    public string SubeKodu { get; set; } = null!;
    public string SubeAdi { get; set; } = null!;
    public string Adres { get; set; } = null!;
    [System.Text.Json.Serialization.JsonIgnore]
    public ICollection<Hesaplar> Hesaplar { get; set; } = new List<Hesaplar>();
}
