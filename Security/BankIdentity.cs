using System.Security.Claims;
using BankBackend.Models;
using Microsoft.AspNetCore.Identity;

namespace BankBackend.Security;

public static class BankIdentity
{
    public const string Staff = "ADMIN,PATRON";
    public static int CustomerId(this ClaimsPrincipal user) => int.TryParse(user.FindFirst(ClaimTypes.NameIdentifier)?.Value, out int id) ? id : 0;
    public static bool IsStaff(this ClaimsPrincipal user) => user.IsInRole("ADMIN") || user.IsInRole("PATRON");
    public static bool CanAccess(this ClaimsPrincipal user, int id) => user.IsStaff() || user.CustomerId() == id;
    public static bool ValidRole(string? role) => role is "MUSTERI" or "ADMIN" or "PATRON";
    public static bool ValidAmount(decimal amount) => amount > 0 && amount <= 9999999999999.99m && decimal.Round(amount, 2) == amount;
    public static ClaimsPrincipal Principal(Musteriler user) => new(new ClaimsIdentity(new[] {
        new Claim(ClaimTypes.NameIdentifier, user.MusteriId.ToString()),
        new Claim(ClaimTypes.Name, user.Ad + " " + user.Soyad),
        new Claim(ClaimTypes.Role, user.Rol ?? "MUSTERI")
    }, "BankDemo"));
}

