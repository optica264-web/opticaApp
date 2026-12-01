
class StockSucursal {
  final String sucursal;
  final int stock;
  final int minStock;

  StockSucursal({
    required this.sucursal,
    required this.stock,
    required this.minStock,
  });
}

class ImagenProducto {
  final String url;
  final bool principal;

  ImagenProducto({required this.url, required this.principal});
}

class ProductoDetalle {
  final int id;
  final String nombre;
  final String? marca;
  final String? modelo;
  final String? color;
  final String? descripcion;
  final double precio;
  final String? codigoProducto;
  final String? codigoBarra;
  final bool isActive;
  final String? categoriaNombre;
  final String? proveedorNombre;
  final List<StockSucursal> sucursales;
  final List<ImagenProducto> imagenes;

  ProductoDetalle({
    required this.id,
    required this.nombre,
    this.marca,
    this.modelo,
    this.color,
    this.descripcion,
    required this.precio,
    this.codigoProducto,
    this.codigoBarra,
    required this.isActive,
    this.categoriaNombre,
    this.proveedorNombre,
    required this.sucursales,
    required this.imagenes,
  });

  int get stockTotal => sucursales.fold(0, (sum, s) => sum + s.stock);

  String? get imagenPrincipalUrl {
    final principal = imagenes.where((i) => i.principal).toList();
    if (principal.isNotEmpty) return principal.first.url;
    return imagenes.isNotEmpty ? imagenes.first.url : null;
  }

  factory ProductoDetalle.fromMap(Map<String, dynamic> m) {
    final categoria = m['categorias'] as Map<String, dynamic>?;
    final proveedor = m['proveedores'] as Map<String, dynamic>?;
    final inventario = (m['inventario_sucursal'] as List? ?? []);
    final imgs = (m['imagenes_productos'] as List? ?? []);

    return ProductoDetalle(
      id: m['id'] as int,
      nombre: m['nombre'] as String? ?? '—',
      marca: m['marca'] as String?,
      modelo: m['modelo'] as String?,
      color: m['color'] as String?,
      descripcion: m['descripcion'] as String?,
      precio: (m['precio'] as num?)?.toDouble() ?? 0,
      codigoProducto: m['codigo_producto'] as String?,
      codigoBarra: m['codigo_barra'] as String?,
      isActive: m['is_active'] as bool? ?? true,
      categoriaNombre: categoria?['nombre'] as String?,
      proveedorNombre: proveedor?['nombre'] as String?,
      sucursales: inventario.map((s) {
        final suc = s['sucursales'] as Map<String, dynamic>?;
        return StockSucursal(
          sucursal: suc?['nombre'] as String? ?? '—',
          stock: s['stock'] as int? ?? 0,
          minStock: s['min_stock'] as int? ?? 5,
        );
      }).toList(),
      imagenes: imgs.map((i) {
        return ImagenProducto(
          url: i['url'] as String,
          principal: i['imagen_principal'] as bool? ?? false,
        );
      }).toList(),
    );
  }
}