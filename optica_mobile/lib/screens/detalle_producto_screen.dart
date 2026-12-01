import 'package:flutter/material.dart';
import '../models/producto_detalle.dart';
import '../theme/app_colors.dart';

/// Equivalente mobile de DetalleProductoWindow (PyQt6): imágenes,
/// nombre/marca, precio grande, chips de estado, stock por sucursal
/// y proveedor. Las imágenes se cargan con Image.network — Flutter
/// ya maneja la carga async y el cacheo, así que no hace falta el
/// hilo manual (_ImageLoader) que usa el escritorio.
class DetalleProductoScreen extends StatelessWidget {
  final ProductoDetalle producto;
  const DetalleProductoScreen({super.key, required this.producto});

  @override
  Widget build(BuildContext context) {
    final p = producto;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('Detalle del producto'),
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildImagenes(),
            const SizedBox(height: 20),
            Text(
              p.nombre,
              style: const TextStyle(
                color: AppColors.textDark,
                fontSize: 20,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              [p.marca, p.modelo].where((s) => s != null && s.isNotEmpty).join(' · '),
              style: const TextStyle(color: AppColors.textMuted),
            ),
            const SizedBox(height: 16),
            const Text(
              'PRECIO',
              style: TextStyle(
                color: AppColors.primary,
                fontSize: 10,
                fontWeight: FontWeight.bold,
                letterSpacing: 2,
              ),
            ),
            Text(
              '\$${p.precio.toStringAsFixed(2)}',
              style: const TextStyle(
                color: AppColors.primary,
                fontSize: 32,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 16),
            const Divider(color: AppColors.border),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (p.color != null && p.color!.isNotEmpty)
                  _chip('🎨  ${p.color}', const Color(0xFFFFF0E6), const Color(0xFF8C3A00)),
                if (p.categoriaNombre != null)
                  _chip('🏷  ${p.categoriaNombre}', const Color(0xFFFFF5E0), const Color(0xFF7A4A00)),
                _chip(
                  p.isActive ? '✅  Activo' : '⏸  Inactivo',
                  p.isActive ? const Color(0xFFEEF7EE) : const Color(0xFFFCE8E6),
                  p.isActive ? const Color(0xFF2E6B30) : const Color(0xFF8C1A10),
                ),
              ],
            ),
            if (p.descripcion != null && p.descripcion!.isNotEmpty) ...[
              const SizedBox(height: 16),
              const Text(
                'DESCRIPCIÓN',
                style: TextStyle(
                  color: AppColors.primary,
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 2,
                ),
              ),
              const SizedBox(height: 4),
              Text(p.descripcion!, style: const TextStyle(color: AppColors.textDark)),
            ],
            const SizedBox(height: 16),
            const Divider(color: AppColors.border),
            const SizedBox(height: 12),
            const Text(
              'STOCK POR SUCURSAL',
              style: TextStyle(
                color: AppColors.primary,
                fontSize: 10,
                fontWeight: FontWeight.bold,
                letterSpacing: 2,
              ),
            ),
            const SizedBox(height: 10),
            if (p.sucursales.isEmpty)
              const Text(
                'Sin registros de inventario',
                style: TextStyle(color: AppColors.textMuted, fontStyle: FontStyle.italic),
              )
            else
              ...p.sucursales.map((s) => _filaStock(s)),
            if (p.proveedorNombre != null) ...[
              const SizedBox(height: 16),
              const Divider(color: AppColors.border),
              const SizedBox(height: 12),
              const Text(
                'PROVEEDOR',
                style: TextStyle(
                  color: AppColors.primary,
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 2,
                ),
              ),
              const SizedBox(height: 4),
              Text(p.proveedorNombre!, style: const TextStyle(color: AppColors.textDark)),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildImagenes() {
    final principales = producto.imagenes.where((i) => i.principal).toList();
    final secundarias = producto.imagenes.where((i) => !i.principal).toList();
    final urlP = principales.isNotEmpty ? principales.first.url : null;
    final urlS = secundarias.isNotEmpty ? secundarias.first.url : null;

    return Row(
      children: [
        Expanded(child: _imagenBox(urlP)),
        const SizedBox(width: 12),
        Expanded(child: _imagenBox(urlS)),
      ],
    );
  }

  Widget _imagenBox(String? url) {
    return Container(
      height: 140,
      decoration: BoxDecoration(
        color: const Color(0xFFFFF5EE),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.border),
      ),
      child: url == null
          ? const Center(
              child: Icon(Icons.image_not_supported, color: AppColors.textMuted),
            )
          : ClipRRect(
              borderRadius: BorderRadius.circular(9),
              child: Image.network(
                url,
                fit: BoxFit.cover,
                loadingBuilder: (context, child, progress) {
                  if (progress == null) return child;
                  return const Center(child: CircularProgressIndicator());
                },
                errorBuilder: (context, error, stack) =>
                    const Center(child: Icon(Icons.broken_image, color: AppColors.textMuted)),
              ),
            ),
    );
  }

  Widget _chip(String texto, Color bg, Color fg) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(8)),
      child: Text(texto, style: TextStyle(color: fg, fontSize: 12, fontWeight: FontWeight.bold)),
    );
  }

  Widget _filaStock(StockSucursal s) {
    Color color;
    String icono;
    if (s.stock == 0) {
      color = const Color(0xFFB52A1C);
      icono = '❌';
    } else if (s.stock <= s.minStock) {
      color = const Color(0xFFA06000);
      icono = '⚠';
    } else {
      color = const Color(0xFF2E7D32);
      icono = '✅';
    }

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text('🏪  ${s.sucursal}', style: const TextStyle(color: AppColors.textDark)),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
            decoration: BoxDecoration(
              color: color.withOpacity(0.1),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: color.withOpacity(0.3)),
            ),
            child: Text(
              '$icono  ${s.stock} ud.',
              style: TextStyle(color: color, fontWeight: FontWeight.bold, fontSize: 12),
            ),
          ),
        ],
      ),
    );
  }
}