import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../core/desain.dart';
import '../../core/halaman_web.dart';
import '../../core/sesi.dart';
import '../../core/takar_repo.dart';
import '../../core/widgets.dart';
import '../pengaturan/menu.dart';

/// Bagian "Akun" di halaman Pengaturan: profil, Pro, keamanan, tentang,
/// dan hapus akun. [tambahan] disisipkan sebelum bagian "Tentang".
class BagianAkun extends ConsumerWidget {
  const BagianAkun({super.key, this.tambahan});

  final Widget? tambahan;

  Future<void> _keluar(BuildContext context, WidgetRef ref) async {
    final ya = await konfirmasi(
      context,
      judul: 'Keluar dari akun?',
      isi: 'Datamu tetap aman di server. Masuk lagi kapan saja dengan email & sandi.',
      tombol: 'Keluar',
    );
    if (!ya) return;
    try {
      await ref.read(repoProvider).keluar();
    } on Exception {
      // Tetap keluar di HP ini walau server tidak bisa dihubungi.
    }
    await ref.read(sesiProvider.notifier).lupakan();
  }

  Future<void> _gantiSandi(BuildContext context, WidgetRef ref) async {
    final berhasil = await showDialog<bool>(
      context: context,
      builder: (_) => const _DialogSandi(),
    );
    if (berhasil == true && context.mounted) {
      tampilkanPesan(context, 'Kata sandi diganti. HP lain otomatis keluar.');
    }
  }

  Future<void> _verifikasi(
    BuildContext context,
    WidgetRef ref,
    String email,
  ) async {
    final berhasil = await showDialog<bool>(
      context: context,
      builder: (_) => _DialogVerifikasi(email: email),
    );
    if (berhasil == true && context.mounted) {
      tampilkanPesan(context, 'Email terverifikasi');
    }
  }

  Future<void> _hapus(BuildContext context, WidgetRef ref) async {
    final berhasil = await showDialog<bool>(
      context: context,
      builder: (_) => const _DialogHapus(),
    );
    if (berhasil == true) await ref.read(sesiProvider.notifier).lupakan();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final akun = ref.watch(akunProvider);
    final a = akun.value;
    final status = switch (a) {
      null => akun.hasError ? 'Gagal memuat akun' : 'Memuat...',
      _ when a.pro =>
        a.proSampai == null
            ? 'Takar Pro'
            : 'Takar Pro sampai '
                  '${DateFormat('d MMM y', 'id_ID').format(a.proSampai!.toLocal())}',
      _ => 'Gratis · ${a.jumlahResep}/${a.batasResep} resep',
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _KartuProfil(
          email: a?.email ?? '-',
          status: status,
          onMuatUlang: a == null && akun.hasError
              ? () => ref.invalidate(akunProvider)
              : null,
        ),
        if (a != null && !a.emailTerverifikasi) ...[
          const SizedBox(height: 10),
          KartuMenu(
            children: [
              BarisMenu(
                ikon: LucideIcons.mailWarning,
                warna: TileWarna.oranye,
                judul: 'Verifikasi email',
                keterangan:
                    'Supaya akunmu bisa dipulihkan jika lupa kata sandi',
                onTap: () => _verifikasi(context, ref, a.email),
              ),
            ],
          ),
        ],
        const SizedBox(height: 10),
        _KartuPro(pro: a?.pro == true, status: status),
        const JudulMenu('Akun'),
        KartuMenu(
          children: [
            BarisMenu(
              ikon: LucideIcons.keyRound,
              warna: TileWarna.biru,
              judul: 'Ganti kata sandi',
              onTap: a == null ? null : () => _gantiSandi(context, ref),
            ),
            if (a?.admin == true)
              BarisMenu(
                ikon: LucideIcons.shieldCheck,
                warna: TileWarna.ungu,
                judul: 'Admin',
                keterangan: 'Pengguna, laporan galat, jejak admin',
                onTap: () => context.push('/admin'),
              ),
            BarisMenu(
              ikon: LucideIcons.logOut,
              warna: TileWarna.netral,
              judul: 'Keluar',
              ikonKanan: null,
              onTap: () => _keluar(context, ref),
            ),
          ],
        ),
        ?tambahan,
        const JudulMenu('Tentang'),
        KartuMenu(
          children: [
            BarisMenu(
              ikon: LucideIcons.shieldCheck,
              warna: TileWarna.lime,
              judul: HalamanWeb.privasi.judul,
              ikonKanan: LucideIcons.externalLink,
              onTap: () => bukaHalamanWeb(context, ref, HalamanWeb.privasi),
            ),
            BarisMenu(
              ikon: LucideIcons.fileText,
              warna: TileWarna.kuning,
              judul: HalamanWeb.syarat.judul,
              ikonKanan: LucideIcons.externalLink,
              onTap: () => bukaHalamanWeb(context, ref, HalamanWeb.syarat),
            ),
          ],
        ),
        const SizedBox(height: 20),
        KartuMenu(
          children: [
            BarisMenu(
              ikon: LucideIcons.trash2,
              warna: TileWarna.merah,
              judul: 'Hapus akun & semua data',
              warnaJudul: TileWarna.merah.ikon,
              ikonKanan: null,
              onTap: a == null ? null : () => _hapus(context, ref),
            ),
          ],
        ),
      ],
    );
  }
}

/// Kartu putih: ikon akun, email, status paket.
class _KartuProfil extends StatelessWidget {
  const _KartuProfil({
    required this.email,
    required this.status,
    required this.onMuatUlang,
  });

  final String email;
  final String status;
  final VoidCallback? onMuatUlang;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(22),
      ),
      child: Row(
        children: [
          const IconTile(
            ikon: LucideIcons.circleUser,
            warna: TileWarna.lime,
            ukuran: 44,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  email,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: gayaTeks(size: 15, weight: FontWeight.w700),
                ),
                Text(status, style: gayaTeks(size: 12, color: AppColors.muted)),
              ],
            ),
          ),
          if (onMuatUlang != null)
            Tekan(
              label: 'Muat ulang akun',
              onTap: onMuatUlang,
              child: const Padding(
                padding: EdgeInsets.all(8),
                child: Icon(
                  LucideIcons.refreshCw,
                  size: 18,
                  color: AppColors.muted,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Kartu gelap ajakan Pro (atau status langganan bagi pengguna Pro).
class _KartuPro extends StatelessWidget {
  const _KartuPro({required this.pro, required this.status});

  final bool pro;
  final String status;

  @override
  Widget build(BuildContext context) {
    final judul = pro ? 'Langganan Pro' : 'Upgrade ke Pro';
    return Tekan(
      label: judul,
      onTap: () => context.push('/pro'),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppColors.ink,
          borderRadius: BorderRadius.circular(22),
        ),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: AppColors.lime,
                borderRadius: BorderRadius.circular(13),
              ),
              child: const Icon(
                LucideIcons.sparkles,
                size: 19,
                color: AppColors.ink,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    judul,
                    style: gayaTeks(
                      size: 15,
                      weight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                  Text(
                    pro ? status : 'Lihat paket dan harganya',
                    style: gayaTeks(size: 12, color: AppColors.onInkMuted),
                  ),
                ],
              ),
            ),
            const Icon(
              LucideIcons.chevronRight,
              size: 18,
              color: AppColors.lime,
            ),
          ],
        ),
      ),
    );
  }
}

class _DialogSandi extends ConsumerStatefulWidget {
  const _DialogSandi();

  @override
  ConsumerState<_DialogSandi> createState() => _DialogSandiState();
}

class _DialogSandiState extends ConsumerState<_DialogSandi> {
  final _kunci = GlobalKey<FormState>();
  final _lama = TextEditingController();
  final _baru = TextEditingController();
  bool _proses = false;

  @override
  void dispose() {
    _lama.dispose();
    _baru.dispose();
    super.dispose();
  }

  Future<void> _simpan() async {
    if (!_kunci.currentState!.validate()) return;
    setState(() => _proses = true);
    try {
      await ref.read(repoProvider).gantiSandi(_lama.text, _baru.text);
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _proses = false);
      tampilkanPesan(context, pesanGalat(e), galat: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Ganti kata sandi'),
      content: Form(
        key: _kunci,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextFormField(
              controller: _lama,
              obscureText: true,
              autofillHints: const [AutofillHints.password],
              inputFormatters: [LengthLimitingTextInputFormatter(128)],
              decoration: const InputDecoration(labelText: 'Sandi sekarang'),
              validator: (v) => (v ?? '').isEmpty ? 'Wajib diisi' : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _baru,
              obscureText: true,
              autofillHints: const [AutofillHints.newPassword],
              inputFormatters: [LengthLimitingTextInputFormatter(128)],
              decoration: const InputDecoration(labelText: 'Sandi baru'),
              validator: (v) =>
                  (v ?? '').length < 8 ? 'Minimal 8 karakter' : null,
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _proses ? null : () => Navigator.pop(context, false),
          child: const Text('Batal'),
        ),
        FilledButton(
          onPressed: _proses ? null : _simpan,
          child: const Text('Simpan'),
        ),
      ],
    );
  }
}

class _DialogHapus extends ConsumerStatefulWidget {
  const _DialogHapus();

  @override
  ConsumerState<_DialogHapus> createState() => _DialogHapusState();
}

class _DialogHapusState extends ConsumerState<_DialogHapus> {
  final _sandi = TextEditingController();
  bool _proses = false;

  @override
  void dispose() {
    _sandi.dispose();
    super.dispose();
  }

  Future<void> _hapus() async {
    if (_sandi.text.isEmpty) return;
    setState(() => _proses = true);
    try {
      await ref.read(repoProvider).hapusAkun(_sandi.text);
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _proses = false);
      tampilkanPesan(context, pesanGalat(e), galat: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final merah = Theme.of(context).colorScheme.error;
    return AlertDialog(
      title: const Text('Hapus akun?'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Akun beserta SEMUA resep, bahan, dan pengaturan akan dihapus permanen '
            'dan tidak bisa dikembalikan. Buat cadangan dulu jika perlu.\n\n'
            'Langganan Google Play tidak otomatis berhenti: batalkan di Play Store.',
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _sandi,
            obscureText: true,
            inputFormatters: [LengthLimitingTextInputFormatter(128)],
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(labelText: 'Ketik kata sandi'),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: _proses ? null : () => Navigator.pop(context, false),
          child: const Text('Batal'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: merah),
          onPressed: _proses || _sandi.text.isEmpty ? null : _hapus,
          child: const Text('Hapus permanen'),
        ),
      ],
    );
  }
}

class _DialogVerifikasi extends ConsumerStatefulWidget {
  const _DialogVerifikasi({required this.email});

  final String email;

  @override
  ConsumerState<_DialogVerifikasi> createState() => _DialogVerifikasiState();
}

class _DialogVerifikasiState extends ConsumerState<_DialogVerifikasi> {
  final _kode = TextEditingController();
  bool _proses = false;
  bool _terkirim = false;

  @override
  void dispose() {
    _kode.dispose();
    super.dispose();
  }

  Future<void> _kirimUlang() async {
    setState(() => _proses = true);
    try {
      await ref.read(repoProvider).kirimKodeVerifikasi();
      if (!mounted) return;
      setState(() => _terkirim = true);
      tampilkanPesan(context, 'Kode baru dikirim ke ${widget.email}');
    } catch (e) {
      if (mounted) tampilkanPesan(context, pesanGalat(e), galat: true);
    } finally {
      if (mounted) setState(() => _proses = false);
    }
  }

  Future<void> _cocokkan() async {
    if (_kode.text.trim().length != 6) return;
    setState(() => _proses = true);
    try {
      await ref.read(repoProvider).verifikasiEmail(_kode.text.trim());
      ref.invalidate(akunProvider);
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _proses = false);
      tampilkanPesan(context, pesanGalat(e), galat: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Verifikasi email'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            _terkirim
                ? 'Masukkan kode 6 angka yang baru dikirim ke ${widget.email}.'
                : 'Masukkan kode 6 angka yang dikirim ke ${widget.email} saat '
                      'kamu mendaftar. Belum terima atau sudah kedaluwarsa? '
                      'Minta kode baru.',
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _kode,
            keyboardType: TextInputType.number,
            autofillHints: const [AutofillHints.oneTimeCode],
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(6),
            ],
            onChanged: (_) => setState(() {}),
            onSubmitted: (_) => _cocokkan(),
            decoration: const InputDecoration(labelText: 'Kode dari email'),
          ),
          const SizedBox(height: 4),
          TextButton.icon(
            onPressed: _proses ? null : _kirimUlang,
            icon: const Icon(LucideIcons.send, size: 16),
            label: const Text('Kirim kode baru'),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: _proses ? null : () => Navigator.pop(context, false),
          child: const Text('Nanti'),
        ),
        FilledButton(
          onPressed: _proses || _kode.text.trim().length != 6
              ? null
              : _cocokkan,
          child: const Text('Verifikasi'),
        ),
      ],
    );
  }
}
