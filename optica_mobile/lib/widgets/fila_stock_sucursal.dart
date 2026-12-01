import 'package:flutter/material.dart';
import '../models/catalogos.dart';
import '../theme/app_colors.dart';

/// Port de FilaStockSucursal (PyQt6): una fila por sucursal, con su
/// propio stock y stock mínimo. Al guardar, solo se insertan las
/// sucursales con stock > 0 — mismo criterio que el escritorio.
class FilaStockSucursalWidget extends StatefulWidget {
  final Sucursal sucursal;
  final int stockInicial;
  final int minStockInicial;

  const FilaStockSucursalWidget({
    super.key,
    required this.sucursal,
    this.stockInicial = 0,
    this.minStockInicial = 5,
  });

  @override
  State<FilaStockSucursalWidget> createState() =>
      FilaStockSucursalWidgetState();
}

class FilaStockSucursalWidgetState extends State<FilaStockSucursalWidget> {
  late final TextEditingController _stockCtrl;
  late final TextEditingController _minCtrl;

  @override
  void initState() {
    super.initState();
    _stockCtrl = TextEditingController(text: widget.stockInicial.toString());
    _minCtrl = TextEditingController(text: widget.minStockInicial.toString());
  }

  @override
  void dispose() {
    _stockCtrl.dispose();
    _minCtrl.dispose();
    super.dispose();
  }

  /// Mismo formato que Python: {id_sucursal, stock, min_stock}.
  Map<String, dynamic> getValores() => {
        'id_sucursal': widget.sucursal.id,
        'stock': int.tryParse(_stockCtrl.text.trim()) ?? 0,
        'min_stock': int.tryParse(_minCtrl.text.trim()) ?? 5,
      };

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Expanded(
            child: Text(
              '🏪  ${widget.sucursal.nombre}',
              style: const TextStyle(color: AppColors.textDark, fontSize: 13),
            ),
          ),
          SizedBox(
            width: 70,
            child: TextField(
              controller: _stockCtrl,
              keyboardType: TextInputType.number,
              textAlign: TextAlign.center,
              decoration: const InputDecoration(
                labelText: 'Stock',
                isDense: true,
              ),
            ),
          ),
          const SizedBox(width: 10),
          SizedBox(
            width: 60,
            child: TextField(
              controller: _minCtrl,
              keyboardType: TextInputType.number,
              textAlign: TextAlign.center,
              decoration: const InputDecoration(
                labelText: 'Mín.',
                isDense: true,
              ),
            ),
          ),
        ],
      ),
    );
  }
}