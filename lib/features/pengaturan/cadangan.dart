import '../akun/pro_page.dart';
import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../../app/theme.dart';
import '../../core/alamat_server.dart';
import '../../core/api_client.dart';
import '../../core/desain.dart';
import '../../core/takar_repo.dart';
import '../../core/widgets.dart';

/// Kirim berkas ke aplikasi lain (WhatsApp, Drive, Simpan ke perangkat, ...).
typedef BagikanBerkas = Future<void> Function(Uint8List isi, String nama);

/// Pilih satu berkas dari HP. `null` jika dibatalkan.
typedef PilihBerkas = Future<Uint8List?> Function();

final bagikanBerkasProvider = Provider<BagikanBerkas>(
  (ref) => (isi, nama) async {
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile.fromData(isi, mimeType: 'application/json')],
        fileNameOverrides: [nama],
        subject: 'Cadangan data Takar',
      ),
    );
  },
);

final pilihBerkasProvider = Provider<PilihBerkas>(
  (ref) => () async {
    final berkas = await FilePicker.pickFile(
      dialogTitle: 'Pilih berkas cadangan Takar',
    );
    return berkas?.readAsBytes();
  },
);

final _tanggalBerkas = DateFormat('yyyy-MM-dd');
final _tanggalTampil = DateFormat('d MMM yyyy, HH.mm', 'id_ID');

/// Buat berkas cadangan lalu bagikan/simpan lewat menu bagikan Android.
Future<void> buatCadangan(
  BuildContext context,
  WidgetRef ref, {
  DateTime? sekarang,
}) async {
  try {
    final isi = await ref.read(repoProvider).cadangan();
    final nama =
        'takar-cadangan-${_tanggalBerkas.format(sekarang ?? DateTime.now())}.json';
    final teks = const JsonEncoder.withIndent('  ').convert(isi);
    await ref.read(bagikanBerkasProvider)(
      Uint8List.fromList(utf8.encode(teks)),
      nama,
    );
  } catch (e) {
    if (context.mounted) tampilkanPesan(context, pesanGalat(e), galat: true);
  }
}

/// Pilih berkas cadangan, minta konfirmasi, lalu ganti semua data dengan isinya.
Future<void> pulihkanCadangan(BuildContext context, WidgetRef ref) async {
  final Uint8List? bytes;
  try {
    bytes = await ref.read(pilihBerkasProvider)();
  } catch (e) {
    if (context.mounted) {
      tampilkanPesan(context, 'Berkas tidak bisa dibuka', galat: true);
    }
    return;
  }
  if (bytes == null || !context.mounted) return;

  final Map<String, dynamic> isi;
  try {
    final data = jsonDecode(utf8.decode(bytes));
    if (data is! Map<String, dynamic> || data['format'] != 'takar-cadangan') {
      throw const FormatException();
    }
    isi = data;
  } catch (_) {
    tampilkanPesan(
      context,
      'Berkas ini bukan cadangan Takar. Pilih berkas '
      'takar-cadangan-….json yang dibuat dari tombol Backup data.',
      galat: true,
    );
    return;
  }

  final jumlahResep = (isi['resep'] as List?)?.length ?? 0;
  final jumlahBahan = (isi['bahan'] as List?)?.length ?? 0;
  final dibuat = DateTime.tryParse('${isi['dibuat_pada']}');
  final waktu = dibuat == null
      ? ''
      : ' (dibuat ${_tanggalTampil.format(dibuat.toLocal())})';
  final ya = await konfirmasi(
    context,
    judul: 'Pulihkan data dari cadangan?',
    isi:
        'Berkas berisi $jumlahResep resep dan $jumlahBahan bahan$waktu.\n\n'
        'Semua resep, bahan, channel, dan pengaturan yang ada sekarang akan '
        'diganti dengan isi berkas ini. Buat backup dulu kalau masih '
        'butuh data yang sekarang.',
    tombol: 'Pulihkan',
  );
  if (!ya || !context.mounted) return;

  try {
    final hasil = await ref.read(repoProvider).pulihkan(isi);
    ref.invalidate(pengaturanProvider);
    ref.invalidate(daftarChannelProvider);
    segarkanData(ref);
    if (context.mounted) {
      tampilkanPesan(
        context,
        'Data dipulihkan: ${hasil.resep} resep, ${hasil.bahan} bahan',
      );
    }
  } catch (e) {
    if (!context.mounted) return;
    if (galatKhususPro(e)) return tawarkanPro(context, pesanGalat(e));
    tampilkanPesan(context, pesanGalat(e), galat: true);
  }
}

/// Tombol "Backup data" & "Pulihkan" seperti di desain layar 11.
class TombolCadangan extends ConsumerWidget {
  const TombolCadangan({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Row(
      children: [
        Expanded(
          child: _Tombol(
            ikon: LucideIcons.download,
            warna: TileWarna.biru,
            label: 'Backup data',
            onTap: () => buatCadangan(context, ref),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _Tombol(
            ikon: LucideIcons.upload,
            warna: TileWarna.oranye,
            label: 'Pulihkan',
            onTap: () => pulihkanCadangan(context, ref),
          ),
        ),
      ],
    );
  }
}

class _Tombol extends StatelessWidget {
  const _Tombol({
    required this.ikon,
    required this.warna,
    required this.label,
    required this.onTap,
  });

  final IconData ikon;
  final TileWarna warna;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tekan(
      label: label,
      onTap: onTap,
      child: Container(
        height: 52,
        decoration: BoxDecoration(
          color: AppColors.card,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(ikon, size: 18, color: warna.ikon),
            const SizedBox(width: 8),
            Text(label, style: gayaTeks(size: 14, weight: FontWeight.w700)),
          ],
        ),
      ),
    );
  }
}

/// Baris "Alamat server" + dialog untuk menggantinya.
/// Dialog ganti alamat server, lalu cek koneksinya.
Future<void> ubahAlamatServer(BuildContext context, WidgetRef ref) async {
    final sekarang = ref.read(alamatServerProvider);
    final hasil = await showDialog<String>(
      context: context,
      builder: (_) => _DialogAlamat(awal: sekarang),
    );
    if (hasil == null || !context.mounted) return;
    await ref.read(alamatServerProvider.notifier).ganti(hasil);
    try {
      await ref.read(repoProvider).kesehatan();
      if (context.mounted) tampilkanPesan(context, 'Terhubung ke server');
    } catch (e) {
      if (context.mounted) tampilkanPesan(context, pesanGalat(e), galat: true);
    }
}

class BarisAlamatServer extends ConsumerWidget {
  const BarisAlamatServer({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final alamat = ref.watch(alamatServerProvider);
    return Card(
      child: ListTile(
        leading: const Icon(LucideIcons.server),
        title: const Text('Alamat server'),
        subtitle: Text(alamat),
        trailing: const Icon(LucideIcons.chevronRight),
        onTap: () => ubahAlamatServer(context, ref),
      ),
    );
  }
}

class _DialogAlamat extends StatefulWidget {
  const _DialogAlamat({required this.awal});

  final String awal;

  @override
  State<_DialogAlamat> createState() => _DialogAlamatState();
}

class _DialogAlamatState extends State<_DialogAlamat> {
  final _kunci = GlobalKey<FormState>();
  late final _alamat = TextEditingController(text: widget.awal);

  @override
  void dispose() {
    _alamat.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Alamat server'),
      content: Form(
        key: _kunci,
        child: TextFormField(
          controller: _alamat,
          autofocus: true,
          keyboardType: TextInputType.url,
          decoration: const InputDecoration(
            labelText: 'Alamat',
            hintText: 'mis. 192.168.1.5:8080',
            helperText: 'Alamat PC (jaringan sendiri) atau server https.',
            helperMaxLines: 2,
          ),
          validator: (v) => rapikanAlamat(v ?? '') == null
              ? 'Isi alamat seperti 192.168.1.5:8080, atau https://... '
                    'untuk server di internet'
              : null,
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, alamatServer),
          child: const Text('Pakai bawaan'),
        ),
        TextButton(
          onPressed: () {
            if (_kunci.currentState!.validate()) {
              Navigator.pop(context, rapikanAlamat(_alamat.text));
            }
          },
          child: const Text('Simpan'),
        ),
      ],
    );
  }
}
