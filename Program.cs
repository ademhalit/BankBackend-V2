using BankBackend.Data;
using BankBackend.Models;
using BankBackend.Security;
using Microsoft.AspNetCore.Authentication;
using Microsoft.AspNetCore.Authentication.Cookies;
using Microsoft.AspNetCore.Identity;
using Microsoft.AspNetCore.DataProtection;
using Microsoft.AspNetCore.RateLimiting;
using Microsoft.EntityFrameworkCore;
using System.Text.Json.Serialization;
using System.Threading.RateLimiting;

AppContext.SetSwitch("Npgsql.EnableLegacyTimestampBehavior", true);
var builder = WebApplication.CreateBuilder(args);
var connection = builder.Configuration.GetConnectionString("BankConnection");
if (string.IsNullOrWhiteSpace(connection))
    throw new InvalidOperationException("BankConnection eksik. README.md dosyasini izleyin.");
builder.Services.AddDbContext<BankDbContext>(options => options.UseNpgsql(connection));
builder.Services.AddScoped<IPasswordHasher<Musteriler>, PasswordHasher<Musteriler>>();
// Local demo cookie keys stay inside the private runtime directory; never package .local.
var demoKeys = new DirectoryInfo(Path.Combine(builder.Environment.ContentRootPath, ".local", "keys"));
var keyProtection = builder.Services.AddDataProtection().SetApplicationName("BankBackend.LocalDemo").PersistKeysToFileSystem(demoKeys);
if (OperatingSystem.IsWindows()) keyProtection.ProtectKeysWithDpapi();
builder.Services.AddAuthentication("BankDemo").AddCookie("BankDemo", options => {
    options.Cookie.Name = "BankDemo.Session";
    options.Cookie.HttpOnly = true;
    options.Cookie.SameSite = SameSiteMode.Strict;
    options.Cookie.SecurePolicy = CookieSecurePolicy.SameAsRequest; // HTTP loopback demo only
    options.ExpireTimeSpan = TimeSpan.FromMinutes(30);
    options.SlidingExpiration = false;
    options.Events.OnRedirectToLogin = context => { context.Response.StatusCode = 401; return Task.CompletedTask; };
    options.Events.OnRedirectToAccessDenied = context => { context.Response.StatusCode = 403; return Task.CompletedTask; };
    options.Events.OnValidatePrincipal = async context => {
        var db = context.HttpContext.RequestServices.GetRequiredService<BankDbContext>();
        var id = context.Principal?.CustomerId() ?? 0;
        var user = await db.Musterilers.AsNoTracking().SingleOrDefaultAsync(m => m.MusteriId == id && m.AktifMi);
        if (user is null || !BankIdentity.ValidRole(user.Rol) || !context.Principal!.IsInRole(user.Rol!)) {
            context.RejectPrincipal();
            await context.HttpContext.SignOutAsync("BankDemo");
        }
    };
});
builder.Services.AddAuthorization();
builder.Services.AddRateLimiter(options => {
    options.RejectionStatusCode = 429;
    options.AddPolicy("login", context => RateLimitPartition.GetFixedWindowLimiter(
        context.Connection.RemoteIpAddress?.ToString() ?? "local", _ => new FixedWindowRateLimiterOptions { PermitLimit = 10, Window = TimeSpan.FromMinutes(1), QueueLimit = 0 }));
});
builder.Services.AddControllers().AddJsonOptions(options => options.JsonSerializerOptions.ReferenceHandler = ReferenceHandler.IgnoreCycles);
builder.Services.AddEndpointsApiExplorer();
builder.Services.AddSwaggerGen();
var app = builder.Build();
if (app.Environment.IsDevelopment()) { app.UseSwagger(); app.UseSwaggerUI(); }
app.Use(async (context, next) => {
    if (context.Request.Path.StartsWithSegments("/api")) {
        context.Response.Headers["Cache-Control"] = "no-store";
        if (!HttpMethods.IsGet(context.Request.Method) && !HttpMethods.IsHead(context.Request.Method) &&
            context.Request.Headers["X-Bank-Request"] != "1") {
            context.Response.StatusCode = 403; return;
        }
    }
    await next();
});
app.UseDefaultFiles();
app.UseStaticFiles();
app.UseRouting();
app.UseRateLimiter();
app.UseAuthentication();
app.UseAuthorization();
app.MapControllers();
app.Run();
