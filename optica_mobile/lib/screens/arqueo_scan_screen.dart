import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/arqueo.dart';
import '../services/arqueo_service.dart';
import '../services/producto_service.dart';
import '../theme/app_colors.dart';
import '../widgets/scanner_view.dart';

/// Conteo de un arqueo escaneando etiquetas con la cámara.
///
/// Dos modos:
/// - "Sumar 1 por lectura" (por defecto): cada lectura confirmada cuenta una
///   unidad. Ideal para contar unidad por unidad caminando entre estantes.
/// - Apagado: cada lectura pregunta la cantidad contada.
///
/// El código leído se busca SOLO entre los productos de este arqueo
/// (coincidencia exacta, luego normalizada, y por último parcial con
/// confirmación). Los conteos se guardan en orden, en segundo plano, para
/// que la cámara no se frene esperando a la red.
class ArqueoScanScreen extends StatefulWidget {
  final Arqueo arqueo;

  /// Lista compartida con la pantalla de detalle: se modifica en el lugar.
  final List<ArqueoDetalle> detalles;
  final ArqueoService service;

  const ArqueoScanScreen({
    super.key,
    required this.arqueo,
    required this.detalles,
    required this.service,
  });

  @override
  State<ArqueoScanScreen> createState() => _ArqueoScanScreenState();
}

class _ArqueoScanScreenState extends State<ArqueoScanScreen> {
  final _productoService = ProductoService();

  final Map<String, Set<ArqueoDetalle>> _porCodigo = {};
  final Map<String, Set<ArqueoDetalle>> _porNormalizado = {};

  bool _modoSumar = true;
  bool _pausa = false;
  ArqueoDetalle? _ultimo;
  String? _mensaje;
  Color _mensajeColor = AppColors.textMuted;

  // Cola de guardado: las escrituras salen de a una y en orden.
  Future<void> _cola = Future.value();
  int _pendientes = 0;

  @override
  void initState() {
    super.initState();
    for (final d in widget.detalles) {
      for (final c in [d.codigoProducto, d.codigoBarra]) {
        if (c == null || c.trim().isEmpty) continue;
        _porCodigo.putIfAbsent(c.trim(), () => <ArqueoDetalle>{}).add(d);
        _porNormalizado
            .putIfAbsent(normalizarCodigo(c), () => <ArqueoDetalle>{})
            .add(d);
      }
    }
  }

  // ── Lectura ─────────────────────────────────────────────────────────────

  Future<void> _onCodigo(String codigo) async {
    final limpio = codigo.trim();
    final norm = normalizarCodigo(limpio);
    if (norm.isEmpty) return;

    // 1) Exacta
    final exactos = _porCodigo[limpio];
    if (exactos != null && exactos.length == 1) {
      _aplicar(exactos.first);
      return;
    }
    if (exactos != null && exactos.length > 1) {
      _avisar('El código «$limpio» está repetido en el arqueo.', error: true);
      return;
    }

    // 2) Normalizada
    final normales = _porNormalizado[norm];
    if (normales != null && normales.length == 1) {
      _aplicar(normales.first);
      return;
    }
    if (normales != null && normales.length > 1) {
      _avisar('Varios productos coinciden con «$limpio».', error: true);
      return;
    }

    // 3) Parcial (lectura incompleta): solo si es única, y con confirmación.
    if (norm.length >= 6) {
      final parciales = widget.detalles.where((d) {
        return [d.codigoProducto, d.codigoBarra]
            .any((c) => c != null && normalizarCodigo(c).contains(norm));
      }).toList();
      if (parciales.length == 1) {
        await _confirmarParcial(limpio, parciales.first);
        return;
      }
      if (parciales.length > 1) {
        _avisar(
          'Lectura incompleta «$limpio»: coincide con ${parciales.length} '
          'productos. Acercate y reintentá.',
          error: true,
        );
        return;
      }
    }

    await _noEncontrado(limpio);
  }

  Future<void> _confirmarParcial(String leido, ArqueoDetalle d) async {
    setState(() => _pausa = true);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Lectura incompleta'),
        content: Text(
          'Se leyó «$leido». ¿Es este producto?\n\n${d.nombre}\n${d.codigoProducto ?? ''}',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('No'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Sí'),
          ),
        ],
      ),
    );
    if (!mounted) return;
    setState(() => _pausa = false);
    if (ok == true) _aplicar(d);
  }

  Future<void> _noEncontrado(String codigo) async {
    _avisar('Buscando «$codigo»…');
    try {
      final res = await _productoService.buscarPorCodigo(codigo);
      if (!mounted) return;
      if (res.isNotEmpty) {
        _avisar(
          '«${res.first.nombre}» existe en el sistema pero no está en este '
          'arqueo (tenía stock 0 cuando se creó). Si ya cargaste su stock, '
          'usá «Sincronizar stock» en el detalle del arqueo.',
          error: true,
        );
      } else {
        _avisar('Código «$codigo» no reconocido.', error: true);
      }
    } catch (_) {
      _avisar('Código «$codigo» no está en este arqueo.', error: true);
    }
  }

  // ── Conteo ──────────────────────────────────────────────────────────────

  void _aplicar(ArqueoDetalle d) {
    if (_modoSumar) {
      _setConteo(d, (d.stockContado ?? 0) + 1);
    } else {
      _pedirCantidad(d);
    }
  }

  Future<void> _pedirCantidad(ArqueoDetalle d) async {
    setState(() {
      _pausa = true;
      _ultimo = d;
    });
    final ctrl = TextEditingController(text: (d.stockContado ?? 0).toString());
    final valor = await showDialog<int>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(d.nombre),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Sistema: ${d.stockSistema}'),
            const SizedBox(height: 8),
            TextField(
              controller: ctrl,
              autofocus: true,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Cantidad contada'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancelar'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, int.tryParse(ctrl.text.trim())),
            child: const Text('Guardar'),
          ),
        ],
      ),
    );
    if (!mounted) return;
    setState(() => _pausa = false);
    if (valor != null && valor >= 0) _setConteo(d, valor);
  }

  void _setConteo(ArqueoDetalle d, int nuevo) {
    if (nuevo < 0) nuevo = 0;
    final anterior = d.stockContado;
    setState(() {
      d.stockContado = nuevo;
      _ultimo = d;
      _mensaje = null;
    });
    _encolar(
      () async {
        final ok = await widget.service.actualizarConteo(
          idDetalle: d.id,
          stockContado: nuevo,
          notas: d.notas,
        );
        if (!ok) throw Exception('el arqueo ya no está en proceso');
      },
      onError: (e) {
        if (!mounted) return;
        setState(() => d.stockContado = anterior);
        _avisar('No se pudo guardar «${d.nombre}»: $e', error: true);
      },
    );
  }

  void _encolar(
    Future<void> Function() tarea, {
    required void Function(Object) onError,
  }) {
    _pendientes++;
    _cola = _cola.then((_) async {
      try {
        await tarea();
      } catch (e) {
        onError(e);
      }
      _pendientes--;
      if (mounted) setState(() {});
    });
  }

  void _avisar(String texto, {bool error = false}) {
    if (!mounted) return;
    if (error) HapticFeedback.vibrate();
    setState(() {
      _mensaje = texto;
      _mensajeColor = error ? AppColors.error : AppColors.textMuted;
    });
  }

  // ── UI ──────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: _pendientes == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Guardando conteos… esperá un instante')),
          );
        }
      },
      child: Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(
          title: Text('Contar — Arqueo #${widget.arqueo.id}'),
          backgroundColor: AppColors.primary,
          foregroundColor: Colors.white,
        ),
        body: Column(
          children: [
            Expanded(
              flex: 5,
              child: ScannerView(onCodigo: _onCodigo, pausado: _pausa),
            ),
            _panel(),
          ],
        ),
      ),
    );
  }

  Widget _panel() {
    final total = widget.detalles.length;
    final contados = widget.detalles.where((d) => d.contado).length;

    return Expanded(
      flex: 4,
      child: Container(
        width: double.infinity,
        color: AppColors.background,
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Contados: $contados / $total',
                      style: const TextStyle(
                        color: AppColors.primary,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  if (_pendientes > 0)
                    const Text(
                      'Guardando…',
                      style: TextStyle(color: AppColors.textMuted, fontSize: 12),
                    ),
                ],
              ),
              const SizedBox(height: 6),
              LinearProgressIndicator(
                value: total == 0 ? 0 : contados / total,
                color: AppColors.primary,
                backgroundColor: AppColors.border,
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                title: const Text('Sumar 1 por lectura'),
                subtitle: Text(
                  _modoSumar
                      ? 'Cada lectura cuenta una unidad'
                      : 'Cada lectura pide la cantidad',
                ),
                value: _modoSumar,
                onChanged: (v) => setState(() => _modoSumar = v),
              ),
              if (_ultimo != null) _tarjetaUltimo(_ultimo!),
              if (_mensaje != null) _banner(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _tarjetaUltimo(ArqueoDetalle d) {
    final contado = d.stockContado;
    final dif = d.diferencia;
    final Color colorDif = dif == 0
        ? const Color(0xFF2E7D32)
        : dif < 0
            ? AppColors.error
            : const Color(0xFFA06000);
    final String textoDif = dif == 0
        ? 'Coincide con el sistema'
        : dif < 0
            ? 'Faltan ${-dif}'
            : 'Sobran $dif';

    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF0E8),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border, width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            d.nombre,
            style: const TextStyle(
              fontWeight: FontWeight.bold,
              color: AppColors.textDark,
              fontSize: 15,
            ),
          ),
          if (d.codigoProducto != null)
            Text(
              d.codigoProducto!,
              style: const TextStyle(color: AppColors.textMuted, fontSize: 12),
            ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: Text(
                  'Sistema: ${d.stockSistema}',
                  style: const TextStyle(color: AppColors.textDark),
                ),
              ),
              IconButton(
                onPressed: (contado == null || contado <= 0)
                    ? null
                    : () => _setConteo(d, contado - 1),
                icon: const Icon(Icons.remove_circle_outline),
                color: AppColors.primary,
              ),
              Text(
                '${contado ?? 0}',
                style: const TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.bold,
                  color: AppColors.primary,
                ),
              ),
              IconButton(
                onPressed: () => _setConteo(d, (contado ?? 0) + 1),
                icon: const Icon(Icons.add_circle_outline),
                color: AppColors.primary,
              ),
              IconButton(
                onPressed: () => _pedirCantidad(d),
                icon: const Icon(Icons.edit_outlined),
                color: AppColors.textMuted,
              ),
            ],
          ),
          Text(
            textoDif,
            style: TextStyle(color: colorDif, fontWeight: FontWeight.bold),
          ),
        ],
      ),
    );
  }

  Widget _banner() {
    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: _mensajeColor.withOpacity(0.08),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: _mensajeColor.withOpacity(0.4)),
      ),
      child: Text(_mensaje!, style: TextStyle(color: _mensajeColor, fontSize: 13)),
    );
  }
}