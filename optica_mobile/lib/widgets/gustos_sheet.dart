import 'package:flutter/material.dart';
import '../services/recomendar_service.dart';
import '../theme/app_colors.dart';

Future<Gustos?> mostrarGustos(BuildContext context, Gustos actual) {
  return showModalBottomSheet<Gustos>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _GustosSheet(inicial: actual),
  );
}

const Map<String, Color> _puntoColor = {
  'Negro': Color(0xFF1A1A1A),
  'Marrón y carey': Color(0xFF8B5A2B),
  'Dorado': Color(0xFFD4AF37),
  'Plateado y gris': Color(0xFFB0B5BA),
  'Azul y celeste': Color(0xFF3B82C4),
  'Rojo': Color(0xFFC0392B),
  'Verde oliva': Color(0xFF6B7F3A),
  'Naranja y mostaza': Color(0xFFE08E1B),
  'Beige y crema': Color(0xFFE8D9BC),
  'Rosa y fucsia': Color(0xFFE0689A),
  'Violeta y lila': Color(0xFF8E6BBF),
  'Burdeos y vino': Color(0xFF722F37),
  'Transparente': Color(0xFFDDEFF5),
};

class _GustosSheet extends StatefulWidget {
  final Gustos inicial;
  const _GustosSheet({required this.inicial});

  @override
  State<_GustosSheet> createState() => _GustosSheetState();
}

class _GustosSheetState extends State<_GustosSheet> {
  late Set<String> _colores;
  late Set<String> _formas;
  bool _conPresupuesto = false;
  double _precio = 500;

  static const double _min = 100, _max = 3000;

  @override
  void initState() {
    super.initState();
    _colores = {...widget.inicial.colores};
    _formas = {...widget.inicial.formas};
    if (widget.inicial.precioMax != null) {
      _conPresupuesto = true;
      _precio = widget.inicial.precioMax!.clamp(_min, _max).toDouble();
    }
  }

  void _alternar(Set<String> s, String v) =>
      setState(() => s.contains(v) ? s.remove(v) : s.add(v));

  Widget _titulo(String t, String ayuda) => Padding(
        padding: const EdgeInsets.only(top: 16, bottom: 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(t,
                style: const TextStyle(
                    color: AppColors.textDark,
                    fontSize: 14,
                    fontWeight: FontWeight.bold)),
            Text(ayuda,
                style: const TextStyle(
                    color: AppColors.textMuted, fontSize: 12)),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints:
          BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.88),
      decoration: const BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: Column(
        children: [
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('¿Qué monturas te gustan?',
                      style: TextStyle(
                          color: AppColors.textDark,
                          fontSize: 20,
                          fontWeight: FontWeight.bold)),
                  const SizedBox(height: 4),
                  const Text(
                      'Combinamos lo que mejor te queda según tu rostro con '
                      'lo que tú prefieres.',
                      style: TextStyle(color: AppColors.textMuted)),
                  _titulo('Colores favoritos', 'Puedes elegir varios'),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final c in kColoresParaGustos)
                        FilterChip(
                          avatar: CircleAvatar(
                            radius: 8,
                            backgroundColor:
                                _puntoColor[c] ?? AppColors.border,
                          ),
                          label: Text(c, style: const TextStyle(fontSize: 12)),
                          selected: _colores.contains(c),
                          selectedColor: AppColors.primary.withOpacity(0.25),
                          backgroundColor: Colors.white,
                          onSelected: (_) => _alternar(_colores, c),
                        ),
                    ],
                  ),
                  _titulo('Formas que te atraen', 'Opcional'),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final e in kNombreForma.entries)
                        FilterChip(
                          label: Text(e.value,
                              style: const TextStyle(fontSize: 12)),
                          selected: _formas.contains(e.key),
                          selectedColor: AppColors.primary.withOpacity(0.25),
                          backgroundColor: Colors.white,
                          onSelected: (_) => _alternar(_formas, e.key),
                        ),
                    ],
                  ),
                  _titulo('Presupuesto', 'Ocultamos lo que lo supere'),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    title: Text(_conPresupuesto
                        ? 'Hasta Bs ${_precio.toStringAsFixed(0)}'
                        : 'Sin límite'),
                    value: _conPresupuesto,
                    activeColor: AppColors.primary,
                    onChanged: (v) => setState(() => _conPresupuesto = v),
                  ),
                  if (_conPresupuesto)
                    Slider(
                      value: _precio,
                      min: _min,
                      max: _max,
                      divisions: ((_max - _min) / 50).round(),
                      activeColor: AppColors.primary,
                      label: 'Bs ${_precio.toStringAsFixed(0)}',
                      onChanged: (v) => setState(() => _precio = v),
                    ),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
            child: Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.pop(context, const Gustos()),
                    child: const Text('Limpiar'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  flex: 2,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      foregroundColor: Colors.white,
                    ),
                    onPressed: () => Navigator.pop(
                      context,
                      Gustos(
                        colores: _colores,
                        formas: _formas,
                        precioMax: _conPresupuesto ? _precio : null,
                      ),
                    ),
                    child: const Text('Aplicar'),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}