class Categoria {
  final int id;
  final String nombre;
  final String? codigoSufijo;

  Categoria({required this.id, required this.nombre, this.codigoSufijo});

  factory Categoria.fromMap(Map<String, dynamic> m) => Categoria(
        id: m['id'] as int,
        nombre: m['nombre'] as String? ?? '—',
        codigoSufijo: m['codigo_sufijo'] as String?,
      );
}

class Proveedor {
  final int id;
  final String nombre;

  Proveedor({required this.id, required this.nombre});

  factory Proveedor.fromMap(Map<String, dynamic> m) => Proveedor(
        id: m['id'] as int,
        nombre: m['nombre'] as String? ?? '—',
      );
}

class Sucursal {
  final int id;
  final String nombre;
  final String? codigoPrefijo;

  Sucursal({required this.id, required this.nombre, this.codigoPrefijo});

  factory Sucursal.fromMap(Map<String, dynamic> m) => Sucursal(
        id: m['id'] as int,
        nombre: m['nombre'] as String? ?? '—',
        codigoPrefijo: m['codigo_prefijo'] as String?,
      );
}