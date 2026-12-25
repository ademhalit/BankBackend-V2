param([string]$PgBin = "$env:ProgramFiles\PostgreSQL\18\bin",
      [ValidateRange(1024,65535)][int]$DbPort=55482,
      [ValidateRange(1024,65535)][int]$WebPort=5187, [switch]$Check)
$ErrorActionPreference='Stop'
if (!$IsWindows -and $PSVersionTable.PSEdition -ne 'Desktop') { throw 'Windows only. See README.md.' }
if (!(Test-Path "$PgBin\initdb.exe")) { throw 'PostgreSQL bin directory missing. Use -PgBin.' }
if ($DbPort -eq $WebPort) { throw 'Choose different ports.' }
$local=Join-Path $PSScriptRoot '.local'
$data=Join-Path $local 'data'
$started=$false
$old=$env:ConnectionStrings__BankConnection
$oldPwd=$env:PGPASSWORD
Push-Location $PSScriptRoot
try {
    dotnet build BankBackend.csproj --nologo
    if ($LASTEXITCODE) { throw 'Build failed.' }
    New-Item -Force -ItemType Directory $local | Out-Null
    if (!(Test-Path "$local\demo.xml")) {
        $secure=ConvertTo-SecureString ([guid]::NewGuid().ToString('N')) -AsPlainText -Force
        [pscredential]::new('bankdemo',$secure) | Export-Clixml "$local\demo.xml"
    }
    $cred=Import-Clixml "$local\demo.xml"
    $env:PGPASSWORD=$cred.GetNetworkCredential().Password
    if (!(Test-Path "$data\PG_VERSION")) {
        try {
            [IO.File]::WriteAllText("$local\init.tmp",$env:PGPASSWORD)
            & "$PgBin\initdb.exe" -D $data -U bankdemo --pwfile="$local\init.tmp" --auth=scram-sha-256 --locale=C -E UTF8
            if ($LASTEXITCODE) { throw 'initdb failed.' }
        } finally { [IO.File]::Delete("$local\init.tmp") }
    }
    $ctl=Start-Process -FilePath "$PgBin\pg_ctl.exe" -ArgumentList ('-D "{0}" -l "{1}\postgres.log" -o "-p {2} -h 127.0.0.1" -w start' -f $data,$local,$DbPort) -PassThru -WindowStyle Hidden
    $ctl.WaitForExit()
    if ($ctl.ExitCode -ne 0) { throw 'Database start failed. See .local/postgres.log.' }
    $started=$true
    foreach ($file in 'db_setup.sql','database/demo.sql') {
        $marker=Join-Path $local ((Split-Path $file -Leaf)+'.done')
        if (!(Test-Path $marker)) {
            & "$PgBin\psql.exe" -X -w -h 127.0.0.1 -p $DbPort -U bankdemo -d postgres -v ON_ERROR_STOP=1 -f $file
            if ($LASTEXITCODE) { throw "Failed: $file" }
            New-Item -ItemType File $marker | Out-Null
        }
    }
    $env:ConnectionStrings__BankConnection="Host=127.0.0.1;Port=$DbPort;Database=postgres;Username=bankdemo;Password=$env:PGPASSWORD"
    $env:PGPASSWORD=$oldPwd
    Write-Host "Open http://127.0.0.1:$WebPort/  |  Ctrl+C to stop"
    if ($Check) {
        $base="http://127.0.0.1:$WebPort"
        $proc=Start-Process -FilePath dotnet.exe -ArgumentList "bin/Debug/net8.0/BankBackend.dll --urls $base" -PassThru -WindowStyle Hidden -RedirectStandardOutput "$local\check.log" -RedirectStandardError "$local\error.log"
        try {
            for ($i=0;$i -lt 40;$i++) {
                if ($proc.HasExited) { throw 'App stopped. Check .local/error.log' }
                if (Select-String -Path "$local\check.log" -Pattern 'Now listening on' -Quiet) { break }
                Start-Sleep -Milliseconds 500
            }
            if ($proc.HasExited -or $i -eq 40) { throw 'Startup failed.' }
            foreach ($page in '/','/dashboard.html','/admin_dashboard.html') {
                if ((Invoke-WebRequest -UseBasicParsing "$base$page").StatusCode -ne 200) { throw $page }
            }
            foreach ($role in 'MUSTERI','ADMIN') {
                $tc=if ($role -eq 'ADMIN') {'00000000002'} else {'00000000001'}
                $body=@{tcKimlikNo=$tc;sifre='Demo2026'} | ConvertTo-Json
                $user=Invoke-RestMethod "$base/api/Auth/giris" -Method Post -ContentType 'application/json' -Body $body
                if ($user.rol -ne $role) { throw 'Demo login failed.' }
            }
            $stats=Invoke-RestMethod "$base/api/Musterilers/Istatistik"
            if ($stats.toplamMusteri -lt 3) { throw 'Demo data missing.' }
            Write-Host "PASS: three pages, two roles, customers=$($stats.toplamMusteri), balance=$($stats.toplamPara)"
        } finally { if (!$proc.HasExited) { $proc.Kill(); $proc.WaitForExit() } }
        return
    }
    dotnet bin/Debug/net8.0/BankBackend.dll --urls "http://127.0.0.1:$WebPort"
} finally {
    $env:ConnectionStrings__BankConnection=$old
    $env:PGPASSWORD=$oldPwd
    if ($started) { & "$PgBin\pg_ctl.exe" -D $data -m fast -w stop }
    Pop-Location
}


