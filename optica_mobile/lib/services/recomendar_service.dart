import 'package:supabase_flutter/supabase_flutter.dart';
import 'reconocimiento_facial_service.dart';

const int kCategoriaMonturas = 1;

const Map<FormaRostro, Set<String>> kFormasPorRostro = {
  FormaRostro.ovalado: {'aviador', 'cuadrada', 'rectangular', 'redonda', 'semiredonda', 'agatado', 'ovalada', 'hexagonal'},
  FormaRostro.redondo: {'rectangular', 'cuadrada','agatado', 'hexagonal'},
  FormaRostro.cuadrado: {'redonda', 'semiredonda', 'ovalada', 'aviador'},
  FormaRostro.corazon: {'ovalada', 'redonda', 'semiredonda', 'aviador'},
  FormaRostro.alargado: {'redonda', 'semiredonda', 'cuadrada' , 'agatado'},
  FormaRostro.diamante: {'agatado', 'ovalada', 'semiredonda', 'rectangular'},
};

const Map<String, String> kNombreForma = {
  'redonda': 'Redonda',
  'semiredonda': 'Semi redonda',
  'cuadrada': 'Cuadrada',
  'rectangular': 'Rectangular',
  'aviador': 'Aviador',
  'agatado': 'Agatada (cat-eye)',
  'ovalada': 'Ovalada',
  'hexagonal': 'Hexagonal',
};

const List<String> _coloresCalidos = [
  'marron', 'carey', 'dorad', 'naranja', 'verde', 'oliva', 'beige', 'crema',
  'cafe', 'mostaza', 'habano', 'tortuga', 'tierra', 'amarill', 'coral',
  'durazno', 'cobre', 'bronce', 'rojo',
];
const List<String> _coloresFrios = [
  'plat', 'gris', 'plom', 'azul', 'celeste', 'rosa', 'violeta', 'morad',
  'lila', 'burdeos', 'vino', 'guinda', 'fucsia', 'turquesa', 'lavanda',
];

class MonturaRecomendada {
  final int id;
  final String genero;
  final String marca, modelo, color, descripcion;
  final double precio;
  final int stock;
  final String? imagenUrl;
  final double puntaje;
  final bool formaCoincide;
  final bool colorCoincide;

  MonturaRecomendada({
    required this.id,
    required this.genero,
    required this.marca,
    required this.modelo,
    required this.color,
    required this.descripcion,
    required this.precio,
    required this.stock,
    required this.imagenUrl,
    required this.puntaje,
    required this.formaCoincide,
    required this.colorCoincide,
  });
}

String normalizar(String s) {
  const de = 'áàäâéèëêíìïîóòöôúùüûñ';
  const a = 'aaaaeeeeiiiioooouuuun';
  var out = s.toLowerCase();
  for (var i = 0; i < de.length; i++) {
    out = out.replaceAll(de[i], a[i]);
  }
  return out;
}

class RecomendadorService {
  final _db = Supabase.instance.client;

  Future<List<MonturaRecomendada>> recomendar(
    ResultadoFacial r, {
    int? idSucursal,
  }) async {
    final data = await _db
        .from('productos')
        .select(
            'id, nombre, marca, modelo, color, descripcion, precio, '
            'imagenes_productos(url, imagen_principal), '
            'inventario_sucursal(id_sucursal, stock)')
        .eq('is_active', true)
        .eq('id_categoria', kCategoriaMonturas);

    final formasBuenas = kFormasPorRostro[r.rostro.forma]!;
    final coloresBuenos = switch (r.piel.subtono) {
      Subtono.calido => _coloresCalidos,
      Subtono.frio => _coloresFrios,
      Subtono.neutro => [..._coloresCalidos, ..._coloresFrios],
    };

    final lista = <MonturaRecomendada>[];
    for (final raw in data) {
      final m = raw as Map<String, dynamic>;

      final inv = (m['inventario_sucursal'] as List?) ?? [];
      final stock = inv
          .where((i) => idSucursal == null || i['id_sucursal'] == idSucursal)
          .fold<int>(0, (s, i) => s + ((i['stock'] as num?)?.toInt() ?? 0));
      if (stock <= 0) continue;

      final modelo = (m['modelo'] ?? '').toString();
      final color = (m['color'] ?? '').toString();
      final forma = _detectarForma(normalizar(modelo));
      final colorNorm = normalizar(color);

      final formaOk = forma != null && formasBuenas.contains(forma);
      final colorOk = coloresBuenos.any(colorNorm.contains);
      final esNegro = colorNorm.contains('negro');

      var puntaje = 0.0;
      if (formaOk) puntaje += 2;
      if (colorOk) puntaje += 1.5;
      if (esNegro) puntaje += 0.5;

      // Imagen principal
      final imgs = (m['imagenes_productos'] as List?) ?? [];
      String? url;
      for (final i in imgs) {
        if (i['imagen_principal'] == true) url = i['url'] as String?;
      }
      url ??= imgs.isNotEmpty ? imgs.first['url'] as String? : null;

      final nombreNorm = normalizar((m['nombre'] ?? '').toString());
      final genero = nombreNorm.contains('dama')
          ? 'dama'
          : (nombreNorm.contains('varon') ? 'varon' : '');

      lista.add(MonturaRecomendada(
        id: (m['id'] as num).toInt(),
        genero: genero,
        marca: (m['marca'] ?? '').toString(),
        modelo: modelo,
        color: color,
        descripcion: (m['descripcion'] ?? '').toString(),
        precio: (m['precio'] as num?)?.toDouble() ?? 0,
        stock: stock,
        imagenUrl: url,
        puntaje: puntaje,
        formaCoincide: formaOk,
        colorCoincide: colorOk,
      ));
    }

    lista.sort((a, b) {
      final c = b.puntaje.compareTo(a.puntaje);
      return c != 0 ? c : a.precio.compareTo(b.precio);
    });
    return lista;
  }
  String? _detectarForma(String t) {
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
}