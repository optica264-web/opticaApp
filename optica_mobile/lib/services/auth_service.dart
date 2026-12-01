import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/usuario.dart';

/// Port directo de AuthService (Python). Mismos pasos, mismo orden:
/// 1) sign in contra Supabase Auth
/// 2) traer el perfil de la tabla `usuarios`
/// 3) chequear is_active
/// 4) resolver el nombre de sucursal si tiene una asignada
///
/// La diferencia frente al Python: acá NO existe SupabaseClient.get()
/// con service_role — esta app corre siempre como usuario `authenticated`,
/// apoyada en las políticas de RLS que ya armamos en la base.
class AuthService {
  final SupabaseClient _client = Supabase.instance.client;

  Future<Usuario> login(String email, String password) async {
    late final AuthResponse response;
    try {
      response = await _client.auth.signInWithPassword(
        email: email,
        password: password,
      );
    } on AuthException {
      throw Exception('Credenciales incorrectas');
    }

    final user = response.user;
    if (user == null) {
      throw Exception('Credenciales incorrectas');
    }

    final perfil = await _client
        .from('usuarios')
        .select()
        .eq('id', user.id)
        .maybeSingle();

    if (perfil == null) {
      await _client.auth.signOut();
      throw Exception('El usuario no tiene perfil asignado');
    }

    if (perfil['is_active'] != true) {
      await _client.auth.signOut();
      throw Exception('Usuario desactivado, contacta al administrador');
    }

    String? nombreSucursal;
    final idSucursal = perfil['id_sucursal'] as int?;
    if (idSucursal != null) {
      final sucursal = await _client
          .from('sucursales')
          .select('nombre')
          .eq('id', idSucursal)
          .maybeSingle();
      nombreSucursal = sucursal?['nombre'] as String?;
    }

    return Usuario(
      id: user.id,
      email: user.email ?? email,
      nombre: perfil['nombre'] as String? ?? '',
      rol: perfil['rol'] as String? ?? '',
      idSucursal: idSucursal,
      sucursal: nombreSucursal,
      trabajadorLaboratorio: perfil['trabajador_laboratorio'] as bool? ?? false,
    );
  }

  Future<void> logout() async {
    await _client.auth.signOut();
  }

  /// true si ya hay una sesión activa (útil en main.dart para saltar
  /// el login si el usuario no cerró sesión la última vez).
  bool get haySesionActiva => _client.auth.currentSession != null;
}