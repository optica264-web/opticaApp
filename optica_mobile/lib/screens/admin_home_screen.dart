import 'package:flutter/material.dart';
import '../app_router.dart';
import '../models/usuario.dart';
import '../theme/app_colors.dart';
import 'agregar_producto_screen.dart';
import 'arqueos_screen.dart';
import 'buscar_producto_screen.dart';
import 'generador_codigos_screen.dart';
import 'catalogo_screen.dart';
import 'traspasos_screen.dart';

class AdminHomeScreen extends StatefulWidget {
  final Usuario usuario;

  const AdminHomeScreen({super.key, required this.usuario});

  @override
  State<AdminHomeScreen> createState() => _AdminHomeScreenState();
}

class _AdminHomeScreenState extends State<AdminHomeScreen> {
  bool _cerrandoSesion = false;

  Future<void> _cerrarSesion() async {
    setState(() => _cerrandoSesion = true);
    // cerrarSesionYVolverALogin ya cierra la sesión en Supabase y crea
    // un login nuevo desde cero, eliminando toda la pila anterior —
    // no hace falta (ni conviene) tocar el Navigator acá directamente.
    await cerrarSesionYVolverALogin(context);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildEncabezado(),
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 24, 24, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'PANEL DE ADMINISTRADOR',
                      style: TextStyle(
                        color: AppColors.primary,
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 2,
                      ),
                    ),
                    const SizedBox(height: 20),
                    _opcionMenu(
                      icono: Icons.search,
                      titulo: 'Buscar Producto',
                      subtitulo: 'Consultar inventario por código o nombre',
                      onTap: () {
                        Navigator.of(context).push(MaterialPageRoute(
                          builder: (_) => const BuscarProductoScreen(),
                        ));
                      },
                    ),
                    _opcionMenu(
                      icono: Icons.add_photo_alternate_outlined,
                      titulo: 'Agregar Producto',
                      subtitulo: 'Cargar producto nuevo con foto tomada al momento',
                      onTap: () {
                        Navigator.of(context).push(MaterialPageRoute(
                          builder: (_) => AgregarProductoScreen(usuario: widget.usuario),
                        ));
                      },
                    ),
                    _opcionMenu(
                      icono: Icons.qr_code_2,
                      titulo: 'Generar Códigos',
                      subtitulo: 'Etiquetas de código de barras por rango, para imprimir',
                      onTap: () {
                        Navigator.of(context).push(MaterialPageRoute(
                          builder: (_) => const GeneradorCodigosScreen(),
                        ));
                      },
                    ),
                    _opcionMenu(
                      icono: Icons.fact_check_outlined,
                      titulo: 'Arqueo de Inventario',
                      subtitulo: 'Contar el stock escaneando las etiquetas',
                      onTap: () {
                        Navigator.of(context).push(MaterialPageRoute(
                          builder: (_) => ArqueosScreen(usuario: widget.usuario),
                        ));
                      },
                    ),
                    _opcionMenu(
                      icono: Icons.people_outline,
                      titulo: 'Usuarios',
                      subtitulo: 'Administrar cuentas y roles',
                      onTap: () => _proximamente(context, 'Usuarios'),
                    ),
                    _opcionMenu(
                      icono: Icons.store_outlined,
                      titulo: 'Sucursales',
                      subtitulo: 'Ver y administrar sucursales',
                      onTap: () => _proximamente(context, 'Sucursales'),
                    ),
                    _opcionMenu(
  icono: Icons.grid_view_rounded,
  titulo: 'Catálogo digital',
  subtitulo: 'Ver monturas y stock por sucursal',
  onTap: () => Navigator.of(context).push(MaterialPageRoute(
    builder: (_) => CatalogoScreen(usuario: widget.usuario),
  )),
),
_opcionMenu(
  icono: Icons.swap_horiz,
  titulo: 'Traspasos',
  subtitulo: 'Pedir, despachar y recibir entre sucursales',
  onTap: () => Navigator.of(context).push(MaterialPageRoute(
    builder: (_) => TraspasosScreen(usuario: widget.usuario),
  )),
),
                    const SizedBox(height: 12),
                    _botonCerrarSesion(),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildEncabezado() {
    return Container(
      padding: const EdgeInsets.fromLTRB(24, 20, 24, 28),
      decoration: const BoxDecoration(gradient: AppColors.topPanelGradient),
      child: Row(
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(0.18),
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white.withOpacity(0.35)),
            ),
            child: const Center(
              child: Icon(Icons.admin_panel_settings_outlined,
                  color: Colors.white, size: 28),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.usuario.nombre.isNotEmpty
                      ? widget.usuario.nombre
                      : widget.usuario.email,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 4),
                Text(
                  widget.usuario.sucursal != null
                      ? '${widget.usuario.rol} · ${widget.usuario.sucursal}'
                      : widget.usuario.rol,
                  style: TextStyle(
                    color: Colors.white.withOpacity(0.8),
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _opcionMenu({
    required IconData icono,
    required String titulo,
    required String subtitulo,
    required VoidCallback onTap,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              border: Border.all(color: AppColors.border, width: 1.5),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: AppColors.border.withOpacity(0.5),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(icono, color: AppColors.primary),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        titulo,
                        style: const TextStyle(
                          color: AppColors.textDark,
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitulo,
                        style: const TextStyle(
                          color: AppColors.textMuted,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
                const Icon(Icons.chevron_right, color: AppColors.textMuted),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _botonCerrarSesion() {
    return SizedBox(
      height: 46,
      child: OutlinedButton.icon(
        onPressed: _cerrandoSesion ? null : _cerrarSesion,
        style: OutlinedButton.styleFrom(
          side: const BorderSide(color: AppColors.error, width: 1.5),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
        ),
        icon: _cerrandoSesion
            ? const SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: AppColors.error,
                ),
              )
            : const Icon(Icons.logout, color: AppColors.error, size: 18),
        label: Text(
          _cerrandoSesion ? 'Cerrando sesión...' : 'CERRAR SESIÓN',
          style: const TextStyle(
            color: AppColors.error,
            fontWeight: FontWeight.bold,
            letterSpacing: 1,
          ),
        ),
      ),
    );
  }

  void _proximamente(BuildContext context, String seccion) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('$seccion: próximamente')),
    );
  }
}