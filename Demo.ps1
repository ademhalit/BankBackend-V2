param([string]$PgBin = "$env:ProgramFiles\PostgreSQL\18\bin",
      [ValidateRange(1024,65535)][int]$DbPort=55482,
      [ValidateRange(1024,65535)][int]$WebPort=5187, [switch]$Check)
$ErrorActionPreference='Stop'
if (!$IsWindows -and $PSVersionTable.PSEdition -ne 'Desktop') { throw 'Windows only. See README.md.' }
if (!(Test-Path "$PgBin\initdb.exe")) {
    $portable = Join-Path $env:USERPROFILE 'Downloads\postgresql-18.4-2-windows-x64-binaries\pgsql\bin'
    if (Test-Path "$portable\initdb.exe") { $PgBin = $portable }
    else { throw 'PostgreSQL bin directory missing. Use -PgBin.' }
}
if (!(dotnet --list-sdks | Where-Object { $_ -match '^8\.' })) { throw '.NET 8 SDK missing: https://dotnet.microsoft.com/download/dotnet/8.0' }
if ($DbPort -eq $WebPort) { throw 'Choose different ports.' }
$local=Join-Path $PSScriptRoot '.local'
if ($Check) { $local=Join-Path $local ('check-' + [guid]::NewGuid().ToString('N')) }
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
    # Reuse only the exact local demo cluster; never connect to another database
    # that happens to occupy the configured port.
    & "$PgBin\pg_isready.exe" -h 127.0.0.1 -p $DbPort -q
    if ($LASTEXITCODE -eq 0) {
        $runningDir = & "$PgBin\psql.exe" -X -w -h 127.0.0.1 -p $DbPort -U bankdemo -d postgres -At -c "SHOW data_directory;"
        if ($LASTEXITCODE -ne 0 -or !$runningDir) { throw 'This port is occupied by another database. Choose a different DbPort.' }
        $actualDir = [IO.Path]::GetFullPath(([string]$runningDir).Trim()).TrimEnd([char]92,[char]47)
        $expectedDir = [IO.Path]::GetFullPath($data).TrimEnd([char]92,[char]47)
        if (![string]::Equals($actualDir,$expectedDir,[StringComparison]::OrdinalIgnoreCase)) { throw 'This port is occupied by another database. Choose a different DbPort.' }
        Write-Host 'Existing local demo PostgreSQL instance reused.'
    } else {
        $ctl=Start-Process -FilePath "$PgBin\pg_ctl.exe" -ArgumentList ('-D "{0}" -l "{1}\postgres.log" -o "-p {2} -h 127.0.0.1" -w start' -f $data,$local,$DbPort) -PassThru -WindowStyle Hidden
        $ctl.WaitForExit()
        if ($ctl.ExitCode -ne 0) { throw 'Database start failed. See .local/postgres.log.' }
        $started=$true
    }
    foreach ($file in 'db_setup.sql','database/migrations/001_security.sql','database/migrations/002_branches_crud.sql','database/demo.sql') {
        $marker=Join-Path $local ((Split-Path $file -Leaf)+'.done')
        if (!(Test-Path $marker)) {
            & "$PgBin\psql.exe" -X -w -h 127.0.0.1 -p $DbPort -U bankdemo -d postgres -v ON_ERROR_STOP=1 -f $file
            if ($LASTEXITCODE) { throw "Failed: $file" }
            New-Item -ItemType File $marker | Out-Null
            # Fresh setup already contains both migrations, atomically committed with the schema.
            if ($file -eq 'db_setup.sql') {
                foreach ($migrationMarker in '001_security.sql.done','002_branches_crud.sql.done') {
                    New-Item -ItemType File -Force (Join-Path $local $migrationMarker) | Out-Null
                }
            }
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
            $headers=@{'X-Bank-Request'='1'}
            function Expect-Status($uri, $status, $session, $method='GET', $body=$null, $sendHeader=$true) {
                $params=@{Uri="$base$uri"; Method=$method; UseBasicParsing=$true; ErrorAction='Stop'}
                if($sendHeader){$params.Headers=$headers}
                if($session){$params.WebSession=$session}
                if($body){$params.Body=$body; $params.ContentType='application/json'}
                try { $r=Invoke-WebRequest @params; $actual=[int]$r.StatusCode }
                catch { if (!$_.Exception.Response) { throw }; $actual=[int]$_.Exception.Response.StatusCode }
                if($actual -ne $status){throw "Expected $status, got $actual for $uri"}
            }
            Expect-Status '/api/Musterilers/Istatistik' 401 $null
            $body=@{tcKimlikNo='00000000001';sifre='Demo2026'} | ConvertTo-Json
            $customer=Invoke-RestMethod "$base/api/Auth/giris" -Method Post -ContentType 'application/json' -Body $body -Headers $headers -SessionVariable customerSession
            $body=@{tcKimlikNo='00000000002';sifre='Demo2026'} | ConvertTo-Json
            $admin=Invoke-RestMethod "$base/api/Auth/giris" -Method Post -ContentType 'application/json' -Body $body -Headers $headers -SessionVariable adminSession
            if($customer.rol -ne 'MUSTERI' -or $admin.rol -ne 'ADMIN'){throw 'Demo login failed.'}
            Expect-Status '/api/Musterilers/Istatistik' 403 $customerSession
            $users=Invoke-RestMethod "$base/api/Musterilers" -WebSession $adminSession
            if($users | Where-Object { $_.PSObject.Properties.Name -contains 'sifre' }) {throw 'Password exposed'}
            $other=$users | Where-Object tcKimlikNo -eq '00000000003' | Select-Object -First 1
            Expect-Status "/api/Hesaplars/Musteri/$($other.musteriId)" 403 $customerSession
            $a=@(Invoke-RestMethod "$base/api/Hesaplars/Musteri/$($customer.musteriId)" -WebSession $customerSession)[0]
            $b=@(Invoke-RestMethod "$base/api/Hesaplars/Musteri/$($other.musteriId)" -WebSession $adminSession)[0]
            $stats=Invoke-RestMethod "$base/api/Musterilers/Istatistik" -WebSession $adminSession
            $beforeA=[decimal]$a.bakiye; $beforeB=[decimal]$b.bakiye
            $invalid=@{gonderenId=$a.hesapId;aliciId=$b.hesapId;miktar=($beforeA + 1)} | ConvertTo-Json
            Expect-Status '/api/Transfer/yap' 400 $customerSession 'POST' $invalid
            $forged=@{gonderenId=$b.hesapId;aliciId=$a.hesapId;miktar=1} | ConvertTo-Json
            Expect-Status '/api/Transfer/yap' 403 $customerSession 'POST' $forged
            Expect-Status '/api/Transfer/yap' 403 $customerSession 'POST' $invalid $false
            $afterA=Invoke-RestMethod "$base/api/Hesaplars/$($a.hesapId)" -WebSession $customerSession
            $afterB=Invoke-RestMethod "$base/api/Hesaplars/$($b.hesapId)" -WebSession $adminSession
            $afterStats=Invoke-RestMethod "$base/api/Musterilers/Istatistik" -WebSession $adminSession
            if($afterA.bakiye -ne $beforeA -or $afterB.bakiye -ne $beforeB -or $afterStats.toplamIslem -ne $stats.toplamIslem){throw 'Failed transfer mutated data'}
            # Verify a real demo transfer only on an isolated check database; compensate with a second transfer.
            if($beforeA -ge 1){
                $valid=@{gonderenId=$a.hesapId;aliciId=$b.hesapId;miktar=1} | ConvertTo-Json
                Expect-Status '/api/Transfer/yap' 200 $customerSession 'POST' $valid
                $aa=Invoke-RestMethod "$base/api/Hesaplars/$($a.hesapId)" -WebSession $customerSession
                $bb=Invoke-RestMethod "$base/api/Hesaplars/$($b.hesapId)" -WebSession $adminSession
                $ss=Invoke-RestMethod "$base/api/Musterilers/Istatistik" -WebSession $adminSession
                if($aa.bakiye -ne ($beforeA-1) -or $bb.bakiye -ne ($beforeB+1) -or $ss.toplamIslem -ne ($stats.toplamIslem+1)){throw 'Transfer integrity failed'}
                $body=@{tcKimlikNo='00000000003';sifre='Demo2026'} | ConvertTo-Json
                $recipient=Invoke-RestMethod "$base/api/Auth/giris" -Method Post -ContentType 'application/json' -Body $body -Headers $headers -SessionVariable recipientSession
                Expect-Status '/api/Transfer/yap' 200 $recipientSession 'POST' $forged
            }
            # CRUD tests use new artificial records in the isolated -Check database only.
            $branchBody=@{subeKodu='TEST01';subeAdi='Test Sube';adres='Demo adres'} | ConvertTo-Json
            Expect-Status '/api/Subeler' 403 $customerSession 'POST' $branchBody
            $branch=Invoke-RestMethod "$base/api/Subeler" -Method Post -ContentType 'application/json' -Body $branchBody -Headers $headers -WebSession $adminSession
            $branchBody=@{subeKodu='TEST02';subeAdi='Guncel Sube';adres='Guncel demo adres'} | ConvertTo-Json
            Expect-Status "/api/Subeler/$($branch.subeId)" 204 $adminSession 'PUT' $branchBody
            if((Invoke-RestMethod "$base/api/Subeler/$($branch.subeId)" -WebSession $adminSession).subeKodu -ne 'TEST02'){throw 'Branch update failed'}
            $newCustomerBody=@{ad='Test';soyad='Demo';tcKimlikNo='00000000099';sifre='DemoTest2026';rol='MUSTERI'} | ConvertTo-Json
            $newCustomer=Invoke-RestMethod "$base/api/Musterilers" -Method Post -ContentType 'application/json' -Body $newCustomerBody -Headers $headers -WebSession $adminSession
            $editCustomerBody=@{ad='Guncel';soyad='Demo'} | ConvertTo-Json
            Expect-Status "/api/Musterilers/$($newCustomer.musteriId)" 204 $adminSession 'PUT' $editCustomerBody
            if((Invoke-RestMethod "$base/api/Musterilers/$($newCustomer.musteriId)" -WebSession $adminSession).ad -ne 'Guncel'){throw 'Customer update failed'}
            $newAccountBody=@{musteriId=$newCustomer.musteriId;subeId=$branch.subeId;hesapAdi='Test Hesap'} | ConvertTo-Json
            $newAccount=Invoke-RestMethod "$base/api/Hesaplars" -Method Post -ContentType 'application/json' -Body $newAccountBody -Headers $headers -WebSession $adminSession
            $editAccountBody=@{subeId=$branch.subeId;hesapAdi='Guncel Hesap'} | ConvertTo-Json
            Expect-Status "/api/Hesaplars/$($newAccount.hesapId)" 204 $adminSession 'PUT' $editAccountBody
            if((Invoke-RestMethod "$base/api/Hesaplars/$($newAccount.hesapId)" -WebSession $adminSession).hesapAdi -ne 'Guncel Hesap'){throw 'Account update failed'}
            Expect-Status "/api/Subeler/$($branch.subeId)" 409 $adminSession 'DELETE'
            Expect-Status "/api/Hesaplars/$($newAccount.hesapId)" 204 $adminSession 'DELETE'
            Expect-Status "/api/Hesaplars/$($newAccount.hesapId)" 404 $adminSession
            Expect-Status "/api/Musterilers/$($newCustomer.musteriId)" 204 $adminSession 'DELETE'
            Expect-Status "/api/Musterilers/$($newCustomer.musteriId)" 404 $adminSession
            Expect-Status "/api/Subeler/$($branch.subeId)" 204 $adminSession 'DELETE'
            Expect-Status "/api/Subeler/$($branch.subeId)" 404 $adminSession
            Expect-Status '/api/Auth/cikis' 204 $customerSession 'POST'
            Expect-Status '/api/Auth/me' 401 $customerSession
            Write-Host 'PASS: pages, login, roles, CSRF, password hiding, transfer integrity, three CRUD entities and logout'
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



