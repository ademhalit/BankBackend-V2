using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Authorization;
using Microsoft.EntityFrameworkCore;
using BankBackend.Data;
using BankBackend.Models;
using BankBackend.Security;
using System.Data;
using Npgsql;

namespace BankBackend.Controllers;
public record NewAccount(int MusteriId, int? SubeId = null, string? HesapAdi = null);
public record AccountUpdate(int SubeId, string HesapAdi);
[Route("api/[controller]")]
[ApiController, Authorize]
public class HesaplarsController(BankDbContext context) : ControllerBase
{
    [HttpGet, Authorize(Roles = BankIdentity.Staff)]
    public async Task<ActionResult<IEnumerable<Hesaplar>>> GetHesaplars() => await context.Hesaplars.AsNoTracking().Include(h=>h.Sube).ToListAsync();
    [HttpGet("{id}")]
    public async Task<ActionResult<Hesaplar>> GetHesaplar(int id) {
        var account = await context.Hesaplars.AsNoTracking().Include(h=>h.Sube).FirstOrDefaultAsync(h => h.HesapId == id);
        if (account is null) return NotFound();
        if (!User.CanAccess(account.MusteriId)) return Forbid();
        return account;
    }
    [HttpGet("Musteri/{musteriId}")]
    public async Task<ActionResult<IEnumerable<Hesaplar>>> GetHesaplarByMusteri(int musteriId) {
        if (!User.CanAccess(musteriId)) return Forbid();
        return await context.Hesaplars.AsNoTracking().Include(h=>h.Sube).Where(h => h.MusteriId == musteriId).OrderBy(h => h.HesapId).ToListAsync();
    }
    [HttpPost]
    public async Task<ActionResult<Hesaplar>> PostHesaplar(NewAccount request) {
        if (!User.CanAccess(request.MusteriId)) return Forbid();
        await using var tx = await context.Database.BeginTransactionAsync(IsolationLevel.Serializable);
        try {
        if (!await context.Musterilers.AnyAsync(m => m.MusteriId == request.MusteriId && m.AktifMi)) return NotFound();
        var name = string.IsNullOrWhiteSpace(request.HesapAdi) ? "Vadesiz Hesap" : request.HesapAdi.Trim();
        if(name.Length > 50) return BadRequest("Hesap adi en fazla 50 karakter.");
        var branchId = request.SubeId ?? await context.Subeler.OrderBy(b=>b.SubeId).Select(b=>(int?)b.SubeId).FirstOrDefaultAsync();
        if(branchId is null || !await context.Subeler.AnyAsync(b=>b.SubeId == branchId)) return BadRequest("Gecerli sube secin.");
        var account = new Hesaplar { MusteriId = request.MusteriId, SubeId=branchId.Value, HesapAdi=name, HesapNo = "TR" + Guid.NewGuid().ToString("N")[..18].ToUpperInvariant(), Bakiye = 0, AktifMi = true, OlusturmaTarihi = DateTime.UtcNow };
        context.Hesaplars.Add(account);
        await context.SaveChangesAsync();
        await tx.CommitAsync();
        return CreatedAtAction(nameof(GetHesaplar), new { id = account.HesapId }, account);
        } catch (DbUpdateException) { return Conflict("Hesap acilamadi."); }
          catch (PostgresException) { return Conflict("Hesap acilamadi."); }
    }
    [HttpPut("{id}"), Authorize(Roles=BankIdentity.Staff)]
    public async Task<IActionResult> Update(int id, AccountUpdate r) {
        if(string.IsNullOrWhiteSpace(r.HesapAdi) || r.HesapAdi.Trim().Length>50) return BadRequest("Hesap adi gecersiz.");
        await using var tx=await context.Database.BeginTransactionAsync(IsolationLevel.Serializable);
        try {
            var h=await context.Hesaplars.FindAsync(id); if(h is null) return NotFound();
            if(h.AktifMi != true) return Conflict("Kapali hesap degistirilemez.");
            if(!await context.Subeler.AnyAsync(s=>s.SubeId==r.SubeId)) return BadRequest("Sube bulunamadi.");
            h.HesapAdi=r.HesapAdi.Trim(); h.SubeId=r.SubeId;
            await context.SaveChangesAsync(); await tx.CommitAsync(); return NoContent();
        } catch(DbUpdateException) {return Conflict("Hesap guncellenemedi.");} catch(PostgresException) {return Conflict("Hesap guncellenemedi.");}
    }
    // Demo ATM only: no external funds are moved.
    [HttpPost("ParaYatir")]
    public Task<IActionResult> ParaYatir(int hesapId, decimal miktar) => Atm(hesapId, miktar, true);
    [HttpPost("ParaCek")]
    public Task<IActionResult> ParaCek(int hesapId, decimal miktar) => Atm(hesapId, miktar, false);
    private async Task<IActionResult> Atm(int id, decimal amount, bool deposit) {
        if (!BankIdentity.ValidAmount(amount)) return BadRequest("Gecersiz tutar (en fazla iki ondalik basamak).");
        await using var tx = await context.Database.BeginTransactionAsync(IsolationLevel.Serializable);
        try {
            var account = await context.Hesaplars.FindAsync(id);
            if (account is null) return NotFound();
            if (User.CustomerId() != account.MusteriId) return Forbid();
            if (account.AktifMi != true) return BadRequest("Hesap kapali.");
            var balance = account.Bakiye ?? 0m;
            if (!deposit && balance < amount) return BadRequest("Yetersiz bakiye.");
            var next = deposit ? balance + amount : balance - amount;
            if (next > 9999999999999.99m) return BadRequest("Bakiye limiti asildi.");
            account.Bakiye = next;
            context.IslemHareketleris.Add(new IslemHareketleri { AliciHesapId = deposit ? id : null, GonderenHesapId = deposit ? null : id, Miktar = amount, IslemTarihi = DateTime.UtcNow, Aciklama = deposit ? "ATM Para Yatirma" : "ATM Para Cekme" });
            await context.SaveChangesAsync(); await tx.CommitAsync();
            return Ok(new { YeniBakiye = next });
        } catch (DbUpdateException) { return Conflict("Islem kaydedilemedi. Bakiyeyi kontrol edip tekrar deneyin."); }
          catch (PostgresException) { return Conflict("Islem tamamlanamadi. Bakiyeyi kontrol edin."); }
    }
    [HttpDelete("{id}"), Authorize(Roles = BankIdentity.Staff)]
    public async Task<IActionResult> DeleteHesaplar(int id) {
        await using var tx = await context.Database.BeginTransactionAsync(IsolationLevel.Serializable);
        try {
            var account = await context.Hesaplars.FindAsync(id);
            if (account is null) return NotFound();
            if ((account.Bakiye ?? 0) != 0) return Conflict("Yalnizca sifir bakiyeli hesap kapatilabilir.");
            var hasHistory = await context.IslemHareketleris.AnyAsync(i=>i.GonderenHesapId==id || i.AliciHesapId==id) || await context.RiskMasasis.AnyAsync(i=>i.HesapId==id);
            if(hasHistory) account.AktifMi=false; else context.Hesaplars.Remove(account);
            await context.SaveChangesAsync(); await tx.CommitAsync();
            return NoContent();
        } catch (DbUpdateException) { return Conflict("Hesap kapatilamadi."); }
          catch (PostgresException) { return Conflict("Hesap kapatilamadi."); }
    }
}

