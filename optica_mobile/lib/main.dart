import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'app_router.dart';
import 'theme/app_colors.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Carga las claves desde .env (nunca hardcodeadas en el código).
  // Ver .env.example para saber qué variables necesita.
  await dotenv.load(fileName: '.env');

  final url = dotenv.env['SUPABASE_URL'];
  final anonKey = dotenv.env['SUPABASE_ANON_KEY'];

  if (url == null || anonKey == null) {
    throw Exception(
      'Faltan SUPABASE_URL o SUPABASE_ANON_KEY en el archivo .env',
    );
  }

  // OJO: esta es la clave "anon / public", NUNCA la service_role.
  await Supabase.initialize(url: url, anonKey: anonKey);

  runApp(const OpticaMobileApp());
}

class OpticaMobileApp extends StatelessWidget {
  const OpticaMobileApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'MiÓptica',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: AppColors.primary),
        primaryColor: AppColors.primary,
        scaffoldBackgroundColor: AppColors.background,
        fontFamily: 'Georgia', // fallback serif; ver nota sobre Palatino
      ),
      home: crearPantallaLogin(),
    );
  }
}