import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/catalogos.dart';
import '../models/producto_detalle.dart';


class ProductoService {
  final SupabaseClient _client = Supabase.instance.client;

  Future<List<Categoria>> getCategorias() async {
    final data = await _client
        .from('categorias')
        .select('id, nombre, codigo_sufijo')
        .order('nombre');
    return (data as List)
        .map((m) => Categoria.fromMap(m as Map<String, dynamic>))
        .toList();
  }

  Future<List<Proveedor>> getProveedores() async {
    final data = await _client
        .from('proveedores')
        .select('id, nombre')
        .eq('is_active', true)
        .order('nombre');
    return (data as List)
        .map((m) => Proveedor.fromMap(m as Map<String, dynamic>))
        .toList();
  }

  Future<List<Sucursal>> getSucursalesConPrefijo() async {
    final data = await _client
        .from('sucursales')
        .select('id, nombre, codigo_prefijo')
        .eq('is_active', true)
        .order('nombre');
    return (data as List)
        .map((m) => Sucursal.fromMap(m as Map<String, dynamic>))
        .toList();
  }

  
  /// [inventarioSucursales]: lista de {id_sucursal, stock, min_stock}.
  Future<Map<String, dynamic>> crearProducto({
    required Map<String, dynamic> datos,
    List<Map<String, dynamic>> inventarioSucursales = const [],
  }) async {
    final resultado =
        await _client.from('productos').insert(datos).select().single();

    final productoId = resultado['id'] as int;

    for (final inv in inventarioSucursales) {
      final stock = inv['stock'] as int;
      if (stock <= 0) continue; // mismo criterio que el escritorio
      await _client.from('inventario_sucursal').insert({
        'id_sucursal': inv['id_sucursal'],
        'id_producto': productoId,
        'stock': stock,
        'min_stock': inv['min_stock'] ?? 5,
      });
    }

    return resultado;
  }

  Future<void> guardarImagen({
    required int productoId,
    required String url,
    bool esPrincipal = true,
  }) async {
    await _client.from('imagenes_productos').insert({
      'id_producto': productoId,
      'url': url,
      'imagen_principal': esPrincipal,
    });
  }

  static const String _selectDetalle = '''
    *,
    categorias(nombre),
    proveedores(nombre),
    inventario_sucursal(stock, min_stock, sucursales(nombre)),
    imagenes_productos(url, imagen_principal)
  ''';

  String _normalizar(String texto) =>
      texto.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');

  Future<List<ProductoDetalle>> buscarPorCodigo(String codigoCrudo) async {
    final codigo = codigoCrudo.trim();
    if (codigo.isEmpty) return [];

    // 1) Coincidencia exacta — la más común y la más barata.
    final exactos = await _client
        .from('productos')
        .select(_selectDetalle)
        .eq('eliminado', false)
        .or('codigo_producto.eq.$codigo,codigo_barra.eq.$codigo');

    if ((exactos as List).isNotEmpty) {
      return exactos.map((m) => ProductoDetalle.fromMap(m as Map<String, dynamic>)).toList();
    }

    final candidatosRaw = await _client
        .from('productos')
        .select(_selectDetalle)
        .eq('eliminado', false)
        .or('codigo_producto.ilike.%$codigo%,codigo_barra.ilike.%$codigo%')
        .limit(20);

    final candidatos = (candidatosRaw as List)
        .map((m) => ProductoDetalle.fromMap(m as Map<String, dynamic>))
        .toList();

    final codigoNorm = _normalizar(codigo);

    final normalizados = candidatos.where((p) {
      final cp = _normalizar(p.codigoProducto ?? '');
      final cb = _normalizar(p.codigoBarra ?? '');
      return cp == codigoNorm || cb == codigoNorm;
    }).toList();

    if (normalizados.isNotEmpty) return normalizados;

    if (codigoNorm.length >= 4) {
      return candidatos.where((p) {
        final cp = _normalizar(p.codigoProducto ?? '');
        final cb = _normalizar(p.codigoBarra ?? '');
        return cp.contains(codigoNorm) || cb.contains(codigoNorm);
      }).toList();
    }

    return [];
  }
}