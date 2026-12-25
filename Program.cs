using Microsoft.EntityFrameworkCore;
using BankBackend.Data;
using System.Text.Json.Serialization; // Bunu eklemeyi unutma

AppContext.SetSwitch("Npgsql.EnableLegacyTimestampBehavior", true);

var builder = WebApplication.CreateBuilder(args);

// 1. Veritabanı Bağlantısı
var connection = builder.Configuration.GetConnectionString("BankConnection");
if (string.IsNullOrWhiteSpace(connection))
    throw new InvalidOperationException("BankConnection eksik. README.md dosyasindaki kurulum adimlarini izleyin.");
builder.Services.AddDbContext<BankBackend.Data.BankDbContext>(options =>
    options.UseNpgsql(connection));

// 3. Controller ve JSON Ayarı (Döngü Hatası Çözümü) - Bunlar birbirine bağlı
builder.Services.AddControllers()
    .AddJsonOptions(options =>
    {
        // Ali -> Hesap -> Ali döngüsünü kırmak için:
        options.JsonSerializerOptions.ReferenceHandler = ReferenceHandler.IgnoreCycles;
    });

// 4. Swagger
builder.Services.AddEndpointsApiExplorer();
builder.Services.AddSwaggerGen();

var app = builder.Build();

// --- HTTP Pipeline ---

if (app.Environment.IsDevelopment())
{
    app.UseSwagger();
    app.UseSwaggerUI();
}

app.UseHttpsRedirection();



app.UseDefaultFiles(); // index.html'i varsayilan olarak arar
app.UseStaticFiles();  // wwwroot klasorunu acar

app.UseAuthorization();

app.MapControllers();

app.Run();
