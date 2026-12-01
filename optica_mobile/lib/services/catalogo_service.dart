import 'package:supabase_flutter/supabase_flutter.dart';
import 'recomendar_service.dart' show normalizar;

// ───────────────────────── Modelos ─────────────────────────

class StockSucursal {
  final int idSucursal;
  final String nombre;
  final int stock;
  StockSucursal(this.idSucursal, this.nombre, this.stock);
}

class SucursalInfo {
  final int id;
  final String nombre;
  SucursalInfo(this.id, this.nombre);
}

class CategoriaInfo {
  final int id;
  final String nombre;
  CategoriaInfo(this.id, this.nombre);
}

class ProductoCatalogo {
  final int id;
  final int? idCategoria;
  final String codigo, nombre, marca, modelo, color, descripcion;
  final double precio;
  List<String> imagenes; // se llena por página (cargarImagenes)
  List<StockSucursal> stocks;
  bool imagenesCargadas;
  final String textoBusqueda; // todo normalizado, para buscar
  final String? forma; // redonda, cuadrada, agatado...
  final String genero; // 'dama', 'varon' o ''

  ProductoCatalogo({
    required this.id,
    required this.idCategoria,
    required this.codigo,
    required this.nombre,
    required this.marca,
    required this.modelo,
    required this.color,
    required this.descripcion,
    required this.precio,
    required this.imagenes,
    required this.stocks,
    this.imagenesCargadas = false,
    required this.textoBusqueda,
    required this.forma,
    required this.genero,
  });

  int get stockTotal => stocks.fold(0, (s, e) => s + e.stock);

  int stockEn(int idSucursal) => stocks
      .where((e) => e.idSucursal == idSucursal)
      .fold(0, (s, e) => s + e.stock);

  String? get imagenPrincipal => imagenes.isEmpty ? null : imagenes.first;
}

class ResultadoBusqueda {
  final ProductoCatalogo producto;
  final int coincidencias;
  final int total;
  ResultadoBusqueda(this.producto, this.coincidencias, this.total);
}

// ───────────────────────── Búsqueda ─────────────────────────

/// Palabras que no aportan a la búsqueda.
const Set<String> _stop = {
  'de', 'con', 'en', 'para', 'y', 'el', 'la', 'los', 'las', 'un', 'una',
  'quiero', 'busco', 'necesito', 'montura', 'monturas', 'lente', 'lentes',
  'tipo', 'color', 'que', 'sea', 'a', 'o', 'del', 'al', 'mas', 'me', 'por',
  'favor', 'algo', 'como',
};

/// Sinónimos (las claves ya van "recortadas" con _raiz).
/// Agrega aquí las palabras que use tu gente al pedir una montura.
const Map<String, List<String>> _sinonimos = {
  'gatun': ['agatad'],
  'gat': ['agatad'],
  'cateye': ['agatad'],
  'cat': ['agatad'],
  'piloto': ['aviador'],
  'gota': ['aviador'],
  'platead': ['plat'],
  'gris': ['plom', 'gris'],
  'plom': ['gris', 'plom'],
  'cafe': ['marron', 'cafe', 'carey'],
  'marron': ['marron', 'cafe', 'carey'],
  'transparent': ['cristal', 'transparent'],
  'mujer': ['dama'],
  'femenin': ['dama'],
  'hombre': ['varon'],
  'masculin': ['varon'],
  'caballer': ['varon'],
  'rosad': ['rosa'],
  'metal': ['metal'],
  'plastic': ['acetato', 'plastic'],
};

String _raiz(String t) {
  if (t.length > 4 && t.endsWith('s')) t = t.substring(0, t.length - 1);
  if (t.length > 3 && (t.endsWith('o') || t.endsWith('a'))) {
    t = t.substring(0, t.length - 1);
  }
  return t;
}

List<List<String>> _tokenizar(String consulta) {
  final partes = normalizar(consulta)
      .split(RegExp(r'[^a-z0-9]+'))
      .where((p) => p.isNotEmpty && !_stop.contains(p));
  return partes.map((p) {
    final r = _raiz(p);
    return <String>{r, ...(_sinonimos[r] ?? const [])}.toList();
  }).toList();
}

String? formaDeModelo(String modeloNormalizado) {
  final t = modeloNormalizado;
  if (t.contains('semi') && t.contains('redond')) return 'semiredonda';
  if (t.contains('redond') || t.contains('round')) return 'redonda';
  if (t.contains('cuadrad') || t.contains('square')) return 'cuadrada';
  if (t.contains('rectang')) return 'rectangular';
  if (t.contains('aviador') || t.contains('gota')) return 'aviador';
  if (t.contains('agatad') || t.contains('gato') || t.contains('cat') ||
      t.contains('mariposa')) {
    return 'agatado';
  }
  if (t.contains('oval')) return 'ovalada';
  if (t.contains('wayfar') || t.contains('wayfer')) return 'wayfarer';
  if (t.contains('hexagon')) return 'hexagonal';
  return null;
}

// ───────────────────────── Servicio ─────────────────────────

class CatalogoService {
  final _db = Supabase.instance.client;

  /// Carga liviana: datos de texto + stock por sucursal (SIN imágenes).
  /// Las fotos se piden por página con [cargarImagenes].
  Future<List<ProductoCatalogo>> cargarProductos() async {
    // Se lanzan las tres consultas a la vez y luego se espera cada una.
    final fProd = _traerTodo(
      'productos',
      'id, codigo_producto, codigo_barra, nombre, marca, modelo, color, '
          'descripcion, precio, id_categoria',
      soloActivos: true,
    );
    final fInv = _traerTodo('inventario_sucursal', 'id_producto, id_sucursal, stock');
    final fSuc = cargarSucursales();

    final prods = await fProd;
    final inv = await fInv;
    final sucs = await fSuc;

    final nombres = {for (final s in sucs) s.id: s.nombre};
    final porProducto = <int, List<StockSucursal>>{};
    for (final i in inv) {
      final idp = (i['id_producto'] as num).toInt();
      final ids = (i['id_sucursal'] as num).toInt();
      (porProducto[idp] ??= []).add(StockSucursal(
        ids,
        nombres[ids] ?? 'Sucursal $ids',
        (i['stock'] as num?)?.toInt() ?? 0,
      ));
    }

    return [
      for (final m in prods)
        _parsearBasico(m, porProducto[(m['id'] as num).toInt()] ?? [])
    ];
  }

  Future<List<Map<String, dynamic>>> _traerTodo(String tabla, String columnas,
      {bool soloActivos = false}) async {
    final out = <Map<String, dynamic>>[];
    const pagina = 1000;
    var desde = 0;
    while (true) {
      var q = _db.from(tabla).select(columnas);
      if (soloActivos) q = q.eq('is_active', true);
      final data = await q.order('id').range(desde, desde + pagina - 1);
      out.addAll(data.cast<Map<String, dynamic>>());
      if (data.length < pagina) break;
      desde += pagina;
    }
    return out;
  }

  /// Trae las fotos SOLO de los productos indicados (una consulta).
  Future<void> cargarImagenes(List<ProductoCatalogo> productos) async {
    final pendientes = productos.where((p) => !p.imagenesCargadas).toList();
    if (pendientes.isEmpty) return;
    try {
      final data = await _db
          .from('imagenes_productos')
          .select('id_producto, url, imagen_principal')
          .inFilter('id_producto', pendientes.map((p) => p.id).toList());

      final porProducto = <int, List<Map<String, dynamic>>>{};
      for (final r in data) {
        (porProducto[(r['id_producto'] as num).toInt()] ??= []).add(r);
      }
      for (final p in pendientes) {
        final lista = porProducto[p.id] ?? [];
        lista.sort((a, b) {
          final pa = a['imagen_principal'] == true ? 0 : 1;
          final pb = b['imagen_principal'] == true ? 0 : 1;
          return pa.compareTo(pb);
        });
        p.imagenes = [
          for (final i in lista)
            if (i['url'] != null && i['url'].toString().isNotEmpty)
              i['url'].toString()
        ];
        p.imagenesCargadas = true;
      }
    } catch (_) {
      // Si falla, se muestran sin foto en vez de reintentar sin fin.
      for (final p in pendientes) {
        p.imagenesCargadas = true;
      }
    }
  }

  /// Todas las fotos de un producto (la principal primero).
  Future<List<String>> imagenesDe(int idProducto) async {
    try {
      final data = await _db
          .from('imagenes_productos')
          .select('url, imagen_principal')
          .eq('id_producto', idProducto);
      final lista = [...data]..sort((a, b) {
          final pa = a['imagen_principal'] == true ? 0 : 1;
          final pb = b['imagen_principal'] == true ? 0 : 1;
          return pa.compareTo(pb);
        });
      return [
        for (final i in lista)
          if (i['url'] != null && i['url'].toString().isNotEmpty)
            i['url'].toString()
      ];
    } catch (_) {
      return [];
    }
  }

  Future<List<SucursalInfo>> cargarSucursales() async {
    final data = await _db
        .from('sucursales')
        .select('id, nombre')
        .eq('is_active', true)
        .order('nombre');
    return [
      for (final r in data)
        SucursalInfo((r['id'] as num).toInt(), (r['nombre'] ?? '').toString())
    ];
  }

  Future<List<CategoriaInfo>> cargarCategorias() async {
    final data = await _db.from('categorias').select('id, nombre').order('id');
    return [
      for (final r in data)
        CategoriaInfo((r['id'] as num).toInt(), (r['nombre'] ?? '').toString())
    ];
  }

  ProductoCatalogo _parsearBasico(Map<String, dynamic> m, List<StockSucursal> stocks) {
    final nombre = (m['nombre'] ?? '').toString();
    final marca = (m['marca'] ?? '').toString();
    final modelo = (m['modelo'] ?? '').toString();
    final color = (m['color'] ?? '').toString();
    final desc = (m['descripcion'] ?? '').toString();
    final codigo = (m['codigo_producto'] ?? '').toString();
    final barra = (m['codigo_barra'] ?? '').toString();
    final nombreNorm = normalizar(nombre);

    return ProductoCatalogo(
      id: (m['id'] as num).toInt(),
      idCategoria: (m['id_categoria'] as num?)?.toInt(),
      codigo: codigo,
      nombre: nombre,
      marca: marca,
      modelo: modelo,
      color: color,
      descripcion: desc,
      precio: (m['precio'] as num?)?.toDouble() ?? 0,
      imagenes: [],
      stocks: stocks,
      textoBusqueda:
          normalizar([nombre, marca, modelo, color, desc, codigo, barra].join(' ')),
      forma: formaDeModelo(normalizar(modelo)),
      genero: nombreNorm.contains('dama')
          ? 'dama'
          : (nombreNorm.contains('varon') ? 'varon' : ''),
    );
  }

  /// Búsqueda por texto libre: "montura redonda negra dama".
  /// Devuelve primero los que cumplen más criterios.
  static List<ResultadoBusqueda> buscar(
      List<ProductoCatalogo> todos, String consulta) {
    final tokens = _tokenizar(consulta);
    if (tokens.isEmpty) {
      return [for (final p in todos) ResultadoBusqueda(p, 0, 0)];
    }
    final res = <ResultadoBusqueda>[];
    for (final p in todos) {
      var n = 0;
      for (final alternativas in tokens) {
        if (alternativas.any(p.textoBusqueda.contains)) n++;
      }
      if (n > 0) res.add(ResultadoBusqueda(p, n, tokens.length));
    }
    res.sort((a, b) {
      final c = b.coincidencias.compareTo(a.coincidencias);
      return c != 0 ? c : b.producto.stockTotal.compareTo(a.producto.stockTotal);
    });
    return res;
  }

  /// Productos parecidos a [base]: misma categoría, con stock, ordenados por
  /// parecido (forma, color, género, marca y rango de precio).
  static List<ProductoCatalogo> similares(
      ProductoCatalogo base, List<ProductoCatalogo> todos,
      {int max = 8}) {
    Set<String> palabrasColor(ProductoCatalogo p) => normalizar(p.color)
        .split(RegExp(r'[^a-z]+'))
        .where((w) => w.length >= 3 && !_colorStop.contains(w))
        .map(_raiz)
        .toSet();

    final colorBase = palabrasColor(base);
    final puntos = <ProductoCatalogo, double>{};

    for (final p in todos) {
      if (p.id == base.id || p.idCategoria != base.idCategoria) continue;
      if (p.stockTotal <= 0) continue;

      var s = 0.0;
      if (base.forma != null && p.forma == base.forma) s += 3;
      s += (colorBase.intersection(palabrasColor(p)).length * 2).clamp(0, 4);
      if (base.genero.isNotEmpty && p.genero == base.genero) s += 1;
      if (base.marca.isNotEmpty && p.marca == base.marca) s += 1;
      if (base.precio > 0 &&
          (p.precio - base.precio).abs() <= base.precio * 0.3) {
        s += 1;
      }
      if (s >= 3) puntos[p] = s;
    }

    final orden = puntos.keys.toList()
      ..sort((a, b) => puntos[b]!.compareTo(puntos[a]!));
    return orden.take(max).toList();
  }
}

const Set<String> _colorStop = {
  'con', 'los', 'las', 'del', 'parte', 'trasera', 'brazos', 'rayas', 'y',
  'fuerte', 'claro', 'oscuro',
};