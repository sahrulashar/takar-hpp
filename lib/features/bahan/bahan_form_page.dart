import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/format_angka.dart';
import '../../core/input_angka.dart';
import '../../core/model.dart';
import '../../core/takar_repo.dart';
import '../../core/widgets.dart';

/// Tambah ([id] null) atau ubah bahan.
class BahanFormPage extends ConsumerWidget {
  const BahanFormPage({super.key, this.id});

  final int? id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final referensi = ref.watch(referensiProvider);
    final bahan = ref.watch(daftarBahanProvider);
    final judul = Text(id == null ? 'Tambah bahan' : 'Ubah bahan');

    Widget muat(Object galat) => Scaffold(
      appBar: AppBar(title: judul),
      body: TampilanGalat(
        galat: galat,
        onCoba: () {
          ref.invalidate(referensiProvider);
          ref.invalidate(daftarBahanProvider);
        },
      ),
    );

    if (referensi.hasError) return muat(referensi.error!);
    if (bahan.hasError) return muat(bahan.error!);
    final dataRef = referensi.value;
    final daftar = bahan.value;
    if (dataRef == null || daftar == null) {
      return Scaffold(
        appBar: AppBar(title: judul),
        body: const Center(child: CircularProgressIndicator()),
      );
    }
    Bahan? awal;
    if (id != null) {
      awal = daftar.where((b) => b.id == id).firstOrNull;
      if (awal == null) {
        return Scaffold(
          appBar: AppBar(title: judul),
          body: const Center(child: Text('Bahan tidak ditemukan')),
        );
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
  final _kunciForm = GlobalKey<FormState>();
  late final _nama = TextEditingController(text: widget.awal?.nama);
  late final _harga = TextEditingController(
    text: widget.awal == null ? '' : formatJumlah(widget.awal!.hargaBeli),
  );
  late final _jumlah = TextEditingController(
    text: widget.awal == null ? '1' : teksJumlah(widget.awal!.jumlahBeli),
  );
  late final _kemasan = TextEditingController(text: widget.awal?.namaKemasan);
  late final _susut = TextEditingController(
    text: (widget.awal?.susutPersen ?? 0) > 0
        ? teksJumlah(widget.awal!.susutPersen)
        : '',
  );
  late String _kategori =
      widget.awal?.kategori ?? widget.referensi.kategoriBahan.last;
  late String _satuan = widget.awal?.satuanBeli ?? 'kg';
  bool _menyimpan = false;

  bool get _baru => widget.awal == null;

  @override
  void dispose() {
    for (final c in [_nama, _harga, _jumlah, _kemasan, _susut]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _simpan() async {
    if (!_kunciForm.currentState!.validate()) return;
    final kemasan = _kemasan.text.trim();
    final input = InputBahan(
      nama: _nama.text.trim(),
      kategori: _kategori,
      hargaBeli: parseRupiah(_harga.text)!,
      jumlahBeli: parseJumlah(_jumlah.text)!,
      satuanBeli: _satuan,
      namaKemasan: kemasan.isEmpty ? null : kemasan,
      susutPersen: parseJumlah(_susut.text) ?? 0,
    );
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

  String? _wajibRupiah(String? v) {
    final n = parseRupiah(v ?? '');
    return (n == null || n <= 0) ? 'Isi harga beli' : null;
  }

  String? _wajibJumlah(String? v) => cekJumlahWajib(v);

  String? _cekSusut(String? v) {
    if (v == null || v.trim().isEmpty) return null;
    final n = parseJumlah(v);
    return (n == null || n < 0 || n > 90) ? 'Susut 0–90%' : null;
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final petunjuk = tema.textTheme.bodySmall?.copyWith(
      color: tema.colorScheme.onSurfaceVariant,
    );
    return Scaffold(
      appBar: AppBar(
        title: Text(_baru ? 'Tambah bahan' : 'Ubah bahan'),
        actions: [
          if (!_baru)
            IconButton(
              tooltip: 'Simulasi kalau harganya naik',
              onPressed: () =>
                  context.push('/simulasi?bahan=${widget.awal!.id}'),
              icon: const Icon(Icons.tune),
            ),
          if (!_baru)
            IconButton(
              tooltip: 'Hapus bahan',
              onPressed: _menyimpan ? null : _hapus,
              icon: const Icon(Icons.delete_outline),
            ),
        ],
      ),
      body: Form(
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
                labelText: 'Nama bahan',
                hintText: 'mis. Tepung terigu',
              ),
              validator: (v) =>
                  (v == null || v.trim().isEmpty) ? 'Isi nama bahan' : null,
            ),
            const SizedBox(height: 16),
            DropdownButtonFormField<String>(
              initialValue: _kategori,
              decoration: const InputDecoration(labelText: 'Kategori'),
              items: [
                for (final k in widget.referensi.kategoriBahan)
                  DropdownMenuItem(value: k, child: Text(k)),
              ],
              onChanged: (v) => setState(() => _kategori = v ?? _kategori),
            ),
            const JudulBagian('Harga beli'),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  flex: 5,
                  child: TextFormField(
                    controller: _harga,
                    keyboardType: TextInputType.number,
                    inputFormatters: [RupiahInputFormatter()],
                    decoration: const InputDecoration(
                      labelText: 'Harga',
                      prefixText: 'Rp ',
                    ),
                    validator: _wajibRupiah,
                  ),
                ),
                const Padding(
                  padding: EdgeInsets.fromLTRB(8, 18, 8, 0),
                  child: Text('untuk'),
                ),
                Expanded(
                  flex: 3,
                  child: TextFormField(
                    controller: _jumlah,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    inputFormatters: [jumlahInputFormatter],
                    decoration: const InputDecoration(labelText: 'Jumlah'),
                    validator: _wajibJumlah,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  flex: 3,
                  child: DropdownButtonFormField<String>(
                    initialValue: _satuan,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Satuan'),
                    items: [
                      for (final s in widget.referensi.satuan)
                        DropdownMenuItem(value: s.kode, child: Text(s.label)),
                    ],
                    onChanged: (v) => setState(() => _satuan = v ?? _satuan),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              'Tulis sesuai struk belanja, mis. Rp14.000 untuk 1 kg, '
              'atau Rp2.000 untuk 1 butir.',
              style: petunjuk,
            ),
            const JudulBagian('Opsional'),
            TextFormField(
              controller: _kemasan,
              textCapitalization: TextCapitalization.sentences,
              inputFormatters: [batasHuruf(50)],
              decoration: const InputDecoration(
                labelText: 'Nama kemasan',
                hintText: 'mis. karung, botol, pak',
              ),
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _susut,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              inputFormatters: [jumlahInputFormatter],
              decoration: const InputDecoration(
                labelText: 'Susut',
                suffixText: '%',
                hintText: '0',
              ),
              validator: _cekSusut,
            ),
            const SizedBox(height: 6),
            Text(
              'Bagian yang dibuang, mis. kulit, batang, atau tulang. '
              'Cabai yang 10% batangnya dibuang → isi 10.',
              style: petunjuk,
            ),
            const SizedBox(height: 32),
            FilledButton(
              onPressed: _menyimpan ? null : _simpan,
              child: Text(_menyimpan ? 'Menyimpan…' : 'Simpan bahan'),
            ),
          ],
        ),
      ),
    );
  }
}
