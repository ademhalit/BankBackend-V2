using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Authentication;
using Microsoft.AspNetCore.Identity;
using Microsoft.AspNetCore.RateLimiting;
using BankBackend.Data;
using BankBackend.Models;
using BankBackend.Security;
using System.Security.Cryptography;
using System.Text;

namespace BankBackend.Controllers;

public record LoginModel(string TcKimlikNo, string Sifre);
[Route("api/[controller]")]
[ApiController]
[Authorize]
public class AuthController(BankDbContext context, IPasswordHasher<Musteriler> hasher) : ControllerBase
{
    [AllowAnonymous, EnableRateLimiting("login"), HttpPost("giris")]
    public async Task<IActionResult> GirisYap(LoginModel model)
    {
        if (model.TcKimlikNo?.Length != 11 || !model.TcKimlikNo.All(char.IsAsciiDigit) || string.IsNullOrEmpty(model.Sifre) || model.Sifre.Length > 128)
            return Unauthorized("Kimlik veya parola hatali.");
        var user = await context.Musterilers.SingleOrDefaultAsync(m => m.TcKimlikNo == model.TcKimlikNo && m.AktifMi);
        if (user is null || !BankIdentity.ValidRole(user.Rol)) return Unauthorized("Kimlik veya parola hatali.");
        var stored = user.Sifre.Trim();
        // Only legacy SHA256 demo hashes are migrated; no plaintext fallback.
        bool legacy = stored.Length == 64 && stored.All(Uri.IsHexDigit);
        PasswordVerificationResult result = PasswordVerificationResult.Failed;
        if (legacy) {
            var hash = Convert.ToHexString(SHA256.HashData(Encoding.UTF8.GetBytes(model.Sifre))).ToLowerInvariant();
            if (CryptographicOperations.FixedTimeEquals(Encoding.ASCII.GetBytes(hash), Encoding.ASCII.GetBytes(stored.ToLowerInvariant())))
                result = PasswordVerificationResult.SuccessRehashNeeded;
        } else {
            try { result = hasher.VerifyHashedPassword(user, stored, model.Sifre); }
            catch (FormatException) { }
        }
        if (result == PasswordVerificationResult.Failed) return Unauthorized("Kimlik veya parola hatali.");
        if (result == PasswordVerificationResult.SuccessRehashNeeded) {
            user.Sifre = hasher.HashPassword(user, model.Sifre);
            await context.SaveChangesAsync();
        }
        await HttpContext.SignInAsync("BankDemo", BankIdentity.Principal(user));
        return Ok(Profile(user));
    }
    [HttpGet("me")]
    public async Task<IActionResult> Me() {
        var user = await context.Musterilers.AsNoTracking().SingleOrDefaultAsync(m => m.MusteriId == User.CustomerId() && m.AktifMi);
        return user is null ? Unauthorized() : Ok(Profile(user));
    }
    [HttpPost("cikis")]
    public async Task<IActionResult> Cikis() { await HttpContext.SignOutAsync("BankDemo"); return NoContent(); }
    private static object Profile(Musteriler m) => new { m.MusteriId, m.Ad, m.Soyad, m.Rol };
}
