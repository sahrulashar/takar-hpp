import 'package:material_ui/material_ui.dart';

import 'core/api_client.dart';
import 'core/format_angka.dart';
import 'features/bahan/bahan.dart';

// Layar uji koneksi Fase 2: memastikan HP bisa membaca & menulis data ke server.
// Diganti UI sungguhan (onboarding, daftar bahan, resep) di Fase 3.

void main() {
  runApp(const TakarApp());
}

class TakarApp extends StatelessWidget {
  const TakarApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Takar',
      theme: ThemeData(colorSchemeSeed: Colors.teal, useMaterial3: true),
      home: const UjiKoneksiPage(),
    );
  }
}

class UjiKoneksiPage extends StatefulWidget {
  const UjiKoneksiPage({super.key});

  @override
  State<UjiKoneksiPage> createState() => _UjiKoneksiPageState();
}

class _UjiKoneksiPageState extends State<UjiKoneksiPage> {
  final _api = ApiClient();

  bool _memuat = true;
  bool _menyimpan = false;
  String? _galat;
  List<Bahan> _bahan = const [];

  @override
  void initState() {
    super.initState();
    _muat();
  }

  Future<void> _muat() async {
    setState(() {
      _memuat = true;
      _galat = null;
    });
    try {
      await _api.get('/kesehatan');
      final data = await _api.get('/bahan') as List<dynamic>;
      _bahan = data
          .map((e) => Bahan.fromJson(e as Map<String, dynamic>))
          .toList();
    } on ApiException catch (e) {
      _galat = e.pesan;
    }
    if (mounted) setState(() => _memuat = false);
  }

  /// Bahan resep Nastar (bagian 7.8 prompt). Yang sudah ada dilewati.
  Future<void> _tambahContoh() async {
    const contoh = [
      ('Tepung terigu', 'Tepung & Gula', 14000, 1, 'kg'),
      ('Mentega', 'Minyak & Lemak', 80000, 1, 'kg'),
      ('Gula halus', 'Tepung & Gula', 9000, 500, 'g'),
      ('Telur', 'Protein', 2000, 1, 'butir'),
      ('Selai nanas', 'Lainnya', 25000, 500, 'g'),
    ];
    setState(() => _menyimpan = true);
    var ditambah = 0;
    try {
      for (final (nama, kategori, harga, jumlah, satuan) in contoh) {
        try {
          await _api.post('/bahan', {
            'nama': nama,
            'kategori': kategori,
            'harga_beli': harga,
            'jumlah_beli': jumlah,
            'satuan_beli': satuan,
          });
          ditambah++;
        } on ApiException catch (e) {
          if (e.kode != 'NAMA_SUDAH_ADA') rethrow;
        }
      }
      _tampilkanPesan('$ditambah bahan contoh ditambahkan');
    } on ApiException catch (e) {
      _tampilkanPesan(e.pesan);
    }
    if (mounted) setState(() => _menyimpan = false);
    await _muat();
  }

  void _tampilkanPesan(String pesan) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(pesan)));
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Takar — Uji koneksi')),
      body: RefreshIndicator(
        onRefresh: _muat,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Card(
              child: ListTile(
                leading: Icon(
                  _galat == null ? Icons.cloud_done : Icons.cloud_off,
                  color: _galat == null ? Colors.teal : tema.colorScheme.error,
                ),
                title: Text(
                  _memuat
                      ? 'Menghubungi server…'
                      : _galat == null
                      ? 'Terhubung ke server & MySQL'
                      : 'Gagal terhubung',
                ),
                subtitle: Text(_galat ?? alamatServer),
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 48,
              child: FilledButton.icon(
                onPressed: _memuat || _menyimpan ? null : _tambahContoh,
                icon: const Icon(Icons.add),
                label: Text(
                  _menyimpan ? 'Menyimpan…' : 'Tambah contoh bahan Nastar',
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'Bahan di database (${_bahan.length})',
              style: tema.textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            if (_memuat)
              const Center(child: CircularProgressIndicator())
            else if (_bahan.isEmpty && _galat == null)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 24),
                child: Text(
                  'Belum ada bahan. Mulai dengan menambahkan bahan yang paling '
                  'sering kamu beli.',
                  textAlign: TextAlign.center,
                ),
              )
            else
              for (final b in _bahan)
                Card(
                  child: ListTile(
                    title: Text(b.nama),
                    subtitle: Text(
                      '${formatRupiah(b.hargaBeli)} / '
                      '${formatJumlah(b.jumlahBeli)} ${b.satuanBeli}'
                      ' · ${b.kategori}',
                    ),
                  ),
                ),
          ],
        ),
      ),
    );
  }
}
