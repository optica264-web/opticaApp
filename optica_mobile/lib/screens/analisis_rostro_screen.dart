import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import '../services/reconocimiento_facial_service.dart';
import '../services/recomendar_service.dart';
import '../theme/app_colors.dart';
import 'recomendaciones_screen.dart';

class AnalisisRostroScreen extends StatefulWidget {
  /// Si lo pasas, el stock se filtra por esa sucursal; si es null, se
  /// considera el stock total de todas las sucursales.
  final int? idSucursal;

  const AnalisisRostroScreen({super.key, this.idSucursal});

  @override
  State<AnalisisRostroScreen> createState() => _AnalisisRostroScreenState();
}

class _AnalisisRostroScreenState extends State<AnalisisRostroScreen> {
  final _servicio = ReconocimientoFacialService();
  CameraController? _camara;
  bool _procesando = false;
  String? _error;
  ResultadoFacial? _resultado;
  String? _genero; // 'dama' | 'varon' | null (cualquiera)

  @override
  void initState() {
    super.initState();
    _iniciarCamara();
  }

  Future<void> _iniciarCamara() async {
    try {
      final camaras = await availableCameras();
      final frontal = camaras.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.front,
        orElse: () => camaras.first,
      );
      final ctrl = CameraController(frontal, ResolutionPreset.high,
          enableAudio: false);
      await ctrl.initialize();
      if (!mounted) return;
      setState(() => _camara = ctrl);
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'No se pudo abrir la cámara. Revisa los permisos.');
      }
    }
  }

  Future<void> _capturar() async {
    final ctrl = _camara;
    if (ctrl == null || _procesando) return;
    setState(() {
      _procesando = true;
      _error = null;
    });
    try {
      final foto = await ctrl.takePicture();
      final r = await _servicio.analizar(foto.path);
      if (mounted) setState(() => _resultado = r);
    } on RostroException catch (e) {
      if (mounted) setState(() => _error = e.mensaje);
    } catch (e) {
      if (mounted) setState(() => _error = 'Error al analizar la foto: $e');
    } finally {
      if (mounted) setState(() => _procesando = false);
    }
  }

  @override
  void dispose() {
    _camara?.dispose();
    _servicio.dispose();
    super.dispose();
  }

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
              : Stack(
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
                    Center(
                      child: Container(
                        width: 240,
                        height: 320,
                        decoration: BoxDecoration(
                          border: Border.all(color: Colors.white, width: 2),
                          borderRadius: BorderRadius.circular(160),
                        ),
                      ),
                    ),
                  ],
                ),
        ),
        Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            children: [
              if (_error != null && ctrl != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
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
              const SizedBox(height: 10),
              const Text(
                'Luz natural o de ventana, sin flash. Mira de frente, con el '
                'cabello recogido y sin anteojos.',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.textMuted, fontSize: 12),
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: ElevatedButton.icon(
                  onPressed: _procesando || ctrl == null ? null : _capturar,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10)),
                  ),
                  icon: _procesando
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                              strokeWidth: 2, color: Colors.white))
                      : const Icon(Icons.face_retouching_natural),
                  label: Text(_procesando ? 'Analizando...' : 'Analizar rostro'),
                ),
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
              onPressed: () => setState(() => _resultado = null),
              child: const Text('Repetir análisis'),
            ),
          ),
          const SizedBox(height: 20),
          // Datos para calibrar los umbrales durante las pruebas.
          Text(
            'Calibración · largo/ancho ${r.rostro.largoSobreAncho.toStringAsFixed(2)} · '
            'frente ${r.rostro.frenteSobrePomulo.toStringAsFixed(2)} · '
            'mandíbula ${r.rostro.mandibulaSobrePomulo.toStringAsFixed(2)} · '
            'L ${r.piel.luminosidad.toStringAsFixed(1)} · '
            'hue ${r.piel.tono.toStringAsFixed(1)}°',
            style: const TextStyle(color: AppColors.textMuted, fontSize: 11),
          ),
        ],
      ),
    );
  }
}