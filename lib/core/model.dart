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
    bool? onboardingSelesai,
  }) => Pengaturan(
    namaUsaha: namaUsaha ?? this.namaUsaha,
    targetMarginPersen: targetMarginPersen ?? this.targetMarginPersen,
    pembulatan: pembulatan ?? this.pembulatan,
    biayaTetapBulanan: biayaTetapBulanan,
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
    required this.galat,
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
    galat: j['galat'] as String?,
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
  final String? galat;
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
  );

  final int totalBahan;
  final int biayaPerBatch;
  final int biayaPerPorsi;
  final int hppBatch;
  final int hppPerPorsi;
  final List<KomponenBiaya> komponen;
}
