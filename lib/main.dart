import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';

import 'app/router.dart';
import 'app/theme.dart';
import 'core/alamat_server.dart';
import 'core/sesi.dart';
import 'features/akun/langganan.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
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
    return MaterialApp.router(
      title: 'Takar',
      theme: buatTema(),
      routerConfig: ref.watch(routerProvider),
      locale: const Locale('id', 'ID'),
      supportedLocales: const [Locale('id', 'ID')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      debugShowCheckedModeBanner: false,
    );
  }
}
