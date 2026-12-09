/// Bahan seperti yang dikirim server (`GET /api/bahan`).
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

  factory Bahan.fromJson(Map<String, dynamic> json) => Bahan(
    id: json['id'] as int,
    nama: json['nama'] as String,
    kategori: json['kategori'] as String,
    hargaBeli: json['harga_beli'] as int,
    jumlahBeli: (json['jumlah_beli'] as num).toDouble(),
    satuanBeli: json['satuan_beli'] as String,
    namaKemasan: json['nama_kemasan'] as String?,
    susutPersen: (json['susut_persen'] as num).toDouble(),
    diperbaruiPada: DateTime.parse(json['diperbarui_pada'] as String),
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
