import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../core/desain.dart';
import '../../core/format_angka.dart';
import '../../core/input_angka.dart';
import '../../core/model.dart';
import '../../core/takar_repo.dart';
import '../../core/widgets.dart';
import '../akun/bagian_akun.dart';
import 'cadangan.dart';

/// Tab "Lainnya": profil usaha, hitungan (target untung, pembulatan,
/// biaya tetap), channel jual & komisi, backup, akun, dan alamat server.
/// Tiap isian dibuka di lembar bawah dan langsung disimpan.
class PengaturanPage extends ConsumerWidget {
  const PengaturanPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pengaturan = ref.watch(pengaturanProvider);
    return Scaffold(
      backgroundColor: AppColors.page,
      body: PatternBackground(
        lingkaranAtas: TileWarna.ungu.latar,
        lingkaranBawah: TileWarna.lime.latar,
        ikon: const [LucideIcons.sun],
        child: SafeArea(
          bottom: false,
          child: switch (pengaturan) {
            AsyncData(:final value) => _Isi(value),
            AsyncError(:final error) => TampilanGalat(
              galat: error,
              onCoba: () => ref.invalidate(pengaturanProvider),
            ),
            _ => const Center(
              child: CircularProgressIndicator(color: AppColors.ink),
            ),
          },
        ),
      ),
    );
  }
}

/// Simpan satu perubahan pengaturan, lalu segarkan semua yang bergantung.
Future<bool> _simpan(
  BuildContext context,
  WidgetRef ref,
  Pengaturan baru,
) async {
  try {
    await ref.read(repoProvider).simpanPengaturan(baru);
    ref.invalidate(pengaturanProvider);
    segarkanData(ref);
    if (context.mounted) tampilkanPesan(context, 'Pengaturan disimpan');
    return true;
  } catch (e) {
    if (context.mounted) tampilkanPesan(context, pesanGalat(e), galat: true);
    return false;
  }
}

/// "Rp1,5 jt" untuk sejuta ke atas, selain itu "Rp750.000".
String _rupiahRingkas(int n) {
  if (n < 1000000) return formatRupiah(n);
  final juta = NumberFormat('#,##0.#', 'id_ID').format(n / 1000000);
  return 'Rp$juta jt';
}

/// "Dapur Bunda" → "DB", "Takar" → "TA".
String _inisial(String nama) {
  final kata = nama.trim().split(RegExp(r'\s+')).where((k) => k.isNotEmpty);
  if (kata.isEmpty) return '?';
  if (kata.length == 1) {
    final k = kata.first;
    return k.substring(0, k.length < 2 ? k.length : 2).toUpperCase();
  }
  return (kata.elementAt(0)[0] + kata.elementAt(1)[0]).toUpperCase();
}

class _Isi extends ConsumerWidget {
  const _Isi(this.p);

  final Pengaturan p;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ListView(
      padding: EdgeInsets.fromLTRB(20, 20, 20, 24 + ruangBawah(context)),
      children: [
        Semantics(
          header: true,
          child: Text('Lainnya', style: gayaJudul(size: 30)),
        ),
        const SizedBox(height: 16),
        _KartuUsaha(p),
        const _Judul('Hitungan'),
        _KartuHitungan(p),
        const _BagianChannel(),
        const SizedBox(height: 16),
        const TombolCadangan(),
        const SizedBox(height: 8),
        Text(
          'Backup menyimpan semua resep, bahan, channel, dan pengaturan ke '
          'satu berkas. Simpan di Google Drive atau kirim ke WhatsApp sendiri.',
          style: gayaTeks(size: 12, color: AppColors.muted),
        ),
        const BagianAkun(),
        const SizedBox(height: 8),
        const BarisAlamatServer(),
      ],
    );
  }
}

class _Judul extends StatelessWidget {
  const _Judul(this.teks, {this.aksi});

  final String teks;
  final Widget? aksi;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(0, 20, 0, 10),
      child: Row(
        children: [
          Expanded(
            child: Semantics(
              header: true,
              child: Text(
                teks,
                style: gayaTeks(
                  size: 14,
                  weight: FontWeight.w600,
                  color: AppColors.muted,
                ),
              ),
            ),
          ),
          ?aksi,
        ],
      ),
    );
  }
}

/// Kartu gelap: inisial, nama usaha, jumlah resep & bahan, tombol ubah nama.
class _KartuUsaha extends ConsumerWidget {
  const _KartuUsaha(this.p);

  final Pengaturan p;

  Future<void> _ubahNama(BuildContext context, WidgetRef ref) async {
    final nama = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: AppColors.page,
      builder: (_) => _LembarNama(awal: p.namaUsaha),
    );
    if (nama == null || nama == p.namaUsaha || !context.mounted) return;
    await _simpan(context, ref, p.copyWith(namaUsaha: nama));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final d = ref.watch(dashboardProvider).value;
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
      decoration: BoxDecoration(
        color: AppColors.ink,
        borderRadius: BorderRadius.circular(26),
      ),
      child: Row(
        children: [
          Container(
            width: 48,
            height: 48,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: AppColors.lime,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Text(_inisial(p.namaUsaha), style: gayaJudul(size: 17)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  p.namaUsaha,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: gayaJudul(size: 17, color: Colors.white),
                ),
                if (d != null)
                  Text(
                    '${d.jumlahResep} resep · ${d.jumlahBahan} bahan',
                    style: gayaTeks(size: 12, color: AppColors.onInkMuted),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Tekan(
            label: 'Ubah nama usaha',
            onTap: () => _ubahNama(context, ref),
            child: Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: AppColors.inkSoft,
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(
                LucideIcons.pencil,
                size: 17,
                color: AppColors.lime,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _KartuHitungan extends ConsumerWidget {
  const _KartuHitungan(this.p);

  final Pengaturan p;

  Future<T?> _lembar<T>(BuildContext context, Widget isi) =>
      showModalBottomSheet<T>(
        context: context,
        isScrollControlled: true,
        showDragHandle: true,
        backgroundColor: AppColors.page,
        builder: (_) => isi,
      );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    Widget garis() => const Divider(
      height: 1,
      thickness: 1,
      indent: 12,
      endIndent: 12,
      color: AppColors.neutralTile,
    );
    return Container(
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(22),
      ),
      child: Column(
        children: [
          _BarisHitungan(
            ikon: LucideIcons.trendingUp,
            warna: TileWarna.lime,
            judul: 'Target untung',
            nilai: formatPersen(p.targetMarginPersen),
            onTap: () async {
              final v = await _lembar<double>(
                context,
                _LembarTarget(awal: p.targetMarginPersen),
              );
              if (v == null || v == p.targetMarginPersen || !context.mounted) {
                return;
              }
              await _simpan(context, ref, p.copyWith(targetMarginPersen: v));
            },
          ),
          garis(),
          _BarisHitungan(
            ikon: LucideIcons.circleDollarSign,
            warna: TileWarna.biru,
            judul: 'Pembulatan harga',
            nilai: formatRupiah(p.pembulatan),
            onTap: () async {
              final v = await _lembar<int>(
                context,
                _LembarPembulatan(awal: p.pembulatan),
              );
              if (v == null || v == p.pembulatan || !context.mounted) return;
              await _simpan(context, ref, p.copyWith(pembulatan: v));
            },
          ),
          garis(),
          _BarisHitungan(
            ikon: LucideIcons.house,
            warna: TileWarna.ungu,
            judul: 'Biaya tetap / bulan',
            nilai: p.biayaTetapBulanan == 0
                ? 'Belum diisi'
                : _rupiahRingkas(p.biayaTetapBulanan),
            onTap: () async {
              final v = await _lembar<int>(
                context,
                _LembarBiayaTetap(awal: p.biayaTetapBulanan),
              );
              if (v == null || v == p.biayaTetapBulanan || !context.mounted) {
                return;
              }
              await _simpan(context, ref, p.copyWith(biayaTetapBulanan: v));
            },
          ),
        ],
      ),
    );
  }
}

class _BarisHitungan extends StatelessWidget {
  const _BarisHitungan({
    required this.ikon,
    required this.warna,
    required this.judul,
    required this.nilai,
    required this.onTap,
  });

  final IconData ikon;
  final TileWarna warna;
  final String judul;
  final String nilai;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tekan(
      label: '$judul $nilai',
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
        child: Row(
          children: [
            IconTile(ikon: ikon, warna: warna, ukuran: 32),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                judul,
                style: gayaTeks(size: 15, weight: FontWeight.w500),
              ),
            ),
            Text(nilai, style: gayaTeks(size: 15, weight: FontWeight.w700)),
            const SizedBox(width: 6),
            const Icon(
              LucideIcons.chevronRight,
              size: 18,
              color: AppColors.muted,
            ),
          ],
        ),
      ),
    );
  }
}

/// Kerangka lembar bawah: judul, keterangan, isi, tombol Simpan.
class _Lembar extends StatelessWidget {
  const _Lembar({
    required this.judul,
    required this.keterangan,
    required this.isi,
    this.onSimpan,
  });

  final String judul;
  final String keterangan;
  final Widget isi;

  /// Null: tidak ada tombol Simpan (pilihan langsung tersimpan).
  final VoidCallback? onSimpan;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        0,
        20,
        20 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(judul, style: gayaJudul(size: 20)),
            const SizedBox(height: 4),
            Text(keterangan, style: gayaTeks(size: 13, color: AppColors.muted)),
            const SizedBox(height: 16),
            isi,
            if (onSimpan != null) ...[
              const SizedBox(height: 16),
              Tekan(
                label: 'Simpan',
                onTap: onSimpan,
                child: Container(
                  height: 54,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: AppColors.ink,
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: Text(
                    'Simpan',
                    style: gayaTeks(
                      weight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Isian putih di lembar bawah.
class _KotakIsian extends StatelessWidget {
  const _KotakIsian({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(16),
      ),
      child: child,
    );
  }
}

const _tanpaGaris = InputDecoration(
  border: InputBorder.none,
  enabledBorder: InputBorder.none,
  focusedBorder: InputBorder.none,
  filled: false,
);

class _LembarNama extends StatefulWidget {
  const _LembarNama({required this.awal});

  final String awal;

  @override
  State<_LembarNama> createState() => _LembarNamaState();
}

class _LembarNamaState extends State<_LembarNama> {
  late final _nama = TextEditingController(text: widget.awal);

  @override
  void dispose() {
    _nama.dispose();
    super.dispose();
  }

  void _simpan() {
    final nama = _nama.text.trim();
    if (nama.isEmpty) {
      tampilkanPesan(context, 'Nama usaha wajib diisi', galat: true);
      return;
    }
    Navigator.pop(context, nama);
  }

  @override
  Widget build(BuildContext context) {
    return _Lembar(
      judul: 'Nama usaha',
      keterangan: 'Tampil di beranda dan di kartu harga yang dibagikan.',
      onSimpan: _simpan,
      isi: _KotakIsian(
        child: TextField(
          controller: _nama,
          autofocus: true,
          textCapitalization: TextCapitalization.words,
          inputFormatters: [batasHuruf(100)],
          style: gayaTeks(size: 16, weight: FontWeight.w600),
          decoration: _tanpaGaris.copyWith(hintText: 'mis. Dapur Bunda'),
          onSubmitted: (_) => _simpan(),
        ),
      ),
    );
  }
}

class _LembarTarget extends StatefulWidget {
  const _LembarTarget({required this.awal});

  final double awal;

  @override
  State<_LembarTarget> createState() => _LembarTargetState();
}

class _LembarTargetState extends State<_LembarTarget> {
  late double _nilai = widget.awal.clamp(10, 70).roundToDouble();

  @override
  Widget build(BuildContext context) {
    return _Lembar(
      judul: 'Target untung',
      keterangan:
          'Dari setiap Rp100 penjualan, ${formatRupiah(_nilai.round())} ingin '
          'jadi untung kotor. Dipakai untuk harga saran & status resep.',
      onSimpan: () => Navigator.pop(context, _nilai),
      isi: Container(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
        decoration: BoxDecoration(
          color: AppColors.card,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Column(
          children: [
            Text(formatPersen(_nilai), style: gayaJudul(size: 44, height: 1)),
            SliderTheme(
              data: SliderTheme.of(context).copyWith(
                activeTrackColor: AppColors.ink,
                inactiveTrackColor: AppColors.neutralTile,
                thumbColor: AppColors.ink,
                overlayColor: AppColors.ink.withValues(alpha: 0.08),
              ),
              child: Slider(
                value: _nilai,
                min: 10,
                max: 70,
                divisions: 60,
                label: formatPersen(_nilai),
                semanticFormatterCallback: (v) =>
                    'Target untung ${formatPersen(v)}',
                onChanged: (v) => setState(() => _nilai = v),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LembarPembulatan extends StatelessWidget {
  const _LembarPembulatan({required this.awal});

  final int awal;

  @override
  Widget build(BuildContext context) {
    return _Lembar(
      judul: 'Pembulatan harga',
      keterangan: 'Harga jual saran dibulatkan ke atas ke kelipatan ini.',
      isi: Row(
        children: [
          for (final (i, n) in const [100, 500, 1000].indexed) ...[
            if (i > 0) const SizedBox(width: 8),
            Expanded(
              child: Tekan(
                label: 'Bulatkan ke ${formatRupiah(n)}',
                onTap: () => Navigator.pop(context, n),
                child: Container(
                  height: 52,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: n == awal ? AppColors.ink : AppColors.card,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Text(
                    formatRupiah(n),
                    style: gayaTeks(
                      weight: FontWeight.w700,
                      color: n == awal ? AppColors.lime : AppColors.ink,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _LembarBiayaTetap extends StatefulWidget {
  const _LembarBiayaTetap({required this.awal});

  final int awal;

  @override
  State<_LembarBiayaTetap> createState() => _LembarBiayaTetapState();
}

class _LembarBiayaTetapState extends State<_LembarBiayaTetap> {
  late final _biaya = TextEditingController(
    text: widget.awal == 0 ? '' : formatJumlah(widget.awal),
  );

  @override
  void dispose() {
    _biaya.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return _Lembar(
      judul: 'Biaya tetap / bulan',
      keterangan:
          'Sewa, gaji, listrik, dan biaya lain yang tetap keluar walau tidak '
          'ada penjualan. Dipakai untuk menghitung balik modal.',
      onSimpan: () => Navigator.pop(context, parseRupiah(_biaya.text) ?? 0),
      isi: _KotakIsian(
        child: Row(
          children: [
            Text(
              'Rp',
              style: gayaTeks(weight: FontWeight.w600, color: AppColors.muted),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: TextField(
                controller: _biaya,
                autofocus: true,
                keyboardType: TextInputType.number,
                inputFormatters: [RupiahInputFormatter()],
                style: gayaTeks(size: 18, weight: FontWeight.w700),
                decoration: _tanpaGaris.copyWith(hintText: '0'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Ikon channel menurut namanya: ojek online pakai motor, Shopee keranjang.
(IconData, TileWarna) _ikonChannel(Channel c) {
  final n = c.nama.toLowerCase();
  if (c.bawaan) return (LucideIcons.store, TileWarna.lime);
  if (n.contains('shopee')) {
    return (LucideIcons.shoppingBasket, TileWarna.oranye);
  }
  if (n.contains('gofood') ||
      n.contains('grab') ||
      n.contains('gojek') ||
      n.contains('maxim')) {
    return (LucideIcons.bike, TileWarna.biru);
  }
  return (LucideIcons.shoppingBag, TileWarna.kuning);
}

/// Sinyal dari dialog channel: hapus channel ini.
const _hapusChannel = #hapus;

class _BagianChannel extends ConsumerWidget {
  const _BagianChannel();

  Future<void> _ubah(
    BuildContext context,
    WidgetRef ref, [
    Channel? lama,
  ]) async {
    final hasil = await showDialog<Object>(
      context: context,
      builder: (_) => _DialogChannel(lama: lama),
    );
    if (hasil == null || !context.mounted) return;
    if (hasil == _hapusChannel && lama != null) {
      return _hapus(context, ref, lama);
    }
    if (hasil case (String nama, double komisi)) {
      try {
        await ref.read(repoProvider).simpanChannel(lama?.id, nama, komisi);
        ref.invalidate(daftarChannelProvider);
        segarkanData(ref);
        if (context.mounted) tampilkanPesan(context, '$nama disimpan');
      } catch (e) {
        if (context.mounted) {
          tampilkanPesan(context, pesanGalat(e), galat: true);
        }
      }
    }
  }

  Future<void> _hapus(BuildContext context, WidgetRef ref, Channel c) async {
    final ya = await konfirmasi(
      context,
      judul: 'Hapus ${c.nama}?',
      isi: 'Channel ini tidak akan muncul lagi di harga saran.',
      tombol: 'Hapus',
    );
    if (!ya || !context.mounted) return;
    try {
      await ref.read(repoProvider).hapusChannel(c.id);
      ref.invalidate(daftarChannelProvider);
      segarkanData(ref);
    } catch (e) {
      if (context.mounted) tampilkanPesan(context, pesanGalat(e), galat: true);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final channel = ref.watch(daftarChannelProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Judul(
          'Channel jual dan komisi',
          aksi: Tekan(
            label: 'Tambah channel',
            onTap: () => _ubah(context, ref),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Text(
                '+ Tambah',
                style: gayaTeks(
                  size: 14,
                  weight: FontWeight.w700,
                  color: AppColors.limeDeep,
                ),
              ),
            ),
          ),
        ),
        switch (channel) {
          AsyncData(:final value) => LayoutBuilder(
            builder: (context, batas) {
              final lebar = (batas.maxWidth - 10) / 2;
              return Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  for (final c in value)
                    SizedBox(
                      width: lebar,
                      child: _KartuChannel(
                        c,
                        onTap: c.bawaan ? null : () => _ubah(context, ref, c),
                      ),
                    ),
                ],
              );
            },
          ),
          AsyncError(:final error) => TampilanGalat(
            galat: error,
            onCoba: () => ref.invalidate(daftarChannelProvider),
          ),
          _ => const Padding(
            padding: EdgeInsets.all(24),
            child: Center(
              child: CircularProgressIndicator(color: AppColors.ink),
            ),
          ),
        },
        const SizedBox(height: 8),
        Text(
          'Isi komisi sesuai yang dipotong aplikasi pesan-antar di akunmu. '
          'Ketuk channel untuk mengubah atau menghapusnya.',
          style: gayaTeks(size: 12, color: AppColors.muted),
        ),
      ],
    );
  }
}

class _KartuChannel extends StatelessWidget {
  const _KartuChannel(this.c, {required this.onTap});

  final Channel c;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final (ikon, warna) = _ikonChannel(c);
    final komisi = formatPersen(c.komisiPersen);
    final isi = Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        children: [
          IconTile(ikon: ikon, warna: warna, ukuran: 30),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  c.nama,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: gayaTeks(size: 14, weight: FontWeight.w700),
                ),
                Text(komisi, style: gayaTeks(size: 12, color: AppColors.muted)),
              ],
            ),
          ),
        ],
      ),
    );
    if (onTap == null) {
      return Semantics(label: '${c.nama}, komisi $komisi', child: isi);
    }
    return Tekan(label: '${c.nama}, komisi $komisi', onTap: onTap, child: isi);
  }
}

class _DialogChannel extends StatefulWidget {
  const _DialogChannel({this.lama});

  final Channel? lama;

  @override
  State<_DialogChannel> createState() => _DialogChannelState();
}

class _DialogChannelState extends State<_DialogChannel> {
  final _kunci = GlobalKey<FormState>();
  late final _nama = TextEditingController(text: widget.lama?.nama ?? '');
  late final _komisi = TextEditingController(
    text: widget.lama == null || widget.lama!.komisiPersen == 0
        ? ''
        : teksJumlah(widget.lama!.komisiPersen),
  );

  @override
  void dispose() {
    _nama.dispose();
    _komisi.dispose();
    super.dispose();
  }

  void _simpan() {
    if (!_kunci.currentState!.validate()) return;
    Navigator.pop(context, (
      _nama.text.trim(),
      parseJumlah(_komisi.text) ?? 0.0,
    ));
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.lama == null ? 'Channel baru' : 'Ubah channel'),
      content: Form(
        key: _kunci,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextFormField(
              controller: _nama,
              autofocus: widget.lama == null,
              textCapitalization: TextCapitalization.words,
              inputFormatters: [batasHuruf(50)],
              decoration: const InputDecoration(
                labelText: 'Nama channel',
                hintText: 'mis. Titip di kantin',
              ),
              validator: (v) =>
                  (v ?? '').trim().isEmpty ? 'Nama wajib diisi' : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _komisi,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              inputFormatters: [
                jumlahInputFormatter,
                LengthLimitingTextInputFormatter(6),
              ],
              decoration: const InputDecoration(
                labelText: 'Komisi',
                suffixText: '%',
                helperText: 'Kosongkan jika tanpa komisi.',
              ),
              validator: (v) {
                if ((v ?? '').trim().isEmpty) return null;
                final n = parseJumlah(v!);
                if (n == null || n < 0 || n >= 100) {
                  return 'Isi angka 0 sampai di bawah 100';
                }
                return null;
              },
            ),
          ],
        ),
      ),
      actions: [
        if (widget.lama != null)
          TextButton(
            onPressed: () => Navigator.pop(context, _hapusChannel),
            child: const Text('Hapus'),
          ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Batal'),
        ),
        TextButton(onPressed: _simpan, child: const Text('Simpan')),
      ],
    );
  }
}
