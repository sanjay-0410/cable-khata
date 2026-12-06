import 'package:flutter/material.dart';

import 'screens/home_screen.dart';
import 'services/khata_store.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final store = KhataStore();
  await store.load();

  runApp(CableKhataApp(store: store));
}

class CableKhataApp extends StatelessWidget {
  final KhataStore? store;

  const CableKhataApp({super.key, this.store});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Cable Khata',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.blue),
        useMaterial3: true,
        cardTheme: CardThemeData(
          elevation: 1,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
        inputDecorationTheme: InputDecorationTheme(
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ),
      home: HomeScreen(store: store ?? KhataStore()),
    );
  }
}
