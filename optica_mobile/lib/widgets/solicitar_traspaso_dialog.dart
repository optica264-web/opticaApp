import 'package:flutter/material.dart';
import '../models/usuario.dart';
import '../services/catalogo_service.dart';
import '../services/traspaso_service.dart';
import '../theme/app_colors.dart';

/// Devuelve true si la solicitud se creó.
Future<bool> mostrarSolicitudTraspaso(
  BuildContext context, {
  required ProductoCatalogo producto,
  required Usuario usuario,
}) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (_) => _SolicitudDialog(producto: producto, usuario: usuario),
  );
  return r ?? false;
}

class _SolicitudDialog extends StatefulWidget {
  final ProductoCatalogo producto;
  final Usuario usuario;
  const _SolicitudDialog({required this.producto, required this.usuario});

  @override
  State<_SolicitudDialog> createState() => _SolicitudDialogState();
}

class _SolicitudDialogState extends State<_SolicitudDialog> {
  late final List<StockSucursal> _origenes;
  late StockSucursal _origen;
  int _cantidad = 1;
  final _notas = TextEditingController();
  bool _enviando = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _origenes = widget.producto.stocks
        .where((s) => s.idSucursal != widget.usuario.idSucursal && s.stock > 0)
        .toList()
      ..sort((a, b) => b.stock.compareTo(a.stock));
    _origen = _origenes.first;
  }

  @override
  void dispose() {
    _notas.dispose();
    super.dispose();
  }

  Future<void> _enviar() async {
    setState(() {
      _enviando = true;
      _error = null;
    });
    try {
      await TraspasoService().solicitar(
        idOrigen: _origen.idSucursal,
        idDestino: widget.usuario.idSucursal!,
        idProducto: widget.producto.id,
        cantidad: _cantidad,
        idUsuario: widget.usuario.id,
        notas: _notas.text.trim().isEmpty ? null : _notas.text.trim(),
      );
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = mensajeError(e);
          _enviando = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.producto;
    return AlertDialog(
      title: const Text('Solicitar traspaso'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('${p.marca} ${p.modelo} · ${p.color}',
                style: const TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 14),
            const Text('Pedir a:',
                style: TextStyle(color: AppColors.textMuted, fontSize: 12)),
            DropdownButton<StockSucursal>(
              isExpanded: true,
              value: _origen,
              items: [
                for (final o in _origenes)
                  DropdownMenuItem(
                      value: o, child: Text('${o.nombre} (${o.stock} disp.)')),
              ],
              onChanged: _enviando
                  ? null
                  : (v) => setState(() {
                        _origen = v!;
                        if (_cantidad > _origen.stock) _cantidad = _origen.stock;
                      }),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                const Text('Cantidad:',
                    style: TextStyle(color: AppColors.textMuted, fontSize: 12)),
                const Spacer(),
                IconButton(
                  icon: const Icon(Icons.remove_circle_outline),
                  onPressed: _enviando || _cantidad <= 1
                      ? null
                      : () => setState(() => _cantidad--),
                ),
                Text('$_cantidad',
                    style: const TextStyle(
                        fontSize: 16, fontWeight: FontWeight.bold)),
                IconButton(
                  icon: const Icon(Icons.add_circle_outline),
                  onPressed: _enviando || _cantidad >= _origen.stock
                      ? null
                      : () => setState(() => _cantidad++),
                ),
              ],
            ),
            TextField(
              controller: _notas,
              enabled: !_enviando,
              decoration: const InputDecoration(
                  labelText: 'Nota (opcional)', isDense: true),
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Text(_error!,
                    style: const TextStyle(color: AppColors.error, fontSize: 12)),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _enviando ? null : () => Navigator.of(context).pop(false),
          child: const Text('Cancelar'),
        ),
        ElevatedButton(
          onPressed: _enviando ? null : _enviar,
          style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary, foregroundColor: Colors.white),
          child: Text(_enviando ? 'Enviando...' : 'Solicitar'),
        ),
      ],
    );
  }
}