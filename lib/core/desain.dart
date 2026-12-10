import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../app/theme.dart';
import 'model.dart';

/// Komponen desain baru Takar (design/DESIGN.md bagian 6), dipakai bertahap per layar.

/// Matikan di test widget: google_fonts mengunduh font lewat internet.
bool pakaiGoogleFonts = true;

/// Matikan di test widget: animasi latar berulang terus sehingga
/// `pumpAndSettle` tidak pernah selesai.
bool latarBergerak = true;

/// Bricolage Grotesque: judul & angka besar.
TextStyle gayaJudul({
  double size = 19,
  Color color = AppColors.ink,
  double? height,
}) {
  final dasar = TextStyle(
    fontSize: size,
    fontWeight: FontWeight.w700,
    color: color,
    height: height,
    fontFeatures: const [FontFeature.tabularFigures()],
  );
  if (!pakaiGoogleFonts) return dasar;
  return _simpananGaya.putIfAbsent((
    'judul',
    size,
    FontWeight.w700,
    color,
    height,
  ), () => GoogleFonts.bricolageGrotesque(textStyle: dasar));
}

/// Plus Jakarta Sans: teks lain.
TextStyle gayaTeks({
  double size = 15,
  FontWeight weight = FontWeight.w400,
  Color color = AppColors.ink,
}) {
  final dasar = TextStyle(
    fontSize: size,
    fontWeight: weight,
    color: color,
    fontFeatures: const [FontFeature.tabularFigures()],
  );
  if (!pakaiGoogleFonts) return dasar;
  return _simpananGaya.putIfAbsent((
    'teks',
    size,
    weight,
    color,
    null,
  ), () => GoogleFonts.plusJakartaSans(textStyle: dasar));
}

/// Gaya Google Fonts yang sudah jadi. Membuatnya ulang tiap `build` cukup mahal
/// (mencari varian font & memeriksa unduhan), padahal kombinasinya sedikit.
final _simpananGaya =
    <(String, double, FontWeight, Color, double?), TextStyle>{};

/// Ikon & warna tile untuk kategori bahan atau resep.
(IconData, TileWarna) ikonKategori(String kategori) => switch (kategori) {
  'Bumbu' => (LucideIcons.flame, TileWarna.merah),
  'Sayur' => (LucideIcons.carrot, TileWarna.lime),
  'Protein' => (LucideIcons.egg, TileWarna.ungu),
  'Tepung & Gula' => (LucideIcons.wheat, TileWarna.biru),
  'Minyak & Lemak' => (LucideIcons.droplet, TileWarna.oranye),
  'Minuman' => (LucideIcons.coffee, TileWarna.biru),
  'Kemasan' => (LucideIcons.package, TileWarna.ungu),
  'Kue' => (LucideIcons.cookie, TileWarna.oranye),
  'Makanan' => (LucideIcons.soup, TileWarna.lime),
  _ => (LucideIcons.box, TileWarna.kuning),
};

/// Kotak ikon berwarna pastel dengan sudut membulat.
class IconTile extends StatelessWidget {
  const IconTile({
    super.key,
    required this.ikon,
    required this.warna,
    this.ukuran = 44,
  });

  final IconData ikon;
  final TileWarna warna;
  final double ukuran;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: ukuran,
      height: ukuran,
      decoration: BoxDecoration(
        color: warna.latar,
        borderRadius: BorderRadius.circular(ukuran >= 50 ? 18 : 14),
      ),
      child: Icon(ikon, color: warna.ikon, size: ukuran * 0.44),
    );
  }
}

/// Efek tekan: skala 1 → 0.97 + getar halus. Membungkus apa saja yang bisa diketuk.
class Tekan extends StatefulWidget {
  const Tekan({
    super.key,
    required this.child,
    required this.onTap,
    this.label,
  });

  final Widget child;
  final VoidCallback? onTap;

  /// Label untuk pembaca layar.
  final String? label;

  @override
  State<Tekan> createState() => _TekanState();
}

class _TekanState extends State<Tekan> {
  bool _ditekan = false;

  void _set(bool v) {
    if (widget.onTap != null && v != _ditekan) setState(() => _ditekan = v);
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: widget.onTap != null,
      label: widget.label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => _set(true),
        onTapUp: (_) => _set(false),
        onTapCancel: () => _set(false),
        onTap: widget.onTap == null
            ? null
            : () {
                HapticFeedback.selectionClick();
                widget.onTap!();
              },
        child: AnimatedScale(
          scale: _ditekan ? 0.97 : 1,
          duration: AppMotion.of(context, AppMotion.tap),
          curve: AppMotion.tapCurve,
          child: widget.child,
        ),
      ),
    );
  }
}

/// Chip status margin: selalu ikon + teks (DESIGN.md: jangan hanya warna).
class StatusChip extends StatelessWidget {
  const StatusChip(this.status, {super.key, this.margin});

  final StatusMargin status;

  /// Jika diisi, ditampilkan setelah label, mis. "Tipis 36%".
  final double? margin;

  static (Color, Color, IconData) gaya(StatusMargin s) => switch (s) {
    StatusMargin.aman => (
      const Color(0xFFEEF9C9),
      AppColors.limeDeep,
      LucideIcons.checkCircle2,
    ),
    StatusMargin.tipis => (
      const Color(0xFFFFE7D6),
      const Color(0xFFB4400B),
      LucideIcons.alertTriangle,
    ),
    StatusMargin.rugi => (
      const Color(0xFFFFE1DE),
      const Color(0xFFB42318),
      LucideIcons.trendingDown,
    ),
    StatusMargin.belumAdaHarga => (
      AppColors.neutralTile,
      AppColors.muted,
      LucideIcons.minus,
    ),
  };

  @override
  Widget build(BuildContext context) {
    final (latar, teks, ikon) = gaya(status);
    final angka = margin == null ? '' : ' ${persenBulat(margin!)}';
    return AnimatedContainer(
      duration: AppMotion.of(context, AppMotion.fast),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: latar,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(ikon, size: 14, color: teks),
          const SizedBox(width: 5),
          Text(
            '${status.label}$angka',
            style: gayaTeks(size: 12, weight: FontWeight.w700, color: teks),
          ),
        ],
      ),
    );
  }
}

/// Label status ringkas tanpa ikon untuk baris daftar (design/layar/03),
/// mis. "Tipis 36%" atau "Belum" bila harga jual belum diisi.
class LabelStatus extends StatelessWidget {
  const LabelStatus(this.status, {super.key, this.margin});

  final StatusMargin status;
  final double? margin;

  @override
  Widget build(BuildContext context) {
    final (latar, teks, _) = StatusChip.gaya(status);
    final label = status == StatusMargin.belumAdaHarga
        ? 'Belum'
        : margin == null
        ? status.label
        : '${status.label} ${persenBulat(margin!)}';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        color: latar,
        borderRadius: BorderRadius.circular(9),
      ),
      child: Text(
        label,
        semanticsLabel: status == StatusMargin.belumAdaHarga
            ? 'Belum ada harga jual'
            : null,
        style: gayaTeks(size: 12, weight: FontWeight.w700, color: teks),
      ),
    );
  }
}

/// 36.23 → "36%", -4.2 → "−4%" (tanda minus tipografis). Hanya untuk tampilan.
String persenBulat(double nilai) {
  final bulat = nilai.round();
  return bulat < 0 ? '−${-bulat}%' : '$bulat%';
}

/// Latar halaman: pola titik, dua lingkaran lembut, dan ikon makanan raksasa samar.
/// Tidak bisa disentuh.
///
/// Sengaja DIAM (tidak beranimasi): latar ini ada di belakang semua halaman utama, dan
/// animasi yang berjalan terus memaksa HP menggambar ulang ribuan titik pola setiap
/// frame, sehingga scroll terasa patah-patah. Seluruh latar digambar sekali lalu
/// disimpan sebagai lapisan (RepaintBoundary), jadi scroll tidak menggambarnya ulang.
class PatternBackground extends StatelessWidget {
  const PatternBackground({
    super.key,
    required this.child,
    this.lingkaranAtas = AppColors.lime,
    this.lingkaranBawah = const Color(0xFFFFE7D6),
    this.ikon = const [LucideIcons.cookie, LucideIcons.coffee],
  });

  final Widget child;
  final Color lingkaranAtas;
  final Color lingkaranBawah;
  final List<IconData> ikon;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: AppColors.page,
      child: Stack(
        children: [
          Positioned.fill(
            child: IgnorePointer(
              child: RepaintBoundary(
                child: Stack(
                  clipBehavior: Clip.hardEdge,
                  children: [
                    Positioned.fill(
                      child: CustomPaint(
                        painter: _PolaTitik(
                          MediaQuery.devicePixelRatioOf(context),
                        ),
                      ),
                    ),
                    Positioned(
                      top: -90,
                      right: -80,
                      child: _Lingkaran(
                        240,
                        lingkaranAtas.withValues(alpha: 0.55),
                      ),
                    ),
                    Positioned(
                      bottom: 150,
                      left: -70,
                      child: _Lingkaran(
                        180,
                        lingkaranBawah.withValues(alpha: 0.8),
                      ),
                    ),
                    if (ikon.isNotEmpty)
                      Positioned(
                        bottom: 110,
                        right: -34,
                        child: _IkonRaksasa(ikon[0], 150, -18),
                      ),
                    if (ikon.length > 1)
                      Positioned(
                        top: 330,
                        left: -30,
                        child: _IkonRaksasa(ikon[1], 120, 14),
                      ),
                  ],
                ),
              ),
            ),
          ),
          child,
        ],
      ),
    );
  }
}

class _Lingkaran extends StatelessWidget {
  const _Lingkaran(this.ukuran, this.warna);

  final double ukuran;
  final Color warna;

  @override
  Widget build(BuildContext context) => Container(
    width: ukuran,
    height: ukuran,
    decoration: BoxDecoration(color: warna, shape: BoxShape.circle),
  );
}

class _IkonRaksasa extends StatelessWidget {
  const _IkonRaksasa(this.ikon, this.ukuran, this.derajat);

  final IconData ikon;
  final double ukuran;
  final double derajat;

  @override
  Widget build(BuildContext context) => Transform.rotate(
    angle: derajat * math.pi / 180,
    child: Icon(
      ikon,
      size: ukuran,
      color: AppColors.ink.withValues(alpha: 0.07),
    ),
  );
}

/// Pola titik latar. Satu ubin 18×18 berisi satu titik dibuat sekali, lalu
/// diulang lewat [ImageShader]: satu gambar per frame, bukan ~1.000 lingkaran.
/// Impeller (dipakai di Android) tidak menyimpan hasil gambar seperti Skia,
/// jadi tanpa ini setiap frame scroll menggambar ulang semua titik.
class _PolaTitik extends CustomPainter {
  const _PolaTitik(this.rasio);

  /// devicePixelRatio, supaya ubinnya setajam layar.
  final double rasio;

  static const _jarak = 18.0;
  static ui.Image? _ubin;
  static double _rasioUbin = 0;

  static ui.Image _ambilUbin(double rasio) {
    final ada = _ubin;
    if (ada != null && _rasioUbin == rasio) return ada;
    final sisi = (_jarak * rasio).round();
    final perekam = ui.PictureRecorder();
    final kanvas = Canvas(perekam)..scale(sisi / _jarak);
    kanvas.drawCircle(
      const Offset(_jarak / 2, _jarak / 2),
      1.2,
      Paint()..color = AppColors.dot,
    );
    final gambar = perekam.endRecording();
    _ubin = gambar.toImageSync(sisi, sisi);
    gambar.dispose();
    _rasioUbin = rasio;
    return _ubin!;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final ubin = _ambilUbin(rasio);
    final skala = _jarak / ubin.width;
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = ImageShader(
          ubin,
          TileMode.repeated,
          TileMode.repeated,
          Matrix4.diagonal3Values(skala, skala, 1).storage,
          filterQuality: FilterQuality.low,
        ),
    );
  }

  @override
  bool shouldRepaint(_PolaTitik lama) => lama.rasio != rasio;
}

/// Angka yang "bergulir" dari nilai lama ke nilai baru.
class AngkaBergulir extends StatelessWidget {
  const AngkaBergulir({
    super.key,
    required this.nilai,
    required this.format,
    required this.style,
  });

  final double nilai;
  final String Function(double) format;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: nilai),
      duration: AppMotion.of(context, AppMotion.count),
      curve: AppMotion.countCurve,
      builder: (_, v, _) => Text(format(v), style: style),
    );
  }
}

/// Ruang bawah yang tertutup navigasi melayang (dipakai daftar yang punya padding sendiri).
double ruangBawah(BuildContext context) => MediaQuery.paddingOf(context).bottom;

/// Baris atas halaman: tombol kembali putih 44×44, judul di tengah, [trailing] di kanan.
class KepalaHalaman extends StatelessWidget {
  const KepalaHalaman({super.key, required this.judul, this.trailing});

  final String judul;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 44,
      child: Stack(
        alignment: Alignment.center,
        children: [
          // Judul selalu di tengah layar, tidak tergeser tombol kiri/kanan.
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 52),
            child: Semantics(
              header: true,
              child: Text(
                judul,
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: gayaTeks(weight: FontWeight.w700),
              ),
            ),
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: Tekan(
              label: 'Kembali',
              onTap: () => Navigator.maybePop(context),
              child: Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: AppColors.card,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Icon(
                  LucideIcons.arrowLeft,
                  size: 20,
                  color: AppColors.ink,
                ),
              ),
            ),
          ),
          if (trailing != null)
            Align(alignment: Alignment.centerRight, child: trailing),
        ],
      ),
    );
  }
}

/// Kartu putih yang bisa diketuk untuk memilih sesuatu (resep/bahan).
class KartuPilih extends StatelessWidget {
  const KartuPilih({
    super.key,
    required this.ikon,
    required this.warna,
    required this.judul,
    required this.subjudul,
    required this.onTap,
  });

  final IconData ikon;
  final TileWarna warna;
  final String judul;
  final String subjudul;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tekan(
      label: '$judul, ketuk untuk mengganti',
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
        decoration: BoxDecoration(
          color: AppColors.card,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(
          children: [
            IconTile(ikon: ikon, warna: warna, ukuran: 44),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    judul,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: gayaTeks(weight: FontWeight.w700),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subjudul,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: gayaTeks(size: 12, color: AppColors.muted),
                  ),
                ],
              ),
            ),
            const Icon(
              LucideIcons.chevronsUpDown,
              size: 18,
              color: AppColors.muted,
            ),
          ],
        ),
      ),
    );
  }
}

/// Kotak isian angka putih: label kecil, isian tebal, keterangan di bawah.
class KotakIsian extends StatelessWidget {
  const KotakIsian({
    super.key,
    required this.label,
    required this.controller,
    required this.keterangan,
    this.inputFormatters = const [],
    this.akhiran,
    this.awalan,
  });

  final String label;
  final TextEditingController controller;
  final String keterangan;
  final List<TextInputFormatter> inputFormatters;
  final String? akhiran;
  final String? awalan;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: gayaTeks(
              size: 11,
              weight: FontWeight.w600,
              color: AppColors.muted,
            ),
          ),
          TextField(
            controller: controller,
            keyboardType: TextInputType.number,
            inputFormatters: inputFormatters,
            style: gayaTeks(size: 16, weight: FontWeight.w700),
            decoration: InputDecoration(
              isDense: true,
              filled: false,
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
              contentPadding: const EdgeInsets.symmetric(vertical: 4),
              prefixText: awalan,
              prefixStyle: gayaTeks(size: 16, weight: FontWeight.w700),
              suffixText: akhiran,
              suffixStyle: gayaTeks(size: 14, color: AppColors.muted),
            ),
          ),
          Text(keterangan, style: gayaTeks(size: 11, color: AppColors.muted)),
        ],
      ),
    );
  }
}

/// Daftar pilihan di bottom sheet (resep atau bahan), dengan pencarian.
class LembarPilih<T> extends StatefulWidget {
  const LembarPilih({
    super.key,
    required this.judul,
    required this.item,
    required this.nama,
    required this.subjudul,
    required this.kategori,
    this.kosong = 'Belum ada data.',
  });

  final String judul;
  final List<T> item;
  final String Function(T) nama;
  final String Function(T) subjudul;
  final String Function(T) kategori;
  final String kosong;

  @override
  State<LembarPilih<T>> createState() => _LembarPilihState<T>();
}

class _LembarPilihState<T> extends State<LembarPilih<T>> {
  String _cari = '';

  @override
  Widget build(BuildContext context) {
    final kata = _cari.trim().toLowerCase();
    final tampil = [
      for (final i in widget.item)
        if (kata.isEmpty || widget.nama(i).toLowerCase().contains(kata)) i,
    ];
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.7,
      maxChildSize: 0.95,
      builder: (context, gulir) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
            child: Text(widget.judul, style: gayaJudul(size: 19)),
          ),
          if (widget.item.length > 6)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: TextField(
                decoration: const InputDecoration(
                  hintText: 'Cari…',
                  prefixIcon: Icon(LucideIcons.search),
                ),
                onChanged: (v) => setState(() => _cari = v),
              ),
            ),
          Expanded(
            child: ListView(
              controller: gulir,
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
              children: [
                if (tampil.isEmpty)
                  Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      widget.item.isEmpty ? widget.kosong : 'Tidak ditemukan.',
                      textAlign: TextAlign.center,
                      style: gayaTeks(size: 13, color: AppColors.muted),
                    ),
                  ),
                for (final i in tampil)
                  Builder(
                    builder: (context) {
                      final (ikon, warna) = ikonKategori(widget.kategori(i));
                      return Tekan(
                        label: widget.nama(i),
                        onTap: () => Navigator.pop(context, i),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          child: Row(
                            children: [
                              IconTile(ikon: ikon, warna: warna, ukuran: 40),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      widget.nama(i),
                                      style: gayaTeks(
                                        size: 14,
                                        weight: FontWeight.w700,
                                      ),
                                    ),
                                    Text(
                                      widget.subjudul(i),
                                      style: gayaTeks(
                                        size: 12,
                                        color: AppColors.muted,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
