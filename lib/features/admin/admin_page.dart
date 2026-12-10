import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../core/desain.dart';
import '../../core/model.dart';
import '../../core/takar_repo.dart';
import '../../core/widgets.dart';

final ringkasanAdminProvider = FutureProvider.autoDispose<RingkasanAdmin>(
  (ref) => ref.watch(repoProvider).ringkasanAdmin(),
);

/// Kunci: sumber (`null` = semua, `APP`, `SERVER`).
final laporanGalatProvider = FutureProvider.autoDispose
    .family<List<LaporanGalat>, String?>(
      (ref, sumber) => ref.watch(repoProvider).laporanGalat(sumber: sumber),
    );

final logAdminProvider = FutureProvider.autoDispose<List<LogAdmin>>(
  (ref) => ref.watch(repoProvider).logAdmin(),
);

/// "baru saja", "5 menit lalu", "3 jam lalu", "2 hari lalu", atau tanggal.
String waktuLalu(DateTime waktu, {DateTime? sekarang}) {
  final selisih = (sekarang ?? DateTime.now()).difference(waktu);
  if (selisih.inMinutes < 1) return 'baru saja';
  if (selisih.inHours < 1) return '${selisih.inMinutes} menit lalu';
  if (selisih.inDays < 1) return '${selisih.inHours} jam lalu';
  if (selisih.inDays < 30) return '${selisih.inDays} hari lalu';
  return DateFormat('d MMM y', 'id_ID').format(waktu.toLocal());
}

String _tanggalJam(DateTime t) =>
    DateFormat('d MMM y, HH:mm', 'id_ID').format(t.toLocal());

/// Halaman admin: pengguna, laporan galat, dan jejak tindakan admin.
/// Hanya muncul untuk akun admin (server tetap menolak akun lain).
class AdminPage extends ConsumerStatefulWidget {
  const AdminPage({super.key});

  @override
  ConsumerState<AdminPage> createState() => _AdminPageState();
}

class _AdminPageState extends ConsumerState<AdminPage> {
  int _tab = 0;

  /// `null` = sedang memeriksa 2FA.
  ({bool aktif, bool terverifikasi})? _dua;
  Object? _galatDua;

  @override
  void initState() {
    super.initState();
    _periksa2fa();
  }

  Future<void> _periksa2fa() async {
    setState(() {
      _dua = null;
      _galatDua = null;
    });
    try {
      final s = await ref.read(repoProvider).status2faAdmin();
      if (mounted) setState(() => _dua = s);
    } catch (e) {
      if (mounted) setState(() => _galatDua = e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final dua = _dua;
    if (dua == null || !dua.terverifikasi) {
      return Scaffold(
        backgroundColor: AppColors.page,
        body: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Padding(
                padding: EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: KepalaHalaman(judul: 'Admin'),
              ),
              Expanded(
                child: _galatDua != null
                    ? TampilanGalat(galat: _galatDua!, onCoba: _periksa2fa)
                    : dua == null
                    ? const Center(child: CircularProgressIndicator())
                    : _Gerbang2fa(
                        aktif: dua.aktif,
                        onLolos: () => setState(
                          () => _dua = (aktif: true, terverifikasi: true),
                        ),
                      ),
              ),
            ],
          ),
        ),
      );
    }
    return Scaffold(
      backgroundColor: AppColors.page,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 8, 16, 12),
              child: KepalaHalaman(judul: 'Admin'),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: _PilihanTab(
                pilihan: const ['Pengguna', 'Galat', 'Jejak'],
                aktif: _tab,
                onPilih: (i) => setState(() => _tab = i),
              ),
            ),
            const SizedBox(height: 12),
            Expanded(
              child: switch (_tab) {
                0 => const _TabPengguna(),
                1 => const _TabGalat(),
                _ => const _TabJejak(),
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _PilihanTab extends StatelessWidget {
  const _PilihanTab({
    required this.pilihan,
    required this.aktif,
    required this.onPilih,
  });

  final List<String> pilihan;
  final int aktif;
  final ValueChanged<int> onPilih;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: AppColors.neutralTile,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          for (var i = 0; i < pilihan.length; i++)
            Expanded(
              child: Tekan(
                label: pilihan[i],
                onTap: () => onPilih(i),
                child: AnimatedContainer(
                  duration: AppMotion.fast,
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  decoration: BoxDecoration(
                    color: i == aktif ? AppColors.ink : Colors.transparent,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    pilihan[i],
                    textAlign: TextAlign.center,
                    style: gayaTeks(
                      size: 14,
                      weight: FontWeight.w700,
                      color: i == aktif ? Colors.white : AppColors.muted,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Kartu putih standar halaman admin.
class _Kartu extends StatelessWidget {
  const _Kartu({required this.child, this.onTap, this.label});

  final Widget child;
  final VoidCallback? onTap;
  final String? label;

  @override
  Widget build(BuildContext context) {
    final isi = Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(20),
      ),
      child: child,
    );
    if (onTap == null) return isi;
    return Tekan(label: label ?? '', onTap: onTap, child: isi);
  }
}

class _Lencana extends StatelessWidget {
  const _Lencana(this.teks, {required this.latar, required this.warna});

  final String teks;
  final Color latar;
  final Color warna;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
    decoration: BoxDecoration(
      color: latar,
      borderRadius: BorderRadius.circular(99),
    ),
    child: Text(
      teks,
      style: gayaTeks(size: 11, weight: FontWeight.w800, color: warna),
    ),
  );
}

const _lencanaPro = _Lencana(
  'PRO',
  latar: AppColors.lime,
  warna: AppColors.limeDeep,
);
const _lencanaAdmin = _Lencana(
  'ADMIN',
  latar: AppColors.ink,
  warna: Colors.white,
);
const _lencanaBelumVerif = _Lencana(
  'Belum verifikasi',
  latar: Color(0xFFFFE7D6),
  warna: Color(0xFFB4400B),
);

// ───────────────────────────── Pengguna ─────────────────────────────

class _TabPengguna extends ConsumerStatefulWidget {
  const _TabPengguna();

  @override
  ConsumerState<_TabPengguna> createState() => _TabPenggunaState();
}

class _TabPenggunaState extends ConsumerState<_TabPengguna> {
  final _cari = TextEditingController();
  Timer? _jeda;
  final _isi = <PenggunaAdmin>[];
  int _halaman = 0;
  bool _habis = false;
  bool _memuat = false;
  Object? _galat;

  /// Penanda permintaan terbaru, supaya hasil pencarian lama tidak menimpa.
  int _nomor = 0;

  @override
  void initState() {
    super.initState();
    _muat(ulang: true);
  }

  @override
  void dispose() {
    _jeda?.cancel();
    _cari.dispose();
    super.dispose();
  }

  Future<void> _muat({bool ulang = false}) async {
    final nomor = ++_nomor;
    setState(() {
      _memuat = true;
      _galat = null;
      if (ulang) {
        _isi.clear();
        _halaman = 0;
        _habis = false;
      }
    });
    try {
      final baru = await ref
          .read(repoProvider)
          .penggunaAdmin(cari: _cari.text.trim(), halaman: _halaman);
      if (!mounted || nomor != _nomor) return;
      setState(() {
        _isi.addAll(baru);
        _halaman++;
        _habis = baru.length < 50;
        _memuat = false;
      });
    } catch (e) {
      if (!mounted || nomor != _nomor) return;
      setState(() {
        _galat = e;
        _memuat = false;
      });
    }
  }

  Future<void> _segarkan() async {
    ref.invalidate(ringkasanAdminProvider);
    await _muat(ulang: true);
  }

  Future<void> _buka(PenggunaAdmin p) async {
    final baru = await showModalBottomSheet<PenggunaAdmin>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.page,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (_) => _LembarPengguna(pengguna: p),
    );
    if (baru == null || !mounted) return;
    setState(() {
      final i = _isi.indexWhere((x) => x.id == baru.id);
      if (i >= 0) _isi[i] = baru;
    });
    ref.invalidate(ringkasanAdminProvider);
  }

  @override
  Widget build(BuildContext context) {
    final ringkasan = ref.watch(ringkasanAdminProvider);
    return RefreshIndicator(
      onRefresh: _segarkan,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
        children: [
          ringkasan.when(
            data: (r) => _Ringkasan(r),
            loading: () => const SizedBox(
              height: 92,
              child: Center(child: CircularProgressIndicator()),
            ),
            error: (e, _) => TampilanGalat(
              galat: e,
              onCoba: () => ref.invalidate(ringkasanAdminProvider),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _cari,
            textInputAction: TextInputAction.search,
            inputFormatters: [LengthLimitingTextInputFormatter(100)],
            decoration: InputDecoration(
              hintText: 'Cari email atau nama usaha',
              prefixIcon: const Icon(LucideIcons.search, size: 20),
              filled: true,
              fillColor: AppColors.card,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: BorderSide.none,
              ),
            ),
            onChanged: (_) {
              _jeda?.cancel();
              _jeda = Timer(
                const Duration(milliseconds: 400),
                () => _muat(ulang: true),
              );
            },
            onSubmitted: (_) => _muat(ulang: true),
          ),
          const SizedBox(height: 12),
          if (_galat != null)
            TampilanGalat(
              galat: _galat!,
              onCoba: () => _muat(ulang: _isi.isEmpty),
            )
          else if (!_memuat && _isi.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 32),
              child: Center(child: Text('Tidak ada pengguna yang cocok')),
            ),
          for (final p in _isi) ...[
            _BarisPengguna(p, onTap: () => _buka(p)),
            const SizedBox(height: 8),
          ],
          if (_memuat)
            const Padding(
              padding: EdgeInsets.all(16),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (!_habis && _isi.isNotEmpty && _galat == null)
            TextButton(
              onPressed: _muat,
              child: const Text('Tampilkan lebih banyak'),
            ),
        ],
      ),
    );
  }
}

class _Ringkasan extends StatelessWidget {
  const _Ringkasan(this.r);

  final RingkasanAdmin r;

  @override
  Widget build(BuildContext context) {
    Widget angka(String label, int nilai, {bool bahaya = false}) => Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '$nilai',
            style: gayaJudul(
              size: 22,
              color: bahaya && nilai > 0 ? AppColors.rugiOnInk : Colors.white,
            ),
          ),
          Text(
            label,
            maxLines: 2,
            style: gayaTeks(size: 12, color: AppColors.onInkMuted),
          ),
        ],
      ),
    );
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.ink,
        borderRadius: BorderRadius.circular(24),
      ),
      child: Column(
        children: [
          Row(
            children: [
              angka('Pengguna', r.jumlahPengguna),
              angka('Baru 7 hari', r.baru7Hari),
              angka('Pro aktif', r.proAktif),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              angka('Email terverifikasi', r.terverifikasi),
              angka('Crash HP 24 jam', r.galatApp24Jam, bahaya: true),
              angka('Galat server 24 jam', r.galatServer24Jam, bahaya: true),
            ],
          ),
        ],
      ),
    );
  }
}

class _BarisPengguna extends StatelessWidget {
  const _BarisPengguna(this.p, {required this.onTap});

  final PenggunaAdmin p;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return _Kartu(
      label: p.email,
      onTap: onTap,
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  p.email,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: gayaTeks(size: 15, weight: FontWeight.w700),
                ),
                const SizedBox(height: 2),
                Text(
                  '${p.namaUsaha.isEmpty ? 'Tanpa nama usaha' : p.namaUsaha}'
                  ' · ${p.jumlahResep} resep · ${p.jumlahBahan} bahan',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: gayaTeks(size: 13, color: AppColors.muted),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    if (p.pro) _lencanaPro,
                    if (p.admin) _lencanaAdmin,
                    if (!p.emailTerverifikasi) _lencanaBelumVerif,
                    Text(
                      p.terakhirMasuk == null
                          ? 'Belum pernah masuk'
                          : 'Masuk ${waktuLalu(p.terakhirMasuk!)}',
                      style: gayaTeks(size: 12, color: AppColors.muted),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const Icon(
            LucideIcons.chevronRight,
            size: 20,
            color: AppColors.muted,
          ),
        ],
      ),
    );
  }
}

/// Rincian satu pengguna + tindakan bantuan. Ditutup dengan data terbaru.
class _LembarPengguna extends ConsumerStatefulWidget {
  const _LembarPengguna({required this.pengguna});

  final PenggunaAdmin pengguna;

  @override
  ConsumerState<_LembarPengguna> createState() => _LembarPenggunaState();
}

class _LembarPenggunaState extends ConsumerState<_LembarPengguna> {
  late PenggunaAdmin _p = widget.pengguna;
  bool _proses = false;

  Future<void> _jalankan(
    Future<String> Function() aksi, {
    String? tanya,
    String? isiTanya,
    String tombol = 'Lanjut',
  }) async {
    if (tanya != null) {
      final ya = await konfirmasi(
        context,
        judul: tanya,
        isi: isiTanya ?? '',
        tombol: tombol,
      );
      if (!ya || !mounted) return;
    }
    setState(() => _proses = true);
    try {
      final pesan = await aksi();
      if (mounted) tampilkanPesan(context, pesan);
    } catch (e) {
      if (mounted) tampilkanPesan(context, pesanGalat(e), galat: true);
    } finally {
      if (mounted) setState(() => _proses = false);
    }
  }

  Future<String> _pro(int hari) async {
    final baru = await ref.read(repoProvider).aturProPengguna(_p.id, hari);
    setState(() => _p = baru);
    return hari == 0
        ? 'Pro ${_p.email} dicabut'
        : 'Pro ${_p.email} diperpanjang $hari hari';
  }

  @override
  Widget build(BuildContext context) {
    final p = _p;
    Widget baris(String label, String nilai) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 130,
            child: Text(
              label,
              style: gayaTeks(size: 13, color: AppColors.muted),
            ),
          ),
          Expanded(
            child: Text(
              nilai,
              style: gayaTeks(size: 13, weight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
    Widget tombol(
      String teks,
      IconData ikon,
      VoidCallback aksi, {
      bool bahaya = false,
    }) => Padding(
      padding: const EdgeInsets.only(top: 8),
      child: OutlinedButton.icon(
        onPressed: _proses ? null : aksi,
        icon: Icon(ikon, size: 18),
        label: Text(teks),
        style: OutlinedButton.styleFrom(
          foregroundColor: bahaya ? const Color(0xFFB3261E) : AppColors.ink,
          minimumSize: const Size.fromHeight(48),
          alignment: Alignment.centerLeft,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
      ),
    );

    return PopScope(
      canPop: !_proses,
      child: SafeArea(
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            20,
            12,
            20,
            20 + MediaQuery.viewInsetsOf(context).bottom,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppColors.dot,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Text(p.email, style: gayaJudul(size: 20)),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                children: [
                  if (p.pro) _lencanaPro,
                  if (p.admin) _lencanaAdmin,
                  if (!p.emailTerverifikasi) _lencanaBelumVerif,
                ],
              ),
              const SizedBox(height: 10),
              _Kartu(
                child: Column(
                  children: [
                    baris('Usaha', p.namaUsaha.isEmpty ? '-' : p.namaUsaha),
                    baris('Daftar', _tanggalJam(p.dibuatPada)),
                    baris(
                      'Terakhir masuk',
                      p.terakhirMasuk == null
                          ? 'Belum pernah'
                          : _tanggalJam(p.terakhirMasuk!),
                    ),
                    baris(
                      'Paket',
                      p.pro
                          ? 'Pro sampai ${_tanggalJam(p.proSampai!)}'
                          : 'Gratis',
                    ),
                    baris(
                      'Isi',
                      '${p.jumlahResep} resep, ${p.jumlahBahan} bahan',
                    ),
                    baris(
                      'Email',
                      p.emailTerverifikasi
                          ? 'Terverifikasi'
                          : 'Belum diverifikasi',
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              tombol(
                'Beri Pro 30 hari',
                LucideIcons.sparkles,
                () => _jalankan(() => _pro(30)),
              ),
              tombol(
                'Beri Pro 1 tahun',
                LucideIcons.calendarPlus,
                () => _jalankan(() => _pro(365)),
              ),
              if (p.pro)
                tombol(
                  'Cabut Pro',
                  LucideIcons.circleSlash,
                  () => _jalankan(
                    () => _pro(0),
                    tanya: 'Cabut Pro?',
                    isiTanya:
                        '${p.email} langsung kembali ke paket gratis. '
                        'Langganan Google Play-nya (jika ada) tidak ikut dibatalkan.',
                    tombol: 'Cabut',
                  ),
                  bahaya: true,
                ),
              tombol(
                'Kirim kode reset kata sandi',
                LucideIcons.keyRound,
                () => _jalankan(
                  () async {
                    await ref.read(repoProvider).kirimResetPengguna(p.id);
                    return 'Kode reset dikirim ke ${p.email}';
                  },
                  tanya: 'Kirim kode reset?',
                  isiTanya:
                      'Kode 6 angka dikirim ke ${p.email}. Kamu tidak akan '
                      'melihat kodenya: hanya pemilik email yang bisa memakainya.',
                  tombol: 'Kirim',
                ),
              ),
              tombol(
                'Keluarkan dari semua HP',
                LucideIcons.logOut,
                () => _jalankan(
                  () async {
                    final n = await ref
                        .read(repoProvider)
                        .keluarkanPengguna(p.id);
                    return '$n sesi ${p.email} diakhiri';
                  },
                  tanya: 'Keluarkan dari semua HP?',
                  isiTanya:
                      '${p.email} harus masuk lagi di setiap HP. Datanya tidak '
                      'hilang. Pakai ini jika HP-nya hilang atau dicuri.',
                  tombol: 'Keluarkan',
                ),
                bahaya: true,
              ),
              const SizedBox(height: 8),
              TextButton(
                onPressed: _proses ? null : () => Navigator.pop(context, _p),
                child: const Text('Selesai'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ───────────────────────────── Galat ─────────────────────────────

class _TabGalat extends ConsumerStatefulWidget {
  const _TabGalat();

  @override
  ConsumerState<_TabGalat> createState() => _TabGalatState();
}

class _TabGalatState extends ConsumerState<_TabGalat> {
  String? _sumber;

  Future<void> _kosongkan() async {
    final ya = await konfirmasi(
      context,
      judul: 'Kosongkan semua laporan?',
      isi:
          'Pakai ini setelah masalahnya dibereskan. Laporan yang dihapus '
          'tidak bisa dikembalikan.',
      tombol: 'Kosongkan',
    );
    if (!ya || !mounted) return;
    try {
      final n = await ref.read(repoProvider).bersihkanGalat();
      ref
        ..invalidate(laporanGalatProvider)
        ..invalidate(ringkasanAdminProvider);
      if (mounted) tampilkanPesan(context, '$n laporan dihapus');
    } catch (e) {
      if (mounted) tampilkanPesan(context, pesanGalat(e), galat: true);
    }
  }

  void _lihat(LaporanGalat g) {
    final teks = [
      g.pesan,
      if (g.lokasi != null) 'Lokasi: ${g.lokasi}',
      if (g.versiApp != null) 'Versi: ${g.versiApp}',
      if (g.platform != null) 'Platform: ${g.platform}',
      if (g.email != null) 'Pengguna: ${g.email}',
      'Waktu: ${_tanggalJam(g.dibuatPada)}',
      if (g.rincian != null) '\n${g.rincian}',
    ].join('\n');
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(g.dariServer ? 'Galat server' : 'Crash aplikasi'),
        content: SingleChildScrollView(
          child: SelectableText(
            teks,
            style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () {
              Clipboard.setData(ClipboardData(text: teks));
              tampilkanPesan(context, 'Disalin');
            },
            child: const Text('Salin'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Tutup'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final daftar = ref.watch(laporanGalatProvider(_sumber));
    return RefreshIndicator(
      onRefresh: () => ref.refresh(laporanGalatProvider(_sumber).future),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
        children: [
          Row(
            children: [
              Expanded(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      for (final (label, nilai) in const [
                        ('Semua', null),
                        ('Aplikasi', 'APP'),
                        ('Server', 'SERVER'),
                      ]) ...[
                        ChoiceChip(
                          label: Text(label),
                          selected: _sumber == nilai,
                          onSelected: (_) => setState(() => _sumber = nilai),
                        ),
                        const SizedBox(width: 6),
                      ],
                    ],
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Kosongkan laporan',
                onPressed: _kosongkan,
                icon: const Icon(LucideIcons.trash2, size: 20),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ...daftar.when(
            data: (isi) => isi.isEmpty
                ? [
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 40),
                      child: Center(child: Text('Belum ada laporan galat 🎉')),
                    ),
                  ]
                : [
                    for (final g in isi) ...[
                      _BarisGalat(g, onTap: () => _lihat(g)),
                      const SizedBox(height: 8),
                    ],
                  ],
            loading: () => [
              const Padding(
                padding: EdgeInsets.all(32),
                child: Center(child: CircularProgressIndicator()),
              ),
            ],
            error: (e, _) => [
              TampilanGalat(
                galat: e,
                onCoba: () => ref.invalidate(laporanGalatProvider(_sumber)),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _BarisGalat extends StatelessWidget {
  const _BarisGalat(this.g, {required this.onTap});

  final LaporanGalat g;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final info = [
      if (g.lokasi != null) g.lokasi!,
      if (g.versiApp != null) 'v${g.versiApp}',
      if (g.email != null) g.email!,
      waktuLalu(g.dibuatPada),
    ].join(' · ');
    return _Kartu(
      label: g.pesan,
      onTap: onTap,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          IconTile(
            ikon: g.dariServer ? LucideIcons.server : LucideIcons.smartphone,
            warna: g.dariServer ? TileWarna.ungu : TileWarna.oranye,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  g.pesan,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: gayaTeks(size: 14, weight: FontWeight.w700),
                ),
                const SizedBox(height: 4),
                Text(
                  info,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: gayaTeks(size: 12, color: AppColors.muted),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ───────────────────────────── Jejak ─────────────────────────────

/// Minta kode 2FA (TOTP) sebelum data admin dibuka.
class _Gerbang2fa extends ConsumerStatefulWidget {
  const _Gerbang2fa({required this.aktif, required this.onLolos});

  final bool aktif;
  final VoidCallback onLolos;

  @override
  ConsumerState<_Gerbang2fa> createState() => _Gerbang2faState();
}

class _Gerbang2faState extends ConsumerState<_Gerbang2fa> {
  final _kode = TextEditingController();
  bool _proses = false;

  @override
  void dispose() {
    _kode.dispose();
    super.dispose();
  }

  Future<void> _kirim() async {
    if (_kode.text.trim().length != 6 || _proses) return;
    setState(() => _proses = true);
    try {
      await ref.read(repoProvider).verifikasi2faAdmin(_kode.text.trim());
      if (mounted) widget.onLolos();
    } catch (e) {
      if (!mounted) return;
      setState(() => _proses = false);
      _kode.clear();
      tampilkanPesan(context, pesanGalat(e), galat: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Icon(LucideIcons.shieldCheck, size: 48, color: AppColors.ink),
        const SizedBox(height: 16),
        Text(
          'Verifikasi 2 langkah',
          textAlign: TextAlign.center,
          style: gayaJudul(size: 22),
        ),
        const SizedBox(height: 8),
        if (!widget.aktif)
          Text(
            '2FA admin belum aktif. Jalankan di server:\n'
            'takar_server admin-2fa <email>\n'
            'lalu tambahkan kuncinya ke aplikasi authenticator.',
            textAlign: TextAlign.center,
            style: gayaTeks(size: 14, color: AppColors.muted),
          )
        else ...[
          Text(
            'Masukkan kode 6 angka dari aplikasi authenticator.',
            textAlign: TextAlign.center,
            style: gayaTeks(size: 14, color: AppColors.muted),
          ),
          const SizedBox(height: 20),
          TextField(
            key: const Key('kode-2fa'),
            controller: _kode,
            autofocus: true,
            keyboardType: TextInputType.number,
            textAlign: TextAlign.center,
            autofillHints: const [AutofillHints.oneTimeCode],
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(6),
            ],
            style: gayaTeks(size: 24, weight: FontWeight.w800),
            decoration: const InputDecoration(hintText: '000000'),
            onChanged: (_) => setState(() {}),
            onSubmitted: (_) => _kirim(),
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: _proses || _kode.text.trim().length != 6 ? null : _kirim,
            child: Text(_proses ? 'Memeriksa…' : 'Lanjut'),
          ),
        ],
      ],
    );
  }
}

String labelAksi(String aksi) => switch (aksi) {
  'BERI_PRO' => 'Beri Pro',
  'CABUT_PRO' => 'Cabut Pro',
  'KELUARKAN' => 'Keluarkan dari semua HP',
  'KIRIM_RESET' => 'Kirim kode reset sandi',
  'HAPUS_GALAT' => 'Kosongkan laporan galat',
  'MASUK_2FA' => 'Masuk admin (2FA)',
  _ => aksi,
};

class _TabJejak extends ConsumerWidget {
  const _TabJejak();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final daftar = ref.watch(logAdminProvider);
    return RefreshIndicator(
      onRefresh: () => ref.refresh(logAdminProvider.future),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
        children: daftar.when(
          data: (isi) => isi.isEmpty
              ? [
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 40),
                    child: Center(child: Text('Belum ada tindakan admin')),
                  ),
                ]
              : [
                  for (final l in isi) ...[
                    _Kartu(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${labelAksi(l.aksi)}'
                            '${l.rincian.isEmpty ? '' : ' (${l.rincian})'}',
                            style: gayaTeks(size: 14, weight: FontWeight.w700),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            [
                              if (l.targetEmail != '-') l.targetEmail,
                              'oleh ${l.admin ?? 'admin terhapus'}',
                              waktuLalu(l.dibuatPada),
                            ].join(' · '),
                            style: gayaTeks(size: 12, color: AppColors.muted),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
                  ],
                ],
          loading: () => [
            const Padding(
              padding: EdgeInsets.all(32),
              child: Center(child: CircularProgressIndicator()),
            ),
          ],
          error: (e, _) => [
            TampilanGalat(
              galat: e,
              onCoba: () => ref.invalidate(logAdminProvider),
            ),
          ],
        ),
      ),
    );
  }
}
