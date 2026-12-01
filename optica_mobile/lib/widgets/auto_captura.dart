import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

enum EstadoCaptura {
  sinRostro,
  variosRostros,
  acercate,
  alejate,
  centrate,
  mirarAlFrente,
  ojosCerrados,
  estable,
  cuentaRegresiva,
  capturado,
}

/// Métricas de un frame. Las llena tu detector facial (ML Kit, MediaPipe...).
class MetricasRostro {
  final int rostros;

  /// Ancho del rostro / ancho de la imagen (0..1).
  final double anchoRelativo;

  /// Desvío del centro del rostro respecto al centro de la imagen (-0.5..0.5).
  final double dx, dy;

  /// Orientación de la cabeza en grados.
  final double yaw, pitch, roll;
  final bool ojosAbiertos;

  const MetricasRostro({
    required this.rostros,
    required this.anchoRelativo,
    required this.dx,
    required this.dy,
    required this.yaw,
    required this.pitch,
    required this.roll,
    required this.ojosAbiertos,
  });
}

String mensajeGuia(EstadoCaptura e) => switch (e) {
      EstadoCaptura.sinRostro => 'Busca tu rostro frente a la cámara',
      EstadoCaptura.variosRostros => 'Solo una persona, por favor',
      EstadoCaptura.acercate => 'Acércate un poco',
      EstadoCaptura.alejate => 'Aléjate un poco',
      EstadoCaptura.centrate => 'Centra tu rostro en el óvalo',
      EstadoCaptura.mirarAlFrente => 'Mira de frente, sin inclinar la cabeza',
      EstadoCaptura.ojosCerrados => 'Mantén los ojos abiertos',
      EstadoCaptura.estable => 'Perfecto, no te muevas…',
      EstadoCaptura.cuentaRegresiva => '¡Quieto!',
      EstadoCaptura.capturado => 'Analizando con IA…',
    };

/// Máquina de estados: captura sola cuando el rostro cumple todas las
/// condiciones durante un tiempo seguido y luego hace una cuenta regresiva.
class AutoCaptura {
  final VoidCallback onCapturar;
  final int framesEstables;
  final int segundosCuenta;

  /// Rango aceptado del ancho del rostro respecto al ancho visible de la
  /// vista (0..1). Debe coincidir con el tamaño del óvalo guía.
  final double minAncho;
  final double maxAncho;

  final estado = ValueNotifier<EstadoCaptura>(EstadoCaptura.sinRostro);
  final cuenta = ValueNotifier<int>(0);

  AutoCaptura({
    required this.onCapturar,
    this.framesEstables = 8,
    this.segundosCuenta = 3,
    this.minAncho = 0.35,
    this.maxAncho = 0.65,
  });

  int _ok = 0;
  Timer? _timer;

  EstadoCaptura _evaluar(MetricasRostro? m) {
    if (m == null || m.rostros == 0) return EstadoCaptura.sinRostro;
    if (m.rostros > 1) return EstadoCaptura.variosRostros;
    if (m.anchoRelativo < minAncho) return EstadoCaptura.acercate;
    if (m.anchoRelativo > maxAncho) return EstadoCaptura.alejate;
    if (m.dx.abs() > 0.08 || m.dy.abs() > 0.10) return EstadoCaptura.centrate;
    if (m.yaw.abs() > 8 || m.pitch.abs() > 8 || m.roll.abs() > 6) {
      return EstadoCaptura.mirarAlFrente;
    }
    if (!m.ojosAbiertos) return EstadoCaptura.ojosCerrados;
    return EstadoCaptura.estable;
  }

  /// Llamar en cada frame procesado (null si no hay rostro).
  void procesar(MetricasRostro? m) {
    if (estado.value == EstadoCaptura.capturado) return;
    final e = _evaluar(m);

    if (e != EstadoCaptura.estable) {
      _ok = 0;
      _cancelarCuenta();
      estado.value = e;
      return;
    }
    if (estado.value == EstadoCaptura.cuentaRegresiva) return;

    _ok++;
    estado.value = EstadoCaptura.estable;
    if (_ok >= framesEstables) _iniciarCuenta();
  }

  void _iniciarCuenta() {
    estado.value = EstadoCaptura.cuentaRegresiva;
    cuenta.value = segundosCuenta;
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      cuenta.value = cuenta.value - 1;
      if (cuenta.value <= 0) {
        t.cancel();
        _timer = null;
        estado.value = EstadoCaptura.capturado;
        onCapturar();
      }
    });
  }

  void _cancelarCuenta() {
    _timer?.cancel();
    _timer = null;
  }

  /// Volver a empezar (por ejemplo, "repetir escaneo").
  void reiniciar() {
    _ok = 0;
    _cancelarCuenta();
    cuenta.value = 0;
    estado.value = EstadoCaptura.sinRostro;
  }

  void dispose() {
    _cancelarCuenta();
    estado.dispose();
    cuenta.dispose();
  }
}

/// Óvalo guía + mensaje + cuenta regresiva. Ponlo encima de la vista previa
/// de la cámara dentro de un Stack.
class GuiaCapturaOverlay extends StatelessWidget {
  final AutoCaptura control;
  const GuiaCapturaOverlay({super.key, required this.control});

  Color _color(EstadoCaptura e) => switch (e) {
        EstadoCaptura.sinRostro => Colors.redAccent,
        EstadoCaptura.estable ||
        EstadoCaptura.cuentaRegresiva ||
        EstadoCaptura.capturado =>
          Colors.greenAccent.shade400,
        _ => Colors.amber,
      };

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: ValueListenableBuilder<EstadoCaptura>(
        valueListenable: control.estado,
        builder: (_, e, __) {
          final c = _color(e);
          return LayoutBuilder(builder: (_, box) {
            final w = box.maxWidth * 0.62;
            return Stack(
              alignment: Alignment.center,
              children: [
                Container(
                  width: w,
                  height: w * 1.3,
                  decoration: BoxDecoration(
                    borderRadius:
                        BorderRadius.all(Radius.elliptical(w / 2, w * 0.65)),
                    border: Border.all(color: c, width: 4),
                  ),
                ),
                if (e == EstadoCaptura.cuentaRegresiva)
                  ValueListenableBuilder<int>(
                    valueListenable: control.cuenta,
                    builder: (_, n, __) => Text('$n',
                        style: TextStyle(
                            color: c,
                            fontSize: 96,
                            fontWeight: FontWeight.bold,
                            shadows: const [
                              Shadow(blurRadius: 12, color: Colors.black54)
                            ])),
                  ),
                Positioned(
                  bottom: 24,
                  left: 16,
                  right: 16,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 10),
                    decoration: BoxDecoration(
                      color: Colors.black.withOpacity(0.65),
                      borderRadius: BorderRadius.circular(24),
                    ),
                    child: Text(mensajeGuia(e),
                        textAlign: TextAlign.center,
                        style: TextStyle(
                            color: c,
                            fontSize: 16,
                            fontWeight: FontWeight.bold)),
                  ),
                ),
              ],
            );
          });
        },
      ),
    );
  }
}