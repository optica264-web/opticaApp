import 'package:flutter/material.dart';
import '../models/catalogos.dart';
import '../theme/app_colors.dart';

/// Port fiel de GeneradorCodigo (PyQt6). Mismo formato exacto:
/// PREFIJO-NUMERO(7 dígitos, con ceros a la izquierda)-SUFIJO
///
/// A diferencia del desktop, acá el dropdown de sufijo se pre-selecciona
/// automáticamente según la categoría elegida en el formulario (si tiene
/// codigo_sufijo) — pero sigue siendo editable, por si necesitás uno
/// distinto. Es una comodidad extra, no cambia el formato final del código.
class GeneradorCodigoWidget extends StatefulWidget {
  final List<Sucursal> sucursales;
  final List<Categoria> categorias;
  final String? sufijoPreseleccionado;
  final void Function(String codigo) onCambio;

  const GeneradorCodigoWidget({
    super.key,
    required this.sucursales,
    required this.categorias,
    required this.onCambio,
    this.sufijoPreseleccionado,
  });

  @override
  State<GeneradorCodigoWidget> createState() => GeneradorCodigoWidgetState();
}

class GeneradorCodigoWidgetState extends State<GeneradorCodigoWidget> {
  String? _prefijo;
  String? _sufijo;
  final _numeroCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _sufijo = widget.sufijoPreseleccionado;
  }

  @override
  void didUpdateWidget(covariant GeneradorCodigoWidget old) {
    super.didUpdateWidget(old);
    if (widget.sufijoPreseleccionado != old.sufijoPreseleccionado) {
      setState(() => _sufijo = widget.sufijoPreseleccionado);
      _notificar();
    }
  }

  @override
  void dispose() {
    _numeroCtrl.dispose();
    super.dispose();
  }

  void _notificar() => widget.onCambio(getCodigo());

  /// Mismo criterio exacto que Python: si no hay número, código vacío;
  /// si hay, se rellena a 7 dígitos y se unen las partes no vacías con "-".
  String getCodigo() {
    final numero = _numeroCtrl.text.trim();
    if (numero.isEmpty) return '';
    final numeroFmt = numero.padLeft(7, '0');
    final partes = [_prefijo, numeroFmt, _sufijo]
        .where((p) => p != null && p.isNotEmpty)
        .toList();
    return partes.join('-');
  }

  String get preview {
    final numero = _numeroCtrl.text.trim();
    final numeroFmt = numero.isEmpty ? '0000000' : numero.padLeft(7, '0');
    final partes = [_prefijo, numeroFmt, _sufijo]
        .where((p) => p != null && p.isNotEmpty)
        .toList();
    return partes.isEmpty ? '—' : partes.join('-');
  }

  @override
  Widget build(BuildContext context) {
    final prefijos = widget.sucursales
        .where((s) => (s.codigoPrefijo ?? '').isNotEmpty)
        .toList();
    final sufijos = widget.categorias
        .where((c) => (c.codigoSufijo ?? '').isNotEmpty)
        .toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: DropdownButtonFormField<String>(
                initialValue: _prefijo,
                decoration: const InputDecoration(labelText: 'Sucursal'),
                items: prefijos
                    .map((s) => DropdownMenuItem(
                          value: s.codigoPrefijo,
                          child: Text(s.codigoPrefijo!),
                        ))
                    .toList(),
                onChanged: (v) {
                  setState(() => _prefijo = v);
                  _notificar();
                },
              ),
            ),
            const SizedBox(width: 8),
            const Text('—', style: TextStyle(color: AppColors.textMuted)),
            const SizedBox(width: 8),
            SizedBox(
              width: 100,
              child: TextField(
                controller: _numeroCtrl,
                keyboardType: TextInputType.number,
                maxLength: 7,
                textAlign: TextAlign.center,
                decoration: const InputDecoration(
                  labelText: 'Número',
                  counterText: '',
                ),
                onChanged: (_) {
                  setState(() {});
                  _notificar();
                },
              ),
            ),
            const SizedBox(width: 8),
            const Text('—', style: TextStyle(color: AppColors.textMuted)),
            const SizedBox(width: 8),
            Expanded(
              child: DropdownButtonFormField<String>(
                initialValue: _sufijo,
                decoration: const InputDecoration(labelText: 'Categoría'),
                items: sufijos
                    .map((c) => DropdownMenuItem(
                          value: c.codigoSufijo,
                          child: Text(c.codigoSufijo!),
                        ))
                    .toList(),
                onChanged: (v) {
                  setState(() => _sufijo = v);
                  _notificar();
                },
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          'Vista previa: $preview',
          style: const TextStyle(
            color: AppColors.primary,
            fontWeight: FontWeight.bold,
            letterSpacing: 1,
          ),
        ),
      ],
    );
  }
}