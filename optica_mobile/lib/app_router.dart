import 'package:flutter/material.dart';
import 'models/usuario.dart';
import 'screens/admin_home_screen.dart';
import 'screens/login_screen.dart';
import 'screens/user_home_screen.dart';
import 'services/auth_service.dart';

/// Después de un login exitoso, navega según el rol reemplazando la
/// pantalla de login (pushReplacement) — así el login queda destruido
/// y no arrastra datos escritos si más adelante se vuelve a él.
void irSegunRol(BuildContext context, Usuario usuario) {
  if (usuario.esAdministrador) {
    Navigator.of(context).pushReplacement(MaterialPageRoute(
      builder: (_) => AdminHomeScreen(usuario: usuario),
    ));
  } else {
    Navigator.of(context).pushReplacement(MaterialPageRoute(
      builder: (_) => UserHomeScreen(usuario: usuario),
    ));
  }
}

/// Arma una pantalla de login "de fábrica" — se usa tanto al iniciar
/// la app como al cerrar sesión, para garantizar que siempre sea una
/// instancia nueva (campos vacíos, sin residuos del usuario anterior).
Widget crearPantallaLogin() {
  return Builder(
    builder: (context) => LoginScreen(
      onLoginExitoso: (usuario) => irSegunRol(context, usuario),
    ),
  );
}

/// Cierra la sesión en Supabase y vuelve a un login recién creado,
/// eliminando TODA la pila de pantallas anteriores (pushAndRemoveUntil)
/// — así se destruyen sus estados (formularios, controllers, cámara
/// del escáner, etc.) y no queda nada del usuario que salió.
Future<void> cerrarSesionYVolverALogin(BuildContext context) async {
  await AuthService().logout();
  if (!context.mounted) return;
  Navigator.of(context).pushAndRemoveUntil(
    MaterialPageRoute(builder: (_) => crearPantallaLogin()),
    (route) => false,
  );
}