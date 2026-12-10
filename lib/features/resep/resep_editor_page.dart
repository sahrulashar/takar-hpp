import '../akun/pro_page.dart';
import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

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
    final tema = Theme.of(context);
    final satuanHasil = _hasilSatuan.text.trim().isEmpty
        ? 'porsi'
        : _hasilSatuan.text.trim();
    return PopScope(
      canPop: !_kotor,
      onPopInvokedWithResult: (sudahKeluar, _) {
        if (!sudahKeluar) _tanyaKeluar();
      },
      child: Scaffold(
        appBar: AppBar(title: Text(_baru ? 'Resep baru' : 'Ubah resep')),
        body: Column(
          children: [
            Expanded(child: _form(context, tema, satuanHasil)),
            // Di dalam body (bukan bottomNavigationBar) supaya HPP tetap
            // terlihat di atas keyboard saat mengetik.
            _PanelHpp(
              hpp: _hpp,
              galat: _galatHpp,
              menghitung: _menghitung,
              satuanHasil: satuanHasil,
              menyimpan: _menyimpan,
              tampilkanSimpan: MediaQuery.viewInsetsOf(context).bottom == 0,
              onSimpan: _simpan,
            ),
          ],
        ),
      ),
    );
  }

  Widget _form(BuildContext context, ThemeData tema, String satuanHasil) {
    return Form(
      key: _kunciForm,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          TextFormField(
            controller: _nama,
            autofocus: _baru,
            textCapitalization: TextCapitalization.sentences,
            inputFormatters: [batasHuruf(100)],
            decoration: const InputDecoration(
              labelText: 'Nama resep',
              hintText: 'mis. Nastar',
            ),
            validator: (v) =>
                (v == null || v.trim().isEmpty) ? 'Isi nama resep' : null,
          ),
          const SizedBox(height: 16),
          DropdownButtonFormField<String>(
            initialValue: _kategori,
            decoration: const InputDecoration(labelText: 'Kategori'),
            items: [
              for (final k in widget.referensi.kategoriResep)
                DropdownMenuItem(value: k, child: Text(k)),
            ],
            onChanged: (v) {
              setState(() => _kategori = v ?? _kategori);
              _berubah();
            },
          ),
          const JudulBagian('Hasil satu kali masak'),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                flex: 2,
                child: TextFormField(
                  controller: _hasilJumlah,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  inputFormatters: [jumlahInputFormatter],
                  decoration: const InputDecoration(labelText: 'Jumlah'),
                  validator: _wajibJumlah,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                flex: 3,
                child: TextFormField(
                  controller: _hasilSatuan,
                  inputFormatters: [batasHuruf(30)],
                  decoration: InputDecoration(
                    labelText: 'Satuan',
                    suffixIcon: PopupMenuButton<String>(
                      tooltip: 'Pilih satuan',
                      icon: const Icon(Icons.arrow_drop_down),
                      itemBuilder: (_) => [
                        for (final s in _satuanHasil)
                          PopupMenuItem(value: s, child: Text(s)),
                      ],
                      onSelected: (s) => _hasilSatuan.text = s,
                    ),
                  ),
                  validator: (v) =>
                      (v == null || v.trim().isEmpty) ? 'Isi satuan' : null,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'HPP per $satuanHasil = HPP sekali masak dibagi jumlah ini.',
            style: tema.textTheme.bodySmall?.copyWith(
              color: tema.colorScheme.onSurfaceVariant,
            ),
          ),
          JudulBagian(
            'Bahan',
            aksi: TextButton.icon(
              onPressed: _pilihBahan,
              icon: const Icon(Icons.add),
              label: const Text('Tambah'),
            ),
          ),
          if (_baris.isEmpty)
            OutlinedButton.icon(
              onPressed: _pilihBahan,
              icon: const Icon(Icons.add),
              label: const Text('Pilih bahan pertama'),
            ),
          for (final b in _baris)
            _KartuBaris(
              key: ObjectKey(b),
              baris: b,
              pilihanSatuan: widget.referensi.satuanSedimensi(b.satuanAcuan),
              validator: _wajibJumlah,
              onSatuan: (s) {
                setState(() => b.satuan = s);
                _berubah();
              },
              onHapus: () => _hapusBaris(b),
            ),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: _pilihSubResep,
              icon: const Icon(Icons.menu_book_outlined),
              label: const Text('Pakai resep lain (sub-resep)'),
            ),
          ),
          JudulBagian(
            'Biaya lain',
            aksi: TextButton.icon(
              onPressed: () {
                final baru = _BarisBiaya();
                setState(() => _tambahBiaya(baru));
                WidgetsBinding.instance.addPostFrameCallback(
                  (_) => baru.fokus.requestFocus(),
                );
              },
              icon: const Icon(Icons.add),
              label: const Text('Tambah'),
            ),
          ),
          Text(
            'Gas, listrik, kemasan, label. "Per batch" dibayar sekali '
            'masak; "per porsi" dibayar untuk setiap porsi.',
            style: tema.textTheme.bodySmall?.copyWith(
              color: tema.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 8),
          for (final b in _biaya)
            _KartuBiaya(
              key: ObjectKey(b),
              biaya: b,
              onBasis: (basis) {
                setState(() => b.basis = basis);
                _berubah();
              },
              onHapus: () => _hapusBiaya(b),
            ),
          const JudulBagian('Harga jual (opsional)'),
          TextFormField(
            controller: _hargaJual,
            keyboardType: TextInputType.number,
            inputFormatters: [RupiahInputFormatter()],
            validator: (v) =>
                (v ?? '').trim().isNotEmpty && parseRupiah(v!) == 0
                ? 'Harga jual harus lebih dari Rp0'
                : null,
            decoration: InputDecoration(
              labelText: 'Harga jual per $satuanHasil',
              prefixText: 'Rp ',
              helperText: 'Kosongkan jika belum menentukan harga.',
            ),
          ),
        ],
      ),
    );
  }
}

class _KartuBaris extends StatelessWidget {
  const _KartuBaris({
    super.key,
    required this.baris,
    required this.pilihanSatuan,
    required this.validator,
    required this.onSatuan,
    required this.onHapus,
  });

  final _Baris baris;
  final List<Satuan> pilihanSatuan;
  final FormFieldValidator<String> validator;
  final ValueChanged<String> onSatuan;
  final VoidCallback onHapus;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final ada = pilihanSatuan.any((s) => s.kode == baris.satuan);
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 4, 4, 12),
        child: Column(
          children: [
            Row(
              children: [
                if (baris.subResepId != null)
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: Icon(
                      Icons.menu_book,
                      size: 18,
                      color: tema.colorScheme.primary,
                    ),
                  ),
                Expanded(
                  child: Text(
                    baris.nama,
                    style: tema.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Hapus dari resep',
                  onPressed: onHapus,
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: baris.jumlah,
                      focusNode: baris.fokus,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      inputFormatters: [jumlahInputFormatter],
                      decoration: const InputDecoration(
                        labelText: 'Jumlah',
                        isDense: true,
                      ),
                      validator: validator,
                    ),
                  ),
                  const SizedBox(width: 8),
                  SizedBox(
                    width: 120,
                    child: DropdownButtonFormField<String>(
                      initialValue: ada ? baris.satuan : null,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Satuan',
                        isDense: true,
                      ),
                      items: [
                        for (final s in pilihanSatuan)
                          DropdownMenuItem(value: s.kode, child: Text(s.label)),
                      ],
                      validator: (v) => v == null ? 'Pilih satuan' : null,
                      onChanged: (v) {
                        if (v != null) onSatuan(v);
                      },
                    ),
                  ),
                ],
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
    required this.onBasis,
    required this.onHapus,
  });

  final _BarisBiaya biaya;
  final ValueChanged<BasisBiaya> onBasis;
  final VoidCallback onHapus;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 12, 4, 12),
        child: Column(
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  flex: 3,
                  child: TextFormField(
                    controller: biaya.nama,
                    focusNode: biaya.fokus,
                    textCapitalization: TextCapitalization.sentences,
                    inputFormatters: [batasHuruf(100)],
                    decoration: const InputDecoration(
                      labelText: 'Nama biaya',
                      hintText: 'mis. Gas & listrik',
                      isDense: true,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  flex: 2,
                  child: TextFormField(
                    controller: biaya.nominal,
                    keyboardType: TextInputType.number,
                    inputFormatters: [RupiahInputFormatter()],
                    decoration: const InputDecoration(
                      labelText: 'Nominal',
                      prefixText: 'Rp ',
                      isDense: true,
                    ),
                    validator: (v) =>
                        parseRupiah(v ?? '') == null ? 'Isi nominal' : null,
                  ),
                ),
                IconButton(
                  tooltip: 'Hapus biaya',
                  onPressed: onHapus,
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: SegmentedButton<BasisBiaya>(
                segments: [
                  for (final b in BasisBiaya.values)
                    ButtonSegment(value: b, label: Text(b.label)),
                ],
                selected: {biaya.basis},
                showSelectedIcon: false,
                onSelectionChanged: (s) => onBasis(s.first),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Panel bawah: HPP live + tombol simpan.
class _PanelHpp extends StatelessWidget {
  const _PanelHpp({
    required this.hpp,
    required this.galat,
    required this.menghitung,
    required this.satuanHasil,
    required this.menyimpan,
    required this.tampilkanSimpan,
    required this.onSimpan,
  });

  final bool tampilkanSimpan;
  final RincianHpp? hpp;
  final String? galat;
  final bool menghitung;
  final String satuanHasil;
  final bool menyimpan;
  final VoidCallback onSimpan;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final h = hpp;
    final redup = tema.textTheme.bodySmall?.copyWith(
      color: tema.colorScheme.onSurfaceVariant,
    );
    return Material(
      color: tema.colorScheme.surfaceContainer,
      elevation: 8,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Text('HPP per $satuanHasil', style: redup),
                            if (menghitung) ...[
                              const SizedBox(width: 8),
                              const SizedBox.square(
                                dimension: 12,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              ),
                            ],
                          ],
                        ),
                        Text(
                          h == null ? '—' : formatRupiah(h.hppPerPorsi),
                          style: tema.textTheme.headlineSmall?.copyWith(
                            fontWeight: FontWeight.w800,
                            color: galat == null
                                ? tema.colorScheme.primary
                                : tema.colorScheme.outline,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (h != null)
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text('Sekali masak', style: redup),
                        Text(
                          formatRupiah(h.hppBatch),
                          style: tema.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          'bahan ${formatRupiah(h.totalBahan)}',
                          style: redup,
                        ),
                      ],
                    ),
                ],
              ),
              if (galat != null) ...[
                const SizedBox(height: 4),
                Text(
                  galat!,
                  style: tema.textTheme.bodySmall?.copyWith(
                    color: h == null
                        ? tema.colorScheme.onSurfaceVariant
                        : tema.colorScheme.error,
                  ),
                ),
              ],
              if (tampilkanSimpan) ...[
                const SizedBox(height: 10),
                FilledButton(
                  onPressed: menyimpan ? null : onSimpan,
                  child: Text(menyimpan ? 'Menyimpan…' : 'Simpan resep'),
                ),
              ],
            ],
          ),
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
