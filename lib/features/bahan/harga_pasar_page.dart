import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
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

/// "Harga pasar hari ini" (design/layar/08): semua bahan dalam satu layar,
/// harga langsung diedit, lalu tampilkan resep yang terdampak.
class HargaPasarPage extends ConsumerStatefulWidget {
  const HargaPasarPage({super.key, this.sekarang});

  /// Untuk test: tanggal di judul.
  final DateTime? sekarang;

  @override
  ConsumerState<HargaPasarPage> createState() => _HargaPasarPageState();
}

class _HargaPasarPageState extends ConsumerState<HargaPasarPage> {
  final Map<int, TextEditingController> _harga = {};
  List<Bahan> _semua = const [];
  bool _menyimpan = false;
  HasilHargaMassal? _hasil;

  /// Jumlah resep yang ikut terdampak oleh perubahan sekarang (pratinjau server).
  int? _terdampak;
  String _tandaPratinjau = '';
  Timer? _tunda;

  @override
  void dispose() {
    _tunda?.cancel();
    for (final c in _harga.values) {
      c.dispose();
    }
    super.dispose();
  }

  TextEditingController _kontrol(Bahan b) => _harga.putIfAbsent(b.id, () {
    final c = TextEditingController(text: formatJumlah(b.hargaBeli));
    c.addListener(() {
      setState(() {});
      _jadwalkanPratinjau();
    });
    return c;
  });

  /// id bahan → harga baru, hanya yang berubah.
  Map<int, int> _perubahan(List<Bahan> semua) => {
    for (final b in semua)
      if (_harga[b.id] case final c?)
        if (parseRupiah(c.text) case final h? when h != b.hargaBeli) b.id: h,
  };

  bool _adaKosong(List<Bahan> semua) => semua.any((b) {
    final c = _harga[b.id];
    if (c == null) return false;
    final h = parseRupiah(c.text);
    return h == null || h <= 0;
  });

  /// Hitung "N resep ikut terdampak" sebentar setelah harga berhenti diketik.
  void _jadwalkanPratinjau() {
    _tunda?.cancel();
    _tunda = Timer(const Duration(milliseconds: 500), _pratinjau);
  }

  Future<void> _pratinjau() async {
    final perubahan = _perubahan(_semua);
    final tanda = perubahan.toString();
    if (tanda == _tandaPratinjau) return;
    _tandaPratinjau = tanda;
    if (perubahan.isEmpty || _adaKosong(_semua)) {
      setState(() => _terdampak = null);
      return;
    }
    try {
      final hasil = await ref
          .read(repoProvider)
          .updateHargaMassal(perubahan, pratinjau: true);
      if (!mounted || tanda != _tandaPratinjau) return;
      setState(() => _terdampak = hasil.resep.length);
    } catch (_) {
      // Hanya pratinjau: kalau gagal, barisnya disembunyikan.
      if (!mounted || tanda != _tandaPratinjau) return;
      setState(() => _terdampak = null);
    }
  }

  Future<void> _simpan(List<Bahan> semua) async {
    FocusScope.of(context).unfocus();
    _tunda?.cancel();
    setState(() => _menyimpan = true);
    try {
      final hasil = await ref
          .read(repoProvider)
          .updateHargaMassal(_perubahan(semua));
      segarkanData(ref);
      if (!mounted) return;
      setState(() {
        _hasil = hasil;
        _menyimpan = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _menyimpan = false);
      tampilkanPesan(context, pesanGalat(e), galat: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final hasil = _hasil;
    if (hasil != null) return _HasilUpdate(hasil: hasil);

    final bahan = ref.watch(daftarBahanProvider);
    final semua = bahan.value ?? const <Bahan>[];
    _semua = semua;
    final berubah = _perubahan(semua);
    final tanggal = DateFormat(
      'EEEE, d MMMM',
      'id_ID',
    ).format(widget.sekarang ?? DateTime.now());
    return PopScope(
      canPop: berubah.isEmpty,
      onPopInvokedWithResult: (sudah, _) async {
        if (sudah) return;
        final buang = await konfirmasi(
          context,
          judul: 'Buang perubahan?',
          isi: '${berubah.length} harga yang sudah diubah belum disimpan.',
          tombol: 'Buang',
        );
        if (buang && context.mounted) context.pop();
      },
      child: Scaffold(
        backgroundColor: AppColors.page,
        body: PatternBackground(
          lingkaranAtas: TileWarna.biru.latar,
          lingkaranBawah: TileWarna.lime.latar,
          ikon: const [LucideIcons.rotateCw],
          child: SafeArea(
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
                  child: _Kepala(tanggal: tanggal),
                ),
                Expanded(
                  child: switch (bahan) {
                    AsyncData(:final value) when value.isEmpty => KeadaanKosong(
                      ikon: LucideIcons.shoppingBasket,
                      pesan:
                          'Belum ada bahan. Tambahkan bahan dulu, lalu '
                          'harganya bisa diperbarui di sini setiap habis '
                          'belanja.',
                      aksi: FilledButton.icon(
                        onPressed: () => context.push('/bahan/baru'),
                        icon: const Icon(LucideIcons.plus),
                        label: const Text('Tambah bahan'),
                      ),
                    ),
                    AsyncData(:final value) => _daftar(value),
                    AsyncError(:final error) => TampilanGalat(
                      galat: error,
                      onCoba: () => ref.invalidate(daftarBahanProvider),
                    ),
                    _ => const Center(
                      child: CircularProgressIndicator(color: AppColors.ink),
                    ),
                  },
                ),
                if (semua.isNotEmpty)
                  _PanelSimpan(
                    jumlah: berubah.length,
                    terdampak: _terdampak,
                    adaKosong: _adaKosong(semua),
                    menyimpan: _menyimpan,
                    onSimpan: () => _simpan(semua),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _daftar(List<Bahan> semua) {
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
      itemCount: semua.length + 1,
      separatorBuilder: (_, i) => SizedBox(height: i == 0 ? 14 : 8),
      itemBuilder: (context, i) {
        if (i == 0) return const _Petunjuk();
        final b = semua[i - 1];
        return _BarisHarga(bahan: b, kontrol: _kontrol(b));
      },
    );
  }
}

class _Kepala extends StatelessWidget {
  const _Kepala({required this.tanggal});

  final String tanggal;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Tekan(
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
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(
                header: true,
                child: Text(
                  'Harga pasar hari ini',
                  style: gayaJudul(size: 21, height: 1.1),
                ),
              ),
              Text(tanggal, style: gayaTeks(size: 12, color: AppColors.muted)),
            ],
          ),
        ),
      ],
    );
  }
}

class _Petunjuk extends StatelessWidget {
  const _Petunjuk();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: AppColors.ink,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: AppColors.inkSoft,
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(
              LucideIcons.shoppingBasket,
              size: 17,
              color: AppColors.lime,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Ketik harga terbaru dari pasar. Yang tidak berubah, biarkan saja.',
              style: gayaTeks(size: 13, color: const Color(0xFFD9DCD4)),
            ),
          ),
        ],
      ),
    );
  }
}

class _BarisHarga extends StatelessWidget {
  const _BarisHarga({required this.bahan, required this.kontrol});

  final Bahan bahan;
  final TextEditingController kontrol;

  @override
  Widget build(BuildContext context) {
    final (ikon, warna) = ikonKategori(bahan.kategori);
    final baru = parseRupiah(kontrol.text);
    final kosong = baru == null || baru <= 0;
    final berubah = !kosong && baru != bahan.hargaBeli;
    final ukuran = bahan.jumlahBeli == 1
        ? bahan.satuanBeli
        : '${formatJumlah(bahan.jumlahBeli)} ${bahan.satuanBeli}';
    final kemasan = bahan.namaKemasan == null ? '' : ' (${bahan.namaKemasan})';
    final redup = gayaTeks(size: 11, color: AppColors.muted);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        children: [
          IconTile(ikon: ikon, warna: warna, ukuran: 40),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  bahan.nama,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: gayaTeks(size: 14, weight: FontWeight.w700),
                ),
                Text.rich(
                  TextSpan(
                    style: redup,
                    children: [
                      TextSpan(text: 'per $ukuran$kemasan'),
                      if (berubah) ...[
                        const TextSpan(text: ' · dulu '),
                        TextSpan(
                          text: formatRupiah(bahan.hargaBeli),
                          style: redup.copyWith(
                            decoration: TextDecoration.lineThrough,
                          ),
                        ),
                      ],
                      if (kosong)
                        TextSpan(
                          text: ' · Isi harga',
                          style: redup.copyWith(
                            color: TileWarna.merah.ikon,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          AnimatedContainer(
            duration: AppMotion.of(context, AppMotion.fast),
            width: 118,
            height: 40,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: BoxDecoration(
              color: berubah ? TileWarna.lime.latar : AppColors.page,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                width: 2,
                color: kosong
                    ? TileWarna.merah.ikon
                    : berubah
                    ? AppColors.ink
                    : Colors.transparent,
              ),
            ),
            child: Row(
              children: [
                Text(
                  'Rp',
                  style: gayaTeks(
                    size: 12,
                    weight: FontWeight.w600,
                    color: berubah ? AppColors.limeDeep : AppColors.muted,
                  ),
                ),
                const SizedBox(width: 3),
                Expanded(
                  child: Semantics(
                    label: 'Harga ${bahan.nama}',
                    child: TextField(
                      controller: kontrol,
                      keyboardType: TextInputType.number,
                      inputFormatters: [RupiahInputFormatter()],
                      style: gayaTeks(weight: FontWeight.w700),
                      decoration: const InputDecoration(
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        filled: false,
                        isDense: true,
                        contentPadding: EdgeInsets.zero,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Bar bawah gelap: "N harga berubah · M resep ikut terdampak" + Simpan dan cek.
class _PanelSimpan extends StatelessWidget {
  const _PanelSimpan({
    required this.jumlah,
    required this.terdampak,
    required this.adaKosong,
    required this.menyimpan,
    required this.onSimpan,
  });

  final int jumlah;
  final int? terdampak;
  final bool adaKosong;
  final bool menyimpan;
  final VoidCallback onSimpan;

  @override
  Widget build(BuildContext context) {
    final aktif = jumlah > 0 && !adaKosong && !menyimpan;
    final String? keterangan = adaKosong
        ? 'Ada harga yang kosong. Isi dulu sebelum menyimpan.'
        : jumlah == 0
        ? null
        : terdampak == null
        ? null
        : terdampak == 0
        ? 'Tidak ada resep yang terdampak'
        : '$terdampak resep ikut terdampak';
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
      child: Container(
        padding: const EdgeInsets.fromLTRB(18, 8, 8, 8),
        decoration: BoxDecoration(
          color: AppColors.ink,
          borderRadius: BorderRadius.circular(22),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    jumlah == 0
                        ? 'Belum ada harga yang diubah'
                        : '$jumlah harga berubah',
                    style: gayaTeks(
                      weight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                  if (keterangan != null)
                    Text(
                      keterangan,
                      style: gayaTeks(
                        size: 12,
                        color: adaKosong
                            ? AppColors.rugiOnInk
                            : AppColors.onInkMuted,
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Tekan(
              label: 'Simpan dan cek',
              onTap: aktif ? onSimpan : null,
              child: AnimatedOpacity(
                duration: AppMotion.of(context, AppMotion.fast),
                opacity: aktif || menyimpan ? 1 : 0.4,
                child: Container(
                  height: 50,
                  padding: const EdgeInsets.symmetric(horizontal: 18),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: AppColors.lime,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: menyimpan
                      ? const SizedBox.square(
                          dimension: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: AppColors.ink,
                          ),
                        )
                      : Text(
                          'Simpan dan cek',
                          style: gayaTeks(weight: FontWeight.w700),
                        ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Setelah disimpan: resep mana yang statusnya berubah & HPP-nya ikut berubah.
class _HasilUpdate extends StatelessWidget {
  const _HasilUpdate({required this.hasil});

  final HasilHargaMassal hasil;

  @override
  Widget build(BuildContext context) {
    final statusBerubah = [
      for (final r in hasil.resep)
        if (r.statusBerubah) r,
    ];
    final hppSaja = [
      for (final r in hasil.resep)
        if (!r.statusBerubah) r,
    ];
    Widget judul(String teks) => Padding(
      padding: const EdgeInsets.fromLTRB(0, 20, 0, 8),
      child: Semantics(
        header: true,
        child: Text(teks, style: gayaJudul(size: 17)),
      ),
    );
    return Scaffold(
      backgroundColor: AppColors.page,
      body: PatternBackground(
        lingkaranAtas: TileWarna.lime.latar,
        lingkaranBawah: TileWarna.biru.latar,
        ikon: const [LucideIcons.circleCheck],
        child: SafeArea(
          child: Column(
            children: [
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(20, 32, 20, 16),
                  children: [
                    Center(
                      child: Container(
                        width: 64,
                        height: 64,
                        decoration: BoxDecoration(
                          color: AppColors.lime,
                          borderRadius: BorderRadius.circular(22),
                        ),
                        child: const Icon(
                          LucideIcons.check,
                          size: 32,
                          color: AppColors.ink,
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      '${hasil.jumlahDiubah} harga bahan disimpan',
                      textAlign: TextAlign.center,
                      style: gayaJudul(size: 22),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      hasil.resep.isEmpty
                          ? 'Tidak ada resep yang HPP-nya berubah.'
                          : '${hasil.resep.length} resep ikut berubah HPP-nya.',
                      textAlign: TextAlign.center,
                      style: gayaTeks(size: 14, color: AppColors.muted),
                    ),
                    if (statusBerubah.isNotEmpty) ...[
                      judul('Status resep berubah'),
                      for (final r in statusBerubah) ...[
                        _KartuDampak(r),
                        const SizedBox(height: 8),
                      ],
                    ],
                    if (hppSaja.isNotEmpty) ...[
                      judul('HPP ikut berubah'),
                      for (final r in hppSaja) ...[
                        _KartuDampak(r),
                        const SizedBox(height: 8),
                      ],
                    ],
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
                child: Tekan(
                  label: 'Selesai',
                  onTap: () => context.pop(),
                  child: Container(
                    height: 58,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: AppColors.ink,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      'Selesai',
                      style: gayaTeks(
                        weight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _KartuDampak extends StatelessWidget {
  const _KartuDampak(this.d);

  final DampakResep d;

  @override
  Widget build(BuildContext context) {
    final (ikon, warna) = ikonKategori(d.kategori);
    final margin = d.marginBaru == null
        ? ''
        : ' · margin ${formatPersen(d.marginBaru!)}';
    return Tekan(
      label: d.nama,
      onTap: () => context.push('/resep/${d.resepId}'),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
        decoration: BoxDecoration(
          color: AppColors.card,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(
          children: [
            IconTile(ikon: ikon, warna: warna, ukuran: 40),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(d.nama, style: gayaTeks(weight: FontWeight.w700)),
                  Text(
                    'HPP ${formatRupiah(d.hppLama)} → ${formatRupiah(d.hppBaru)}$margin',
                    style: gayaTeks(size: 12, color: AppColors.muted),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                if (d.statusBerubah)
                  Text(
                    'dulu ${d.statusLama.label.toLowerCase()}',
                    style: gayaTeks(size: 11, color: AppColors.muted),
                  ),
                const SizedBox(height: 2),
                LabelStatus(d.statusBaru),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
