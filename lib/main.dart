import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';

import 'app/router.dart';
import 'app/theme.dart';
import 'core/alamat_server.dart';
import 'core/pelapor_galat.dart';
import 'core/sesi.dart';
import 'core/takar_repo.dart';
import 'features/akun/langganan.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Crash yang tidak tertangkap dikirim ke server (lihat halaman admin).
  pelaporGalat.pasang();
  await initializeDateFormatting('id_ID');
  final alamat = await bacaAlamatTersimpan();
  final token = await const PenyimpanTokenAman().baca();
  runApp(
    // Tanpa coba-ulang otomatis: error koneksi langsung ditampilkan
    // dengan tombol "Coba lagi".
    ProviderScope(
      retry: (_, _) => null,
      overrides: [
        alamatAwalProvider.overrideWithValue(alamat),
        tokenAwalProvider.overrideWithValue(token),
      ],
      child: const TakarApp(),
    ),
  );
}

class TakarApp extends ConsumerWidget {
  const TakarApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Dengarkan pembelian Google Play sejak aplikasi dibuka (termasuk yang tertunda).
    ref.listen(pengelolaLanggananProvider, (_, _) {});
    // Akun gratis: cari pembelian yang selesai saat aplikasi tertutup.
    if (ref.watch(sesiProvider) != null) {
      ref.listen(akunProvider, (_, baru) {
        final akun = baru.value;
        if (akun != null && !akun.pro) {
          ref
              .read(pengelolaLanggananProvider.notifier)
              .pulihkanDiam(akun.idTagihan);
        }
      });
    }
    final router = ref.watch(routerProvider);
    // Laporan galat memakai alamat server, token, & halaman yang sedang dibuka.
    pelaporGalat
      ..alamat = (() => ref.read(alamatServerProvider))
      ..token = (() => ref.read(sesiProvider))
      ..lokasi = (() => router.routerDelegate.currentConfiguration.uri.path);
    return MaterialApp.router(
      title: 'Takar',
      theme: buatTema(),
      routerConfig: router,
      locale: const Locale('id', 'ID'),
      supportedLocales: const [Locale('id', 'ID')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      debugShowCheckedModeBanner: false,
    );
  }
}
