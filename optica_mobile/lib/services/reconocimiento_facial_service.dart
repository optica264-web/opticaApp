import 'dart:io';
import 'dart:math';
import 'dart:ui' show Color;
import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';
import 'package:image/image.dart' as img;

/// Ángulo máximo (grados) de inclinación de cabeza aceptado para analizar.
const double kAnguloMax = 8;

enum FormaRostro { ovalado, redondo, cuadrado, corazon, alargado, diamante }

extension FormaRostroInfo on FormaRostro {
  String get nombre => const {
        FormaRostro.ovalado: 'Ovalado',
        FormaRostro.redondo: 'Redondo',
        FormaRostro.cuadrado: 'Cuadrado',
        FormaRostro.corazon: 'Corazón',
        FormaRostro.alargado: 'Alargado',
        FormaRostro.diamante: 'Diamante',
      }[this]!;

  String get descripcion => const {
        FormaRostro.ovalado:
            'Proporciones equilibradas, casi cualquier montura te favorece.',
        FormaRostro.redondo:
            'Ancho y largo similares. Conviene dar estructura y ángulos.',
        FormaRostro.cuadrado:
            'Mandíbula marcada. Conviene suavizar con formas curvas.',
        FormaRostro.corazon:
            'Frente amplia y mentón estrecho. Conviene equilibrar la parte inferior.',
        FormaRostro.alargado:
            'Rostro más largo que ancho. Conviene acortar visualmente.',
        FormaRostro.diamante:
            'Pómulos prominentes, frente y mandíbula más estrechas.',
      }[this]!;
}

enum Subtono { calido, frio, neutro }

extension SubtonoInfo on Subtono {
  String get nombre => const {
        Subtono.calido: 'Cálido',
        Subtono.frio: 'Frío',
        Subtono.neutro: 'Neutro',
      }[this]!;
}

enum Claridad { clara, media, oscura }

extension ClaridadInfo on Claridad {
  String get nombre => const {
        Claridad.clara: 'Clara',
        Claridad.media: 'Media',
        Claridad.oscura: 'Oscura',
      }[this]!;
}

class ResultadoRostro {
  final FormaRostro forma;
  final double largoSobreAncho;
  final double frenteSobrePomulo;
  final double mandibulaSobrePomulo;
  ResultadoRostro(this.forma, this.largoSobreAncho, this.frenteSobrePomulo,
      this.mandibulaSobrePomulo);
}

class ResultadoPiel {
  final Subtono subtono;
  final Claridad claridad;
  final Color color;
  final double luminosidad;
  final double tono;
  ResultadoPiel(
      this.subtono, this.claridad, this.color, this.luminosidad, this.tono);
}

class ResultadoFacial {
  final ResultadoRostro rostro;
  final ResultadoPiel piel;

  /// Cuánto tardó el análisis completo (ms). Para mostrar en la demo.
  final int tiempoMs;

  /// Total de puntos de contorno que detectó el modelo. Para la demo.
  final int puntosContorno;

  ResultadoFacial(this.rostro, this.piel,
      {this.tiempoMs = 0, this.puntosContorno = 0});
}

class RostroException implements Exception {
  final String mensaje;
  RostroException(this.mensaje);
  @override
  String toString() => mensaje;
}

// ───────────────────────── Servicio ─────────────────────────

class ReconocimientoFacialService {
  static const double _hueFrioMax = 50;
  static const double _hueCalidoMin = 58;

  final FaceDetector _detector = FaceDetector(
    options: FaceDetectorOptions(
      enableContours: true,
      enableLandmarks: true,
      performanceMode: FaceDetectorMode.accurate,
    ),
  );

  Future<ResultadoFacial> analizar(String rutaOriginal) async {
    final reloj = Stopwatch()..start();
    final rutaNorm = '$rutaOriginal.norm.jpg';
    try {
      final bytes = await File(rutaOriginal).readAsBytes();
      var imagen = img.decodeImage(bytes);
      if (imagen == null) throw RostroException('No se pudo leer la foto.');
      imagen = img.bakeOrientation(imagen);
      if (imagen.width > 1024) imagen = img.copyResize(imagen, width: 1024);
      await File(rutaNorm).writeAsBytes(img.encodeJpg(imagen, quality: 92));

      final caras =
          await _detector.processImage(InputImage.fromFilePath(rutaNorm));
      if (caras.isEmpty) throw RostroException('No se detectó ningún rostro.');
      if (caras.length > 1) {
        throw RostroException(
            'Se detectó más de un rostro. Que aparezca solo uno.');
      }
      final cara = caras.first;

      final ang = [
        cara.headEulerAngleX ?? 0,
        cara.headEulerAngleY ?? 0,
        cara.headEulerAngleZ ?? 0,
      ];
      if (ang.any((a) => a.abs() > kAnguloMax)) {
        throw RostroException(
            'Mira de frente a la cámara, sin inclinar la cabeza.');
      }

      final rostro = _analizarForma(cara);
      final piel = _analizarPiel(imagen, cara);
      final puntos = cara.contours.values
          .fold<int>(0, (s, c) => s + (c?.points.length ?? 0));

      reloj.stop();
      return ResultadoFacial(rostro, piel,
          tiempoMs: reloj.elapsedMilliseconds, puntosContorno: puntos);
    } finally {
      // Limpia el archivo temporal normalizado.
      try {
        final f = File(rutaNorm);
        if (await f.exists()) await f.delete();
      } catch (_) {}
    }
  }

  // ───────── Forma del rostro ─────────

  ResultadoRostro _analizarForma(Face cara) {
    final pts = cara.contours[FaceContourType.face]?.points;
    if (pts == null || pts.length < 20) {
      throw RostroException('No se pudo leer el contorno del rostro.');
    }
    final top = pts.map((p) => p.y).reduce(min).toDouble();
    final bottom = pts.map((p) => p.y).reduce(max).toDouble();
    final alto = bottom - top;
    final cx = pts.map((p) => p.x).reduce((a, b) => a + b) / pts.length;

    final frente = _anchoEn(pts, cx, top, alto, 0.22);
    final pomulo = _anchoEn(pts, cx, top, alto, 0.45);
    final mandibula = _anchoEn(pts, cx, top, alto, 0.78);

    final largo = alto / pomulo;
    final f = frente / pomulo;
    final m = mandibula / pomulo;
    return ResultadoRostro(_clasificar(largo, f, m), largo, f, m);
  }

  /// Umbrales heurísticos: ajustar probando con fotos reales.
  FormaRostro _clasificar(double largo, double f, double m) {
    if (largo > 1.5) return FormaRostro.alargado;
    if (largo < 1.25) {
      return m >= 0.85 ? FormaRostro.cuadrado : FormaRostro.redondo;
    }
    if (f < 0.8 && m < 0.8) return FormaRostro.diamante;
    if (f > m + 0.08 && m < 0.78) return FormaRostro.corazon;
    return FormaRostro.ovalado;
  }

  double _anchoEn(List<Point<int>> pts, double cx, double top, double alto,
      double fraccion) {
    final y = top + alto * fraccion;
    var banda = alto * 0.06;
    double izq = 0, der = 0;
    while (banda < alto) {
      izq = 0;
      der = 0;
      for (final p in pts) {
        if ((p.y - y).abs() <= banda) {
          final d = p.x - cx;
          if (d < 0) izq = max(izq, -d);
          if (d > 0) der = max(der, d);
        }
      }
      if (izq > 0 && der > 0) break;
      banda *= 1.5;
    }
    return izq + der;
  }

  // ───────── Tono de piel ─────────

  ResultadoPiel _analizarPiel(img.Image im, Face cara) {
    final bb = cara.boundingBox;
    final centros = <Point<int>>[];
    final izq = cara.landmarks[FaceLandmarkType.leftCheek]?.position;
    final der = cara.landmarks[FaceLandmarkType.rightCheek]?.position;
    if (izq != null) centros.add(izq);
    if (der != null) centros.add(der);
    if (centros.isEmpty) {
      centros.add(Point<int>((bb.left + bb.width * 0.28).round(),
          (bb.top + bb.height * 0.6).round()));
      centros.add(Point<int>((bb.left + bb.width * 0.72).round(),
          (bb.top + bb.height * 0.6).round()));
    }

    final radio = max(3, (bb.width * 0.05).round());
    final rs = <int>[], gs = <int>[], bs = <int>[];

    for (final c in centros) {
      for (var y = c.y - radio; y <= c.y + radio; y += 2) {
        for (var x = c.x - radio; x <= c.x + radio; x += 2) {
          if (x < 0 || y < 0 || x >= im.width || y >= im.height) continue;
          final p = im.getPixel(x, y);
          final r = p.r.toInt(), g = p.g.toInt(), b = p.b.toInt();
          final lum = 0.299 * r + 0.587 * g + 0.114 * b;
          if (lum < 40 || lum > 245) continue; // descarta sombras y brillos
          rs.add(r);
          gs.add(g);
          bs.add(b);
        }
      }
    }
    if (rs.length < 20) {
      throw RostroException(
          'No se pudo leer el color de la piel. Mejora la luz.');
    }

    int mediana(List<int> v) {
      v.sort();
      return v[v.length ~/ 2];
    }

    final r = mediana(rs), g = mediana(gs), b = mediana(bs);
    final lab = _rgbToLab(r, g, b);
    final hue = atan2(lab[2], lab[1]) * 180 / pi;

    final subtono = hue < _hueFrioMax
        ? Subtono.frio
        : (hue > _hueCalidoMin ? Subtono.calido : Subtono.neutro);
    final claridad = lab[0] > 65
        ? Claridad.clara
        : (lab[0] >= 50 ? Claridad.media : Claridad.oscura);

    return ResultadoPiel(
        subtono, claridad, Color.fromARGB(255, r, g, b), lab[0], hue);
  }

  List<double> _rgbToLab(int r, int g, int b) {
    double lin(int c) {
      final v = c / 255;
      return v <= 0.04045
          ? v / 12.92
          : pow((v + 0.055) / 1.055, 2.4).toDouble();
    }

    final R = lin(r), G = lin(g), B = lin(b);
    final x = (0.4124 * R + 0.3576 * G + 0.1805 * B) / 0.95047;
    final y = 0.2126 * R + 0.7152 * G + 0.0722 * B;
    final z = (0.0193 * R + 0.1192 * G + 0.9505 * B) / 1.08883;
    double f(double t) =>
        t > 0.008856 ? pow(t, 1 / 3).toDouble() : 7.787 * t + 16 / 116;
    final fx = f(x), fy = f(y), fz = f(z);
    return [116 * fy - 16, 500 * (fx - fy), 200 * (fy - fz)];
  }

  void dispose() => _detector.close();
}