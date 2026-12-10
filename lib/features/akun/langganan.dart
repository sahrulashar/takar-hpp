import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:in_app_purchase/in_app_purchase.dart';

import '../../core/api_client.dart';
import '../../core/sesi.dart';
import '../../core/takar_repo.dart';

/// Id produk langganan di Play Console. Bisa diganti saat build:
/// `--dart-define=PRODUK_PRO=takar_pro`
const idProdukPro = String.fromEnvironment(
  'PRODUK_PRO',
  defaultValue: 'takar_pro',
);

/// Produk langganan yang bisa dibeli (harga sudah diformat oleh Google Play).
class ProdukPro {
  const ProdukPro({required this.id, required this.harga, this.asli});

  final String id;
  final String harga;
  final Object? asli;
}

enum StatusBeli { menunggu, berhasil, gagal, batal }

/// Satu kabar pembelian dari Google Play.
class PembelianMasuk {
  const PembelianMasuk({
    required this.produkId,
    required this.token,
    required this.status,
    this.pesan,
    this.perluDiselesaikan = false,
    this.asli,
  });

  final String produkId;

  /// Token pembelian; dikirim ke server untuk diperiksa langsung ke Google.
  final String token;
  final StatusBeli status;
  final String? pesan;
  final bool perluDiselesaikan;
  final Object? asli;
}

/// Toko langganan. Di HP: Google Play Billing. Di test: tiruan.
abstract class TokoLangganan {
  Stream<List<PembelianMasuk>> get pembelian;

  /// `null` jika toko tidak tersedia atau produk belum ada di Play Console.
  Future<ProdukPro?> cariProduk(String id);

  /// [idTagihan] diteruskan ke Google sebagai `obfuscatedAccountId`, sehingga server
  /// bisa memastikan pembelian ini milik akun yang sedang masuk.
  Future<void> beli(ProdukPro produk, String idTagihan);

  Future<void> pulihkan(String idTagihan);

  Future<void> selesaikan(PembelianMasuk p);
}

class TokoGooglePlay implements TokoLangganan {
  TokoGooglePlay([InAppPurchase? iap]) : _iap = iap ?? InAppPurchase.instance;

  final InAppPurchase _iap;

  static StatusBeli _status(PurchaseStatus s) => switch (s) {
    PurchaseStatus.pending => StatusBeli.menunggu,
    PurchaseStatus.purchased || PurchaseStatus.restored => StatusBeli.berhasil,
    PurchaseStatus.error => StatusBeli.gagal,
    PurchaseStatus.canceled => StatusBeli.batal,
  };

  @override
  Stream<List<PembelianMasuk>> get pembelian => _iap.purchaseStream.map(
    (daftar) => [
      for (final p in daftar)
        PembelianMasuk(
          produkId: p.productID,
          token: p.verificationData.serverVerificationData,
          status: _status(p.status),
          pesan: p.error?.message,
          perluDiselesaikan: p.pendingCompletePurchase,
          asli: p,
        ),
    ],
  );

  @override
  Future<ProdukPro?> cariProduk(String id) async {
    if (!await _iap.isAvailable()) return null;
    final hasil = await _iap.queryProductDetails({id});
    if (hasil.productDetails.isEmpty) return null;
    final p = hasil.productDetails.first;
    return ProdukPro(id: p.id, harga: p.price, asli: p);
  }

  @override
  Future<void> beli(ProdukPro produk, String idTagihan) async {
    await _iap.buyNonConsumable(
      purchaseParam: PurchaseParam(
        productDetails: produk.asli! as ProductDetails,
        applicationUserName: idTagihan,
      ),
    );
  }

  @override
  Future<void> pulihkan(String idTagihan) =>
      _iap.restorePurchases(applicationUserName: idTagihan);

  @override
  Future<void> selesaikan(PembelianMasuk p) async {
    final asli = p.asli;
    if (asli is PurchaseDetails) await _iap.completePurchase(asli);
  }
}

final tokoLanggananProvider = Provider<TokoLangganan>(
  (ref) => TokoGooglePlay(),
);

/// Harga langganan Pro dari Google Play (`null` = belum tersedia di HP ini).
final produkProProvider = FutureProvider.autoDispose<ProdukPro?>((ref) async {
  try {
    return await ref.watch(tokoLanggananProvider).cariProduk(idProdukPro);
  } on Exception {
    return null;
  }
});

class KeadaanLangganan {
  const KeadaanLangganan({
    this.memproses = false,
    this.pesan,
    this.galat = false,
  });

  final bool memproses;
  final String? pesan;
  final bool galat;
}

/// Mendengarkan pembelian dari Google Play sepanjang aplikasi hidup, lalu
/// memverifikasinya ke server. Pro hanya aktif setelah SERVER memastikannya ke Google.
final pengelolaLanggananProvider =
    NotifierProvider<PengelolaLangganan, KeadaanLangganan>(
      PengelolaLangganan.new,
    );

class PengelolaLangganan extends Notifier<KeadaanLangganan> {
  /// Id tagihan yang sudah dicari pembelian lamanya diam-diam (sekali per aplikasi dibuka).
  String? _dipulihkanUntuk;

  /// Sedang memulihkan diam-diam: penolakan server tidak ditampilkan sebagai galat
  /// (mis. langganan milik akun Takar lain di akun Google yang sama).
  bool _diam = false;

  @override
  KeadaanLangganan build() {
    final langganan = ref
        .watch(tokoLanggananProvider)
        .pembelian
        .listen(_tangani, onError: (_) {});
    ref.onDispose(langganan.cancel);
    return const KeadaanLangganan();
  }

  Future<void> _tangani(List<PembelianMasuk> daftar) async {
    for (final p in daftar) {
      await _satu(p);
    }
  }

  Future<void> _satu(PembelianMasuk p) async {
    final toko = ref.read(tokoLanggananProvider);
    switch (p.status) {
      case StatusBeli.menunggu:
        state = const KeadaanLangganan(
          memproses: true,
          pesan: 'Menunggu pembayaran selesai...',
        );
      case StatusBeli.batal:
        state = const KeadaanLangganan();
        if (p.perluDiselesaikan) await toko.selesaikan(p);
      case StatusBeli.gagal:
        state = KeadaanLangganan(
          pesan: p.pesan ?? 'Pembayaran gagal. Coba lagi.',
          galat: true,
        );
        if (p.perluDiselesaikan) await toko.selesaikan(p);
      case StatusBeli.berhasil:
        if (p.produkId != idProdukPro) return;
        // Belum masuk: biarkan, Google Play akan mengirim ulang saat aplikasi dibuka lagi.
        if (ref.read(sesiProvider) == null) return;
        state = const KeadaanLangganan(
          memproses: true,
          pesan: 'Memeriksa pembelian...',
        );
        try {
          await ref.read(repoProvider).verifikasiLangganan(p.produkId, p.token);
          ref.invalidate(akunProvider);
          if (p.perluDiselesaikan) await toko.selesaikan(p);
          state = const KeadaanLangganan(
            pesan: 'Takar Pro aktif. Terima kasih!',
          );
        } on ApiException catch (e) {
          // Tidak diselesaikan: pembelian yang tidak sah tidak di-acknowledge
          // (Google mengembalikan dananya), gangguan jaringan dicoba lagi nanti.
          state = _diam
              ? const KeadaanLangganan()
              : KeadaanLangganan(pesan: e.pesan, galat: true);
        }
    }
  }

  /// Ambil pembelian yang selesai saat aplikasi tertutup (mis. bayar tertunda di
  /// minimarket) lalu verifikasi ke server. Dipanggil sekali saat akun gratis termuat.
  /// Cadangan untuk notifikasi Google Play di server (RTDN).
  Future<void> pulihkanDiam(String idTagihan) async {
    if (_dipulihkanUntuk == idTagihan) return;
    _dipulihkanUntuk = idTagihan;
    _diam = true;
    try {
      await ref.read(tokoLanggananProvider).pulihkan(idTagihan);
    } on Exception {
      // Google Play tidak tersedia (mis. APK di luar Play Store): abaikan.
    }
  }

  Future<void> beli(ProdukPro produk) async {
    _diam = false;
    final akun = await ref.read(akunProvider.future);
    state = const KeadaanLangganan(memproses: true);
    try {
      await ref.read(tokoLanggananProvider).beli(produk, akun.idTagihan);
    } on Exception {
      state = const KeadaanLangganan(
        pesan: 'Tidak bisa membuka Google Play. Coba lagi.',
        galat: true,
      );
    }
  }

  Future<void> pulihkan() async {
    _diam = false;
    final akun = await ref.read(akunProvider.future);
    state = const KeadaanLangganan(
      memproses: true,
      pesan: 'Mencari pembelian sebelumnya...',
    );
    try {
      await ref.read(tokoLanggananProvider).pulihkan(akun.idTagihan);
      // Jika ada, hasilnya datang lewat aliran pembelian.
      state = const KeadaanLangganan(
        pesan:
            'Selesai. Jika ada langganan aktif, Pro akan aktif sebentar lagi.',
      );
    } on Exception {
      state = const KeadaanLangganan(
        pesan: 'Google Play tidak tersedia di HP ini.',
        galat: true,
      );
    }
  }
}
