import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/format_angka.dart';
import '../../core/input_angka.dart';
import '../../core/model.dart';
import '../../core/takar_repo.dart';
import '../../core/widgets.dart';

/// Sekali saja di awal: nama usaha, target margin, pembulatan harga.
class OnboardingPage extends ConsumerStatefulWidget {
  const OnboardingPage({super.key});

  @override
  ConsumerState<OnboardingPage> createState() => _OnboardingPageState();
}

class _OnboardingPageState extends ConsumerState<OnboardingPage> {
  final _kunciForm = GlobalKey<FormState>();
  final _nama = TextEditingController();
  double _margin = 40;
  int _pembulatan = 500;
  bool _menyimpan = false;
  bool _terisi = false;

  @override
  void dispose() {
    _nama.dispose();
    super.dispose();
  }

  void _isiDari(Pengaturan p) {
    if (_terisi) return;
    _terisi = true;
    _nama.text = p.namaUsaha;
    _margin = p.targetMarginPersen.clamp(10, 70).roundToDouble();
    _pembulatan = p.pembulatan;
  }

  Future<void> _simpan(Pengaturan lama) async {
    if (!_kunciForm.currentState!.validate()) return;
    setState(() => _menyimpan = true);
    try {
      await ref
          .read(repoProvider)
          .simpanPengaturan(
            lama.copyWith(
              namaUsaha: _nama.text.trim(),
              targetMarginPersen: _margin,
              pembulatan: _pembulatan,
              onboardingSelesai: true,
            ),
          );
      ref.invalidate(pengaturanProvider);
      if (mounted) context.go('/beranda');
    } catch (e) {
      if (mounted) tampilkanPesan(context, pesanGalat(e), galat: true);
      if (mounted) setState(() => _menyimpan = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final pengaturan = ref.watch(pengaturanProvider);
    return Scaffold(
      body: SafeArea(
        child: switch (pengaturan) {
          AsyncData(:final value) => _form(context, value),
          AsyncError(:final error) => TampilanGalat(
            galat: error,
            onCoba: () => ref.invalidate(pengaturanProvider),
          ),
          _ => const Center(child: CircularProgressIndicator()),
        },
      ),
    );
  }

  Widget _form(BuildContext context, Pengaturan p) {
    _isiDari(p);
    final tema = Theme.of(context);
    final contohUntung = formatRupiah(_margin.round());
    return Form(
      key: _kunciForm,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 32, 20, 24),
        children: [
          Icon(Icons.scale, size: 48, color: tema.colorScheme.primary),
          const SizedBox(height: 12),
          Text(
            'Selamat datang di Takar',
            style: tema.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Atur sebentar supaya harga jual yang disarankan pas dengan usahamu. '
            'Semua bisa diubah lagi nanti.',
            style: tema.textTheme.bodyLarge,
          ),
          const SizedBox(height: 28),
          TextFormField(
            controller: _nama,
            textCapitalization: TextCapitalization.words,
            inputFormatters: [batasHuruf(100)],
            decoration: const InputDecoration(
              labelText: 'Nama usaha',
              hintText: 'mis. Kue Bu Ani',
            ),
            validator: (v) => (v == null || v.trim().isEmpty)
                ? 'Nama usaha wajib diisi'
                : null,
          ),
          const SizedBox(height: 28),
          Text('Target untung kotor', style: tema.textTheme.titleMedium),
          Row(
            children: [
              Expanded(
                child: Slider(
                  value: _margin,
                  min: 10,
                  max: 70,
                  divisions: 60,
                  label: formatPersen(_margin),
                  onChanged: (v) => setState(() => _margin = v),
                ),
              ),
              SizedBox(
                width: 56,
                child: Text(
                  formatPersen(_margin),
                  textAlign: TextAlign.end,
                  style: tema.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          Text(
            'Dari setiap Rp100 penjualan, $contohUntung ingin jadi untung kotor '
            '(sebelum gaji & sewa). Kebanyakan usaha kuliner memakai 30–50%.',
            style: tema.textTheme.bodyMedium?.copyWith(
              color: tema.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 28),
          Text(
            'Bulatkan harga jual ke atas',
            style: tema.textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          SegmentedButton<int>(
            segments: [
              for (final n in const [100, 500, 1000])
                ButtonSegment(value: n, label: Text(formatRupiah(n))),
            ],
            selected: {_pembulatan},
            onSelectionChanged: (s) => setState(() => _pembulatan = s.first),
          ),
          const SizedBox(height: 6),
          Text(
            'Contoh dengan ${formatRupiah(_pembulatan)}: harga Rp12.130 '
            'dibulatkan jadi ${formatRupiah(_contohBulat(_pembulatan))}.',
            style: tema.textTheme.bodyMedium?.copyWith(
              color: tema.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 36),
          FilledButton(
            onPressed: _menyimpan ? null : () => _simpan(p),
            child: Text(_menyimpan ? 'Menyimpan…' : 'Mulai pakai Takar'),
          ),
        ],
      ),
    );
  }

  /// Teks contoh saja (bukan perhitungan harga): hasil untuk Rp12.130.
  static int _contohBulat(int kelipatan) => switch (kelipatan) {
    100 => 12200,
    500 => 12500,
    _ => 13000,
  };
}
