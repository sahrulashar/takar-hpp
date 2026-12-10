# Buat .env untuk uji coba Docker (sekali saja). Sandi MySQL dibuat acak di komputer ini
# dan tidak ditampilkan. Jalankan dari folder server\uji-lokal:  .\siapkan.ps1
$ErrorActionPreference = 'Stop'
Set-Location $PSScriptRoot
if (Test-Path .env) {
    Write-Host '.env sudah ada, tidak diubah.'
    exit 0
}
function New-Sandi {
    $b = New-Object byte[] 24
    [Security.Cryptography.RandomNumberGenerator]::Create().GetBytes($b)
    # Hanya huruf & angka supaya aman di URL koneksi database.
    ([Convert]::ToBase64String($b) -replace '[^A-Za-z0-9]', '').Substring(0, 28)
}
$isi = @"
# Uji coba Takar di Docker. JANGAN di-commit.
MYSQL_PASSWORD=$(New-Sandi)
MYSQL_ROOT_PASSWORD=$(New-Sandi)

# Tunnel tetap (docker compose --profile tunnel up -d): tempel token dari
# Cloudflare Zero Trust > Networks > Tunnels > (tunnel) > Install connector.
TUNNEL_TOKEN=

# Opsional: email kode verifikasi lewat Resend. Kosong = kode hanya di log:
#   docker compose logs takar | Select-String EMAIL
TAKAR_RESEND_KUNCI=
TAKAR_EMAIL_DARI=
TAKAR_PENGELOLA=
TAKAR_KONTAK=
"@
[IO.File]::WriteAllText((Join-Path $PSScriptRoot '.env'), $isi, (New-Object Text.UTF8Encoding $false))
Write-Host '.env dibuat (sandi MySQL acak). Lanjut: docker compose up -d --build'
