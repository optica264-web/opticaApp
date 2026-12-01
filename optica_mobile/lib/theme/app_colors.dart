import 'package:flutter/material.dart';

/// Paleta calcada de LoginView (PyQt6): mismo naranja, mismo fondo blanco,
/// mismos textos. Mantener esto centralizado permite que el resto de
/// pantallas de la app (inventario, agregar producto, etc.) combinen
/// exactamente con el login sin repetir códigos de color sueltos.
class AppColors {
  static const Color primary = Color(0xFFC45000); // #c45000
  static const Color primaryLight = Color(0xFFE06820); // #e06820
  static const Color primaryDark = Color(0xFF8C2E00); // #8c2e00
  static const Color primaryDarker = Color(0xFFB03A00); // #b03a00

  static const Color background = Colors.white;
  static const Color textDark = Color(0xFF3A1800); // #3a1800
  static const Color textMuted = Color(0xFFC08060); // #c08060
  static const Color textPlaceholder = Color(0xFFD4A882); // #d4a882
  static const Color border = Color(0xFFF0D5C0); // #f0d5c0
  static const Color error = Color(0xFFB52A1C); // #b52a1c

  static const LinearGradient topPanelGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [primary, primaryLight, primaryDarker],
    stops: [0.0, 0.5, 1.0],
  );

  static const LinearGradient buttonGradient = LinearGradient(
    begin: Alignment.centerLeft,
    end: Alignment.centerRight,
    colors: [primary, primaryDark],
  );

  static const LinearGradient buttonGradientHover = LinearGradient(
    begin: Alignment.centerLeft,
    end: Alignment.centerRight,
    colors: [primaryLight, Color(0xFFA83800)],
  );
}