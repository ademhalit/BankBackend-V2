using BankBackend.Data;
using BankBackend.Models;
using BankBackend.Security;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;

namespace BankBackend.Controllers;
public record BranchRequest(string SubeKodu, string SubeAdi, string Adres);
[ApiController, Authorize, Route("api/[controller]")]
public class SubelerController(BankDbContext context) : ControllerBase
{
    [HttpGet]
    public async Task<ActionResult<IEnumerable<Subeler>>> List() => await context.Subeler.AsNoTracking().OrderBy(s => s.SubeAdi).ToListAsync();
    [HttpGet("{id}")]
    public async Task<ActionResult<Subeler>> Get(int id) {
        var sube = await context.Subeler.FindAsync(id);
        if (sube is null) return NotFound(); return sube;
    }
    private static bool Valid(BranchRequest r) => !string.IsNullOrWhiteSpace(r.SubeKodu) && r.SubeKodu.Trim().Length <= 12 && !string.IsNullOrWhiteSpace(r.SubeAdi) && r.SubeAdi.Trim().Length <= 80 && !string.IsNullOrWhiteSpace(r.Adres) && r.Adres.Trim().Length <= 200;
    [HttpPost, Authorize(Roles=BankIdentity.Staff)]
    public async Task<ActionResult<Subeler>> Create(BranchRequest r) {
        if (!Valid(r)) return BadRequest("Sube bilgilerini kontrol edin.");
        var s = new Subeler { SubeKodu=r.SubeKodu.Trim().ToUpperInvariant(), SubeAdi=r.SubeAdi.Trim(), Adres=r.Adres.Trim() };
        context.Subeler.Add(s);
        try { await context.SaveChangesAsync(); } catch(DbUpdateException) { return Conflict("Sube kodu benzersiz olmali."); }
        return CreatedAtAction(nameof(Get),new {id=s.SubeId},s);
    }
    [HttpPut("{id}"), Authorize(Roles=BankIdentity.Staff)]
    public async Task<IActionResult> Update(int id, BranchRequest r) {
        if (!Valid(r)) return BadRequest("Sube bilgilerini kontrol edin.");
        var s=await context.Subeler.FindAsync(id); if(s is null) return NotFound();
        s.SubeKodu=r.SubeKodu.Trim().ToUpperInvariant(); s.SubeAdi=r.SubeAdi.Trim(); s.Adres=r.Adres.Trim();
        try { await context.SaveChangesAsync(); } catch(DbUpdateException) { return Conflict("Sube kodu benzersiz olmali."); } return NoContent();
    }
    [HttpDelete("{id}"), Authorize(Roles=BankIdentity.Staff)]
    public async Task<IActionResult> Delete(int id) {
        var s=await context.Subeler.FindAsync(id); if(s is null) return NotFound();
        if(await context.Hesaplars.AnyAsync(h => h.SubeId==id)) return Conflict("Hesap baglantisi olan sube silinemez.");
        // Only an unused demo branch can be deleted; FK protects concurrent account creation.
        context.Subeler.Remove(s);
        try { await context.SaveChangesAsync(); } catch(DbUpdateException) { return Conflict("Sube silinemedi."); }
        return NoContent();
    }
}
