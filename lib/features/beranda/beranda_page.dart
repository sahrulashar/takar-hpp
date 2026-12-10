import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../core/desain.dart';
import '../../core/format_angka.dart';
import '../../core/model.dart';
import '../../core/takar_repo.dart';
import '../../core/widgets.dart';

/// Beranda (design/layar/02-beranda.html): kartu margin, aksi cepat,
/// resep yang perlu perhatian, dan bahan yang harganya naik.
class BerandaPage extends ConsumerWidget {
  const BerandaPage({super.key, this.sekarang});

  /// Untuk test: jam yang dipakai sapaan.
  final DateTime? sekarang;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dashboard = ref.watch(dashboardProvider);
    return Scaffold(
      backgroundColor: AppColors.page,
      body: PatternBackground(
        child: SafeArea(
          bottom: false,
          child: switch (dashboard) {
            AsyncData(:final value) => RefreshIndicator(
              color: AppColors.ink,
              backgroundColor: AppColors.lime,
              onRefresh: () => ref.refresh(dashboardProvider.future),
              child: _Isi(d: value, sekarang: sekarang ?? DateTime.now()),
            ),
            AsyncError(:final error) => TampilanGalat(
              galat: error,
              onCoba: () => ref.invalidate(dashboardProvider),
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

class _Isi extends StatelessWidget {
  const _Isi({required this.d, required this.sekarang});

  final Dashboard d;
  final DateTime sekarang;

  @override
  Widget build(BuildContext context) {
    final blok = <Widget>[
      _Kepala(d: d, sekarang: sekarang),
      if (d.jumlahBahan == 0 && d.jumlahResep == 0)
        const _Sambutan()
      else ...[
        _KartuMargin(d),
        const _AksiCepat(),
        _PerluPerhatian(d),
        _BahanNaik(d.bahanNaik),
      ],
    ];
    final jeda = AppMotion.of(context, const Duration(milliseconds: 40));
    final durasi = AppMotion.of(context, AppMotion.base);
    // Column (bukan ListView): blok sedikit, dibangun sekali, sehingga animasi
    // masuknya tidak terputar ulang (dan berkedip) setiap kali di-scroll.
    return SingleChildScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      // Ruang bawah untuk navigasi.
      padding: EdgeInsets.fromLTRB(20, 20, 20, 24 + ruangBawah(context)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, b) in blok.indexed)
            Padding(
              padding: EdgeInsets.only(top: i == 0 ? 0 : 18),
              child: b
                  .animate(delay: jeda * i.clamp(0, 8))
                  .fadeIn(duration: durasi, curve: AppMotion.baseCurve)
                  .slideY(
                    begin: 0.08,
                    end: 0,
                    duration: durasi,
                    curve: AppMotion.baseCurve,
                  ),
            ),
        ],
      ),
    );
  }
}

/// "Selamat pagi" + nama usaha, dengan inisial di kotak gelap.
class _Kepala extends StatelessWidget {
  const _Kepala({required this.d, required this.sekarang});

  final Dashboard d;
  final DateTime sekarang;

  @override
  Widget build(BuildContext context) {
    final nama = d.namaUsaha.trim().isEmpty ? 'Usahamu' : d.namaUsaha.trim();
    final adaKabar = d.perluPerhatian.isNotEmpty || d.bahanNaik.isNotEmpty;
    return Row(
      children: [
        Container(
          width: 44,
          height: 44,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: AppColors.ink,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Text(
            inisial(nama),
            style: gayaJudul(size: 17, color: AppColors.lime),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                sapaan(sekarang),
                style: gayaTeks(size: 12, color: AppColors.muted),
              ),
              Text(
                nama,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: gayaTeks(size: 16, weight: FontWeight.w700),
              ),
            ],
          ),
        ),
        Tekan(
          label: adaKabar ? 'Pemberitahuan, ada yang baru' : 'Pemberitahuan',
          onTap: () => showModalBottomSheet<void>(
            context: context,
            isScrollControlled: true,
            backgroundColor: AppColors.page,
            shape: const RoundedRectangleBorder(
              borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
            ),
            builder: (_) => _Pemberitahuan(d),
          ),
          child: Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: AppColors.card,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Stack(
              alignment: Alignment.center,
              children: [
                const Icon(LucideIcons.bell, size: 20, color: AppColors.ink),
                if (adaKabar)
                  Positioned(
                    top: 10,
                    right: 11,
                    child: Container(
                      width: 8,
                      height: 8,
                      decoration: const BoxDecoration(
                        color: Color(0xFFF04438),
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// Isi lonceng: resep yang perlu perhatian dan bahan yang naik.
class _Pemberitahuan extends StatelessWidget {
  const _Pemberitahuan(this.d);

  final Dashboard d;

  @override
  Widget build(BuildContext context) {
    final kosong = d.perluPerhatian.isEmpty && d.bahanNaik.isEmpty;
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.7,
        ),
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
          children: [
            Text('Pemberitahuan', style: gayaJudul(size: 19)),
            const SizedBox(height: 12),
            if (kosong)
              const _KotakInfo(
                'Belum ada kabar. Semua resep aman dan tidak ada bahan '
                'yang naik 7 hari terakhir.',
              ),
            for (final r in d.perluPerhatian)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: _BarisResep(r),
              ),
            for (final b in d.bahanNaik)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: _KotakInfo(
                  '${b.nama} naik ${persenBulat(b.persenNaik)}: '
                  '${formatRupiah(b.hargaLama)} → ${formatRupiah(b.hargaBaru)}'
                  ' per ${formatJumlah(b.jumlahBeli)} ${b.satuanBeli}',
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// "Kue Bu Ani" → "KB", "Takar" → "TA".
String inisial(String nama) {
  final kata = nama.trim().split(RegExp(r'\s+')).where((k) => k.isNotEmpty);
  if (kata.isEmpty) return 'T';
  if (kata.length == 1) {
    final k = kata.first;
    return k.substring(0, k.length < 2 ? k.length : 2).toUpperCase();
  }
  return (kata.elementAt(0)[0] + kata.elementAt(1)[0]).toUpperCase();
}

String sapaan(DateTime waktu) => switch (waktu.hour) {
  >= 4 && < 11 => 'Selamat pagi',
  >= 11 && < 15 => 'Selamat siang',
  >= 15 && < 18 => 'Selamat sore',
  _ => 'Selamat malam',
};

/// Kartu gelap: margin rata-rata, grafik batang kecil, dan jumlah per status.
class _KartuMargin extends StatelessWidget {
  const _KartuMargin(this.d);

  final Dashboard d;

  @override
  Widget build(BuildContext context) {
    final rata = d.marginRataRataPersen;
    return Tekan(
      label: 'Lihat semua resep',
      onTap: () => context.go('/resep'),
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: AppColors.ink,
          borderRadius: BorderRadius.circular(26),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Margin rata-rata menu',
                        style: gayaTeks(size: 12, color: AppColors.onInkMuted),
                      ),
                      const SizedBox(height: 4),
                      if (rata == null)
                        Text(
                          '–',
                          style: gayaJudul(
                            size: 44,
                            color: AppColors.lime,
                            height: 1,
                          ),
                        )
                      else
                        AngkaBergulir(
                          nilai: rata,
                          format: persenBulat,
                          style: gayaJudul(
                            size: 44,
                            color: AppColors.lime,
                            height: 1,
                          ),
                        ),
                    ],
                  ),
                ),
                _GrafikMargin(d.contohMargin, d.targetMarginPersen),
              ],
            ),
            const SizedBox(height: 14),
            Text(
              rata == null
                  ? 'Isi harga jual resep untuk melihat margin. '
                        'Target kamu ${formatPersen(d.targetMarginPersen)}.'
                  : 'Target kamu ${formatPersen(d.targetMarginPersen)} · '
                        '${d.jumlahResep} resep dipantau',
              style: gayaTeks(size: 13, color: AppColors.onInkMuted),
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _ChipGelap(
                  ikon: LucideIcons.checkCircle2,
                  teks: '${d.jumlahAman} aman',
                  warna: AppColors.lime,
                ),
                _ChipGelap(
                  ikon: LucideIcons.alertTriangle,
                  teks: '${d.jumlahTipis} tipis',
                  warna: AppColors.tipisOnInk,
                ),
                _ChipGelap(
                  ikon: LucideIcons.trendingDown,
                  teks: '${d.jumlahRugi} rugi',
                  warna: AppColors.rugiOnInk,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Lima batang kecil. Batang data (margin resep, urut naik) berada di kanan;
/// sisanya batang hias redup. Batang tertinggi (terakhir) disorot lime.
class _GrafikMargin extends StatelessWidget {
  const _GrafikMargin(this.margin, this.target);

  final List<double> margin;
  final double target;

  /// Tinggi batang hias, sama dengan desain.
  static const _hias = [20.0, 30.0, 24.0, 38.0, 48.0];

  @override
  Widget build(BuildContext context) {
    final data = margin.length > 5 ? margin.sublist(margin.length - 5) : margin;
    final tertinggi = data.fold<double>(target, (a, b) => b > a ? b : a);
    final tinggi = [
      ..._hias.take(5 - data.length),
      // Margin minus tetap tampil sebagai batang pendek.
      for (final m in data) (m / tertinggi * 48).clamp(6, 48).toDouble(),
    ];
    final jeda = AppMotion.of(context, const Duration(milliseconds: 50));
    final durasi = AppMotion.of(context, AppMotion.base);
    return ExcludeSemantics(
      child: SizedBox(
        height: 48,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            for (final (i, t) in tinggi.indexed)
              Padding(
                padding: EdgeInsets.only(left: i == 0 ? 0 : 5),
                child:
                    Container(
                          width: 8,
                          height: t,
                          decoration: BoxDecoration(
                            color: i == 4 && data.isNotEmpty
                                ? AppColors.lime
                                : AppColors.inkBar,
                            borderRadius: BorderRadius.circular(4),
                          ),
                        )
                        .animate(delay: jeda * i)
                        .scaleY(
                          begin: 0,
                          end: 1,
                          alignment: Alignment.bottomCenter,
                          duration: durasi,
                          curve: AppMotion.baseCurve,
                        ),
              ),
          ],
        ),
      ),
    );
  }
}

class _ChipGelap extends StatelessWidget {
  const _ChipGelap({
    required this.ikon,
    required this.teks,
    required this.warna,
  });

  final IconData ikon;
  final String teks;
  final Color warna;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
      decoration: BoxDecoration(
        color: AppColors.inkSoft,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(ikon, size: 14, color: warna),
          const SizedBox(width: 6),
          Text(
            teks,
            style: gayaTeks(size: 12, weight: FontWeight.w600, color: warna),
          ),
        ],
      ),
    );
  }
}

/// Empat aksi cepat di bawah kartu margin.
class _AksiCepat extends StatelessWidget {
  const _AksiCepat();

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _Aksi(
          ikon: LucideIcons.bookOpen,
          warna: TileWarna.lime,
          label: 'Resep baru',
          onTap: () => context.push('/resep/baru'),
        ),
        _Aksi(
          ikon: LucideIcons.refreshCw,
          warna: TileWarna.oranye,
          label: 'Update harga',
          onTap: () => context.push('/bahan/harga-pasar'),
        ),
        _Aksi(
          ikon: LucideIcons.slidersHorizontal,
          warna: TileWarna.biru,
          label: 'Simulasi',
          onTap: () => context.push('/simulasi'),
        ),
        _Aksi(
          ikon: LucideIcons.target,
          warna: TileWarna.ungu,
          label: 'Balik modal',
          onTap: () => context.push('/balik-modal'),
        ),
      ],
    );
  }
}

class _Aksi extends StatelessWidget {
  const _Aksi({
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
    return Expanded(
      child: Tekan(
        label: label,
        onTap: onTap,
        child: Column(
          children: [
            IconTile(ikon: ikon, warna: warna, ukuran: 58),
            const SizedBox(height: 7),
            Text(
              label,
              textAlign: TextAlign.center,
              style: gayaTeks(size: 12, weight: FontWeight.w600),
            ),
          ],
        ),
      ),
    );
  }
}

class _JudulSeksi extends StatelessWidget {
  const _JudulSeksi(this.teks, {this.aksi, this.onAksi});

  final String teks;
  final String? aksi;
  final VoidCallback? onAksi;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Expanded(
          child: Semantics(
            header: true,
            child: Text(teks, style: gayaJudul(size: 19)),
          ),
        ),
        if (aksi != null)
          Tekan(
            label: aksi,
            onTap: onAksi,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Text(
                aksi!,
                style: gayaTeks(
                  size: 13,
                  weight: FontWeight.w600,
                  color: AppColors.muted,
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _PerluPerhatian extends StatelessWidget {
  const _PerluPerhatian(this.d);

  final Dashboard d;

  @override
  Widget build(BuildContext context) {
    final daftar = d.perluPerhatian;
    final pesanKosong = d.jumlahResep == 0
        ? 'Belum ada resep. Buat resep pertamamu untuk tahu HPP-nya.'
        : d.jumlahAman == 0
        ? 'Belum ada resep yang punya harga jual. Isi di halaman detail resep.'
        : 'Semua resep yang punya harga jual sudah di atas target. Mantap!';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _JudulSeksi(
          'Perlu perhatian',
          aksi: d.jumlahResep == 0 ? null : 'Lihat semua',
          onAksi: () => context.go('/resep'),
        ),
        const SizedBox(height: 10),
        if (daftar.isEmpty)
          _KotakInfo(pesanKosong)
        else
          for (final (i, r) in daftar.indexed)
            Padding(
              padding: EdgeInsets.only(top: i == 0 ? 0 : 8),
              child: _BarisResep(r),
            ),
      ],
    );
  }
}

class _BarisResep extends StatelessWidget {
  const _BarisResep(this.r);

  final RingkasanResep r;

  @override
  Widget build(BuildContext context) {
    final (ikon, warna) = ikonKategori(r.kategori);
    final hpp = r.hppPerPorsi == null ? '–' : formatRupiah(r.hppPerPorsi!);
    final jual = r.hargaJual == null ? '–' : formatRupiah(r.hargaJual!);
    return Tekan(
      label: '${r.nama}, ${r.status.label}',
      onTap: () => context.push('/resep/${r.id}'),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: AppColors.card,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(
          children: [
            IconTile(ikon: ikon, warna: warna, ukuran: 46),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    r.nama,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: gayaTeks(weight: FontWeight.w700),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    r.alasan ?? 'HPP $hpp · jual $jual',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: gayaTeks(size: 12, color: AppColors.muted),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            StatusChip(r.status, margin: r.marginAktualPersen),
          ],
        ),
      ),
    );
  }
}

class _BahanNaik extends StatelessWidget {
  const _BahanNaik(this.daftar);

  final List<BahanNaik> daftar;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _JudulSeksi('Harga bahan naik'),
        const SizedBox(height: 10),
        if (daftar.isEmpty)
          const _KotakInfo(
            'Tidak ada bahan yang naik 7 hari terakhir. Habis belanja? '
            'Catat harganya lewat "Update harga".',
          )
        else
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [for (final b in daftar) _ChipNaik(b)],
          ),
      ],
    );
  }
}

class _ChipNaik extends StatelessWidget {
  const _ChipNaik(this.b);

  final BahanNaik b;

  static const _merah = Color(0xFFB42318);

  @override
  Widget build(BuildContext context) {
    final (ikon, warna) = ikonKategori(b.kategori);
    return Tekan(
      label:
          '${b.nama} naik ${formatPersen(b.persenNaik)}, '
          '${formatRupiah(b.hargaLama)} jadi ${formatRupiah(b.hargaBaru)}',
      onTap: () => context.push('/bahan/${b.bahanId}'),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
        decoration: BoxDecoration(
          color: AppColors.card,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(ikon, size: 16, color: warna.ikon),
            const SizedBox(width: 7),
            Text(b.nama, style: gayaTeks(size: 13, weight: FontWeight.w600)),
            const SizedBox(width: 5),
            Text(
              '+${persenBulat(b.persenNaik)}',
              style: gayaTeks(size: 13, weight: FontWeight.w600, color: _merah),
            ),
          ],
        ),
      ),
    );
  }
}

class _KotakInfo extends StatelessWidget {
  const _KotakInfo(this.teks);

  final String teks;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.card.withValues(alpha: 0.85),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Text(teks, style: gayaTeks(size: 13, color: AppColors.muted)),
    );
  }
}

/// Belum ada bahan & resep sama sekali: arahkan ke langkah pertama.
class _Sambutan extends StatelessWidget {
  const _Sambutan();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppColors.lime,
        borderRadius: BorderRadius.circular(26),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const IconTile(
            ikon: LucideIcons.shoppingBasket,
            warna: TileWarna.netral,
            ukuran: 44,
          ),
          const SizedBox(height: 14),
          Text('Selamat datang di Takar!', style: gayaJudul(size: 22)),
          const SizedBox(height: 6),
          Text(
            'Langkah pertama: catat bahan yang paling sering kamu beli beserta '
            'harganya. Setelah itu buat resep pertamamu.',
            style: gayaTeks(size: 14, color: AppColors.limeDeep),
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            height: 58,
            child: FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.ink,
                foregroundColor: AppColors.lime,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20),
                ),
              ),
              onPressed: () => context.push('/bahan/baru'),
              icon: const Icon(LucideIcons.plus),
              label: Text(
                'Tambah bahan pertama',
                style: gayaTeks(weight: FontWeight.w700, color: AppColors.lime),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
