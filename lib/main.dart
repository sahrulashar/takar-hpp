import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';

import 'app/router.dart';
import 'app/theme.dart';
import 'core/alamat_server.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('id_ID');
  final alamat = await bacaAlamatTersimpan();
  runApp(
    // Tanpa coba-ulang otomatis: error koneksi langsung ditampilkan
    // dengan tombol "Coba lagi".
    ProviderScope(
      retry: (_, _) => null,
      overrides: [alamatAwalProvider.overrideWithValue(alamat)],
      child: const TakarApp(),
    ),
  );
}

class TakarApp extends StatelessWidget {
  const TakarApp({super.key});

  @override
  Widget build(BuildContext context) {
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
