import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/sesi.dart';
import '../../core/takar_repo.dart';
import '../../core/widgets.dart';

/// Bagian "Akun" di Pengaturan.
class BagianAkun extends ConsumerWidget {
  const BagianAkun({super.key});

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
      _ when a.pro => a.proSampai == null
          ? 'Takar Pro'
          : 'Takar Pro sampai '
                '${DateFormat('d MMM y', 'id_ID').format(a.proSampai!.toLocal())}',
      _ => 'Gratis · ${a.jumlahResep}/${a.batasResep} resep',
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const JudulBagian('Akun'),
        Card(
          child: Column(
            children: [
              ListTile(
                leading: const Icon(LucideIcons.circleUser),
                title: Text(a?.email ?? '-'),
                subtitle: Text(status),
                trailing: a == null && akun.hasError
                    ? IconButton(
                        tooltip: 'Muat ulang akun',
                        onPressed: () => ref.invalidate(akunProvider),
                        icon: const Icon(LucideIcons.refreshCw),
                      )
                    : null,
              ),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(LucideIcons.sparkles),
                title: Text(a?.pro == true ? 'Langganan Pro' : 'Upgrade ke Pro'),
                trailing: const Icon(LucideIcons.chevronRight),
                onTap: () => context.push('/pro'),
              ),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(LucideIcons.keyRound),
                title: const Text('Ganti kata sandi'),
                onTap: a == null ? null : () => _gantiSandi(context, ref),
              ),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(LucideIcons.logOut),
                title: const Text('Keluar'),
                onTap: () => _keluar(context, ref),
              ),
              const Divider(height: 1),
              ListTile(
                leading: Icon(
                  LucideIcons.trash2,
                  color: Theme.of(context).colorScheme.error,
                ),
                title: Text(
                  'Hapus akun & semua data',
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
                onTap: a == null ? null : () => _hapus(context, ref),
              ),
            ],
          ),
        ),
      ],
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
