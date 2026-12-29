param([switch]$Durum)
$ErrorActionPreference = 'Stop'
$url = 'http://127.0.0.1:5187/'

function Test-BankBackendPort {
    $client = [Net.Sockets.TcpClient]::new()
    try {
        $client.Connect('127.0.0.1', 5187)
        return $true
    } catch [Net.Sockets.SocketException] {
        return $false
    } finally {
        $client.Dispose()
    }
}

if ($Durum) {
    $response = Invoke-WebRequest -Uri $url -UseBasicParsing -TimeoutSec 5
    if ($response.StatusCode -ne 200 -or $response.Content -notmatch 'BankBackend') {
        throw 'BankBackend yanit vermiyor.'
    }
    Write-Host "BankBackend HTTP 200 - $url"
    return
}

$local = Join-Path $PSScriptRoot '.local'
if (!(Test-Path -LiteralPath "$local\demo.xml") -or !(Test-Path -LiteralPath "$local\data\PG_VERSION")) {
    throw 'Mevcut demo bulunamadi. Ilk kurulum icin Demo.ps1 kullanin.'
}
try {
    $lock = [IO.File]::Open("$local\site-monitor.lock", 'OpenOrCreate', 'ReadWrite', 'None')
} catch [IO.IOException] {
    Write-Host 'BankBackend izleyicisi zaten acik veya kilit dosyasina erisilemiyor.'
    return
}
try {
    Write-Host "BankBackend - $url"
    Write-Host 'Bu pencereyi simge durumuna kucultebilirsiniz. Durdurmak icin Ctrl+C.'
    $waiting = $false
    while ($true) {
        if (Test-BankBackendPort) {
            if (!$waiting) { Write-Host '5187 kullanimda. Ikinci bir sunucu acmadan izleniyor.' }
            $waiting = $true
            Start-Sleep -Seconds 5
            continue
        }
        $waiting = $false
        Write-Host 'BankBackend baslatiliyor...'
        try {
            & (Join-Path $PSScriptRoot 'Demo.ps1')
        } catch {
            Write-Warning 'Baslatma basarisiz. Demo.ps1 ve PostgreSQL durumunu kontrol edin.'
        }
        Write-Host 'Sunucu durdu. 10 saniye sonra yeniden denenecek.'
        Start-Sleep -Seconds 10
    }
} finally {
    $lock.Dispose()
}
