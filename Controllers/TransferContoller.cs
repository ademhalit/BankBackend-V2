using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Authorization;
using Microsoft.EntityFrameworkCore;
using BankBackend.Data;
using BankBackend.Models;
using BankBackend.Security;
using System.Data;
using Npgsql;

namespace BankBackend.Controllers;
public record TransferRequest(int GonderenId, int AliciId, decimal Miktar, string? Aciklama);
[Route("api/[controller]")]
[ApiController, Authorize]
public class TransferController(BankDbContext context) : ControllerBase
{
    [HttpPost("yap")]
    public async Task<IActionResult> ParaTransferiYap(TransferRequest request) {
        if (request.GonderenId == request.AliciId || !BankIdentity.ValidAmount(request.Miktar) || request.Aciklama?.Length > 100)
            return BadRequest(new { Hata = "Gecersiz hesap, tutar veya aciklama." });
        await using var tx = await context.Database.BeginTransactionAsync(IsolationLevel.Serializable);
        try {
            var sender = await context.Hesaplars.FindAsync(request.GonderenId);
            if (sender is null) return NotFound();
            if (User.CustomerId() != sender.MusteriId) return Forbid();
            var receiver = await context.Hesaplars.FindAsync(request.AliciId);
            if (receiver is null) return NotFound(new { Hata = "Alici hesap bulunamadi." });
            if (sender.AktifMi != true || receiver.AktifMi != true) return BadRequest(new { Hata = "Kapali hesapla transfer yapilamaz." });
            if ((sender.Bakiye ?? 0) < request.Miktar) return BadRequest(new { Hata = "Yetersiz bakiye." });
            if ((receiver.Bakiye ?? 0) + request.Miktar > 9999999999999.99m) return BadRequest(new { Hata = "Bakiye limiti asildi." });
            var description = string.IsNullOrWhiteSpace(request.Aciklama) ? "Para Transferi" : request.Aciklama.Trim();
            await context.Database.ExecuteSqlInterpolatedAsync($"CALL public.sp_paratransferi({request.GonderenId}, {request.AliciId}, {request.Miktar}, {description})");
            var balance = await context.Hesaplars.AsNoTracking().Where(h=>h.HesapId==request.GonderenId).Select(h=>h.Bakiye).SingleAsync();
            await tx.CommitAsync();
            return Ok(new { Mesaj = "Transfer tamamlandi.", YeniBakiye = balance });
        } catch (DbUpdateException) { return Conflict(new { Hata = "Islem kaydedilemedi. Bakiyeyi kontrol edin." }); }
          catch (PostgresException) { return Conflict(new { Hata = "Islem tamamlanamadi. Bakiyeyi kontrol edin." }); }
    }
}

