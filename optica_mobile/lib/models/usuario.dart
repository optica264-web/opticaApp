/// Espejo exacto del dict que devuelve AuthService.login() en Python.
/// Mismos campos, mismos nombres de tabla detrás — así cualquier lógica
/// de "qué mostrar según el rol" es directa de portar.
class Usuario {
  final String id; // uuid de auth.users / usuarios.id
  final String email;
  final String nombre;
  final String rol; // 'administrador' u otro
  final int? idSucursal;
  final String? sucursal;
  final bool trabajadorLaboratorio;

  Usuario({
    required this.id,
    required this.email,
    required this.nombre,
    required this.rol,
    required this.idSucursal,
    required this.sucursal,
    required this.trabajadorLaboratorio,
  });

  bool get esAdministrador => rol == 'administrador';
}