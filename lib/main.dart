import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'controlador.dart';
import 'firebase_options.dart';
import 'modelos.dart';
import 'pantallas/home_page.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  } catch (e) {
    debugPrint('Firebase no inició: $e'); // la app sigue funcionando sin historial
  }
  await ctrl.iniciar();
  runApp(const MiApp());
}

class MiApp extends StatelessWidget {
  const MiApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'SOS Alertas',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(
      colorSchemeSeed: verdeOk,
      useMaterial3: true,
      scaffoldBackgroundColor: fondoApp,
    ),
    home: const HomePage(),
  );
}