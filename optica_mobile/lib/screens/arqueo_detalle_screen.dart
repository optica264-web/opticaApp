import 'package:flutter/material.dart';

import '../models/arqueo.dart';
import '../services/arqueo_service.dart';
import '../theme/app_colors.dart';
import 'arqueo_scan_screen.dart';

enum _Filtro { todos, pendientes, diferencias }

/// Detalle de un arqueo: progreso, lista de productos con lo contado vs el
/// sistema, edición manual, escaneo con cámara, sincronizar y cerrar.
class ArqueoDetalleScreen extends StatefulWidget {
  final Arqueo arqueo;
  const ArqueoDetalleScreen({super.key, required this.arqueo});

  @override
  State<ArqueoDetalleScreen> createState() => _ArqueoDetalleScreenState();
}

class _ArqueoDetalleScreenState extends State<ArqueoDetalleScreen> {
  final _service = ArqueoService();
  late Arqueo _arqueo;
  List<ArqueoDetalle> _detalles = [];
  bool _cargando = true;
  bool _ocupado = false;
  String? _error;
  _Filtro _filtro = _Filtro.todos;
  String _busqueda = '';

  @override
  void initState() {
    super.initState();
    _arqueo = widget.arqueo;
    _cargar();
  }

  Future<void> _cargar() async {
    setState(() {
      _cargando = true;
      _error = null;
    });
    try {
      final arqueo = await _service.getArqueo(_arqueo.id);
      final detalles = await _service.getDetalle(_arqueo.id);
      detalles.sort(
        (a, b) => a.nombre.toLowerCase().compareTo(b.nombre.toLowerCase()),
      );
      if (!mounted) return;
      setState(() {
        if (arqueo != null) _arqueo = arqueo;
        _detalles = detalles;
        _cargando = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'No se pudo cargar el arqueo: $e';
        _cargando = false;
      });
    }
  }

  List<ArqueoDetalle> get _visibles {
    final terminos = _busqueda
        .trim()
        .toLowerCase()
        .split(' ')
        .where((t) => t.isNotEmpty)
        .toList();
    return _detalles.where((d) {
      if (_filtro == _Filtro.pendientes && d.contado) return false;
      if (_filtro == _Filtro.diferencias && (!d.contado || d.diferencia == 0)) {
        return false;
      }
      if (terminos.isEmpty) return true;
      final texto = '${d.nombre} ${d.codigoProducto ?? ''} ${d.codigoBarra ?? ''} '
              '${d.marca ?? ''} ${d.modelo ?? ''} ${d.color ?? ''}'
          .toLowerCase();
      return terminos.every((t) => texto.contains(t));
    }).toList();
  }

  void _snack(String texto) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(texto)));
  }

  // ── Acciones ────────────────────────────────────────────────────────────

  Future<void> _escanear() async {
    await Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => ArqueoScanScreen(
        arqueo: _arqueo,
        detalles: _detalles,
        service: _service,
      ),
    ));
    // La pantalla de escaneo modifica los mismos objetos: solo refrescamos.
    if (mounted) setState(() {});
  }

  Future<void> _editar(ArqueoDetalle d) async {
    if (!_arqueo.enProceso) return;
    final cantCtrl = TextEditingController(text: d.stockContado?.toString() ?? '');
    final notasCtrl = TextEditingController(text: d.notas ?? '');

    final guardar = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(d.nombre),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Sistema: ${d.stockSistema}'),
              const SizedBox(height: 8),
              TextField(
                controller: cantCtrl,
                keyboardType: TextInputType.number,
                autofocus: true,
                decoration: const InputDecoration(
                  labelText: 'Cantidad contada',
                  helperText: 'Vacío = sin contar',
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: notasCtrl,
                decoration: const InputDecoration(labelText: 'Notas'),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Guardar'),
          ),
        ],
      ),
    );
    if (guardar != true) return;

    final texto = cantCtrl.text.trim();
    final nuevo = int.tryParse(texto);
    if (texto.isNotEmpty && (nuevo == null || nuevo < 0)) {
      _snack('Cantidad inválida');
      return;
    }
    final notas = notasCtrl.text.trim().isEmpty ? null : notasCtrl.text.trim();

    setState(() => _ocupado = true);
    try {
      final ok = await _service.actualizarConteo(
        idDetalle: d.id,
        stockContado: nuevo,
        notas: notas,
      );
      if (!ok) throw Exception('el arqueo ya no está en proceso');
      if (!mounted) return;
      setState(() {
        d.stockContado = nuevo;
        d.notas = notas;
      });
    } catch (e) {
      _snack('No se pudo guardar: $e');
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  Future<void> _sincronizar() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Sincronizar stock'),
        content: const Text(
          'Actualiza el stock del sistema con el valor de ahora y agrega los '
          'productos nuevos con stock. Tus conteos y notas se conservan.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Sincronizar'),
          ),
        ],
      ),
    );
    if (ok != true) return;

    setState(() => _ocupado = true);
    try {
      final r = await _service.actualizarSnapshot(_arqueo.id);
      _snack('Nuevos: ${r['nuevos']} · Actualizados: ${r['actualizados']}');
      await _cargar();
    } catch (e) {
      _snack('No se pudo sincronizar: $e');
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  Future<void> _cerrar() async {
    final r = ArqueoResumen.de(_detalles, enProceso: true);
    final obsCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Cerrar arqueo'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                r.sinContar > 0
                    ? 'Hay ${r.sinContar} productos sin contar. Al cerrar se '
                        'toman como 0 (faltantes).'
                    : 'Todos los productos fueron contados.',
              ),
              const SizedBox(height: 8),
              TextField(
                controller: obsCtrl,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Observaciones (opcional)',
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'Después de cerrar no se puede editar.',
                style: TextStyle(color: AppColors.textMuted, fontSize: 12),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Cerrar arqueo'),
          ),
        ],
      ),
    );
    if (ok != true) return;

    setState(() => _ocupado = true);
    try {
      final cerrado = await _service.cerrarArqueo(
        _arqueo.id,
        observaciones: obsCtrl.text.trim(),
      );
      _snack(cerrado ? 'Arqueo cerrado' : 'El arqueo ya estaba cerrado');
      await _cargar();
    } catch (e) {
      _snack('No se pudo cerrar: $e');
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  // ── UI ──────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: Text('Arqueo #${_arqueo.id}'),
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'Recargar',
            onPressed: (_cargando || _ocupado) ? null : _cargar,
          ),
          if (_arqueo.enProceso)
            PopupMenuButton<String>(
              onSelected: (v) {
                if (v == 'sync') _sincronizar();
                if (v == 'cerrar') _cerrar();
              },
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'sync', child: Text('Sincronizar stock')),
                PopupMenuItem(value: 'cerrar', child: Text('Cerrar arqueo')),
              ],
            ),
        ],
      ),
      floatingActionButton: (_arqueo.enProceso && !_cargando && _detalles.isNotEmpty)
          ? FloatingActionButton.extended(
              onPressed: _ocupado ? null : _escanear,
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
              icon: const Icon(Icons.qr_code_scanner),
              label: const Text('Escanear'),
            )
          : null,
      body: _cargando
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(_error!, style: const TextStyle(color: AppColors.error)),
                  ),
                )
              : Column(
                  children: [
                    if (_ocupado) const LinearProgressIndicator(),
                    _resumenCard(),
                    _filtros(),
                    Expanded(child: _lista()),
                  ],
                ),
    );
  }

  Widget _resumenCard() {
    final r = ArqueoResumen.de(_detalles, enProceso: _arqueo.enProceso);
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 4),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF0E8),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border, width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  _arqueo.enProceso ? 'EN PROCESO' : 'CERRADO',
                  style: TextStyle(
                    color: _arqueo.enProceso ? AppColors.primary : const Color(0xFF2E7D32),
                    fontWeight: FontWeight.bold,
                    letterSpacing: 1,
                    fontSize: 12,
                  ),
                ),
              ),
              Text(
                '${r.contados} / ${r.total} contados',
                style: const TextStyle(
                  color: AppColors.textDark,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          LinearProgressIndicator(
            value: r.total == 0 ? 0 : r.contados / r.total,
            color: AppColors.primary,
            backgroundColor: AppColors.border,
          ),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _stat('Con dif.', '${r.conDiferencia}', AppColors.textDark),
              _stat('Faltantes', '${r.faltantes}', AppColors.error),
              _stat('Sobrantes', '${r.sobrantes}', const Color(0xFFA06000)),
              _stat('Sin contar', '${r.sinContar}', AppColors.textMuted),
            ],
          ),
          if (_arqueo.observaciones != null && _arqueo.observaciones!.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              'Obs.: ${_arqueo.observaciones}',
              style: const TextStyle(color: AppColors.textMuted, fontSize: 12),
            ),
          ],
        ],
      ),
    );
  }

  Widget _stat(String etiqueta, String valor, Color color) {
    return Column(
      children: [
        Text(
          valor,
          style: TextStyle(color: color, fontWeight: FontWeight.bold, fontSize: 18),
        ),
        Text(
          etiqueta,
          style: const TextStyle(color: AppColors.textMuted, fontSize: 11),
        ),
      ],
    );
  }

  Widget _filtros() {
    Widget chip(String texto, _Filtro f) {
      return Padding(
        padding: const EdgeInsets.only(right: 8),
        child: ChoiceChip(
          label: Text(texto),
          selected: _filtro == f,
          onSelected: (_) => setState(() => _filtro = f),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
      child: Column(
        children: [
          TextField(
            decoration: const InputDecoration(
              hintText: 'Buscar por nombre, código, marca…',
              prefixIcon: Icon(Icons.search),
              isDense: true,
            ),
            onChanged: (v) => setState(() => _busqueda = v),
          ),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerLeft,
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  chip('Todos', _Filtro.todos),
                  chip('Pendientes', _Filtro.pendientes),
                  chip('Con diferencia', _Filtro.diferencias),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _lista() {
    final items = _visibles;
    if (_detalles.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            'Este arqueo no tiene productos (no había productos activos con stock en la sucursal).',
            textAlign: TextAlign.center,
            style: TextStyle(color: AppColors.textMuted),
          ),
        ),
      );
    }
    if (items.isEmpty) {
      return const Center(
        child: Text('Sin resultados', style: TextStyle(color: AppColors.textMuted)),
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.only(bottom: 90),
      itemCount: items.length,
      separatorBuilder: (_, __) => const Divider(height: 1, color: AppColors.border),
      itemBuilder: (_, i) => _fila(items[i]),
    );
  }

  Widget _fila(ArqueoDetalle d) {
    return ListTile(
      onTap: _arqueo.enProceso ? () => _editar(d) : null,
      leading: _miniatura(d.imagenUrl),
      title: Text(
        d.nombre,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(
          color: AppColors.textDark,
          fontWeight: FontWeight.bold,
          fontSize: 14,
        ),
      ),
      subtitle: Text(
        '${d.codigoProducto ?? ''}\n'
        'Sistema: ${d.stockSistema}  ·  Contado: ${d.stockContado ?? '—'}',
        style: const TextStyle(color: AppColors.textMuted, fontSize: 12),
      ),
      isThreeLine: true,
      trailing: _chipDiferencia(d),
    );
  }

  Widget _miniatura(String? url) {
    const lado = 48.0;
    final vacio = Container(
      width: lado,
      height: lado,
      decoration: BoxDecoration(
        color: const Color(0xFFFFF5EE),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.border),
      ),
      child: const Icon(Icons.image_not_supported_outlined,
          color: AppColors.textMuted, size: 20),
    );
    if (url == null) return vacio;
    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: Image.network(
        miniaturaCloudinary(url),
        width: lado,
        height: lado,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => vacio,
      ),
    );
  }

  Widget _chipDiferencia(ArqueoDetalle d) {
    String texto;
    Color color;
    if (!d.contado) {
      texto = _arqueo.enProceso ? 'Pend.' : '−${d.stockSistema}';
      color = _arqueo.enProceso ? AppColors.textMuted : AppColors.error;
      if (!_arqueo.enProceso && d.stockSistema == 0) {
        texto = '0';
        color = const Color(0xFF2E7D32);
      }
    } else if (d.diferencia == 0) {
      texto = '✓';
      color = const Color(0xFF2E7D32);
    } else if (d.diferencia < 0) {
      texto = '${d.diferencia}';
      color = AppColors.error;
    } else {
      texto = '+${d.diferencia}';
      color = const Color(0xFFA06000);
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withOpacity(0.35)),
      ),
      child: Text(
        texto,
        style: TextStyle(color: color, fontWeight: FontWeight.bold),
      ),
    );
  }
}