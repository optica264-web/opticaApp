import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../theme/app_colors.dart';

class ScannerView extends StatefulWidget {

  final void Function(String codigo) onCodigo;

  final bool pausado;

  final int lecturasRequeridas;
  final int reArmadoMs;

  const ScannerView({
    super.key,
    required this.onCodigo,
    this.pausado = false,
    this.lecturasRequeridas = 2,
    this.reArmadoMs = 700,
  });

  @override
  State<ScannerView> createState() => _ScannerViewState();
}

class _ScannerViewState extends State<ScannerView> {
  late final MobileScannerController _controller = MobileScannerController(
    formats: const [
      BarcodeFormat.code39,
      BarcodeFormat.code128,
      BarcodeFormat.ean13,
      BarcodeFormat.ean8,
      BarcodeFormat.upcA,
      BarcodeFormat.upcE,
    ],
    detectionSpeed: DetectionSpeed.normal,
    detectionTimeoutMs: 120,
    cameraResolution: const Size(1920, 1080),
    facing: CameraFacing.back,
  );

  // Confirmación por lecturas repetidas.
  String? _candidato;
  int _candidatoLecturas = 0;
  DateTime _candidatoTs = DateTime.fromMillisecondsSinceEpoch(0);

  // Control de "ya aceptado y sigue en cuadro".
  final Map<String, DateTime> _ultimoVisto = {};
  final Set<String> _aceptados = {};

  bool _acierto = false;
  Timer? _timerAcierto;
  bool _linterna = false;
  double _zoom = 0;

  @override
  void dispose() {
    _timerAcierto?.cancel();
    _controller.dispose();
    super.dispose();
  }

  /// Si hay varios códigos en la imagen, devuelve el más cercano al centro.
  String? _elegirCentral(BarcodeCapture capture) {
    final candidatos = capture.barcodes
        .where((b) => (b.rawValue ?? '').isNotEmpty)
        .toList();
    if (candidatos.isEmpty) return null;
    if (candidatos.length == 1) return candidatos.first.rawValue;

    final size = capture.size;
    if (size.isEmpty) return candidatos.first.rawValue;
    final centro = Offset(size.width / 2, size.height / 2);

    double distancia(Barcode b) {
      final pts = b.corners;
      if (pts.isEmpty) return double.infinity;
      final cx = pts.map((p) => p.dx).reduce((a, c) => a + c) / pts.length;
      final cy = pts.map((p) => p.dy).reduce((a, c) => a + c) / pts.length;
      return (Offset(cx, cy) - centro).distance;
    }

    candidatos.sort((a, b) => distancia(a).compareTo(distancia(b)));
    return candidatos.first.rawValue;
  }

  void _onDetect(BarcodeCapture capture) {
    final valor = _elegirCentral(capture);
    if (valor == null) return;

    final ahora = DateTime.now();
    final visto = _ultimoVisto[valor];
    // Se registra siempre, incluso en pausa, para saber si sigue en cuadro.
    _ultimoVisto[valor] = ahora;

    if (widget.pausado) {
      _candidato = null;
      _candidatoLecturas = 0;
      return;
    }

    // Ya aceptado: solo se vuelve a aceptar si estuvo fuera de cuadro.
    if (_aceptados.contains(valor)) {
      final ausenteMs =
          visto == null ? 1 << 30 : ahora.difference(visto).inMilliseconds;
      if (ausenteMs < widget.reArmadoMs) return;
      _aceptados.remove(valor);
    }

    // Confirmación: el mismo valor, varias veces seguidas.
    if (_candidato == valor &&
        ahora.difference(_candidatoTs).inMilliseconds <= 1200) {
      _candidatoLecturas++;
    } else {
      _candidato = valor;
      _candidatoLecturas = 1;
    }
    _candidatoTs = ahora;

    if (_candidatoLecturas >= widget.lecturasRequeridas) {
      _candidato = null;
      _candidatoLecturas = 0;
      _aceptados.add(valor);
      HapticFeedback.mediumImpact();
      _destellar();
      widget.onCodigo(valor);
    }
  }

  void _destellar() {
    _timerAcierto?.cancel();
    setState(() => _acierto = true);
    _timerAcierto = Timer(const Duration(milliseconds: 450), () {
      if (mounted) setState(() => _acierto = false);
    });
  }

  Future<void> _alternarLinterna() async {
    try {
      await _controller.toggleTorch();
      if (mounted) setState(() => _linterna = !_linterna);
    } catch (_) {}
  }

  Future<void> _cambiarZoom(double valor) async {
    setState(() => _zoom = valor);
    try {
      await _controller.setZoomScale(valor);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        MobileScanner(controller: _controller, onDetect: _onDetect),
        Center(
          child: IgnorePointer(
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              width: 280,
              height: 160,
              decoration: BoxDecoration(
                border: Border.all(
                  color: _acierto ? Colors.greenAccent : AppColors.primary,
                  width: _acierto ? 5 : 3,
                ),
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
        ),
        Positioned(
          top: 8,
          left: 0,
          right: 0,
          child: Center(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              decoration: BoxDecoration(
                color: Colors.black54,
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Text(
                'Etiqueta plana y dentro del marco',
                style: TextStyle(color: Colors.white, fontSize: 12),
              ),
            ),
          ),
        ),
        Positioned(
          left: 8,
          right: 8,
          bottom: 8,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            decoration: BoxDecoration(
              color: Colors.black54,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                IconButton(
                  tooltip: 'Linterna',
                  onPressed: _alternarLinterna,
                  icon: Icon(
                    _linterna ? Icons.flash_on : Icons.flash_off,
                    color: Colors.white,
                  ),
                ),
                const Icon(Icons.zoom_out, color: Colors.white70, size: 20),
                Expanded(
                  child: Slider(
                    value: _zoom,
                    onChanged: _cambiarZoom,
                  ),
                ),
                const Icon(Icons.zoom_in, color: Colors.white70, size: 20),
                const SizedBox(width: 8),
              ],
            ),
          ),
        ),
      ],
    );
  }
}