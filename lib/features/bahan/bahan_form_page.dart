import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../core/desain.dart';
import '../../core/format_angka.dart';
import '../../core/input_angka.dart';
import '../../core/model.dart';
import '../../core/takar_repo.dart';
import '../../core/widgets.dart';

/// Tambah ([id] null) atau ubah bahan (design/layar/07).
class BahanFormPage extends ConsumerWidget {
  const BahanFormPage({super.key, this.id});

  final int? id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final referensi = ref.watch(referensiProvider);
    final bahan = ref.watch(daftarBahanProvider);
    final judul = id == null ? 'Tambah bahan' : 'Ubah bahan';

    Widget kerangka(Widget isi) => Scaffold(
      backgroundColor: AppColors.page,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
              child: KepalaHalaman(judul: judul),
            ),
            Expanded(child: isi),
          ],
        ),
      ),
    );

    final galat = referensi.error ?? bahan.error;
    if (galat != null) {
      return kerangka(
        TampilanGalat(
          galat: galat,
          onCoba: () {
            ref.invalidate(referensiProvider);
            ref.invalidate(daftarBahanProvider);
          },
        ),
      );
    }
    final dataRef = referensi.value;
    final daftar = bahan.value;
    if (dataRef == null || daftar == null) {
      return kerangka(
        const Center(child: CircularProgressIndicator(color: AppColors.ink)),
      );
    }
    Bahan? awal;
    if (id != null) {
      awal = daftar.where((b) => b.id == id).firstOrNull;
      if (awal == null) {
        return kerangka(const Center(child: Text('Bahan tidak ditemukan')));
      }
    }
    return _FormBahan(referensi: dataRef, awal: awal);
  }
}

class _FormBahan extends ConsumerStatefulWidget {
  const _FormBahan({required this.referensi, this.awal});

  final Referensi referensi;
  final Bahan? awal;

  @override
  ConsumerState<_FormBahan> createState() => _FormBahanState();
}

class _FormBahanState extends ConsumerState<_FormBahan> {
  late final _nama = TextEditingController(text: widget.awal?.nama);
  late final _harga = TextEditingController(
    text: widget.awal == null ? '' : formatJumlah(widget.awal!.hargaBeli),
  );
  late final _jumlah = TextEditingController(
    text: widget.awal == null ? '1' : teksJumlah(widget.awal!.jumlahBeli),
  );
  late final _kemasan = TextEditingController(text: widget.awal?.namaKemasan);
  late double _susut = widget.awal?.susutPersen ?? 0;
  late String _kategori =
      widget.awal?.kategori ?? widget.referensi.kategoriBahan.last;
  late String _satuan = widget.awal?.satuanBeli ?? 'kg';
  bool _menyimpan = false;

  /// Biaya per gram/ml/butir dari server untuk isian sekarang.
  BiayaBahan? _biaya;
  Timer? _tunda;
  int _urutanHitung = 0;

  bool get _baru => widget.awal == null;

  @override
  void initState() {
    super.initState();
    for (final c in [_nama, _harga, _jumlah]) {
      c.addListener(_hitungNanti);
    }
    _hitung();
  }

  @override
  void dispose() {
    _tunda?.cancel();
    for (final c in [_nama, _harga, _jumlah, _kemasan]) {
      c.dispose();
    }
    super.dispose();
  }

  /// Isian sekarang, atau `null` (dengan pesan) jika belum lengkap.
  (InputBahan?, String?) _isian() {
    final harga = parseRupiah(_harga.text);
    if (harga == null || harga <= 0) return (null, 'Isi harga beli');
    final jumlah = parseJumlah(_jumlah.text);
    final galatJumlah = cekJumlahWajib(_jumlah.text);
    if (jumlah == null || galatJumlah != null) {
      return (null, galatJumlah ?? 'Isi jumlah');
    }
    final kemasan = _kemasan.text.trim();
    return (
      InputBahan(
        nama: _nama.text.trim(),
        kategori: _kategori,
        hargaBeli: harga,
        jumlahBeli: jumlah,
        satuanBeli: _satuan,
        namaKemasan: kemasan.isEmpty ? null : kemasan,
        susutPersen: _susut,
      ),
      null,
    );
  }

  void _hitungNanti() {
    _tunda?.cancel();
    _tunda = Timer(const Duration(milliseconds: 350), _hitung);
  }

  Future<void> _hitung() async {
    final nomor = ++_urutanHitung;
    final (input, _) = _isian();
    if (input == null) {
      if (_biaya != null) setState(() => _biaya = null);
      return;
    }
    try {
      final biaya = await ref.read(repoProvider).biayaBahan(input);
      if (!mounted || nomor != _urutanHitung) return;
      setState(() => _biaya = biaya);
    } catch (_) {
      // Hanya pratinjau: kalau gagal, kotaknya disembunyikan saja.
      if (!mounted || nomor != _urutanHitung) return;
      setState(() => _biaya = null);
    }
  }

  Future<void> _simpan() async {
    FocusScope.of(context).unfocus();
    if (_nama.text.trim().isEmpty) {
      tampilkanPesan(context, 'Isi nama bahan', galat: true);
      return;
    }
    final (input, galat) = _isian();
    if (input == null) {
      tampilkanPesan(context, galat!, galat: true);
      return;
    }
    setState(() => _menyimpan = true);
    try {
      await ref.read(repoProvider).simpanBahan(widget.awal?.id, input);
      segarkanData(ref);
      if (!mounted) return;
      tampilkanPesan(
        context,
        _baru ? '${input.nama} ditambahkan' : '${input.nama} disimpan',
      );
      context.pop();
    } catch (e) {
      if (!mounted) return;
      setState(() => _menyimpan = false);
      tampilkanPesan(context, pesanGalat(e), galat: true);
    }
  }

  Future<void> _hapus() async {
    final b = widget.awal!;
    final ya = await konfirmasi(
      context,
      judul: 'Hapus ${b.nama}?',
      isi: 'Riwayat harganya juga ikut terhapus.',
      tombol: 'Hapus',
    );
    if (!ya || !mounted) return;
    setState(() => _menyimpan = true);
    try {
      await ref.read(repoProvider).hapusBahan(b.id);
      segarkanData(ref);
      if (!mounted) return;
      tampilkanPesan(context, '${b.nama} dihapus');
      context.pop();
    } catch (e) {
      if (!mounted) return;
      setState(() => _menyimpan = false);
      tampilkanPesan(context, pesanGalat(e), galat: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final (ikon, warna) = ikonKategori(_kategori);
    final nama = _nama.text.trim();
    return Scaffold(
      backgroundColor: AppColors.page,
      body: PatternBackground(
        lingkaranAtas: TileWarna.oranye.latar,
        lingkaranBawah: TileWarna.lime.latar,
        ikon: const [LucideIcons.package],
        child: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
                child: KepalaHalaman(
                  judul: _baru ? 'Tambah bahan' : 'Ubah bahan',
                  trailing: _baru ? null : _menuLain(),
                ),
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
                  children: [
                    _KartuNama(
                      controller: _nama,
                      autofocus: _baru,
                      ikon: ikon,
                      warna: warna,
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'Kategori',
                      style: gayaTeks(size: 13, weight: FontWeight.w700),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final k in widget.referensi.kategoriBahan)
                          _ChipKategori(
                            kategori: k,
                            terpilih: k == _kategori,
                            onTap: () => setState(() => _kategori = k),
                          ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    _KartuHarga(
                      harga: _harga,
                      jumlah: _jumlah,
                      kemasan: _kemasan,
                      satuan: _satuan,
                      pilihanSatuan: widget.referensi.satuan,
                      onSatuan: (s) {
                        setState(() => _satuan = s);
                        _hitungNanti();
                      },
                    ),
                    const SizedBox(height: 12),
                    _KartuSusut(
                      susut: _susut,
                      namaBahan: nama.isEmpty ? null : nama,
                      onChanged: (v) {
                        setState(() => _susut = v);
                        _hitungNanti();
                      },
                    ),
                    if (_biaya != null) ...[
                      const SizedBox(height: 12),
                      _KotakBiaya(_biaya!),
                    ],
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
                child: _TombolSimpan(menyimpan: _menyimpan, onTap: _simpan),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Menu kanan atas saat mengubah bahan: simulasi & hapus.
  Widget _menuLain() {
    return PopupMenuButton<int>(
      tooltip: 'Lainnya',
      onSelected: (v) {
        if (v == 0) context.push('/simulasi?bahan=${widget.awal!.id}');
        if (v == 1 && !_menyimpan) _hapus();
      },
      itemBuilder: (_) => [
        const PopupMenuItem(
          value: 0,
          child: ListTile(
            leading: Icon(LucideIcons.slidersHorizontal),
            title: Text('Simulasi kalau harganya naik'),
            contentPadding: EdgeInsets.zero,
          ),
        ),
        PopupMenuItem(
          value: 1,
          child: ListTile(
            leading: Icon(LucideIcons.trash2, color: TileWarna.merah.ikon),
            title: Text(
              'Hapus bahan',
              style: TextStyle(color: TileWarna.merah.ikon),
            ),
            contentPadding: EdgeInsets.zero,
          ),
        ),
      ],
      child: Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          color: AppColors.card,
          borderRadius: BorderRadius.circular(14),
        ),
        child: const Icon(LucideIcons.ellipsis, size: 20, color: AppColors.ink),
      ),
    );
  }
}

/// Isian tanpa garis/latar, menyatu dengan kartu di sekitarnya.
InputDecoration _polos({String? hint, TextStyle? gayaHint}) => InputDecoration(
  hintText: hint,
  hintStyle: gayaHint,
  border: InputBorder.none,
  enabledBorder: InputBorder.none,
  focusedBorder: InputBorder.none,
  filled: false,
  isDense: true,
  contentPadding: EdgeInsets.zero,
);

class _KartuNama extends StatelessWidget {
  const _KartuNama({
    required this.controller,
    required this.autofocus,
    required this.ikon,
    required this.warna,
  });

  final TextEditingController controller;
  final bool autofocus;
  final IconData ikon;
  final TileWarna warna;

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
          IconTile(ikon: ikon, warna: warna, ukuran: 52),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Nama bahan',
                  style: gayaTeks(
                    size: 11,
                    weight: FontWeight.w600,
                    color: AppColors.muted,
                  ),
                ),
                Semantics(
                  label: 'Nama bahan',
                  child: TextField(
                    controller: controller,
                    autofocus: autofocus,
                    textCapitalization: TextCapitalization.sentences,
                    inputFormatters: [batasHuruf(100)],
                    style: gayaJudul(size: 22),
                    decoration: _polos(
                      hint: 'mis. Tepung terigu',
                      gayaHint: gayaJudul(
                        size: 22,
                        color: AppColors.muted.withValues(alpha: 0.5),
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

class _ChipKategori extends StatelessWidget {
  const _ChipKategori({
    required this.kategori,
    required this.terpilih,
    required this.onTap,
  });

  final String kategori;
  final bool terpilih;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final (ikon, warna) = ikonKategori(kategori);
    return Semantics(
      selected: terpilih,
      child: Tekan(
        onTap: onTap,
        child: AnimatedContainer(
          duration: AppMotion.of(context, AppMotion.fast),
          height: 36,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: terpilih ? AppColors.ink : AppColors.card,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                terpilih ? LucideIcons.check : ikon,
                size: 15,
                color: terpilih ? AppColors.lime : warna.ikon,
              ),
              const SizedBox(width: 6),
              Text(
                kategori,
                style: gayaTeks(
                  size: 13,
                  weight: FontWeight.w600,
                  color: terpilih ? Colors.white : AppColors.ink,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Kartu gelap: harga beli besar, lalu "untuk [jumlah] [satuan] [kemasan]".
class _KartuHarga extends StatelessWidget {
  const _KartuHarga({
    required this.harga,
    required this.jumlah,
    required this.kemasan,
    required this.satuan,
    required this.pilihanSatuan,
    required this.onSatuan,
  });

  final TextEditingController harga;
  final TextEditingController jumlah;
  final TextEditingController kemasan;
  final String satuan;
  final List<Satuan> pilihanSatuan;
  final ValueChanged<String> onSatuan;

  static const _abu = Color(0xFF8C9089);

  @override
  Widget build(BuildContext context) {
    final teksPutih = gayaTeks(
      size: 15,
      weight: FontWeight.w700,
      color: Colors.white,
    );
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.ink,
        borderRadius: BorderRadius.circular(24),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Harga beli',
            style: gayaTeks(size: 12, color: AppColors.onInkMuted),
          ),
          const SizedBox(height: 4),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text('Rp', style: gayaJudul(size: 22, color: _abu)),
              const SizedBox(width: 6),
              Expanded(
                child: Semantics(
                  label: 'Harga beli',
                  child: TextField(
                    controller: harga,
                    keyboardType: TextInputType.number,
                    inputFormatters: [RupiahInputFormatter()],
                    cursorColor: AppColors.lime,
                    style: gayaJudul(size: 38, color: AppColors.lime),
                    decoration: _polos(
                      hint: '0',
                      gayaHint: gayaJudul(size: 38, color: AppColors.inkBar),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Text(
                'untuk',
                style: gayaTeks(size: 13, color: AppColors.onInkMuted),
              ),
              const SizedBox(width: 8),
              _KotakGelap(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minWidth: 16, maxWidth: 64),
                  child: IntrinsicWidth(
                    child: Semantics(
                      label: 'Jumlah beli',
                      child: TextField(
                        controller: jumlah,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        inputFormatters: [jumlahInputFormatter],
                        cursorColor: AppColors.lime,
                        style: teksPutih,
                        decoration: _polos(),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              PopupMenuButton<String>(
                tooltip: 'Satuan beli',
                onSelected: onSatuan,
                itemBuilder: (_) => [
                  for (final s in pilihanSatuan)
                    PopupMenuItem(value: s.kode, child: Text(s.label)),
                ],
                child: _KotakGelap(
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(satuan, style: teksPutih),
                      const SizedBox(width: 6),
                      const Icon(
                        LucideIcons.chevronDown,
                        size: 16,
                        color: AppColors.lime,
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _KotakGelap(
                  child: Semantics(
                    label: 'Nama kemasan',
                    child: TextField(
                      controller: kemasan,
                      textCapitalization: TextCapitalization.sentences,
                      inputFormatters: [batasHuruf(50)],
                      cursorColor: AppColors.lime,
                      style: gayaTeks(size: 13, color: Colors.white),
                      decoration: _polos(
                        hint: 'kemasan, mis. blok',
                        gayaHint: gayaTeks(size: 13, color: _abu),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _KotakGelap extends StatelessWidget {
  const _KotakGelap({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 40,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      alignment: Alignment.centerLeft,
      decoration: BoxDecoration(
        color: AppColors.inkSoft,
        borderRadius: BorderRadius.circular(12),
      ),
      child: child,
    );
  }
}

class _KartuSusut extends StatelessWidget {
  const _KartuSusut({
    required this.susut,
    required this.namaBahan,
    required this.onChanged,
  });

  final double susut;
  final String? namaBahan;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(22),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Susut / terbuang',
                  style: gayaTeks(size: 13, weight: FontWeight.w700),
                ),
              ),
              Text(formatPersen(susut), style: gayaJudul(size: 20)),
            ],
          ),
          SliderTheme(
            data: SliderTheme.of(context).copyWith(
              activeTrackColor: AppColors.ink,
              inactiveTrackColor: AppColors.neutralTile,
              thumbColor: AppColors.ink,
              overlayColor: AppColors.ink.withValues(alpha: 0.08),
              trackHeight: 4,
              showValueIndicator: ShowValueIndicator.never,
            ),
            child: Slider(
              value: susut.clamp(0, 90),
              max: 90,
              divisions: 90,
              label: formatPersen(susut),
              semanticFormatterCallback: (v) => 'Susut ${formatPersen(v)}',
              onChanged: onChanged,
            ),
          ),
          Text(
            'Bagian yang dibuang, misalnya kulit, batang, atau tulang.'
            '${namaBahan == null || susut > 0 ? '' : ' $namaBahan biasanya 0%.'}',
            style: gayaTeks(size: 12, color: AppColors.muted),
          ),
        ],
      ),
    );
  }
}

/// "Rp100 per gram yang terpakai di resep" (dihitung server).
class _KotakBiaya extends StatelessWidget {
  const _KotakBiaya(this.biaya);

  final BiayaBahan biaya;

  @override
  Widget build(BuildContext context) {
    final nilai = biaya.biayaPerSatuan;
    final rupiah = nilai == nilai.roundToDouble()
        ? formatRupiah(nilai)
        : 'Rp${formatJumlah(double.parse(nilai.toStringAsFixed(2)))}';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: TileWarna.lime.latar,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: AppColors.lime,
              borderRadius: BorderRadius.circular(11),
            ),
            child: const Icon(
              LucideIcons.calculator,
              size: 18,
              color: AppColors.ink,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: '$rupiah per ${biaya.satuan}',
                    style: gayaTeks(size: 13, weight: FontWeight.w700),
                  ),
                  TextSpan(
                    text: ' yang terpakai di resep',
                    style: gayaTeks(size: 13, color: AppColors.limeDeep),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TombolSimpan extends StatelessWidget {
  const _TombolSimpan({required this.menyimpan, required this.onTap});

  final bool menyimpan;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tekan(
      label: 'Simpan bahan',
      onTap: menyimpan ? null : onTap,
      child: Container(
        height: 58,
        decoration: BoxDecoration(
          color: AppColors.ink,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (menyimpan)
              const SizedBox.square(
                dimension: 18,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: AppColors.lime,
                ),
              )
            else
              const Icon(LucideIcons.check, size: 20, color: AppColors.lime),
            const SizedBox(width: 10),
            Text(
              menyimpan ? 'Menyimpan…' : 'Simpan bahan',
              style: gayaTeks(weight: FontWeight.w700, color: Colors.white),
            ),
          ],
        ),
      ),
    );
  }
}
