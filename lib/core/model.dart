// Bentuk data dari server Takar. Semua angka uang = rupiah bulat (int),
// jumlah & persen = double. Tidak ada rumus di sini: hitungan ada di server.

class Satuan {
  const Satuan({
    required this.kode,
    required this.dimensi,
    required this.satuanDasar,
    required this.perkiraan,
  });

  factory Satuan.fromJson(Map<String, dynamic> j) => Satuan(
    kode: j['kode'] as String,
    dimensi: j['dimensi'] as String,
    satuanDasar: j['satuan_dasar'] as String,
    perkiraan: j['perkiraan'] as bool,
  );

  final String kode;

  /// "berat", "volume", atau "jumlah"
  final String dimensi;
  final String satuanDasar;

  /// sdm, sdt, gelas: nilainya perkiraan.
  final bool perkiraan;

  /// "sdm ≈" untuk satuan perkiraan.
  String get label => perkiraan ? '$kode ≈' : kode;
}

class Referensi {
  const Referensi({
    required this.satuan,
    required this.kategoriBahan,
    required this.kategoriResep,
  });

  factory Referensi.fromJson(Map<String, dynamic> j) => Referensi(
    satuan: [
      for (final s in j['satuan'] as List<dynamic>)
        Satuan.fromJson(s as Map<String, dynamic>),
    ],
    kategoriBahan: List<String>.from(j['kategori_bahan'] as List<dynamic>),
    kategoriResep: List<String>.from(j['kategori_resep'] as List<dynamic>),
  );

  final List<Satuan> satuan;
  final List<String> kategoriBahan;
  final List<String> kategoriResep;

  Satuan? cariSatuan(String kode) {
    for (final s in satuan) {
      if (s.kode.toLowerCase() == kode.toLowerCase()) return s;
    }
    return null;
  }

  /// Satuan yang bisa dipakai untuk bahan yang dibeli dalam [kode]
  /// (berat ↔ berat, volume ↔ volume, jumlah ↔ jumlah).
  List<Satuan> satuanSedimensi(String kode) {
    final asal = cariSatuan(kode);
    if (asal == null) return satuan;
    return [
      for (final s in satuan)
        if (s.dimensi == asal.dimensi) s,
    ];
  }
}

class Pengaturan {
  const Pengaturan({
    required this.namaUsaha,
    required this.targetMarginPersen,
    required this.pembulatan,
    required this.biayaTetapBulanan,
    required this.onboardingSelesai,
  });

  factory Pengaturan.fromJson(Map<String, dynamic> j) => Pengaturan(
    namaUsaha: j['nama_usaha'] as String,
    targetMarginPersen: (j['target_margin_persen'] as num).toDouble(),
    pembulatan: j['pembulatan'] as int,
    biayaTetapBulanan: j['biaya_tetap_bulanan'] as int,
    onboardingSelesai: j['onboarding_selesai'] as bool,
  );

  final String namaUsaha;
  final double targetMarginPersen;

  /// 100, 500, atau 1000
  final int pembulatan;
  final int biayaTetapBulanan;
  final bool onboardingSelesai;

  Map<String, dynamic> toJson() => {
    'nama_usaha': namaUsaha,
    'target_margin_persen': targetMarginPersen,
    'pembulatan': pembulatan,
    'biaya_tetap_bulanan': biayaTetapBulanan,
    'onboarding_selesai': onboardingSelesai,
  };

  Pengaturan copyWith({
    String? namaUsaha,
    double? targetMarginPersen,
    int? pembulatan,
    int? biayaTetapBulanan,
    bool? onboardingSelesai,
  }) => Pengaturan(
    namaUsaha: namaUsaha ?? this.namaUsaha,
    targetMarginPersen: targetMarginPersen ?? this.targetMarginPersen,
    pembulatan: pembulatan ?? this.pembulatan,
    biayaTetapBulanan: biayaTetapBulanan ?? this.biayaTetapBulanan,
    onboardingSelesai: onboardingSelesai ?? this.onboardingSelesai,
  );
}

class Bahan {
  const Bahan({
    required this.id,
    required this.nama,
    required this.kategori,
    required this.hargaBeli,
    required this.jumlahBeli,
    required this.satuanBeli,
    required this.namaKemasan,
    required this.susutPersen,
    required this.diperbaruiPada,
  });

  factory Bahan.fromJson(Map<String, dynamic> j) => Bahan(
    id: j['id'] as int,
    nama: j['nama'] as String,
    kategori: j['kategori'] as String,
    hargaBeli: j['harga_beli'] as int,
    jumlahBeli: (j['jumlah_beli'] as num).toDouble(),
    satuanBeli: j['satuan_beli'] as String,
    namaKemasan: j['nama_kemasan'] as String?,
    susutPersen: (j['susut_persen'] as num).toDouble(),
    diperbaruiPada: DateTime.parse(j['diperbarui_pada'] as String),
  );

  final int id;
  final String nama;
  final String kategori;

  /// Harga (rupiah) untuk [jumlahBeli] [satuanBeli].
  final int hargaBeli;
  final double jumlahBeli;
  final String satuanBeli;
  final String? namaKemasan;
  final double susutPersen;
  final DateTime diperbaruiPada;
}

/// Biaya per satuan dasar untuk isian form bahan (`POST /hitung/biaya-bahan`).
class BiayaBahan {
  const BiayaBahan({required this.biayaPerSatuan, required this.satuan});

  factory BiayaBahan.fromJson(Map<String, dynamic> j) => BiayaBahan(
    biayaPerSatuan: (j['biaya_per_satuan'] as num).toDouble(),
    satuan: j['satuan'] as String,
  );

  /// Rupiah per [satuan], sudah dibulatkan server (hanya untuk tampilan).
  final double biayaPerSatuan;

  /// "gram", "ml", atau satuan hitungan seperti "butir".
  final String satuan;
}

/// Isian form bahan yang dikirim ke server.
class InputBahan {
  const InputBahan({
    required this.nama,
    required this.kategori,
    required this.hargaBeli,
    required this.jumlahBeli,
    required this.satuanBeli,
    this.namaKemasan,
    this.susutPersen = 0,
  });

  final String nama;
  final String kategori;
  final int hargaBeli;
  final double jumlahBeli;
  final String satuanBeli;
  final String? namaKemasan;
  final double susutPersen;

  Map<String, dynamic> toJson() => {
    'nama': nama,
    'kategori': kategori,
    'harga_beli': hargaBeli,
    'jumlah_beli': jumlahBeli,
    'satuan_beli': satuanBeli,
    'nama_kemasan': namaKemasan,
    'susut_persen': susutPersen,
  };
}

enum StatusMargin {
  aman('AMAN', 'Aman'),
  tipis('TIPIS', 'Tipis'),
  rugi('RUGI', 'Rugi'),
  belumAdaHarga('BELUM_ADA_HARGA', 'Belum ada harga');

  const StatusMargin(this.kode, this.label);

  final String kode;
  final String label;

  static StatusMargin dariKode(String kode) => values.firstWhere(
    (s) => s.kode == kode,
    orElse: () => StatusMargin.belumAdaHarga,
  );
}

class RingkasanResep {
  const RingkasanResep({
    required this.id,
    required this.nama,
    required this.kategori,
    required this.hasilJumlah,
    required this.hasilSatuan,
    required this.hargaJual,
    required this.hppPerPorsi,
    required this.status,
    required this.marginAktualPersen,
    required this.galat,
    this.alasan,
  });

  factory RingkasanResep.fromJson(Map<String, dynamic> j) => RingkasanResep(
    id: j['id'] as int,
    nama: j['nama'] as String,
    kategori: j['kategori'] as String,
    hasilJumlah: (j['hasil_jumlah'] as num).toDouble(),
    hasilSatuan: j['hasil_satuan'] as String,
    hargaJual: j['harga_jual'] as int?,
    hppPerPorsi: j['hpp_per_porsi'] as int?,
    status: StatusMargin.dariKode(j['status'] as String),
    marginAktualPersen: (j['margin_aktual_persen'] as num?)?.toDouble(),
    galat: j['galat'] as String?,
    alasan: j['alasan'] as String?,
  );

  final int id;
  final String nama;
  final String kategori;
  final double hasilJumlah;
  final String hasilSatuan;
  final int? hargaJual;

  /// null jika HPP gagal dihitung, alasannya di [galat].
  final int? hppPerPorsi;
  final StatusMargin status;

  /// Margin jual langsung; null jika belum ada harga jual.
  final double? marginAktualPersen;
  final String? galat;

  /// Hanya di dashboard "perlu perhatian", mis. "Mentega naik 25%".
  final String? alasan;
}

class ItemResep {
  const ItemResep({
    this.bahanId,
    this.subResepId,
    required this.nama,
    required this.jumlah,
    required this.satuan,
  });

  factory ItemResep.fromJson(Map<String, dynamic> j) => ItemResep(
    bahanId: j['bahan_id'] as int?,
    subResepId: j['sub_resep_id'] as int?,
    nama: j['nama'] as String,
    jumlah: (j['jumlah'] as num).toDouble(),
    satuan: j['satuan'] as String,
  );

  final int? bahanId;
  final int? subResepId;
  final String nama;
  final double jumlah;
  final String satuan;

  Map<String, dynamic> toJson() => {
    'bahan_id': bahanId,
    'sub_resep_id': subResepId,
    'jumlah': jumlah,
    'satuan': satuan,
  };
}

enum BasisBiaya {
  perBatch('PER_BATCH', 'Per batch'),
  perPorsi('PER_PORSI', 'Per porsi');

  const BasisBiaya(this.kode, this.label);

  final String kode;
  final String label;

  static BasisBiaya dariKode(String kode) =>
      kode == perPorsi.kode ? perPorsi : perBatch;
}

class BiayaLain {
  const BiayaLain({
    required this.nama,
    required this.nominal,
    required this.basis,
  });

  factory BiayaLain.fromJson(Map<String, dynamic> j) => BiayaLain(
    nama: j['nama'] as String,
    nominal: j['nominal'] as int,
    basis: BasisBiaya.dariKode(j['basis'] as String),
  );

  final String nama;
  final int nominal;
  final BasisBiaya basis;

  Map<String, dynamic> toJson() => {
    'nama': nama,
    'nominal': nominal,
    'basis': basis.kode,
  };
}

class Resep {
  const Resep({
    required this.id,
    required this.nama,
    required this.kategori,
    required this.hasilJumlah,
    required this.hasilSatuan,
    required this.hargaJual,
    required this.catatan,
    required this.item,
    required this.biayaLain,
  });

  factory Resep.fromJson(Map<String, dynamic> j) => Resep(
    id: j['id'] as int,
    nama: j['nama'] as String,
    kategori: j['kategori'] as String,
    hasilJumlah: (j['hasil_jumlah'] as num).toDouble(),
    hasilSatuan: j['hasil_satuan'] as String,
    hargaJual: j['harga_jual'] as int?,
    catatan: j['catatan'] as String?,
    item: [
      for (final i in j['item'] as List<dynamic>)
        ItemResep.fromJson(i as Map<String, dynamic>),
    ],
    biayaLain: [
      for (final b in j['biaya_lain'] as List<dynamic>)
        BiayaLain.fromJson(b as Map<String, dynamic>),
    ],
  );

  final int id;
  final String nama;
  final String kategori;
  final double hasilJumlah;
  final String hasilSatuan;
  final int? hargaJual;
  final String? catatan;
  final List<ItemResep> item;
  final List<BiayaLain> biayaLain;
}

/// Isian editor resep yang dikirim ke server (simpan atau hitung draf).
class InputResep {
  const InputResep({
    required this.nama,
    required this.kategori,
    required this.hasilJumlah,
    required this.hasilSatuan,
    this.hargaJual,
    this.catatan,
    this.item = const [],
    this.biayaLain = const [],
  });

  final String nama;
  final String kategori;
  final double hasilJumlah;
  final String hasilSatuan;
  final int? hargaJual;
  final String? catatan;
  final List<ItemResep> item;
  final List<BiayaLain> biayaLain;

  Map<String, dynamic> toJson() => {
    'nama': nama,
    'kategori': kategori,
    'hasil_jumlah': hasilJumlah,
    'hasil_satuan': hasilSatuan,
    'harga_jual': hargaJual,
    'catatan': catatan,
    'item': [for (final i in item) i.toJson()],
    'biaya_lain': [for (final b in biayaLain) b.toJson()],
  };
}

enum JenisKomponen {
  bahan('BAHAN'),
  subResep('SUB_RESEP'),
  biayaPerBatch('BIAYA_PER_BATCH'),
  biayaPerPorsi('BIAYA_PER_PORSI');

  const JenisKomponen(this.kode);

  final String kode;

  static JenisKomponen dariKode(String kode) =>
      values.firstWhere((j) => j.kode == kode, orElse: () => bahan);
}

class KomponenBiaya {
  const KomponenBiaya({
    required this.nama,
    required this.jenis,
    required this.biaya,
    required this.perPorsi,
    required this.persenHpp,
  });

  factory KomponenBiaya.fromJson(Map<String, dynamic> j) => KomponenBiaya(
    nama: j['nama'] as String,
    jenis: JenisKomponen.dariKode(j['jenis'] as String),
    biaya: j['biaya'] as int,
    perPorsi: j['per_porsi'] as int,
    persenHpp: (j['persen_hpp'] as num).toDouble(),
  );

  final String nama;
  final JenisKomponen jenis;

  /// Per batch, kecuali biaya per porsi.
  final int biaya;
  final int perPorsi;
  final double persenHpp;
}

class RincianHpp {
  const RincianHpp({
    required this.totalBahan,
    required this.biayaPerBatch,
    required this.biayaPerPorsi,
    required this.hppBatch,
    required this.hppPerPorsi,
    required this.komponen,
    this.status,
    this.marginAktualPersen,
  });

  factory RincianHpp.fromJson(Map<String, dynamic> j) => RincianHpp(
    totalBahan: j['total_bahan'] as int,
    biayaPerBatch: j['biaya_per_batch'] as int,
    biayaPerPorsi: j['biaya_per_porsi'] as int,
    hppBatch: j['hpp_batch'] as int,
    hppPerPorsi: j['hpp_per_porsi'] as int,
    komponen: [
      for (final k in j['komponen'] as List<dynamic>)
        KomponenBiaya.fromJson(k as Map<String, dynamic>),
    ],
    status: j['status'] == null
        ? null
        : StatusMargin.dariKode(j['status'] as String),
    marginAktualPersen: (j['margin_aktual_persen'] as num?)?.toDouble(),
  );

  final int totalBahan;
  final int biayaPerBatch;
  final int biayaPerPorsi;
  final int hppBatch;
  final int hppPerPorsi;
  final List<KomponenBiaya> komponen;

  /// Hanya dari HPP draf: status margin jual langsung untuk harga jual isian.
  final StatusMargin? status;
  final double? marginAktualPersen;
}

// ---------- Fase 4: harga jual, channel, dashboard, update harga ----------

class Channel {
  const Channel({
    required this.id,
    required this.nama,
    required this.komisiPersen,
    required this.bawaan,
  });

  factory Channel.fromJson(Map<String, dynamic> j) => Channel(
    id: j['id'] as int,
    nama: j['nama'] as String,
    komisiPersen: (j['komisi_persen'] as num).toDouble(),
    bawaan: j['bawaan'] as bool,
  );

  final int id;
  final String nama;
  final double komisiPersen;

  /// "Jual langsung": tidak bisa dihapus.
  final bool bawaan;
}

class AnalisisHarga {
  const AnalisisHarga({
    required this.potonganKomisi,
    required this.untungPerPorsi,
    required this.marginAktualPersen,
    required this.foodCostPersen,
  });

  factory AnalisisHarga.fromJson(Map<String, dynamic> j) => AnalisisHarga(
    potonganKomisi: j['potongan_komisi'] as int,
    untungPerPorsi: j['untung_per_porsi'] as int,
    marginAktualPersen: (j['margin_aktual_persen'] as num).toDouble(),
    foodCostPersen: (j['food_cost_persen'] as num).toDouble(),
  );

  final int potonganKomisi;
  final int untungPerPorsi;
  final double marginAktualPersen;
  final double foodCostPersen;
}

class HargaChannel {
  const HargaChannel({
    required this.id,
    required this.nama,
    required this.komisiPersen,
    required this.bawaan,
    required this.hargaSaran,
    required this.untungPerPorsi,
    required this.galat,
  });

  factory HargaChannel.fromJson(Map<String, dynamic> j) => HargaChannel(
    id: j['id'] as int,
    nama: j['nama'] as String,
    komisiPersen: (j['komisi_persen'] as num).toDouble(),
    bawaan: j['bawaan'] as bool,
    hargaSaran: j['harga_saran'] as int?,
    untungPerPorsi: j['untung_per_porsi'] as int?,
    galat: j['galat'] as String?,
  );

  final int id;
  final String nama;
  final double komisiPersen;
  final bool bawaan;

  /// null jika tidak bisa dihitung, alasannya di [galat].
  final int? hargaSaran;
  final int? untungPerPorsi;
  final String? galat;
}

class HargaResep {
  const HargaResep({
    required this.resepId,
    required this.nama,
    required this.hasilJumlah,
    required this.hasilSatuan,
    required this.hppPerPorsi,
    required this.targetMarginPersen,
    required this.pembulatan,
    required this.hargaJual,
    required this.hargaJualTersimpan,
    required this.analisis,
    required this.status,
    required this.channel,
  });

  factory HargaResep.fromJson(Map<String, dynamic> j) => HargaResep(
    resepId: j['resep_id'] as int,
    nama: j['nama'] as String,
    hasilJumlah: (j['hasil_jumlah'] as num).toDouble(),
    hasilSatuan: j['hasil_satuan'] as String,
    hppPerPorsi: j['hpp_per_porsi'] as int,
    targetMarginPersen: (j['target_margin_persen'] as num).toDouble(),
    pembulatan: j['pembulatan'] as int,
    hargaJual: j['harga_jual'] as int?,
    hargaJualTersimpan: j['harga_jual_tersimpan'] as int?,
    analisis: j['analisis'] == null
        ? null
        : AnalisisHarga.fromJson(j['analisis'] as Map<String, dynamic>),
    status: StatusMargin.dariKode(j['status'] as String),
    channel: [
      for (final c in j['channel'] as List<dynamic>)
        HargaChannel.fromJson(c as Map<String, dynamic>),
    ],
  );

  final int resepId;
  final String nama;
  final double hasilJumlah;
  final String hasilSatuan;
  final int hppPerPorsi;
  final double targetMarginPersen;
  final int pembulatan;

  /// Harga yang dianalisis (pratinjau atau yang tersimpan).
  final int? hargaJual;
  final int? hargaJualTersimpan;
  final AnalisisHarga? analisis;
  final StatusMargin status;
  final List<HargaChannel> channel;
}

class BahanNaik {
  const BahanNaik({
    required this.bahanId,
    required this.nama,
    required this.kategori,
    required this.hargaLama,
    required this.hargaBaru,
    required this.jumlahBeli,
    required this.satuanBeli,
    required this.persenNaik,
  });

  factory BahanNaik.fromJson(Map<String, dynamic> j) => BahanNaik(
    bahanId: j['bahan_id'] as int,
    nama: j['nama'] as String,
    kategori: j['kategori'] as String,
    hargaLama: j['harga_lama'] as int,
    hargaBaru: j['harga_baru'] as int,
    jumlahBeli: (j['jumlah_beli'] as num).toDouble(),
    satuanBeli: j['satuan_beli'] as String,
    persenNaik: (j['persen_naik'] as num).toDouble(),
  );

  final int bahanId;
  final String nama;
  final String kategori;
  final int hargaLama;
  final int hargaBaru;
  final double jumlahBeli;
  final String satuanBeli;
  final double persenNaik;
}

class Dashboard {
  const Dashboard({
    required this.namaUsaha,
    required this.jumlahBahan,
    required this.jumlahResep,
    required this.jumlahAman,
    required this.jumlahTipis,
    required this.jumlahRugi,
    required this.jumlahBelumAdaHarga,
    required this.targetMarginPersen,
    required this.marginRataRataPersen,
    required this.contohMargin,
    required this.perluPerhatian,
    required this.bahanNaik,
  });

  factory Dashboard.fromJson(Map<String, dynamic> j) => Dashboard(
    namaUsaha: j['nama_usaha'] as String,
    jumlahBahan: j['jumlah_bahan'] as int,
    jumlahResep: j['jumlah_resep'] as int,
    jumlahAman: j['jumlah_aman'] as int,
    jumlahTipis: j['jumlah_tipis'] as int,
    jumlahRugi: j['jumlah_rugi'] as int,
    jumlahBelumAdaHarga: j['jumlah_belum_ada_harga'] as int,
    targetMarginPersen: (j['target_margin_persen'] as num).toDouble(),
    marginRataRataPersen: (j['margin_rata_rata_persen'] as num?)?.toDouble(),
    contohMargin: [
      for (final m in j['contoh_margin'] as List<dynamic>)
        (m as num).toDouble(),
    ],
    perluPerhatian: [
      for (final r in j['perlu_perhatian'] as List<dynamic>)
        RingkasanResep.fromJson(r as Map<String, dynamic>),
    ],
    bahanNaik: [
      for (final b in j['bahan_naik'] as List<dynamic>)
        BahanNaik.fromJson(b as Map<String, dynamic>),
    ],
  );

  final String namaUsaha;
  final int jumlahBahan;
  final int jumlahResep;
  final int jumlahAman;
  final int jumlahTipis;
  final int jumlahRugi;
  final int jumlahBelumAdaHarga;
  final double targetMarginPersen;

  /// null jika belum ada resep yang punya harga jual.
  final double? marginRataRataPersen;

  /// Maks. 5 margin resep, urut naik, untuk grafik batang kecil.
  final List<double> contohMargin;
  final List<RingkasanResep> perluPerhatian;
  final List<BahanNaik> bahanNaik;
}

class DampakResep {
  const DampakResep({
    required this.resepId,
    required this.nama,
    this.kategori = '',
    required this.hppLama,
    required this.hppBaru,
    required this.marginLama,
    required this.marginBaru,
    required this.statusLama,
    required this.statusBaru,
  });

  factory DampakResep.fromJson(Map<String, dynamic> j) => DampakResep(
    resepId: j['resep_id'] as int,
    nama: j['nama'] as String,
    kategori: j['kategori'] as String? ?? '',
    hppLama: j['hpp_lama'] as int,
    hppBaru: j['hpp_baru'] as int,
    marginLama: (j['margin_lama'] as num?)?.toDouble(),
    marginBaru: (j['margin_baru'] as num?)?.toDouble(),
    statusLama: StatusMargin.dariKode(j['status_lama'] as String),
    statusBaru: StatusMargin.dariKode(j['status_baru'] as String),
  );

  final int resepId;
  final String nama;
  final String kategori;
  final int hppLama;
  final int hppBaru;
  final double? marginLama;
  final double? marginBaru;
  final StatusMargin statusLama;
  final StatusMargin statusBaru;

  bool get statusBerubah => statusLama != statusBaru;
}

class HasilHargaMassal {
  const HasilHargaMassal({required this.jumlahDiubah, required this.resep});

  factory HasilHargaMassal.fromJson(Map<String, dynamic> j) => HasilHargaMassal(
    jumlahDiubah: j['jumlah_diubah'] as int,
    resep: [
      for (final r in j['resep'] as List<dynamic>)
        DampakResep.fromJson(r as Map<String, dynamic>),
    ],
  );

  final int jumlahDiubah;
  final List<DampakResep> resep;
}

enum StatusBep {
  balikModal,

  /// Harga jual ≤ HPP: tidak akan balik modal.
  tidakBalikModal,
  belumAdaHarga;

  static StatusBep dariKode(String kode) => switch (kode) {
    'BALIK_MODAL' => balikModal,
    'TIDAK_BALIK_MODAL' => tidakBalikModal,
    _ => belumAdaHarga,
  };
}

/// Hasil hitung balik modal (BEP) satu resep. Semua angka dari server.
class Bep {
  const Bep({
    required this.resepId,
    required this.nama,
    required this.kategori,
    required this.hasilSatuan,
    required this.hppPerPorsi,
    required this.hargaJual,
    required this.biayaTetapBulanan,
    required this.hariBuka,
    required this.status,
    required this.kontribusiPerPorsi,
    required this.porsiPerBulan,
    required this.porsiPerHari,
    required this.omzetPerBulan,
  });

  factory Bep.fromJson(Map<String, dynamic> j) => Bep(
    resepId: j['resep_id'] as int,
    nama: j['nama'] as String,
    kategori: j['kategori'] as String,
    hasilSatuan: j['hasil_satuan'] as String,
    hppPerPorsi: j['hpp_per_porsi'] as int,
    hargaJual: j['harga_jual'] as int?,
    biayaTetapBulanan: j['biaya_tetap_bulanan'] as int,
    hariBuka: j['hari_buka'] as int,
    status: StatusBep.dariKode(j['status'] as String),
    kontribusiPerPorsi: j['kontribusi_per_porsi'] as int?,
    porsiPerBulan: j['porsi_per_bulan'] as int?,
    porsiPerHari: j['porsi_per_hari'] as int?,
    omzetPerBulan: j['omzet_per_bulan'] as int?,
  );

  final int resepId;
  final String nama;
  final String kategori;
  final String hasilSatuan;
  final int hppPerPorsi;
  final int? hargaJual;
  final int biayaTetapBulanan;
  final int hariBuka;
  final StatusBep status;
  final int? kontribusiPerPorsi;
  final int? porsiPerBulan;
  final int? porsiPerHari;
  final int? omzetPerBulan;
}

/// Hasil simulasi perubahan harga satu bahan. Tidak mengubah data.
class Simulasi {
  const Simulasi({
    required this.bahan,
    required this.persen,
    required this.hargaBaru,
    required this.resep,
  });

  factory Simulasi.fromJson(Map<String, dynamic> j) => Simulasi(
    bahan: Bahan.fromJson(j['bahan'] as Map<String, dynamic>),
    persen: (j['persen'] as num).toDouble(),
    hargaBaru: j['harga_baru'] as int,
    resep: [
      for (final r in j['resep'] as List<dynamic>)
        DampakResep.fromJson(r as Map<String, dynamic>),
    ],
  );

  final Bahan bahan;
  final double persen;

  /// Harga beli baru untuk [Bahan.jumlahBeli] [Bahan.satuanBeli] yang sama.
  final int hargaBaru;
  final List<DampakResep> resep;
}

/// Jumlah data yang dipulihkan dari berkas cadangan.
class HasilPulih {
  const HasilPulih({
    required this.bahan,
    required this.resep,
    required this.channel,
  });

  factory HasilPulih.fromJson(Map<String, dynamic> j) => HasilPulih(
    bahan: j['bahan'] as int,
    resep: j['resep'] as int,
    channel: j['channel'] as int,
  );

  final int bahan;
  final int resep;
  final int channel;
}

/// Akun yang sedang masuk & status paketnya (`GET /api/akun`).
class Akun {
  const Akun({
    required this.email,
    required this.namaUsaha,
    required this.pro,
    required this.proSampai,
    required this.jumlahResep,
    required this.batasResep,
    required this.hariRiwayat,
    required this.idTagihan,
    this.emailTerverifikasi = true,
    this.admin = false,
  });

  final String email;
  final String namaUsaha;
  final bool pro;
  final DateTime? proSampai;
  final int jumlahResep;

  /// `null` = tanpa batas (Pro).
  final int? batasResep;

  /// `null` = riwayat harga lengkap (Pro).
  final int? hariRiwayat;

  /// Diberikan ke Google Play sebagai `obfuscatedAccountId` saat membeli.
  final String idTagihan;

  /// Email sudah diverifikasi lewat kode (dipakai untuk memulihkan akun).
  final bool emailTerverifikasi;

  /// Boleh membuka halaman admin.
  final bool admin;

  /// Masih boleh menambah resep?
  bool get bisaTambahResep => batasResep == null || jumlahResep < batasResep!;

  factory Akun.fromJson(Map<String, dynamic> j) => Akun(
    email: j['email'] as String,
    namaUsaha: j['nama_usaha'] as String? ?? '',
    pro: j['pro'] as bool,
    proSampai: j['pro_sampai'] == null
        ? null
        : DateTime.parse(j['pro_sampai'] as String),
    jumlahResep: (j['jumlah_resep'] as num).toInt(),
    batasResep: (j['batas_resep'] as num?)?.toInt(),
    hariRiwayat: (j['hari_riwayat'] as num?)?.toInt(),
    idTagihan: j['id_tagihan'] as String,
    // Server lama belum punya kolom ini: jangan tampilkan ajakan verifikasi.
    emailTerverifikasi: j['email_terverifikasi'] as bool? ?? true,
    admin: j['admin'] as bool? ?? false,
  );
}

/// Hasil daftar / masuk: token sesi + data akun.
class HasilMasuk {
  const HasilMasuk({required this.token, required this.akun});

  final String token;
  final Akun akun;

  factory HasilMasuk.fromJson(Map<String, dynamic> j) => HasilMasuk(
    token: j['token'] as String,
    akun: Akun.fromJson(j['akun'] as Map<String, dynamic>),
  );
}

DateTime? _waktuOpsi(Object? v) =>
    v == null ? null : DateTime.parse(v as String);

/// Angka ringkas di halaman admin.
class RingkasanAdmin {
  const RingkasanAdmin({
    required this.jumlahPengguna,
    required this.baru7Hari,
    required this.proAktif,
    required this.terverifikasi,
    required this.galatApp24Jam,
    required this.galatServer24Jam,
  });

  final int jumlahPengguna;
  final int baru7Hari;
  final int proAktif;
  final int terverifikasi;
  final int galatApp24Jam;
  final int galatServer24Jam;

  factory RingkasanAdmin.fromJson(Map<String, dynamic> j) => RingkasanAdmin(
    jumlahPengguna: (j['jumlah_pengguna'] as num).toInt(),
    baru7Hari: (j['baru_7_hari'] as num).toInt(),
    proAktif: (j['pro_aktif'] as num).toInt(),
    terverifikasi: (j['terverifikasi'] as num).toInt(),
    galatApp24Jam: (j['galat_app_24_jam'] as num).toInt(),
    galatServer24Jam: (j['galat_server_24_jam'] as num).toInt(),
  );
}

/// Satu baris daftar pengguna di halaman admin.
class PenggunaAdmin {
  const PenggunaAdmin({
    required this.id,
    required this.email,
    required this.namaUsaha,
    required this.dibuatPada,
    required this.terakhirMasuk,
    required this.proSampai,
    required this.pro,
    required this.emailTerverifikasi,
    required this.admin,
    required this.jumlahResep,
    required this.jumlahBahan,
  });

  final int id;
  final String email;
  final String namaUsaha;
  final DateTime dibuatPada;
  final DateTime? terakhirMasuk;
  final DateTime? proSampai;
  final bool pro;
  final bool emailTerverifikasi;
  final bool admin;
  final int jumlahResep;
  final int jumlahBahan;

  factory PenggunaAdmin.fromJson(Map<String, dynamic> j) => PenggunaAdmin(
    id: (j['id'] as num).toInt(),
    email: j['email'] as String,
    namaUsaha: j['nama_usaha'] as String? ?? '',
    dibuatPada: DateTime.parse(j['dibuat_pada'] as String),
    terakhirMasuk: _waktuOpsi(j['terakhir_masuk']),
    proSampai: _waktuOpsi(j['pro_sampai']),
    pro: j['pro'] as bool,
    emailTerverifikasi: j['email_terverifikasi'] as bool,
    admin: j['admin'] as bool,
    jumlahResep: (j['jumlah_resep'] as num).toInt(),
    jumlahBahan: (j['jumlah_bahan'] as num).toInt(),
  );
}

/// Laporan crash aplikasi (`APP`) atau galat 5xx server (`SERVER`).
class LaporanGalat {
  const LaporanGalat({
    required this.id,
    required this.sumber,
    required this.pesan,
    required this.rincian,
    required this.lokasi,
    required this.versiApp,
    required this.platform,
    required this.email,
    required this.dibuatPada,
  });

  final int id;
  final String sumber;
  final String pesan;
  final String? rincian;
  final String? lokasi;
  final String? versiApp;
  final String? platform;
  final String? email;
  final DateTime dibuatPada;

  bool get dariServer => sumber == 'SERVER';

  factory LaporanGalat.fromJson(Map<String, dynamic> j) => LaporanGalat(
    id: (j['id'] as num).toInt(),
    sumber: j['sumber'] as String,
    pesan: j['pesan'] as String,
    rincian: j['rincian'] as String?,
    lokasi: j['lokasi'] as String?,
    versiApp: j['versi_app'] as String?,
    platform: j['platform'] as String?,
    email: j['email'] as String?,
    dibuatPada: DateTime.parse(j['dibuat_pada'] as String),
  );
}

/// Jejak satu tindakan admin.
class LogAdmin {
  const LogAdmin({
    required this.id,
    required this.admin,
    required this.aksi,
    required this.targetEmail,
    required this.rincian,
    required this.dibuatPada,
  });

  final int id;
  final String? admin;
  final String aksi;
  final String targetEmail;
  final String rincian;
  final DateTime dibuatPada;

  factory LogAdmin.fromJson(Map<String, dynamic> j) => LogAdmin(
    id: (j['id'] as num).toInt(),
    admin: j['admin'] as String?,
    aksi: j['aksi'] as String,
    targetEmail: j['target_email'] as String,
    rincian: j['rincian'] as String? ?? '',
    dibuatPada: DateTime.parse(j['dibuat_pada'] as String),
  );
}
