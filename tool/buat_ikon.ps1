# Menggambar ikon aplikasi Takar (gelas takar) dengan System.Drawing.
# Hasil: assets/ikon/ikon.png (ikon penuh), ikon_depan.png (lapisan depan adaptive icon),
#        splash.png (gambar layar pembuka).
# Jalankan dari folder takar:  powershell -File tool\buat_ikon.ps1
Add-Type -AssemblyName System.Drawing

$ink  = [System.Drawing.Color]::FromArgb(255, 0x12, 0x14, 0x12)
$lime = [System.Drawing.Color]::FromArgb(255, 0xCF, 0xF4, 0x65)
$folder = Join-Path $PSScriptRoot '..\assets\ikon'
New-Item -ItemType Directory -Force $folder | Out-Null

function New-Rounded([float]$x, [float]$y, [float]$w, [float]$h, [float]$r) {
  $p = New-Object System.Drawing.Drawing2D.GraphicsPath
  $d = $r * 2
  $p.AddArc($x, $y, $d, $d, 180, 90)
  $p.AddArc($x + $w - $d, $y, $d, $d, 270, 90)
  $p.AddArc($x + $w - $d, $y + $h - $d, $d, $d, 0, 90)
  $p.AddArc($x, $y + $h - $d, $d, $d, 90, 90)
  $p.CloseFigure()
  return $p
}

# Gelas takar di tengah kanvas 1024, skala s (1 = mengisi ±45% lebar).
function Draw-Cup($g, [float]$s, $warnaGelas, $warnaGaris) {
  $g.TranslateTransform(512, 512)
  $g.ScaleTransform($s, $s)
  $g.TranslateTransform(-512, -512)

  # Badan gelas: trapesium membulat
  $badan = New-Object System.Drawing.Drawing2D.GraphicsPath
  $badan.AddLines([System.Drawing.PointF[]]@(
    (New-Object System.Drawing.PointF 330, 300),
    (New-Object System.Drawing.PointF 650, 300),
    (New-Object System.Drawing.PointF 610, 740),
    (New-Object System.Drawing.PointF 370, 740)
  ))
  $badan.CloseFigure()
  $kuas = New-Object System.Drawing.SolidBrush $warnaGelas
  $pena = New-Object System.Drawing.Pen $warnaGelas, 56
  $pena.LineJoin = [System.Drawing.Drawing2D.LineJoin]::Round
  $g.FillPath($kuas, $badan)
  $g.DrawPath($pena, $badan)

  # Gagang di kanan
  $gagang = New-Object System.Drawing.Pen $warnaGelas, 50
  $gagang.StartCap = [System.Drawing.Drawing2D.LineCap]::Round
  $gagang.EndCap = [System.Drawing.Drawing2D.LineCap]::Round
  $g.DrawArc($gagang, 560, 380, 170, 230, -70, 160)

  # Garis takaran
  $garis = New-Object System.Drawing.Pen $warnaGaris, 30
  $garis.StartCap = [System.Drawing.Drawing2D.LineCap]::Round
  $garis.EndCap = [System.Drawing.Drawing2D.LineCap]::Round
  $g.DrawLine($garis, 410, 420, 520, 420)
  $g.DrawLine($garis, 410, 520, 480, 520)
  $g.DrawLine($garis, 410, 620, 520, 620)
  $g.ResetTransform()
}

function New-Canvas() {
  $bmp = New-Object System.Drawing.Bitmap 1024, 1024
  $g = [System.Drawing.Graphics]::FromImage($bmp)
  $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
  $g.Clear([System.Drawing.Color]::Transparent)
  return @($bmp, $g)
}

# 1. Ikon penuh (Android lama & toko): kotak lime membulat + gelas hitam
$bmp, $g = New-Canvas
$g.FillPath((New-Object System.Drawing.SolidBrush $lime), (New-Rounded 0 0 1024 1024 230))
Draw-Cup $g 1.0 $ink $lime
$bmp.Save((Join-Path $folder 'ikon.png'), [System.Drawing.Imaging.ImageFormat]::Png)
$g.Dispose(); $bmp.Dispose()

# 2. Lapisan depan adaptive icon: gelas saja, lebih kecil (zona aman 66%)
$bmp, $g = New-Canvas
Draw-Cup $g 0.72 $ink $lime
$bmp.Save((Join-Path $folder 'ikon_depan.png'), [System.Drawing.Imaging.ImageFormat]::Png)
$g.Dispose(); $bmp.Dispose()

# 3. Splash: lingkaran lime + gelas hitam di latar terang
$bmp, $g = New-Canvas
$g.FillEllipse((New-Object System.Drawing.SolidBrush $lime), 112, 112, 800, 800)
Draw-Cup $g 0.78 $ink $lime
$bmp.Save((Join-Path $folder 'splash.png'), [System.Drawing.Imaging.ImageFormat]::Png)
$g.Dispose(); $bmp.Dispose()

Write-Output "Ikon dibuat di $folder"
