using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Identity;
using Microsoft.EntityFrameworkCore;
using BankBackend.Data;
using BankBackend.Models;
using BankBackend.Security;
using System.Data;
using Npgsql;

namespace BankBackend.Controllers;
public record CustomerUpdate(string Ad, string Soyad);
public record CustomerRequest(string Ad, string Soyad, string TcKimlikNo, string Sifre, string Rol);
[Route("api/[controller]")]
[ApiController, Authorize(Roles = BankIdentity.Staff)]
public class MusterilersController(BankDbContext context, IPasswordHasher<Musteriler> hasher) : ControllerBase
{
    [HttpGet]
    public async Task<ActionResult<IEnumerable<Musteriler>>> GetMusterilers() => await context.Musterilers.AsNoTracking().OrderBy(m => m.MusteriId).ToListAsync();
    [HttpGet("{id}")]
    public async Task<ActionResult<Musteriler>> GetMusteriler(int id) {
        var customer = await context.Musterilers.FindAsync(id);
        if (customer is null) return NotFound();
        return customer;
    }
    [HttpGet("Ara")]
    public async Task<ActionResult<IEnumerable<Musteriler>>> Ara([FromQuery] string? term) {
        var q = context.Musterilers.AsNoTracking();
        if (!string.IsNullOrWhiteSpace(term)) {
            term = term.Trim().ToLowerInvariant();
            bool numeric = int.TryParse(term, out int id);
            q = q.Where(m => (numeric && m.MusteriId == id) || m.Ad.ToLower().Contains(term) || m.Soyad.ToLower().Contains(term) || m.TcKimlikNo.StartsWith(term));
        }
        return await q.OrderBy(m => m.MusteriId).ToListAsync();
    }
    [HttpGet("Istatistik")]
    public async Task<ActionResult<object>> GetIstatistik() {
        var stats = await context.GenelIstatistikler.FromSqlRaw("SELECT * FROM public.sp_genelistatistik()").FirstOrDefaultAsync();
        if (stats is null) return NotFound();
        return new { ToplamMusteri = stats.toplam_musteri, ToplamPara = stats.toplam_para, ToplamIslem = stats.toplam_islem, ToplamRisk = stats.toplam_risk };
    }
    [HttpPut("{id}/Rol")]
    public async Task<IActionResult> UpdateRol(int id, [FromBody] string yeniRol) {
        var role = yeniRol?.Trim().ToUpperInvariant();
        if (!BankIdentity.ValidRole(role) || id == User.CustomerId()) return BadRequest("Gecersiz rol veya kendi rolunuzu degistiremezsiniz.");
        var customer = await context.Musterilers.FindAsync(id);
        if (customer is null) return NotFound();
        if (!customer.AktifMi) return BadRequest("Kapali musteri.");
        if (!User.IsInRole("PATRON") && (role == "PATRON" || customer.Rol == "PATRON")) return Forbid();
        customer.Rol = role; await context.SaveChangesAsync(); return Ok();
    }
    [HttpPost]
    public async Task<ActionResult<Musteriler>> PostMusteriler(CustomerRequest request) {
        var role = request.Rol?.Trim().ToUpperInvariant();
        if (string.IsNullOrWhiteSpace(request.Ad) || request.Ad.Length > 50 || string.IsNullOrWhiteSpace(request.Soyad) || request.Soyad.Length > 50 || request.TcKimlikNo?.Length != 11 || !request.TcKimlikNo.All(char.IsAsciiDigit) || request.Sifre?.Length is null or < 8 or > 128 || request.Sifre == request.TcKimlikNo || !BankIdentity.ValidRole(role)) return BadRequest("Bilgileri kontrol edin. Parola 8-128 karakter olmali, kimlik numarasiyla ayni olmamali.");
        if (role == "PATRON" && !User.IsInRole("PATRON")) return Forbid();
        var customer = new Musteriler { Ad = request.Ad.Trim(), Soyad = request.Soyad.Trim(), TcKimlikNo = request.TcKimlikNo, Rol = role, AktifMi = true, KayitTarihi = DateTime.UtcNow };
        customer.Sifre = hasher.HashPassword(customer, request.Sifre);
        context.Musterilers.Add(customer);
        try { await context.SaveChangesAsync(); }
        catch (DbUpdateException) { return Conflict("Musteri olusturulamadi; kimlik numarasi zaten kayitli olabilir."); }
        return CreatedAtAction(nameof(GetMusteriler), new { id = customer.MusteriId }, customer);
    }
    [HttpPut("{id}")]
    public async Task<IActionResult> Update(int id, CustomerUpdate r) {
        if(string.IsNullOrWhiteSpace(r.Ad) || r.Ad.Trim().Length>50 || string.IsNullOrWhiteSpace(r.Soyad) || r.Soyad.Trim().Length>50) return BadRequest("Ad ve soyad gecersiz.");
        var m=await context.Musterilers.FindAsync(id); if(m is null) return NotFound();
        if(!m.AktifMi) return Conflict("Kapali musteri.");
        if(m.Rol=="PATRON" && !User.IsInRole("PATRON")) return Forbid();
        m.Ad=r.Ad.Trim(); m.Soyad=r.Soyad.Trim(); await context.SaveChangesAsync(); return NoContent();
    }
    [HttpDelete("{id}")]
    public async Task<IActionResult> DeleteMusteriler(int id) {
        if (id == User.CustomerId()) return BadRequest("Kendi hesabinizi kapatamazsiniz.");
        await using var tx = await context.Database.BeginTransactionAsync(IsolationLevel.Serializable);
        try {
            var customer = await context.Musterilers.FindAsync(id);
            if (customer is null) return NotFound();
            if (customer.Rol == "PATRON" && !User.IsInRole("PATRON")) return Forbid();
            if (await context.Hesaplars.AnyAsync(h => h.MusteriId == id && (h.AktifMi == true || h.Bakiye != 0))) return Conflict("Once tum hesaplari sifir bakiye ile kapatin.");
            if(await context.Hesaplars.AnyAsync(h=>h.MusteriId==id)) customer.AktifMi=false; else context.Musterilers.Remove(customer);
            await context.SaveChangesAsync(); await tx.CommitAsync(); return NoContent();
        } catch (DbUpdateException) { return Conflict("Musteri kapatilamadi."); }
          catch (PostgresException) { return Conflict("Musteri kapatilamadi."); }
    }
}
