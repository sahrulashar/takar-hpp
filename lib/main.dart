import 'package:material_ui/material_ui.dart';
import 'package:takar/src/rust/api/simple.dart';
import 'package:takar/src/rust/frb_generated.dart';

Future<void> main() async {
  await RustLib.init();
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Takar',
      theme: ThemeData(colorSchemeSeed: Colors.teal, useMaterial3: true),
      home: Scaffold(
        appBar: AppBar(title: const Text('Takar — Fase 0')),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              greet(name: 'Takar'),
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 22),
            ),
          ),
        ),
      ),
    );
  }
}
