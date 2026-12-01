import 'package:supabase_flutter/supabase_flutter.dart';
import 'reconocimiento_facial_service.dart';

const int kCategoriaMonturas = 1;

// ───────────── Pesos del motor de recomendación ─────────────
// Perfil facial (lo que mejor le queda a la persona)
const double kPtsForma = 2.0;
const double kPtsColor = 1.5;
const double kPtsNegro = 0.5; // negro: neutro, va con cualquier piel
// Gustos (lo que la persona dice que le gusta)
const double kPtsGustoColor = 2.0;
const double kPtsGustoForma = 1.0;

/// Máximo del perfil facial sin contar gustos.
const double kPuntajeMax = kPtsForma + kPtsColor;

const Map<FormaRostro, Set<String>> kFormasPorRostro = {
  FormaRostro.ovalado: {
    'aviador', 'cuadrada', 'rectangular', 'redonda',
    'semiredonda', 'agatado', 'ovalada', 'hexagonal'
  },
  FormaRostro.redondo: {'rectangular', 'cuadrada', 'agatado', 'hexagonal'},
  FormaRostro.cuadrado: {'redonda', 'semiredonda', 'ovalada', 'aviador'},
  FormaRostro.corazon: {'ovalada', 'redonda', 'semiredonda', 'aviador'},
  FormaRostro.alargado: {'redonda', 'semiredonda', 'cuadrada', 'agatado'},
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

const List<String> kColoresCalidos = [
  'marron', 'carey', 'dorad', 'naranja', 'verde', 'oliva', 'beige', 'crema',
  'cafe', 'mostaza', 'habano', 'tortuga', 'tierra', 'amarill', 'coral',
  'durazno', 'cobre', 'bronce', 'rojo',
];
const List<String> kColoresFrios = [
  'plat', 'gris', 'plom', 'azul', 'celeste', 'rosa', 'violeta', 'morad',
  'lila', 'burdeos', 'vino', 'guinda', 'fucsia', 'turquesa', 'lavanda',
];

/// Grupos de color: etiqueta visible → palabras que se buscan en el color
/// de la montura (normalizado, sin tildes).
const Map<String, List<String>> kGruposColor = {
  'Negro': ['negro'],
  'Marrón y carey': ['marron', 'carey', 'cafe', 'habano', 'tortuga'],
  'Dorado': ['dorad'],
  'Plateado y gris': ['plat', 'gris', 'plom'],
  'Azul y celeste': ['azul', 'celeste'],
  'Rojo': ['rojo'],
  'Verde oliva': ['verde', 'oliva'],
  'Naranja y mostaza': ['naranja', 'amarill', 'mostaza'],
  'Beige y crema': ['beige', 'crema'],
  'Rosa y fucsia': ['rosa', 'fucsia'],
  'Violeta y lila': ['violeta', 'morad', 'lila', 'lavanda'],
  'Burdeos y vino': ['burdeos', 'vino', 'guinda'],
  'Transparente': ['transparen', 'cristal'],
  'Tonos cálidos': kColoresCalidos,
  'Tonos fríos': kColoresFrios,
};

/// Colores que se ofrecen al elegir gustos (sin los grupos cálido/frío).
const List<String> kColoresParaGustos = [
  'Negro', 'Marrón y carey', 'Dorado', 'Plateado y gris', 'Azul y celeste',
  'Rojo', 'Verde oliva', 'Naranja y mostaza', 'Beige y crema',
  'Rosa y fucsia', 'Violeta y lila', 'Burdeos y vino', 'Transparente',
];

/// Gustos de la persona. Se guardan solo mientras dura la sesión de
/// recomendación (no se almacena nada personal).
class Gustos {
  final Set<String> colores; // etiquetas de [kGruposColor]
  final Set<String> formas; // claves de [kNombreForma]
  final double? precioMax; // en Bs; null = sin límite

  const Gustos({
    this.colores = const {},
    this.formas = const {},
    this.precioMax,
  });

  bool get vacio => colores.isEmpty && formas.isEmpty && precioMax == null;

  String get resumen {
    final p = <String>[
      ...colores,
      ...formas.map((f) => kNombreForma[f] ?? f),
      if (precioMax != null) 'hasta Bs ${precioMax!.toStringAsFixed(0)}',
    ];
    return p.join(' · ');
  }
}

class MonturaRecomendada {
  final int id;
  final String genero;
  final String marca, modelo, color, descripcion;
  final double precio;
  final int stock;
  final String? imagenUrl;
  final double puntaje;

  /// Puntaje máximo alcanzable con el perfil y los gustos actuales.
  final double maxPosible;

  final bool formaCoincide;
  final bool colorCoincide;
  final bool gustoCoincide;
  final bool fueraPresupuesto;

  /// Forma detectada del modelo (clave de [kNombreForma]) o null.
  final String? forma;

  /// Explicación de por qué se recomendó.
  final List<String> razones;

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
    required this.maxPosible,
    required this.formaCoincide,
    required this.colorCoincide,
    required this.gustoCoincide,
    required this.fueraPresupuesto,
    required this.forma,
    required this.razones,
  });

  /// Compatibilidad con el perfil facial y los gustos, de 0 a 100.
  int get compatibilidad => maxPosible <= 0
      ? 0
      : ((puntaje / maxPosible) * 100).round().clamp(0, 100);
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

/// Detecta la forma a partir del texto (ya normalizado) del modelo.
String? detectarForma(String t) {
  if (t.contains('semi') && t.contains('redond')) return 'semiredonda';
  if (t.contains('redond') || t.contains('round')) return 'redonda';
  if (t.contains('cuadrad') || t.contains('square')) return 'cuadrada';
  if (t.contains('rectang')) return 'rectangular';
  if (t.contains('aviador') || t.contains('gota')) return 'aviador';
  if (t.contains('agatad') ||
      t.contains('gato') ||
      RegExp(r'\bcat\b').hasMatch(t) ||
      t.contains('mariposa')) {
    return 'agatado';
  }
  if (t.contains('oval')) return 'ovalada';
  // Wayfarer es trapezoidal: se trata como cuadrada.
  if (t.contains('wayfar') || t.contains('wayfer')) return 'cuadrada';
  if (t.contains('hexagon')) return 'hexagonal';
  return null;
}

class RecomendadorService {
  final _db = Supabase.instance.client;

  Future<List<MonturaRecomendada>> recomendar(
    ResultadoFacial r, {
    int? idSucursal,
    Gustos gustos = const Gustos(),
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
      Subtono.calido => kColoresCalidos,
      Subtono.frio => kColoresFrios,
      Subtono.neutro => [...kColoresCalidos, ...kColoresFrios],
    };

    // El máximo depende de qué gustos haya elegido la persona.
    final maxPosible = kPuntajeMax +
        (gustos.colores.isEmpty ? 0 : kPtsGustoColor) +
        (gustos.formas.isEmpty ? 0 : kPtsGustoForma);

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
      final precio = (m['precio'] as num?)?.toDouble() ?? 0;
      final forma = detectarForma(normalizar(modelo));
      final colorNorm = normalizar(color);

      final formaOk = forma != null && formasBuenas.contains(forma);
      final colorOk = coloresBuenos.any(colorNorm.contains);
      final esNegro = colorNorm.contains('negro');

      var puntaje = 0.0;
      final razones = <String>[];

      // ── Perfil facial ──
      if (formaOk) {
        puntaje += kPtsForma;
        razones.add('La forma ${kNombreForma[forma] ?? forma} favorece un '
            'rostro ${r.rostro.forma.nombre.toLowerCase()} (+$kPtsForma)');
      }
      if (colorOk) {
        puntaje += kPtsColor;
        razones.add('El color ${color.toLowerCase()} combina con tu subtono '
            '${r.piel.subtono.nombre.toLowerCase()} (+$kPtsColor)');
      } else if (esNegro) {
        puntaje += kPtsNegro;
        razones.add('Negro: tono neutro que funciona con cualquier piel '
            '(+$kPtsNegro)');
      }

      // ── Gustos ──
      var gustoOk = false;
      final colorGusto = gustos.colores
          .where((g) => (kGruposColor[g] ?? const <String>[])
              .any(colorNorm.contains))
          .firstOrNull;
      if (colorGusto != null) {
        puntaje += kPtsGustoColor;
        gustoOk = true;
        razones.add('Coincide con tu gusto por el color '
            '${colorGusto.toLowerCase()} (+$kPtsGustoColor)');
      }
      if (forma != null && gustos.formas.contains(forma)) {
        puntaje += kPtsGustoForma;
        gustoOk = true;
        razones.add('Es de la forma ${kNombreForma[forma] ?? forma} que '
            'te gusta (+$kPtsGustoForma)');
      }

      if (razones.isEmpty) {
        razones.add('Disponible en tu sucursal, pero sin coincidencia '
            'directa con tu perfil facial ni tus gustos');
      }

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
        precio: precio,
        stock: stock,
        imagenUrl: url,
        puntaje: puntaje,
        maxPosible: maxPosible,
        formaCoincide: formaOk,
        colorCoincide: colorOk,
        gustoCoincide: gustoOk,
        fueraPresupuesto:
            gustos.precioMax != null && precio > gustos.precioMax!,
        forma: forma,
        razones: razones,
      ));
    }

    lista.sort((a, b) {
      final c = b.puntaje.compareTo(a.puntaje);
      return c != 0 ? c : a.precio.compareTo(b.precio);
    });
    return lista;
  }
}