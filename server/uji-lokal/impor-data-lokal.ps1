# Salin isi database takar dari MySQL di komputer ini (yang dipakai `cargo run`) ke MySQL
# di Docker, supaya akun & data demo ikut. DATA DI DOCKER DITIMPA.
# Jalankan dari folder server\uji-lokal setelah `docker compose up -d --build`:
#   .\impor-data-lokal.ps1        (tambah -Ya untuk lewati pertanyaan)
param([switch]$Ya)
# 'Continue': di PowerShell 5.1 pesan biasa docker (stderr) dianggap error kalau 'Stop';
# hasil tiap perintah diperiksa lewat $LASTEXITCODE.
$ErrorActionPreference = 'Continue'
Set-Location $PSScriptRoot

function Read-EnvFile($path) {
    $h = @{}
    foreach ($b in Get-Content $path) {
        if ($b -match '^\s*([A-Z_]+)\s*=\s*(.*)$') { $h[$Matches[1]] = $Matches[2].Trim().Trim('"') }
    }
    $h
}

$lokal = Read-EnvFile '..\.env'
$uji = Read-EnvFile '.env'
$u = [Uri]$lokal['DATABASE_URL']
$userInfo = $u.UserInfo.Split(':', 2)
$mysqldump = 'C:\Program Files\MySQL\MySQL Server 8.0\bin\mysqldump.exe'
if (-not (Test-Path $mysqldump)) { throw "mysqldump tidak ditemukan di $mysqldump" }

if (-not $Ya) {
    $jawab = Read-Host 'Data di MySQL Docker akan DITIMPA dengan data lokal. Lanjut? (y/n)'
    if ($jawab -ne 'y') { Write-Host 'Batal.'; exit 0 }
}

$berkas = Join-Path $env:TEMP 'takar-impor.sql'
try {
    $env:MYSQL_PWD = [Uri]::UnescapeDataString($userInfo[1])
    & $mysqldump -h $u.Host -P $u.Port -u ([Uri]::UnescapeDataString($userInfo[0])) `
        --single-transaction --routines --no-tablespaces --set-gtid-purged=OFF `
        --default-character-set=utf8mb4 --result-file=$berkas $u.AbsolutePath.TrimStart('/')
    if ($LASTEXITCODE -ne 0) { throw 'mysqldump gagal' }
    Remove-Item Env:MYSQL_PWD

    docker compose stop takar 2>&1 | Out-Null
    docker compose cp $berkas mysql:/tmp/impor.sql 2>&1 | Out-Null
    if ($LASTEXITCODE -ne 0) { throw 'gagal menyalin berkas ke container MySQL' }
    docker compose exec -T -e "MYSQL_PWD=$($uji['MYSQL_PASSWORD'])" mysql `
        sh -c 'mysql -u takar --default-character-set=utf8mb4 takar < /tmp/impor.sql && rm /tmp/impor.sql'
    if ($LASTEXITCODE -ne 0) { throw 'impor ke MySQL Docker gagal' }
    Write-Host 'Selesai: data lokal sudah ada di Docker.'
} finally {
    # Server selalu dinyalakan lagi, juga kalau impor gagal.
    docker compose start takar 2>&1 | Out-Null
    Remove-Item Env:MYSQL_PWD -ErrorAction SilentlyContinue
    Remove-Item $berkas -ErrorAction SilentlyContinue
}
