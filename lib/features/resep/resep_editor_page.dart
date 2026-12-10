import '../akun/pro_page.dart';

import 'dart:async';

import 'package:flutter/semantics.dart';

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

/// Satuan hasil yang sering dipakai (boleh ketik sendiri).
const _satuanHasil = [
  'porsi',
  'pcs',
  'toples',
  'gelas',
  'cup',
  'bungkus',
  'loyang',
  'botol',
  'kg',
  'g',
  'L',
  'ml',
];

/// Buat ([id] null) atau ubah resep. HPP dihitung ulang oleh server setiap isi berubah.
class ResepEditorPage extends ConsumerWidget {
  const ResepEditorPage({super.key, this.id});

  final int? id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final referensi = ref.watch(referensiProvider);
    final bahan = ref.watch(daftarBahanProvider);
    final resep = id == null ? null : ref.watch(resepProvider(id!));
    final judul = Text(id == null ? 'Resep baru' : 'Ubah resep');

    // Paket gratis: batas jumlah resep (server tetap memeriksa ulang saat simpan).
    final akun = id == null ? ref.watch(akunProvider).value : null;
    if (akun != null && !akun.bisaTambahResep) {
      return Scaffold(
        appBar: AppBar(title: judul),
        body: BatasResepGratis(batas: akun.batasResep!),
      );
    }

    final galat = referensi.error ?? bahan.error ?? resep?.error;
    if (galat != null) {
      return Scaffold(
        appBar: AppBar(title: judul),
        body: TampilanGalat(
          galat: galat,
          onCoba: () {
            ref.invalidate(referensiProvider);
            ref.invalidate(daftarBahanProvider);
            if (id != null) ref.invalidate(resepProvider(id!));
          },
        ),
      );
    }
    final dataRef = referensi.value;
    final daftarBahan = bahan.value;
    final awal = resep?.value;
    if (dataRef == null ||
        daftarBahan == null ||
        (id != null && awal == null)) {
      return Scaffold(
        appBar: AppBar(title: judul),
        body: const Center(child: CircularProgressIndicator()),
      );
    }
    return _Editor(referensi: dataRef, bahan: daftarBahan, awal: awal);
  }
}

/// Satu baris isi resep (bahan atau sub-resep).
class _Baris {
  _Baris({
    this.bahanId,
    this.subResepId,
    required this.nama,
    required this.satuanAcuan,
    required this.satuan,
    String jumlah = '',
  }) : jumlah = TextEditingController(text: jumlah);

  final int? bahanId;
  final int? subResepId;
  final String nama;

  /// Satuan beli bahan: menentukan satuan apa saja yang boleh dipilih.
  final String satuanAcuan;
  String satuan;
  final TextEditingController jumlah;
  final FocusNode fokus = FocusNode();

  void dispose() {
    jumlah.dispose();
    fokus.dispose();
  }
}

class _BarisBiaya {
  _BarisBiaya({
    String nama = '',
    String nominal = '',
    this.basis = BasisBiaya.perBatch,
  }) : nama = TextEditingController(text: nama),
       nominal = TextEditingController(text: nominal);

  final TextEditingController nama;
  final TextEditingController nominal;
  final FocusNode fokus = FocusNode();
  BasisBiaya basis;

  void dispose() {
    nama.dispose();
    nominal.dispose();
    fokus.dispose();
  }
}

class _Editor extends ConsumerStatefulWidget {
  const _Editor({required this.referensi, required this.bahan, this.awal});

  final Referensi referensi;
  final List<Bahan> bahan;
  final Resep? awal;

  @override
  ConsumerState<_Editor> createState() => _EditorState();
}

class _EditorState extends ConsumerState<_Editor> {
  final _kunciForm = GlobalKey<FormState>();
  late final _nama = TextEditingController(text: widget.awal?.nama);
  late final _hasilJumlah = TextEditingController(
    text: widget.awal == null ? '' : teksJumlah(widget.awal!.hasilJumlah),
  );
  late final _hasilSatuan = TextEditingController(
    text: widget.awal?.hasilSatuan ?? 'porsi',
  );
  late final _hargaJual = TextEditingController(
    text: widget.awal?.hargaJual == null
        ? ''
        : formatJumlah(widget.awal!.hargaJual!),
  );
  late String _kategori =
      widget.awal?.kategori ?? widget.referensi.kategoriResep.first;
  final List<_Baris> _baris = [];
  final List<_BarisBiaya> _biaya = [];

  Timer? _tunda;
  int _urutanHitung = 0;
  bool _menghitung = false;
  RincianHpp? _hpp;
  String? _galatHpp;
  bool _kotor = false;
  bool _menyimpan = false;

  bool get _baru => widget.awal == null;

  @override
  void initState() {
    super.initState();
    for (final c in [_nama, _hasilJumlah, _hasilSatuan, _hargaJual]) {
      c.addListener(_berubah);
    }
    final awal = widget.awal;
    if (awal != null) {
      for (final i in awal.item) {
        _tambahBaris(
          _Baris(
            bahanId: i.bahanId,
            subResepId: i.subResepId,
            nama: i.nama,
            satuanAcuan: _bahanById(i.bahanId)?.satuanBeli ?? i.satuan,
            satuan: i.satuan,
            jumlah: teksJumlah(i.jumlah),
          ),
        );
      }
      for (final b in awal.biayaLain) {
        _tambahBiaya(
          _BarisBiaya(
            nama: b.nama,
            nominal: formatJumlah(b.nominal),
            basis: b.basis,
          ),
        );
      }
      WidgetsBinding.instance.addPostFrameCallback((_) => _hitung());
    } else {
      _galatHpp = 'Isi jumlah hasil & tambahkan bahan untuk melihat HPP.';
    }
    _kotor = false;
  }

  @override
  void dispose() {
    _tunda?.cancel();
    for (final c in [_nama, _hasilJumlah, _hasilSatuan, _hargaJual]) {
      c.dispose();
    }
    for (final b in _baris) {
      b.dispose();
    }
    for (final b in _biaya) {
      b.dispose();
    }
    super.dispose();
  }

  Bahan? _bahanById(int? id) =>
      id == null ? null : widget.bahan.where((b) => b.id == id).firstOrNull;

  void _tambahBaris(_Baris b) {
    b.jumlah.addListener(_berubah);
    _baris.add(b);
  }

  void _tambahBiaya(_BarisBiaya b) {
    b.nama.addListener(_berubah);
    b.nominal.addListener(_berubah);
    _biaya.add(b);
  }

  /// Ada isian yang berubah: hitung ulang HPP sebentar lagi.
  void _berubah() {
    _kotor = true;
    _tunda?.cancel();
    _tunda = Timer(const Duration(milliseconds: 400), _hitung);
  }

  /// Isian saat ini sebagai draf. Baris yang belum lengkap dilewati.
  InputResep? _draf() {
    final hasil = parseJumlah(_hasilJumlah.text);
    if (hasil == null || hasil <= 0) return null;
    final satuan = _hasilSatuan.text.trim();
    return InputResep(
      nama: _nama.text.trim(),
      kategori: _kategori,
      hasilJumlah: hasil,
      hasilSatuan: satuan.isEmpty ? 'porsi' : satuan,
      hargaJual: parseRupiah(_hargaJual.text),
      catatan: widget.awal?.catatan,
      item: [
        for (final b in _baris)
          if ((parseJumlah(b.jumlah.text) ?? 0) > 0)
            ItemResep(
              bahanId: b.bahanId,
              subResepId: b.subResepId,
              nama: b.nama,
              jumlah: parseJumlah(b.jumlah.text)!,
              satuan: b.satuan,
            ),
      ],
      biayaLain: [
        for (final b in _biaya)
          if (parseRupiah(b.nominal.text) != null)
            BiayaLain(
              nama: b.nama.text.trim().isEmpty
                  ? 'Biaya lain'
                  : b.nama.text.trim(),
              nominal: parseRupiah(b.nominal.text)!,
              basis: b.basis,
            ),
      ],
    );
  }

  Future<void> _hitung() async {
    final draf = _draf();
    final nomor = ++_urutanHitung;
    if (draf == null) {
      setState(() {
        _hpp = null;
        _menghitung = false;
        _galatHpp = 'Isi jumlah hasil resep untuk melihat HPP.';
      });
      return;
    }
    setState(() => _menghitung = true);
    try {
      final hpp = await ref.read(repoProvider).hppDraf(widget.awal?.id, draf);
      if (!mounted || nomor != _urutanHitung) return;
      setState(() {
        _hpp = hpp;
        _galatHpp = null;
        _menghitung = false;
      });
    } catch (e) {
      if (!mounted || nomor != _urutanHitung) return;
      setState(() {
        _galatHpp = pesanGalat(e);
        _menghitung = false;
      });
    }
  }

  Future<void> _pilihBahan() async {
    FocusScope.of(context).unfocus();
    final dipakai = {for (final b in _baris) b.bahanId};
    final bahan = await showModalBottomSheet<Bahan>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _PilihBahan(dipakai: dipakai),
    );
    if (bahan == null || !mounted) return;
    final acuan = widget.referensi.cariSatuan(bahan.satuanBeli);
    // Bahan berat/volume biasanya ditakar dalam g/ml; bahan hitungan pakai satuan belinya.
    final satuan = (acuan == null || acuan.dimensi == 'jumlah')
        ? bahan.satuanBeli
        : acuan.satuanDasar;
    final baris = _Baris(
      bahanId: bahan.id,
      nama: bahan.nama,
      satuanAcuan: bahan.satuanBeli,
      satuan: satuan,
    );
    setState(() => _tambahBaris(baris));
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => baris.fokus.requestFocus(),
    );
    _berubah();
  }

  /// Pakai resep lain sebagai bahan (sub-resep), mis. selai buatan sendiri.
  Future<void> _pilihSubResep() async {
    FocusScope.of(context).unfocus();
    final dipakai = {for (final b in _baris) b.subResepId};
    final pilih = await showModalBottomSheet<RingkasanResep>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _PilihSubResep(
        referensi: widget.referensi,
        dipakai: dipakai,
        resepIni: widget.awal?.id,
      ),
    );
    if (pilih == null || !mounted) return;
    final acuan = widget.referensi.cariSatuan(pilih.hasilSatuan)!;
    final satuan = acuan.dimensi == 'jumlah' ? acuan.kode : acuan.satuanDasar;
    final baris = _Baris(
      subResepId: pilih.id,
      nama: pilih.nama,
      satuanAcuan: acuan.kode,
      satuan: satuan,
    );
    setState(() => _tambahBaris(baris));
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => baris.fokus.requestFocus(),
    );
    _berubah();
  }

  void _hapusBaris(_Baris b) {
    setState(() => _baris.remove(b));
    b.dispose();
    _berubah();
  }

  void _hapusBiaya(_BarisBiaya b) {
    setState(() => _biaya.remove(b));
    b.dispose();
    _berubah();
  }

  Future<void> _simpan() async {
    final formValid = _kunciForm.currentState!.validate();
    if (!formValid) {
      tampilkanPesan(
        context,
        'Masih ada isian yang perlu dilengkapi',
        galat: true,
      );
      return;
    }
    final draf = _draf()!;
    setState(() => _menyimpan = true);
    try {
      final r = await ref.read(repoProvider).simpanResep(widget.awal?.id, draf);
      segarkanData(ref);
      if (!mounted) return;
      _kotor = false;
      tampilkanPesan(context, '${r.nama} disimpan');
      if (_baru) {
        context.go('/resep/${r.id}');
      } else {
        context.pop();
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _menyimpan = false);
      if (galatKhususPro(e)) {
        ref.invalidate(akunProvider);
        await tawarkanPro(context, pesanGalat(e));
        return;
      }
      tampilkanPesan(context, pesanGalat(e), galat: true);
    }
  }

  Future<void> _tanyaKeluar() async {
    final ya = await konfirmasi(
      context,
      judul: 'Buang perubahan?',
      isi: 'Perubahan pada resep ini belum disimpan.',
      tombol: 'Buang',
    );
    if (ya && mounted) {
      _kotor = false;
      context.pop();
    }
  }

  String? _wajibJumlah(String? v) => cekJumlahWajib(v);

  @override
  Widget build(BuildContext context) {
    final satuanHasil = _hasilSatuan.text.trim().isEmpty
        ? 'porsi'
        : _hasilSatuan.text.trim();
    return PopScope(
      canPop: !_kotor,
      onPopInvokedWithResult: (sudahKeluar, _) {
        if (!sudahKeluar) _tanyaKeluar();
      },
      child: Scaffold(
        backgroundColor: AppColors.page,
        body: PatternBackground(
          lingkaranAtas: TileWarna.lime.latar,
          lingkaranBawah: TileWarna.oranye.latar,
          ikon: const [LucideIcons.chefHat],
          child: SafeArea(
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
                  child: _KepalaEditor(
                    judul: _baru ? 'Resep baru' : 'Edit resep',
                    menyimpan: _menyimpan,
                    onSimpan: _simpan,
                  ),
                ),
                Expanded(child: _form(context, satuanHasil)),
                // Di dalam body (bukan bottomNavigationBar) supaya HPP tetap
                // terlihat di atas keyboard saat mengetik.
                _PanelHpp(
                  hpp: _hpp,
                  galat: _galatHpp,
                  menghitung: _menghitung,
                  satuanHasil: satuanHasil,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _pilihKategori() async {
    FocusScope.of(context).unfocus();
    final pilih = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      backgroundColor: AppColors.card,
      builder: (context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Text('Kategori resep', style: gayaJudul(size: 19)),
            ),
            for (final k in widget.referensi.kategoriResep)
              ListTile(
                leading: Icon(
                  ikonKategori(k).$1,
                  color: ikonKategori(k).$2.ikon,
                ),
                title: Text(k, style: gayaTeks(weight: FontWeight.w600)),
                trailing: k == _kategori
                    ? const Icon(LucideIcons.check, color: AppColors.limeDeep)
                    : null,
                onTap: () => Navigator.pop(context, k),
              ),
          ],
        ),
      ),
    );
    if (pilih == null || pilih == _kategori || !mounted) return;
    setState(() => _kategori = pilih);
    _berubah();
  }

  /// Tombol "Tambah bahan atau sub-resep": pilih jenisnya dulu.
  Future<void> _tambahBahanAtauSub() async {
    FocusScope.of(context).unfocus();
    final jenis = await showModalBottomSheet<int>(
      context: context,
      showDragHandle: true,
      backgroundColor: AppColors.card,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const IconTile(
                ikon: LucideIcons.shoppingBasket,
                warna: TileWarna.lime,
                ukuran: 40,
              ),
              title: Text('Bahan', style: gayaTeks(weight: FontWeight.w700)),
              subtitle: const Text('Tepung, mentega, telur, …'),
              onTap: () => Navigator.pop(context, 0),
            ),
            ListTile(
              leading: const IconTile(
                ikon: LucideIcons.bookOpen,
                warna: TileWarna.ungu,
                ukuran: 40,
              ),
              title: Text(
                'Resep lain (sub-resep)',
                style: gayaTeks(weight: FontWeight.w700),
              ),
              subtitle: const Text('mis. selai buatan sendiri'),
              onTap: () => Navigator.pop(context, 1),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (!mounted) return;
    if (jenis == 0) await _pilihBahan();
    if (jenis == 1) await _pilihSubResep();
  }

  void _tambahBiayaBaru() {
    final baru = _BarisBiaya();
    setState(() => _tambahBiaya(baru));
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => baru.fokus.requestFocus(),
    );
  }

  Widget _form(BuildContext context, String satuanHasil) {
    // Biaya per baris bahan dari hasil hitung server (dicocokkan lewat nama).
    final biayaItem = <String, int>{
      for (final k in _hpp?.komponen ?? const <KomponenBiaya>[])
        if (k.jenis == JenisKomponen.bahan || k.jenis == JenisKomponen.subResep)
          k.nama: k.biaya,
    };
    final (ikon, warna) = ikonKategori(_kategori);
    return Form(
      key: _kunciForm,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
        children: [
          // Nama, kategori, hasil
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppColors.card,
              borderRadius: BorderRadius.circular(22),
            ),
            child: Column(
              children: [
                Row(
                  children: [
                    Tekan(
                      label: 'Ganti kategori',
                      onTap: _pilihKategori,
                      child: IconTile(ikon: ikon, warna: warna, ukuran: 52),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Nama resep', style: _gayaLabel),
                          TextFormField(
                            controller: _nama,
                            autofocus: _baru,
                            textCapitalization: TextCapitalization.sentences,
                            inputFormatters: [batasHuruf(100)],
                            style: gayaJudul(size: 22),
                            decoration: _polos(
                              hint: 'mis. Nastar',
                              gayaHint: gayaJudul(
                                size: 22,
                                color: AppColors.muted.withValues(alpha: 0.5),
                              ),
                            ),
                            validator: (v) => (v == null || v.trim().isEmpty)
                                ? 'Isi nama resep'
                                : null,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: Tekan(
                        label: 'Kategori $_kategori',
                        onTap: _pilihKategori,
                        child: _KotakAbu(
                          label: 'Kategori',
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  _kategori,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: _gayaIsiKotak,
                                ),
                              ),
                              const Icon(
                                LucideIcons.chevronDown,
                                size: 16,
                                color: AppColors.muted,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _KotakAbu(
                        label: 'Hasil 1 adonan',
                        child: Row(
                          children: [
                            ConstrainedBox(
                              constraints: const BoxConstraints(
                                minWidth: 12,
                                maxWidth: 56,
                              ),
                              child: IntrinsicWidth(
                                child: Semantics(
                                  label: 'Jumlah hasil',
                                  child: TextFormField(
                                    controller: _hasilJumlah,
                                    keyboardType:
                                        const TextInputType.numberWithOptions(
                                          decimal: true,
                                        ),
                                    inputFormatters: [jumlahInputFormatter],
                                    style: _gayaIsiKotak,
                                    decoration: _polos(hint: '1'),
                                    validator: _wajibJumlah,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 4),
                            Expanded(
                              child: Semantics(
                                label: 'Satuan hasil',
                                child: TextFormField(
                                  controller: _hasilSatuan,
                                  inputFormatters: [batasHuruf(30)],
                                  style: _gayaIsiKotak,
                                  decoration: _polos(hint: 'porsi'),
                                  validator: (v) =>
                                      (v == null || v.trim().isEmpty)
                                      ? 'Isi satuan'
                                      : null,
                                ),
                              ),
                            ),
                            PopupMenuButton<String>(
                              tooltip: 'Pilih satuan hasil',
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(),
                              icon: const Icon(
                                LucideIcons.chevronDown,
                                size: 16,
                                color: AppColors.muted,
                              ),
                              itemBuilder: (_) => [
                                for (final s in _satuanHasil)
                                  PopupMenuItem(value: s, child: Text(s)),
                              ],
                              onSelected: (s) => _hasilSatuan.text = s,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),

          // Bahan
          _JudulBagian(
            'Bahan',
            keterangan: _hpp == null
                ? null
                : '${formatRupiah(_hpp!.totalBahan)} / adonan',
          ),
          for (final b in _baris) ...[
            _KartuBaris(
              key: ObjectKey(b),
              baris: b,
              ikon: b.subResepId != null
                  ? (LucideIcons.bookOpen, TileWarna.ungu)
                  : ikonKategori(_bahanById(b.bahanId)?.kategori ?? ''),
              biaya: biayaItem[b.nama],
              pilihanSatuan: widget.referensi.satuanSedimensi(b.satuanAcuan),
              validator: _wajibJumlah,
              onSatuan: (s) {
                setState(() => b.satuan = s);
                _berubah();
              },
              onHapus: () => _hapusBaris(b),
            ),
            const SizedBox(height: 6),
          ],
          _TombolGarisPutus(
            label: 'Tambah bahan atau sub-resep',
            onTap: _tambahBahanAtauSub,
          ),
          if (_baris.isNotEmpty || _biaya.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                'Geser baris ke kiri untuk menghapus.',
                textAlign: TextAlign.center,
                style: gayaTeks(size: 11, color: AppColors.muted),
              ),
            ),
          const SizedBox(height: 18),

          // Biaya lain
          const _JudulBagian('Biaya lain'),
          for (final b in _biaya) ...[
            _KartuBiaya(
              key: ObjectKey(b),
              biaya: b,
              satuanHasil: satuanHasil,
              onBasis: (basis) {
                setState(() => b.basis = basis);
                _berubah();
              },
              onHapus: () => _hapusBiaya(b),
            ),
            const SizedBox(height: 6),
          ],
          _TombolGarisPutus(
            label: 'Tambah gas, listrik, kemasan…',
            onTap: _tambahBiayaBaru,
          ),
          const SizedBox(height: 18),

          // Harga jual
          const _JudulBagian('Harga jual'),
          _BarisPutih(
            child: Row(
              children: [
                const IconTile(
                  ikon: LucideIcons.banknote,
                  warna: TileWarna.lime,
                  ukuran: 30,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Per $satuanHasil',
                        style: gayaTeks(size: 14, weight: FontWeight.w600),
                      ),
                      Text(
                        'Kosongkan jika belum ditentukan',
                        style: gayaTeks(size: 11, color: AppColors.muted),
                      ),
                    ],
                  ),
                ),
                _IsianRupiah(
                  controller: _hargaJual,
                  semantik: 'Harga jual per $satuanHasil',
                  validator: (v) =>
                      (v ?? '').trim().isNotEmpty && parseRupiah(v!) == 0
                      ? 'Harga jual harus lebih dari Rp0'
                      : null,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

TextStyle get _gayaLabel =>
    gayaTeks(size: 11, weight: FontWeight.w600, color: AppColors.muted);

TextStyle get _gayaIsiKotak => gayaTeks(size: 14, weight: FontWeight.w700);

/// Isian tanpa garis/latar: menyatu dengan kartu di sekitarnya.
/// Pesan galat disembunyikan (ruangnya sempit); pengguna diberi tahu lewat snackbar.
InputDecoration _polos({String? hint, TextStyle? gayaHint, String? prefix}) =>
    InputDecoration(
      hintText: hint,
      hintStyle: gayaHint ?? gayaTeks(size: 14, color: AppColors.muted),
      prefixText: prefix,
      border: InputBorder.none,
      enabledBorder: InputBorder.none,
      focusedBorder: InputBorder.none,
      errorBorder: InputBorder.none,
      focusedErrorBorder: InputBorder.none,
      filled: false,
      isDense: true,
      contentPadding: EdgeInsets.zero,
      errorStyle: const TextStyle(fontSize: 0, height: 0),
    );

class _KepalaEditor extends StatelessWidget {
  const _KepalaEditor({
    required this.judul,
    required this.menyimpan,
    required this.onSimpan,
  });

  final String judul;
  final bool menyimpan;
  final VoidCallback onSimpan;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 44,
      child: Row(
        children: [
          Tekan(
            label: 'Tutup',
            onTap: () => Navigator.maybePop(context),
            child: Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: AppColors.card,
                borderRadius: BorderRadius.circular(14),
              ),
              child: const Icon(LucideIcons.x, size: 20, color: AppColors.ink),
            ),
          ),
          Expanded(
            child: Semantics(
              header: true,
              child: Text(
                judul,
                textAlign: TextAlign.center,
                style: gayaTeks(weight: FontWeight.w700),
              ),
            ),
          ),
          Tekan(
            label: 'Simpan resep',
            onTap: menyimpan ? null : onSimpan,
            child: AnimatedContainer(
              duration: AppMotion.of(context, AppMotion.fast),
              height: 44,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: menyimpan ? AppColors.limeSoft : AppColors.lime,
                borderRadius: BorderRadius.circular(14),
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
                      'Simpan',
                      style: gayaTeks(size: 14, weight: FontWeight.w700),
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

class _JudulBagian extends StatelessWidget {
  const _JudulBagian(this.judul, {this.keterangan});

  final String judul;
  final String? keterangan;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: [
          Expanded(
            child: Semantics(
              header: true,
              child: Text(judul, style: gayaJudul(size: 17)),
            ),
          ),
          if (keterangan != null)
            Text(
              keterangan!,
              style: gayaTeks(size: 12, color: AppColors.muted),
            ),
        ],
      ),
    );
  }
}

/// Kotak abu-abu berlabel di kartu atas (Kategori, Hasil 1 adonan).
class _KotakAbu extends StatelessWidget {
  const _KotakAbu({required this.label, required this.child});

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
      decoration: BoxDecoration(
        color: AppColors.page,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: _gayaLabel),
          const SizedBox(height: 2),
          child,
        ],
      ),
    );
  }
}

/// Baris putih radius 16 (bahan, biaya, harga jual).
class _BarisPutih extends StatelessWidget {
  const _BarisPutih({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minHeight: 48),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(16),
      ),
      child: child,
    );
  }
}

/// Geser ke kiri untuk menghapus (latar merah dengan ikon tempat sampah).
class _BisaDihapus extends StatelessWidget {
  const _BisaDihapus({
    required this.kunci,
    required this.label,
    required this.onHapus,
    required this.child,
  });

  final Key kunci;
  final String label;
  final VoidCallback onHapus;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      // Pembaca layar tidak bisa menggeser: sediakan aksi hapus.
      customSemanticsActions: {CustomSemanticsAction(label: label): onHapus},
      child: Dismissible(
        key: kunci,
        direction: DismissDirection.endToStart,
        onDismissed: (_) => onHapus(),
        background: Container(
          alignment: Alignment.centerRight,
          padding: const EdgeInsets.only(right: 18),
          decoration: BoxDecoration(
            color: TileWarna.merah.latar,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Icon(
            LucideIcons.trash2,
            size: 20,
            color: TileWarna.merah.ikon,
          ),
        ),
        child: child,
      ),
    );
  }
}

/// Isian rupiah rata kanan yang melebar sesuai isinya.
class _IsianRupiah extends StatelessWidget {
  const _IsianRupiah({
    required this.controller,
    required this.semantik,
    this.validator,
  });

  final TextEditingController controller;
  final String semantik;
  final FormFieldValidator<String>? validator;

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(minWidth: 56, maxWidth: 120),
      child: IntrinsicWidth(
        child: Semantics(
          label: semantik,
          child: TextFormField(
            controller: controller,
            keyboardType: TextInputType.number,
            inputFormatters: [RupiahInputFormatter()],
            textAlign: TextAlign.right,
            style: gayaTeks(size: 13, weight: FontWeight.w700),
            decoration: _polos(
              hint: '0',
              prefix: 'Rp',
              gayaHint: gayaTeks(
                size: 13,
                weight: FontWeight.w700,
                color: AppColors.muted,
              ),
            ),
            validator: validator,
          ),
        ),
      ),
    );
  }
}

class _KartuBaris extends StatelessWidget {
  const _KartuBaris({
    super.key,
    required this.baris,
    required this.ikon,
    required this.biaya,
    required this.pilihanSatuan,
    required this.validator,
    required this.onSatuan,
    required this.onHapus,
  });

  final _Baris baris;
  final (IconData, TileWarna) ikon;

  /// Biaya baris ini per adonan (dari server), `null` jika belum dihitung.
  final int? biaya;
  final List<Satuan> pilihanSatuan;
  final FormFieldValidator<String> validator;
  final ValueChanged<String> onSatuan;
  final VoidCallback onHapus;

  @override
  Widget build(BuildContext context) {
    return _BisaDihapus(
      kunci: ObjectKey(baris),
      label: 'Hapus ${baris.nama} dari resep',
      onHapus: onHapus,
      child: _BarisPutih(
        child: Row(
          children: [
            IconTile(ikon: ikon.$1, warna: ikon.$2, ukuran: 30),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                baris.nama,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: gayaTeks(size: 14, weight: FontWeight.w600),
              ),
            ),
            const SizedBox(width: 8),
            // Jumlah + satuan dalam satu pil abu-abu.
            Container(
              padding: const EdgeInsets.only(left: 8),
              decoration: BoxDecoration(
                color: AppColors.page,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ConstrainedBox(
                    constraints: const BoxConstraints(
                      minWidth: 12,
                      maxWidth: 64,
                    ),
                    child: IntrinsicWidth(
                      child: Semantics(
                        label: 'Jumlah ${baris.nama}',
                        child: TextFormField(
                          controller: baris.jumlah,
                          focusNode: baris.fokus,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          inputFormatters: [jumlahInputFormatter],
                          textAlign: TextAlign.right,
                          style: gayaTeks(size: 12, weight: FontWeight.w600),
                          decoration: _polos(
                            hint: '0',
                            gayaHint: gayaTeks(
                              size: 12,
                              weight: FontWeight.w600,
                              color: AppColors.muted,
                            ),
                          ),
                          validator: validator,
                        ),
                      ),
                    ),
                  ),
                  PopupMenuButton<String>(
                    tooltip: 'Satuan ${baris.nama}',
                    onSelected: onSatuan,
                    itemBuilder: (_) => [
                      for (final s in pilihanSatuan)
                        PopupMenuItem(value: s.kode, child: Text(s.label)),
                    ],
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(4, 4, 8, 4),
                      child: Text(
                        baris.satuan,
                        style: gayaTeks(size: 12, weight: FontWeight.w600),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(
              width: 76,
              child: Text(
                biaya == null ? '—' : formatRupiah(biaya!),
                textAlign: TextAlign.right,
                style: gayaTeks(size: 13, weight: FontWeight.w700),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _KartuBiaya extends StatelessWidget {
  const _KartuBiaya({
    super.key,
    required this.biaya,
    required this.satuanHasil,
    required this.onBasis,
    required this.onHapus,
  });

  final _BarisBiaya biaya;
  final String satuanHasil;
  final ValueChanged<BasisBiaya> onBasis;
  final VoidCallback onHapus;

  String _labelBasis(BasisBiaya b) =>
      b == BasisBiaya.perBatch ? 'Per adonan' : 'Per $satuanHasil';

  @override
  Widget build(BuildContext context) {
    final (ikon, warna) = biaya.basis == BasisBiaya.perBatch
        ? (LucideIcons.flame, TileWarna.merah)
        : (LucideIcons.package, TileWarna.ungu);
    return _BisaDihapus(
      kunci: ObjectKey(biaya),
      label: 'Hapus biaya',
      onHapus: onHapus,
      child: _BarisPutih(
        child: Row(
          children: [
            IconTile(ikon: ikon, warna: warna, ukuran: 30),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Semantics(
                    label: 'Nama biaya',
                    child: TextFormField(
                      controller: biaya.nama,
                      focusNode: biaya.fokus,
                      textCapitalization: TextCapitalization.sentences,
                      inputFormatters: [batasHuruf(100)],
                      style: gayaTeks(size: 14, weight: FontWeight.w600),
                      decoration: _polos(hint: 'mis. Gas dan listrik'),
                    ),
                  ),
                  PopupMenuButton<BasisBiaya>(
                    tooltip: 'Dibayar per adonan atau per $satuanHasil',
                    onSelected: onBasis,
                    itemBuilder: (_) => [
                      for (final b in BasisBiaya.values)
                        PopupMenuItem(value: b, child: Text(_labelBasis(b))),
                    ],
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            _labelBasis(biaya.basis),
                            style: gayaTeks(size: 11, color: AppColors.muted),
                          ),
                          const Icon(
                            LucideIcons.chevronDown,
                            size: 12,
                            color: AppColors.muted,
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            _IsianRupiah(
              controller: biaya.nominal,
              semantik: 'Nominal biaya',
              validator: (v) =>
                  parseRupiah(v ?? '') == null ? 'Isi nominal' : null,
            ),
          ],
        ),
      ),
    );
  }
}

/// Tombol garis putus-putus hijau: "+ Tambah …".
class _TombolGarisPutus extends StatelessWidget {
  const _TombolGarisPutus({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tekan(
      label: label,
      onTap: onTap,
      child: CustomPaint(
        foregroundPainter: const _GarisPutus(),
        child: Container(
          height: 40,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.6),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(LucideIcons.plus, size: 16, color: AppColors.limeDeep),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: gayaTeks(
                    size: 13,
                    weight: FontWeight.w700,
                    color: AppColors.limeDeep,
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

class _GarisPutus extends CustomPainter {
  const _GarisPutus();

  @override
  void paint(Canvas canvas, Size size) {
    final cat = Paint()
      ..color = const Color(0xFF9DBA3A)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    final jalur = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          Offset.zero & size,
          const Radius.circular(14),
        ).deflate(0.75),
      );
    for (final m in jalur.computeMetrics()) {
      for (var d = 0.0; d < m.length; d += 9) {
        canvas.drawPath(m.extractPath(d, d + 5), cat);
      }
    }
  }

  @override
  bool shouldRepaint(_GarisPutus old) => false;
}

/// Bar bawah gelap: modal per porsi live + status margin.
class _PanelHpp extends StatelessWidget {
  const _PanelHpp({
    required this.hpp,
    required this.galat,
    required this.menghitung,
    required this.satuanHasil,
  });

  final RincianHpp? hpp;
  final String? galat;
  final bool menghitung;
  final String satuanHasil;

  @override
  Widget build(BuildContext context) {
    final h = hpp;
    final status = h?.status;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 6, 20, 16),
      child: Container(
        constraints: const BoxConstraints(minHeight: 66),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
        decoration: BoxDecoration(
          color: AppColors.ink,
          borderRadius: BorderRadius.circular(22),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          'Modal per $satuanHasil · dihitung langsung',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: gayaTeks(
                            size: 11,
                            color: AppColors.onInkMuted,
                          ),
                        ),
                      ),
                      if (menghitung) ...[
                        const SizedBox(width: 6),
                        const SizedBox.square(
                          dimension: 10,
                          child: CircularProgressIndicator(
                            strokeWidth: 1.5,
                            color: AppColors.lime,
                          ),
                        ),
                      ],
                    ],
                  ),
                  Text(
                    h == null ? '—' : formatRupiah(h.hppPerPorsi),
                    style: gayaJudul(
                      size: 24,
                      color: galat == null
                          ? AppColors.lime
                          : AppColors.onInkMuted,
                    ),
                  ),
                  if (galat != null)
                    Text(
                      galat!,
                      style: gayaTeks(
                        size: 11,
                        color: h == null
                            ? AppColors.onInkMuted
                            : AppColors.rugiOnInk,
                      ),
                    ),
                ],
              ),
            ),
            if (status != null && galat == null) ...[
              const SizedBox(width: 10),
              StatusChip(
                status,
                key: ValueKey(status),
                margin: h!.marginAktualPersen,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Lembar bawah untuk memilih bahan, dengan pencarian.
class _PilihBahan extends ConsumerStatefulWidget {
  const _PilihBahan({required this.dipakai});

  final Set<int?> dipakai;

  @override
  ConsumerState<_PilihBahan> createState() => _PilihBahanState();
}

class _PilihBahanState extends ConsumerState<_PilihBahan> {
  String _cari = '';

  @override
  Widget build(BuildContext context) {
    final semua = ref.watch(daftarBahanProvider).value ?? const <Bahan>[];
    final kata = _cari.trim().toLowerCase();
    final tampil = [
      for (final b in semua)
        if (kata.isEmpty || b.nama.toLowerCase().contains(kata)) b,
    ];
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.75,
      maxChildSize: 0.95,
      builder: (context, gulir) => Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: TextField(
              autofocus: semua.length > 8,
              decoration: const InputDecoration(
                hintText: 'Cari bahan…',
                prefixIcon: Icon(Icons.search),
              ),
              onChanged: (v) => setState(() => _cari = v),
            ),
          ),
          Expanded(
            child: ListView(
              controller: gulir,
              children: [
                for (final b in tampil)
                  ListTile(
                    title: Text(b.nama),
                    subtitle: Text(
                      '${formatRupiah(b.hargaBeli)} / '
                      '${formatJumlah(b.jumlahBeli)} ${b.satuanBeli}',
                    ),
                    trailing: widget.dipakai.contains(b.id)
                        ? const Icon(Icons.check)
                        : null,
                    enabled: !widget.dipakai.contains(b.id),
                    onTap: () => Navigator.pop(context, b),
                  ),
                if (tampil.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(24),
                    child: Text(
                      'Bahan tidak ditemukan.',
                      textAlign: TextAlign.center,
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: OutlinedButton.icon(
                    onPressed: () => context.push('/bahan/baru'),
                    icon: const Icon(Icons.add),
                    label: const Text('Bahan belum ada? Tambah bahan baru'),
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

/// Pilih resep lain sebagai bahan. Hanya resep yang hasilnya bersatuan terukur
/// (g, ml, pcs, dll.) yang bisa ditakar.
class _PilihSubResep extends ConsumerWidget {
  const _PilihSubResep({
    required this.referensi,
    required this.dipakai,
    this.resepIni,
  });

  final Referensi referensi;
  final Set<int?> dipakai;
  final int? resepIni;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tema = Theme.of(context);
    final daftar = ref.watch(daftarResepProvider);
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.6,
      maxChildSize: 0.95,
      builder: (context, gulir) => switch (daftar) {
        AsyncError(:final error) => TampilanGalat(
          galat: error,
          onCoba: () => ref.invalidate(daftarResepProvider),
        ),
        AsyncData(:final value) => ListView(
          controller: gulir,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Text(
                'Contoh: selai atau saus buatan sendiri yang dipakai di '
                'resep ini. Biayanya ikut dihitung dari resep itu.',
                style: tema.textTheme.bodySmall?.copyWith(
                  color: tema.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
            for (final r in value)
              if (r.id != resepIni)
                Builder(
                  builder: (context) {
                    final terukur = referensi.cariSatuan(r.hasilSatuan) != null;
                    final sudah = dipakai.contains(r.id);
                    final hasil =
                        '${formatJumlah(r.hasilJumlah)} ${r.hasilSatuan}';
                    return ListTile(
                      leading: const Icon(Icons.menu_book_outlined),
                      title: Text(r.nama),
                      subtitle: Text(
                        terukur
                            ? 'Hasil $hasil'
                            : 'Hasil $hasil: ubah satuan hasilnya ke g, ml, '
                                  'atau pcs supaya bisa ditakar',
                      ),
                      trailing: sudah ? const Icon(Icons.check) : null,
                      enabled: terukur && !sudah,
                      onTap: () => Navigator.pop(context, r),
                    );
                  },
                ),
            if (value.where((r) => r.id != resepIni).isEmpty)
              const Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'Belum ada resep lain yang bisa dipakai.',
                  textAlign: TextAlign.center,
                ),
              ),
          ],
        ),
        _ => const Center(child: CircularProgressIndicator()),
      },
    );
  }
}
