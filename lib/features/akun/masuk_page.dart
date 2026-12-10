import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../core/alamat_server.dart';
import '../../core/desain.dart';
import '../../core/input_angka.dart';
import '../../core/sesi.dart';
import '../../core/takar_repo.dart';
import '../../core/widgets.dart';
import '../pengaturan/cadangan.dart';

/// Masuk atau daftar akun. Setelah berhasil, router otomatis membuka aplikasi.
///
/// Tampilan: hero gelap berpola titik dengan ikon melayang, lalu lembar terang
/// berisi formulir (mengikuti desain layar masuk).
class MasukPage extends ConsumerStatefulWidget {
  const MasukPage({super.key});

  @override
  ConsumerState<MasukPage> createState() => _MasukPageState();
}

class _MasukPageState extends ConsumerState<MasukPage> {
  final _kunci = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _sandi = TextEditingController();
  final _usaha = TextEditingController();
  bool _daftar = false;
  bool _lihatSandi = false;
  bool _proses = false;

  @override
  void dispose() {
    _email.dispose();
    _sandi.dispose();
    _usaha.dispose();
    super.dispose();
  }

  Future<void> _kirim() async {
    if (_proses || !_kunci.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() => _proses = true);
    final repo = ref.read(repoProvider);
    try {
      final hasil = _daftar
          ? await repo.daftar(
              _email.text.trim(),
              _sandi.text,
              _usaha.text.trim(),
            )
          : await repo.masuk(_email.text.trim(), _sandi.text);
      _sandi.clear();
      await ref.read(sesiProvider.notifier).masuk(hasil.token);
    } catch (e) {
      if (mounted) {
        tampilkanPesan(context, pesanGalat(e), galat: true);
        setState(() => _proses = false);
      }
    }
  }

  void _gantiMode() => setState(() {
    _daftar = !_daftar;
    _lihatSandi = false;
  });

  @override
  Widget build(BuildContext context) {
    final gerak = latarBergerak && !MediaQuery.of(context).disableAnimations;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: AppColors.ink,
        body: LayoutBuilder(
          builder: (context, batas) => SingleChildScrollView(
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: batas.maxHeight),
              child: IntrinsicHeight(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _Hero(gerak: gerak),
                    Expanded(child: _lembar(context, gerak)),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _lembar(BuildContext context, bool gerak) {
    final alamat = ref.watch(alamatServerProvider);
    final isi = Container(
      decoration: const BoxDecoration(
        color: AppColors.page,
        borderRadius: BorderRadius.vertical(top: Radius.circular(36)),
      ),
      padding: EdgeInsets.fromLTRB(
        20,
        26,
        20,
        20 + MediaQuery.paddingOf(context).bottom,
      ),
      child: Form(
        key: _kunci,
        child: AutofillGroup(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                _daftar ? 'Buat akun baru' : 'Masuk ke akunmu',
                style: gayaJudul(size: 24),
              ),
              const SizedBox(height: 18),
              _Label('Email'),
              _Isian(
                controller: _email,
                ikon: LucideIcons.mail,
                petunjuk: 'nama@contoh.com',
                keyboard: TextInputType.emailAddress,
                autofill: const [AutofillHints.email],
                aksi: TextInputAction.next,
                formatter: [batasHuruf(254)],
                validator: (v) {
                  final t = (v ?? '').trim();
                  if (t.isEmpty) return 'Email wajib diisi';
                  if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(t)) {
                    return 'Alamat email tidak valid';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 14),
              _Label('Kata sandi'),
              _Isian(
                controller: _sandi,
                ikon: LucideIcons.lock,
                petunjuk: _daftar ? 'Minimal 8 karakter' : 'Kata sandimu',
                rahasia: !_lihatSandi,
                autofill: [
                  _daftar ? AutofillHints.newPassword : AutofillHints.password,
                ],
                aksi: _daftar ? TextInputAction.next : TextInputAction.done,
                formatter: [LengthLimitingTextInputFormatter(128)],
                onSelesai: _daftar ? null : _kirim,
                akhir: IconButton(
                  tooltip: _lihatSandi ? 'Sembunyikan sandi' : 'Lihat sandi',
                  icon: Icon(
                    _lihatSandi ? LucideIcons.eyeOff : LucideIcons.eye,
                    size: 20,
                    color: AppColors.muted,
                  ),
                  onPressed: () => setState(() => _lihatSandi = !_lihatSandi),
                ),
                validator: (v) {
                  final t = v ?? '';
                  if (t.isEmpty) return 'Kata sandi wajib diisi';
                  if (_daftar && t.length < 8) return 'Minimal 8 karakter';
                  return null;
                },
              ),
              if (_daftar) ...[
                const SizedBox(height: 14),
                _Label('Nama usaha (boleh nanti)'),
                _Isian(
                  controller: _usaha,
                  ikon: LucideIcons.store,
                  petunjuk: 'mis. Kue Bu Ani',
                  kapital: TextCapitalization.words,
                  aksi: TextInputAction.done,
                  formatter: [batasHuruf(100)],
                  onSelesai: _kirim,
                ),
              ],
              const SizedBox(height: 18),
              _TombolUtama(
                teks: _daftar ? 'Buat akun' : 'Masuk',
                ikon: _daftar ? LucideIcons.userPlus : LucideIcons.logIn,
                proses: _proses,
                onTap: _kirim,
              ),
              const SizedBox(height: 18),
              const _Pemisah(),
              const SizedBox(height: 18),
              _TombolGaris(
                teks: _daftar
                    ? 'Sudah punya akun? Masuk'
                    : 'Belum punya akun? Daftar gratis',
                ikon: _daftar ? LucideIcons.logIn : LucideIcons.sparkles,
                onTap: _proses ? null : _gantiMode,
              ),
              const Spacer(),
              const SizedBox(height: 20),
              Tekan(
                label: 'Ganti alamat server',
                onTap: () => ubahAlamatServer(context, ref),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(
                        LucideIcons.server,
                        size: 16,
                        color: AppColors.limeDeep,
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          'Server: ${Uri.tryParse(alamat)?.authority ?? alamat}',
                          overflow: TextOverflow.ellipsis,
                          style: gayaTeks(
                            size: 13,
                            weight: FontWeight.w700,
                            color: AppColors.limeDeep,
                          ),
                        ),
                      ),
                      const SizedBox(width: 4),
                      const Icon(
                        LucideIcons.arrowRight,
                        size: 16,
                        color: AppColors.limeDeep,
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Kata sandimu tidak disimpan apa adanya di server. '
                'Takar tidak pernah meminta sandi lewat chat.',
                textAlign: TextAlign.center,
                style: gayaTeks(size: 12, color: AppColors.muted),
              ),
            ],
          ),
        ),
      ),
    );
    if (!gerak) return isi;
    return isi
        .animate()
        .fadeIn(duration: 320.ms)
        .slideY(
          begin: 0.06,
          end: 0,
          duration: 420.ms,
          curve: Curves.easeOutCubic,
        );
  }
}

/// Bagian atas gelap: logo, ikon melayang, judul.
class _Hero extends StatelessWidget {
  const _Hero({required this.gerak});

  final bool gerak;

  @override
  Widget build(BuildContext context) {
    final atas = MediaQuery.paddingOf(context).top;
    return SizedBox(
      height: 392 + atas,
      child: Stack(
        clipBehavior: Clip.hardEdge,
        children: [
          const Positioned.fill(child: CustomPaint(painter: _TitikGelap())),
          Positioned(
            top: -70,
            right: -110,
            child: _Bulatan(300, AppColors.lime.withValues(alpha: 0.2)),
          ),
          Positioned(
            top: 170 + atas,
            left: -120,
            child: _Bulatan(
              230,
              const Color(0xFF6D3FD1).withValues(alpha: 0.22),
            ),
          ),
          Positioned(
            top: 84 + atas,
            right: 30,
            width: 180,
            height: 150,
            child: _IkonMelayang(gerak: gerak),
          ),
          Positioned(
            top: atas + 22,
            left: 20,
            right: 20,
            bottom: 26,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: AppColors.lime,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(
                        LucideIcons.house,
                        size: 18,
                        color: AppColors.ink,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Text(
                      'Takar',
                      style: gayaJudul(size: 22, color: Colors.white),
                    ),
                  ],
                ),
                const Spacer(),
                Semantics(
                  header: true,
                  child: Text.rich(
                    TextSpan(
                      children: [
                        const TextSpan(text: 'Hitung untung,\n'),
                        TextSpan(
                          text: 'bukan kira-kira.',
                          style: gayaJudul(
                            size: 36,
                            color: AppColors.lime,
                            height: 1.05,
                          ),
                        ),
                      ],
                    ),
                    style: gayaJudul(
                      size: 36,
                      color: Colors.white,
                      height: 1.05,
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  'Data resepmu aman tersimpan dan bisa dibuka di HP lain.',
                  style: gayaTeks(size: 14, color: AppColors.onInkMuted),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _IkonMelayang extends StatelessWidget {
  const _IkonMelayang({required this.gerak});

  final bool gerak;

  Widget _ubin({
    required IconData ikon,
    required Color latar,
    required Color warna,
    required double ukuran,
    required double derajat,
    required int urutan,
  }) {
    final ubin = Transform.rotate(
      angle: derajat * math.pi / 180,
      child: Container(
        width: ukuran,
        height: ukuran,
        decoration: BoxDecoration(
          color: latar,
          borderRadius: BorderRadius.circular(ukuran * 0.32),
          boxShadow: const [
            BoxShadow(
              color: Color(0x33000000),
              blurRadius: 18,
              offset: Offset(0, 8),
            ),
          ],
        ),
        child: Icon(ikon, color: warna, size: ukuran * 0.46),
      ),
    );
    if (!gerak) return ubin;
    return ubin
        .animate(onPlay: (c) => c.repeat(reverse: true))
        .moveY(
          begin: 0,
          end: urutan.isEven ? -6 : 6,
          delay: (urutan * 400).ms,
          duration: 2600.ms,
          curve: Curves.easeInOutSine,
        );
  }

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: Stack(
        children: [
          Positioned(
            top: 0,
            left: 58,
            child: _ubin(
              ikon: LucideIcons.cookie,
              latar: AppColors.lime,
              warna: AppColors.ink,
              ukuran: 62,
              derajat: -8,
              urutan: 0,
            ),
          ),
          Positioned(
            top: 66,
            left: 0,
            child: _ubin(
              ikon: LucideIcons.coffee,
              latar: AppColors.inkSoft,
              warna: const Color(0xFFFFB77A),
              ukuran: 52,
              derajat: 10,
              urutan: 1,
            ),
          ),
          Positioned(
            top: 82,
            left: 116,
            child: _ubin(
              ikon: LucideIcons.receiptText,
              latar: Colors.white,
              warna: const Color(0xFF2F55D4),
              ukuran: 56,
              derajat: 6,
              urutan: 2,
            ),
          ),
        ],
      ),
    );
  }
}

class _Bulatan extends StatelessWidget {
  const _Bulatan(this.ukuran, this.warna);

  final double ukuran;
  final Color warna;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: Container(
      width: ukuran,
      height: ukuran,
      decoration: BoxDecoration(color: warna, shape: BoxShape.circle),
    ),
  );
}

class _TitikGelap extends CustomPainter {
  const _TitikGelap();

  @override
  void paint(Canvas canvas, Size size) {
    final cat = Paint()..color = const Color(0xFF2E322C);
    const jarak = 18.0;
    for (var y = jarak / 2; y < size.height; y += jarak) {
      for (var x = jarak / 2; x < size.width; x += jarak) {
        canvas.drawCircle(Offset(x, y), 1.2, cat);
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _Label extends StatelessWidget {
  const _Label(this.teks);

  final String teks;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8, left: 2),
    child: Text(
      teks,
      style: gayaTeks(
        size: 13,
        weight: FontWeight.w500,
        color: AppColors.muted,
      ),
    ),
  );
}

/// Isian putih bergaris dengan ikon di kotak abu (seperti "+62" di desain).
class _Isian extends StatelessWidget {
  const _Isian({
    required this.controller,
    required this.ikon,
    required this.petunjuk,
    this.keyboard,
    this.autofill,
    this.aksi,
    this.formatter = const [],
    this.validator,
    this.rahasia = false,
    this.akhir,
    this.onSelesai,
    this.kapital = TextCapitalization.none,
  });

  final TextEditingController controller;
  final IconData ikon;
  final String petunjuk;
  final TextInputType? keyboard;
  final List<String>? autofill;
  final TextInputAction? aksi;
  final List<TextInputFormatter> formatter;
  final String? Function(String?)? validator;
  final bool rahasia;
  final Widget? akhir;
  final VoidCallback? onSelesai;
  final TextCapitalization kapital;

  @override
  Widget build(BuildContext context) {
    OutlineInputBorder garis(Color warna, double tebal) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(20),
      borderSide: BorderSide(color: warna, width: tebal),
    );
    final merah = Theme.of(context).colorScheme.error;
    return TextFormField(
      controller: controller,
      keyboardType: keyboard,
      autofillHints: autofill,
      textInputAction: aksi,
      inputFormatters: formatter,
      obscureText: rahasia,
      enableSuggestions: !rahasia,
      autocorrect: false,
      textCapitalization: kapital,
      validator: validator,
      onFieldSubmitted: onSelesai == null ? null : (_) => onSelesai!(),
      style: gayaTeks(size: 16, weight: FontWeight.w600),
      decoration: InputDecoration(
        hintText: petunjuk,
        hintStyle: gayaTeks(size: 16, color: const Color(0xFF8D918A)),
        filled: true,
        fillColor: AppColors.card,
        contentPadding: const EdgeInsets.symmetric(
          vertical: 18,
          horizontal: 12,
        ),
        prefixIcon: Padding(
          padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
          child: Container(
            width: 44,
            decoration: BoxDecoration(
              color: AppColors.neutralTile,
              borderRadius: BorderRadius.circular(13),
            ),
            child: Icon(ikon, size: 19, color: AppColors.ink),
          ),
        ),
        prefixIconConstraints: const BoxConstraints(
          minWidth: 64,
          minHeight: 56,
        ),
        suffixIcon: akhir,
        enabledBorder: garis(const Color(0xFFD3D6CB), 1.4),
        focusedBorder: garis(AppColors.ink, 2),
        errorBorder: garis(merah, 1.4),
        focusedErrorBorder: garis(merah, 2),
      ),
    );
  }
}

class _TombolUtama extends StatelessWidget {
  const _TombolUtama({
    required this.teks,
    required this.ikon,
    required this.proses,
    required this.onTap,
  });

  final String teks;
  final IconData ikon;
  final bool proses;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      enabled: !proses,
      label: teks,
      excludeSemantics: true,
      child: Tekan(
        onTap: proses ? null : onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          height: 56,
          decoration: BoxDecoration(
            color: proses ? AppColors.limeSoft : AppColors.lime,
            borderRadius: BorderRadius.circular(20),
          ),
          alignment: Alignment.center,
          child: proses
              ? const SizedBox.square(
                  dimension: 22,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.5,
                    color: AppColors.ink,
                  ),
                )
              : Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(ikon, size: 20, color: AppColors.ink),
                    const SizedBox(width: 10),
                    Text(
                      teks,
                      style: gayaTeks(size: 16, weight: FontWeight.w700),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}

class _TombolGaris extends StatelessWidget {
  const _TombolGaris({
    required this.teks,
    required this.ikon,
    required this.onTap,
  });

  final String teks;
  final IconData ikon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: teks,
      excludeSemantics: true,
      child: Tekan(
        onTap: onTap,
        child: Container(
          height: 54,
          decoration: BoxDecoration(
            color: AppColors.card,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: const Color(0xFFD3D6CB), width: 1.4),
          ),
          alignment: Alignment.center,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(ikon, size: 19, color: const Color(0xFF2F55D4)),
              const SizedBox(width: 10),
              Flexible(
                child: Text(
                  teks,
                  overflow: TextOverflow.ellipsis,
                  style: gayaTeks(size: 15, weight: FontWeight.w700),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Pemisah extends StatelessWidget {
  const _Pemisah();

  @override
  Widget build(BuildContext context) => Row(
    children: [
      const Expanded(child: Divider(color: Color(0xFFD3D6CB))),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Text('atau', style: gayaTeks(size: 13, color: AppColors.muted)),
      ),
      const Expanded(child: Divider(color: Color(0xFFD3D6CB))),
    ],
  );
}
