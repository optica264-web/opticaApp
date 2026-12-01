import 'dart:async';
import 'dart:io' show Platform;
import 'dart:math' as math;
import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';
import '../services/reconocimiento_facial_service.dart';
import '../services/recomendar_service.dart';
import '../theme/app_colors.dart';
import '../widgets/auto_captura.dart';
import '../widgets/gustos_sheet.dart';
import 'recomendaciones_screen.dart';

/// Datos de la detección en vivo (ya convertidos a coordenadas de la vista).
class _DeteccionLive {
  final Rect rect;
  final List<Offset> puntos;
  final double yaw, pitch, roll;
  final int rostros;
  const _DeteccionLive(
      this.rect, this.puntos, this.yaw, this.pitch, this.roll, this.rostros);
}

class AnalisisRostroScreen extends StatefulWidget {
  /// Si lo pasas, el stock se filtra por esa sucursal; si es null, se
  /// considera el stock total de todas las sucursales.
  final int? idSucursal;

  const AnalisisRostroScreen({super.key, this.idSucursal});

  @override
  State<AnalisisRostroScreen> createState() => _AnalisisRostroScreenState();
}

class _AnalisisRostroScreenState extends State<AnalisisRostroScreen> {
  static const _orientaciones = {
    DeviceOrientation.portraitUp: 0,
    DeviceOrientation.landscapeLeft: 90,
    DeviceOrientation.portraitDown: 180,
    DeviceOrientation.landscapeRight: 270,
  };

  final _servicio = ReconocimientoFacialService();

  // Detector ligero para el video en vivo (sin contornos, con clasificación
  // para saber si los ojos están abiertos).
  final _detector = FaceDetector(
    options: FaceDetectorOptions(
      enableClassification: true,
      enableLandmarks: true,
      performanceMode: FaceDetectorMode.accurate,
    ),
  );

  CameraController? _camara;
  late final AutoCaptura _auto;
  final _live = ValueNotifier<_DeteccionLive?>(null);

  bool _detectando = false;
  bool _capturando = false;
  bool _analizando = false;
  bool _disposed = false;
  int _ultimoFrameMs = 0;
  Size _vista = Size.zero;

  String? _error;
  ResultadoFacial? _resultado;
  String? _genero; // 'dama' | 'varon' | null (cualquiera)
  Gustos _gustos = const Gustos();

  @override
  void initState() {
    super.initState();
    // El ancho se mide respecto al ancho visible; el óvalo ocupa ~62%.
    _auto = AutoCaptura(
      onCapturar: _capturar,
      minAncho: 0.42,
      maxAncho: 0.80,
    );
    _iniciarCamara();
  }

  // ───────────────────────────── Cámara ─────────────────────────────

  Future<void> _iniciarCamara() async {
    try {
      final camaras = await availableCameras();
      final frontal = camaras.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.front,
        orElse: () => camaras.first,
      );
      final ctrl = CameraController(
        frontal,
        ResolutionPreset.high,
        enableAudio: false,
        imageFormatGroup: Platform.isAndroid
            ? ImageFormatGroup.nv21
            : ImageFormatGroup.bgra8888,
      );
      await ctrl.initialize();
      if (!mounted) {
        await ctrl.dispose();
        return;
      }
      setState(() => _camara = ctrl);
      await _iniciarStream();
    } catch (_) {
      if (mounted) {
        setState(() =>
            _error = 'No se pudo abrir la cámara. Revisa los permisos.');
      }
    }
  }

  Future<void> _iniciarStream() async {
    final c = _camara;
    if (c == null || _disposed || c.value.isStreamingImages) return;
    await c.startImageStream(_onFrame);
  }

  // ───────────────────────────── Detección en vivo ─────────────────────────────

  void _onFrame(CameraImage image) {
    if (_detectando || _capturando || _disposed) return;
    final ahora = DateTime.now().millisecondsSinceEpoch;
    if (ahora - _ultimoFrameMs < 120) return; // ~8 análisis por segundo
    _ultimoFrameMs = ahora;
    _detectando = true;
    _procesarFrame(image).whenComplete(() => _detectando = false);
  }

  InputImage? _aInputImage(CameraImage image, CameraController ctrl) {
    final sensor = ctrl.description.sensorOrientation;
    InputImageRotation? rotation;
    if (Platform.isIOS) {
      rotation = InputImageRotationValue.fromRawValue(sensor);
    } else if (Platform.isAndroid) {
      var comp = _orientaciones[ctrl.value.deviceOrientation];
      if (comp == null) return null;
      if (ctrl.description.lensDirection == CameraLensDirection.front) {
        comp = (sensor + comp) % 360;
      } else {
        comp = (sensor - comp + 360) % 360;
      }
      rotation = InputImageRotationValue.fromRawValue(comp);
    }
    if (rotation == null) return null;

    final format = InputImageFormatValue.fromRawValue(image.format.raw);
    if (format == null ||
        (Platform.isAndroid && format != InputImageFormat.nv21) ||
        (Platform.isIOS && format != InputImageFormat.bgra8888)) {
      return null;
    }
    if (image.planes.length != 1) return null;
    final plane = image.planes.first;

    return InputImage.fromBytes(
      bytes: plane.bytes,
      metadata: InputImageMetadata(
        size: Size(image.width.toDouble(), image.height.toDouble()),
        rotation: rotation,
        format: format,
        bytesPerRow: plane.bytesPerRow,
      ),
    );
  }

  /// Convierte un punto de la imagen (ya girada) a coordenadas de la vista,
  /// considerando el recorte "cover" y el espejo de la cámara frontal.
  Offset _aVista(double x, double y, double imgW, double imgH, bool espejo) {
    final s = math.max(_vista.width / imgW, _vista.height / imgH);
    var dx = x * s - (imgW * s - _vista.width) / 2;
    final dy = y * s - (imgH * s - _vista.height) / 2;
    if (espejo) dx = _vista.width - dx;
    return Offset(dx, dy);
  }

  Future<void> _procesarFrame(CameraImage image) async {
    final ctrl = _camara;
    if (ctrl == null || _vista == Size.zero) return;
    final input = _aInputImage(image, ctrl);
    if (input == null) return;

    try {
      final caras = await _detector.processImage(input);
      if (_disposed || _capturando) return;

      if (caras.isEmpty) {
        _live.value = null;
        _auto.procesar(null);
        return;
      }

      final rot = input.metadata!.rotation;
      final girada = rot == InputImageRotation.rotation90deg ||
          rot == InputImageRotation.rotation270deg;
      final imgW = (girada ? image.height : image.width).toDouble();
      final imgH = (girada ? image.width : image.height).toDouble();
      final espejo = ctrl.description.lensDirection == CameraLensDirection.front;

      // Rostro más grande.
      final cara = caras.reduce((a, b) =>
          a.boundingBox.width * a.boundingBox.height >=
                  b.boundingBox.width * b.boundingBox.height
              ? a
              : b);
      final bb = cara.boundingBox;

      final rect = Rect.fromPoints(
        _aVista(bb.left, bb.top, imgW, imgH, espejo),
        _aVista(bb.right, bb.bottom, imgW, imgH, espejo),
      );
      final puntos = <Offset>[
        for (final l in cara.landmarks.values)
          if (l != null)
            _aVista(l.position.x.toDouble(), l.position.y.toDouble(), imgW,
                imgH, espejo),
      ];

      final escala = math.max(_vista.width / imgW, _vista.height / imgH);
      final anchoVisible = _vista.width / escala; // en px de imagen
      final yaw = cara.headEulerAngleY ?? 0;
      final pitch = cara.headEulerAngleX ?? 0;
      final roll = cara.headEulerAngleZ ?? 0;

      _live.value = _DeteccionLive(rect, puntos, yaw, pitch, roll, caras.length);
      _auto.procesar(MetricasRostro(
        rostros: caras.length,
        anchoRelativo: bb.width / anchoVisible,
        dx: rect.center.dx / _vista.width - 0.5,
        dy: rect.center.dy / _vista.height - 0.5,
        yaw: yaw,
        pitch: pitch,
        roll: roll,
        ojosAbiertos: (cara.leftEyeOpenProbability ?? 1) > 0.4 &&
            (cara.rightEyeOpenProbability ?? 1) > 0.4,
      ));
    } catch (_) {
      // Un frame fallido no debe romper la detección.
    }
  }

  // ───────────────────────────── Captura y análisis ─────────────────────────────

  Future<void> _capturar() async {
    final ctrl = _camara;
    if (ctrl == null || _capturando || _disposed) return;
    _capturando = true;
    if (mounted) {
      setState(() {
        _analizando = true;
        _error = null;
      });
    }
    try {
      if (ctrl.value.isStreamingImages) await ctrl.stopImageStream();
      await Future.delayed(const Duration(milliseconds: 150));
      final foto = await ctrl.takePicture();
      final r = await _servicio.analizar(foto.path);
      if (mounted) setState(() => _resultado = r);
    } on RostroException catch (e) {
      unawaited(_reintentar(e.mensaje));
    } catch (e) {
      unawaited(_reintentar('Error al analizar la foto: $e'));
    } finally {
      if (mounted) setState(() => _analizando = false);
    }
  }

  Future<void> _reintentar(String mensaje) async {
    if (mounted) setState(() => _error = mensaje);
    await Future.delayed(const Duration(milliseconds: 2500));
    if (!mounted) return;
    setState(() => _error = null);
    await _reiniciar();
  }

  Future<void> _reiniciar() async {
    _capturando = false;
    _auto.reiniciar();
    _live.value = null;
    await _iniciarStream();
  }

  @override
  void dispose() {
    _disposed = true;
    _auto.dispose();
    _live.dispose();
    _camara?.dispose();
    _detector.close();
    _servicio.dispose();
    super.dispose();
  }

  // ───────────────────────────── UI ─────────────────────────────

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('Recomendar monturas'),
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
      ),
      body: _resultado != null ? _vistaResultado(_resultado!) : _vistaCamara(),
    );
  }

  Widget _vistaCamara() {
    final ctrl = _camara;
    return Column(
      children: [
        Expanded(
          child: ctrl == null || !ctrl.value.isInitialized
              ? Center(
                  child: _error != null
                      ? Padding(
                          padding: const EdgeInsets.all(24),
                          child: Text(_error!, textAlign: TextAlign.center),
                        )
                      : const CircularProgressIndicator(),
                )
              : LayoutBuilder(builder: (_, box) {
                  _vista = Size(box.maxWidth, box.maxHeight);
                  return Stack(
                    fit: StackFit.expand,
                    children: [
                      ClipRect(
                        child: FittedBox(
                          fit: BoxFit.cover,
                          child: SizedBox(
                            width: ctrl.value.previewSize!.height,
                            height: ctrl.value.previewSize!.width,
                            child: CameraPreview(ctrl),
                          ),
                        ),
                      ),
                      // Detección de la IA en vivo (esquinas + puntos).
                      CustomPaint(
                          painter: _DeteccionPainter(_live, _auto.estado)),
                      // Óvalo guía, mensajes y cuenta regresiva.
                      GuiaCapturaOverlay(control: _auto),
                      // Datos en vivo de la IA.
                      Positioned(
                        top: 10,
                        left: 10,
                        child: ValueListenableBuilder<_DeteccionLive?>(
                          valueListenable: _live,
                          builder: (_, d, __) => Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 10, vertical: 6),
                            decoration: BoxDecoration(
                              color: Colors.black.withOpacity(0.6),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(
                              d == null
                                  ? 'IA: buscando rostro…'
                                  : 'IA: rostro detectado\n'
                                      'Giro ${d.yaw.toStringAsFixed(0)}° · '
                                      'Cabeceo ${d.pitch.toStringAsFixed(0)}° · '
                                      'Inclin. ${d.roll.toStringAsFixed(0)}°',
                              style: const TextStyle(
                                  color: Colors.white, fontSize: 11),
                            ),
                          ),
                        ),
                      ),
                      if (_analizando)
                        Container(
                          color: Colors.black54,
                          child: const Center(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                CircularProgressIndicator(color: Colors.white),
                                SizedBox(height: 12),
                                Text('Analizando tu rostro con IA…',
                                    style: TextStyle(
                                        color: Colors.white, fontSize: 15)),
                              ],
                            ),
                          ),
                        ),
                    ],
                  );
                }),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 12),
          child: Column(
            children: [
              if (_error != null && ctrl != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Text(_error!,
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: AppColors.error)),
                ),
              const Text('Recomendar para:',
                  style: TextStyle(color: AppColors.textMuted, fontSize: 12)),
              const SizedBox(height: 4),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (final (txt, val) in const [
                    ('Cualquiera', null),
                    ('Dama', 'dama'),
                    ('Varón', 'varon'),
                  ])
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: ChoiceChip(
                        label: Text(txt),
                        selected: _genero == val,
                        selectedColor: AppColors.primary.withOpacity(0.2),
                        onSelected: (_) => setState(() => _genero = val),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 6),
              OutlinedButton.icon(
                onPressed: () async {
                  final g = await mostrarGustos(context, _gustos);
                  if (g != null && mounted) setState(() => _gustos = g);
                },
                icon: const Icon(Icons.favorite_border, size: 18),
                label: Text(
                  _gustos.vacio
                      ? 'Mis gustos (color, forma, presupuesto)'
                      : 'Mis gustos: ${_gustos.resumen}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12),
                ),
              ),
              const SizedBox(height: 6),
              const Text(
                'Solo mira de frente dentro del óvalo: la foto se toma sola '
                'cuando todo está bien. Luz natural, sin flash, cabello '
                'recogido y sin anteojos.',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.textMuted, fontSize: 12),
              ),
              // Respaldo discreto por si algún día falla el modo automático.
              TextButton(
                onPressed:
                    (_capturando || ctrl == null) ? null : () => _capturar(),
                child: const Text('Capturar manualmente',
                    style: TextStyle(fontSize: 12)),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _vistaResultado(ResultadoFacial r) {
    final formas = (kFormasPorRostro[r.rostro.forma] ?? {})
        .map((f) => kNombreForma[f] ?? f)
        .toList();

    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Rostro ${r.rostro.forma.nombre.toLowerCase()}',
              style: const TextStyle(
                  color: AppColors.textDark,
                  fontSize: 22,
                  fontWeight: FontWeight.bold)),
          const SizedBox(height: 6),
          Text(r.rostro.forma.descripcion,
              style: const TextStyle(color: AppColors.textMuted)),
          const SizedBox(height: 20),
          Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: r.piel.color,
                  shape: BoxShape.circle,
                  border: Border.all(color: AppColors.border, width: 1.5),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'Piel ${r.piel.claridad.nombre.toLowerCase()} · '
                  'subtono ${r.piel.subtono.nombre.toLowerCase()}',
                  style: const TextStyle(
                      color: AppColors.textDark,
                      fontSize: 15,
                      fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          const Text('Formas de montura que te favorecen',
              style: TextStyle(
                  color: AppColors.textDark,
                  fontSize: 14,
                  fontWeight: FontWeight.bold)),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: formas
                .map((e) => Chip(
                      label: Text(e),
                      backgroundColor: Colors.white,
                      side: const BorderSide(color: AppColors.border),
                    ))
                .toList(),
          ),
          const SizedBox(height: 20),
          _tarjetaMedidas(r),
          const SizedBox(height: 24),
          SizedBox(
            width: double.infinity,
            height: 48,
            child: ElevatedButton.icon(
              onPressed: () => Navigator.of(context).push(MaterialPageRoute(
                builder: (_) => RecomendacionesScreen(
                  resultado: r,
                  idSucursal: widget.idSucursal,
                  generoInicial: _genero,
                  gustos: _gustos,
                ),
              )),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10)),
              ),
              icon: const Icon(Icons.visibility_outlined),
              label: const Text('Ver monturas recomendadas'),
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            height: 46,
            child: OutlinedButton(
              onPressed: () async {
                setState(() {
                  _resultado = null;
                  _error = null;
                });
                await _reiniciar();
              },
              child: const Text('Repetir análisis'),
            ),
          ),
        ],
      ),
    );
  }

  /// Medidas reales que calculó la IA (útil para explicar y calibrar).
  Widget _tarjetaMedidas(ResultadoFacial r) {
    Widget fila(String k, String v) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: Row(
            children: [
              Expanded(
                child: Text(k,
                    style: const TextStyle(
                        color: AppColors.textMuted, fontSize: 12)),
              ),
              Text(v,
                  style: const TextStyle(
                      color: AppColors.textDark,
                      fontSize: 12,
                      fontWeight: FontWeight.bold)),
            ],
          ),
        );

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border, width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('MEDIDAS CALCULADAS POR LA IA',
              style: TextStyle(
                  color: AppColors.primary,
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 1.5)),
          const SizedBox(height: 8),
          fila('Puntos de contorno detectados', '${r.puntosContorno}'),
          fila('Largo / ancho del rostro',
              r.rostro.largoSobreAncho.toStringAsFixed(2)),
          fila('Frente / pómulos',
              r.rostro.frenteSobrePomulo.toStringAsFixed(2)),
          fila('Mandíbula / pómulos',
              r.rostro.mandibulaSobrePomulo.toStringAsFixed(2)),
          fila('Luminosidad de la piel (L*)',
              r.piel.luminosidad.toStringAsFixed(1)),
          fila('Tono de la piel (hue)', '${r.piel.tono.toStringAsFixed(1)}°'),
          fila('Tiempo de análisis', '${r.tiempoMs} ms'),
        ],
      ),
    );
  }
}

/// Dibuja las esquinas del rostro y los puntos que detecta la IA en vivo.
class _DeteccionPainter extends CustomPainter {
  final ValueNotifier<_DeteccionLive?> live;
  final ValueNotifier<EstadoCaptura> estado;

  _DeteccionPainter(this.live, this.estado)
      : super(repaint: Listenable.merge([live, estado]));

  @override
  void paint(Canvas canvas, Size size) {
    final d = live.value;
    if (d == null) return;

    final ok = estado.value == EstadoCaptura.estable ||
        estado.value == EstadoCaptura.cuentaRegresiva ||
        estado.value == EstadoCaptura.capturado;
    final color = ok ? Colors.greenAccent : Colors.amber;

    final trazo = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;
    final r = d.rect;
    final l = math.min(r.width, r.height) * 0.22;

    canvas.drawLine(r.topLeft, r.topLeft + Offset(l, 0), trazo);
    canvas.drawLine(r.topLeft, r.topLeft + Offset(0, l), trazo);
    canvas.drawLine(r.topRight, r.topRight + Offset(-l, 0), trazo);
    canvas.drawLine(r.topRight, r.topRight + Offset(0, l), trazo);
    canvas.drawLine(r.bottomLeft, r.bottomLeft + Offset(l, 0), trazo);
    canvas.drawLine(r.bottomLeft, r.bottomLeft + Offset(0, -l), trazo);
    canvas.drawLine(r.bottomRight, r.bottomRight + Offset(-l, 0), trazo);
    canvas.drawLine(r.bottomRight, r.bottomRight + Offset(0, -l), trazo);

    final punto = Paint()..color = color;
    for (final o in d.puntos) {
      canvas.drawCircle(o, 3.5, punto);
    }
  }

  @override
  bool shouldRepaint(covariant _DeteccionPainter old) => true;
}