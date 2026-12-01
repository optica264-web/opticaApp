import 'package:flutter/material.dart';
import '../services/catalogo_service.dart' show CatalogoService, formaDeModelo;
import '../services/reconocimiento_facial_service.dart';
import '../services/recomendar_service.dart';
import '../theme/app_colors.dart';
import '../widgets/visor_imagenes.dart';

const List<String> _calidos = [
  'marron', 'carey', 'dorad', 'naranja', 'verde', 'oliva', 'beige', 'crema',
  'cafe', 'mostaza', 'habano', 'tortuga', 'tierra', 'amarill', 'coral',
  'durazno', 'cobre', 'bronce', 'rojo',
];
const List<String> _frios = [
  'plat', 'gris', 'plom', 'azul', 'celeste', 'rosa', 'violeta', 'morad',
  'lila', 'burdeos', 'vino', 'guinda', 'fucsia', 'turquesa', 'lavanda',
];

const Map<String, List<String>> _palabrasColor = {
  'Marrón y carey': ['marron', 'carey', 'cafe', 'habano', 'tortuga'],
  'Dorado': ['dorad'],
  'Verde oliva': ['verde', 'oliva'],
  'Naranja y mostaza': ['naranja', 'amarill', 'mostaza'],
  'Beige y crema': ['beige', 'crema'],
  'Rojo': ['rojo'],
  'Plateado y gris': ['plat', 'gris', 'plom'],
  'Azul y celeste': ['azul', 'celeste'],
  'Rosa y fucsia': ['rosa', 'fucsia'],
  'Violeta y lila': ['violeta', 'morad', 'lila', 'lavanda'],
  'Burdeos y vino': ['burdeos', 'vino', 'guinda'],
  'Tonos cálidos': _calidos,
  'Tonos fríos': _frios,
  'Negro': ['negro'],
};

const Map<String, String> _tendencia = {
  'agatado': 'dama',
};

class RecomendacionesScreen extends StatefulWidget {
  final ResultadoFacial resultado;
  final int? idSucursal;

  final String? generoInicial;

  const RecomendacionesScreen({
    super.key,
    required this.resultado,
    this.idSucursal,
    this.generoInicial,
  });

  @override
  State<RecomendacionesScreen> createState() => _RecomendacionesScreenState();
}

class _RecomendacionesScreenState extends State<RecomendacionesScreen> {
  late Future<List<MonturaRecomendada>> _futuro;
  String? _genero; 
  String? _forma; 
  String? _color;

  @override
  void initState() {
    super.initState();
    _genero = widget.generoInicial;
    _futuro = RecomendadorService()
        .recomendar(widget.resultado, idSucursal: widget.idSucursal);
  }

  static List<String> _coloresDe(Subtono s) => switch (s) {
        Subtono.calido => [
            'Marrón y carey', 'Dorado', 'Verde oliva',
            'Naranja y mostaza', 'Beige y crema', 'Rojo',
          ],
        Subtono.frio => [
            'Plateado y gris', 'Azul y celeste', 'Rosa y fucsia',
            'Violeta y lila', 'Burdeos y vino',
          ],
        Subtono.neutro => ['Tonos cálidos', 'Tonos fríos', 'Negro'],
      };

  static String _consejo(Claridad c) => switch (c) {
        Claridad.clara =>
          'Con piel clara van bien los tonos suaves o un contraste moderado.',
        Claridad.media =>
          'Con piel media tienes una amplia gama: cálidos y fríos funcionan.',
        Claridad.oscura =>
          'Con piel oscura destacan los colores intensos o con contraste.',
      };

  bool _generoOk(MonturaRecomendada m) {
    if (_genero == null) return true;
    if (m.genero.isNotEmpty) return m.genero == _genero;
    final t = _tendencia[formaDeModelo(normalizar(m.modelo))];
    return t == null || t == _genero;
  }

  double _puntajeAjustado(MonturaRecomendada m) {
    var p = m.puntaje;
    if (_genero == null) return p;
    if (m.genero == _genero) {
      p += 1.5;
    } else if (m.genero.isEmpty &&
        _tendencia[formaDeModelo(normalizar(m.modelo))] == _genero) {
      p += 1;
    }
    return p;
  }

  bool _formaOk(MonturaRecomendada m, String? f) =>
      f == null || formaDeModelo(normalizar(m.modelo)) == f;

  bool _colorOk(MonturaRecomendada m, String? c) {
    if (c == null) return true;
    final t = normalizar(m.color);
    return (_palabrasColor[c] ?? const <String>[]).any(t.contains);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('Monturas para ti'),
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
      ),
      body: FutureBuilder<List<MonturaRecomendada>>(
        future: _futuro,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snap.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text('Error al cargar monturas:\n${snap.error}',
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: AppColors.error)),
              ),
            );
          }

          final todas = snap.data ?? [];
          final porGenero = todas.where(_generoOk).toList();
          final recomendadas =
              porGenero.where((m) => m.formaCoincide || m.colorCoincide).toList();
          final hayCoincidencias = recomendadas.isNotEmpty;

          
          final activo = _forma != null || _color != null;
          final base = activo
              ? porGenero
              : (hayCoincidencias ? recomendadas : porGenero);
          final lista = base
              .where((m) => _formaOk(m, _forma) && _colorOk(m, _color))
              .toList()
            ..sort((a, b) => _puntajeAjustado(b).compareTo(_puntajeAjustado(a)));

          return ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: lista.length + 2,
            itemBuilder: (_, i) {
              if (i == 0) return _resumen(widget.resultado, porGenero);
              if (i == 1) {
                return _filtroGenero(
                    hayCoincidencias: hayCoincidencias,
                    vacia: lista.isEmpty,
                    activo: activo);
              }
              return Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: _tarjeta(lista[i - 2]),
              );
            },
          );
        },
      ),
    );
  }

  Widget _resumen(ResultadoFacial r, List<MonturaRecomendada> porGenero) {
    final formas = (kFormasPorRostro[r.rostro.forma] ?? <String>{}).map((k) {
      final n = porGenero
          .where((m) => _formaOk(m, k) && _colorOk(m, _color))
          .length;
      return (k, n);
    }).toList()
      ..sort((a, b) => b.$2.compareTo(a.$2));

    final colores = _coloresDe(r.piel.subtono).map((c) {
      final n = porGenero
          .where((m) => _colorOk(m, c) && _formaOk(m, _forma))
          .length;
      return (c, n);
    }).toList()
      ..sort((a, b) => b.$2.compareTo(a.$2));

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border, width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: r.piel.color,
                  shape: BoxShape.circle,
                  border: Border.all(color: AppColors.border, width: 1.5),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Rostro ${r.rostro.forma.nombre.toLowerCase()} · '
                  'piel ${r.piel.claridad.nombre.toLowerCase()} · '
                  'subtono ${r.piel.subtono.nombre.toLowerCase()}',
                  style: const TextStyle(
                      color: AppColors.textDark,
                      fontSize: 14,
                      fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          _subtitulo('ESTILOS QUE TE FAVORECEN'),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final (k, n) in formas)
                FilterChip(
                  label: Text('${kNombreForma[k] ?? k} ($n)',
                      style: const TextStyle(fontSize: 12)),
                  selected: _forma == k,
                  selectedColor: AppColors.primary.withOpacity(0.25),
                  backgroundColor: AppColors.primary.withOpacity(0.08),
                  side: BorderSide.none,
                  visualDensity: VisualDensity.compact,
                  onSelected: (n == 0 && _forma != k)
                      ? null
                      : (_) => setState(() => _forma = _forma == k ? null : k),
                ),
            ],
          ),
          const SizedBox(height: 12),
          _subtitulo('COLORES QUE TE FAVORECEN'),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final (c, n) in colores)
                FilterChip(
                  label: Text('$c ($n)', style: const TextStyle(fontSize: 12)),
                  selected: _color == c,
                  selectedColor: AppColors.primary.withOpacity(0.25),
                  backgroundColor: AppColors.primary.withOpacity(0.08),
                  side: BorderSide.none,
                  visualDensity: VisualDensity.compact,
                  onSelected: (n == 0 && _color != c)
                      ? null
                      : (_) => setState(() => _color = _color == c ? null : c),
                ),
            ],
          ),
          const SizedBox(height: 10),
          const Text('Toca un estilo o un color para ver esas monturas.',
              style: TextStyle(color: AppColors.primary, fontSize: 12)),
          const SizedBox(height: 4),
          Text(_consejo(r.piel.claridad),
              style: const TextStyle(color: AppColors.textMuted, fontSize: 12)),
        ],
      ),
    );
  }

  Widget _subtitulo(String t) => Text(t,
      style: const TextStyle(
          color: AppColors.primary,
          fontSize: 11,
          fontWeight: FontWeight.bold,
          letterSpacing: 1.5));

  Widget _filtroGenero({
    required bool hayCoincidencias,
    required bool vacia,
    required bool activo,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _chipGenero('Todos', null),
              const SizedBox(width: 8),
              _chipGenero('Dama', 'dama'),
              const SizedBox(width: 8),
              _chipGenero('Varón', 'varon'),
            ],
          ),
          if (vacia)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(
                activo
                    ? 'No hay monturas con esa selección en tu sucursal.'
                    : 'No hay monturas con stock en tu sucursal.',
                style: const TextStyle(color: AppColors.textMuted),
              ),
            )
          else if (!hayCoincidencias && !activo)
            const Padding(
              padding: EdgeInsets.only(top: 10),
              child: Text(
                'No hay coincidencias exactas en tu sucursal; '
                'se muestra lo disponible.',
                style: TextStyle(color: AppColors.textMuted, fontSize: 12),
              ),
            ),
        ],
      ),
    );
  }

  Widget _chipGenero(String texto, String? valor) {
    return ChoiceChip(
      label: Text(texto),
      selected: _genero == valor,
      selectedColor: AppColors.primary.withOpacity(0.2),
      onSelected: (_) => setState(() => _genero = valor),
    );
  }

  Widget _tarjeta(MonturaRecomendada m) {
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () => _abrirDetalle(m),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppColors.border, width: 1.5),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: SizedBox(
                width: 90,
                height: 90,
                child: m.imagenUrl == null
                    ? _sinImagen()
                    : Image.network(
                        m.imagenUrl!,
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => _sinImagen(),
                      ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(m.marca.isEmpty ? 'Sin marca' : m.marca,
                      style: const TextStyle(
                          color: AppColors.textDark,
                          fontSize: 15,
                          fontWeight: FontWeight.bold)),
                  const SizedBox(height: 2),
                  Text('${m.modelo} · ${m.color}',
                      style: const TextStyle(
                          color: AppColors.textMuted, fontSize: 12)),
                  const SizedBox(height: 6),
                  Text('Bs ${m.precio.toStringAsFixed(2)}  ·  Stock ${m.stock}',
                      style: const TextStyle(
                          color: AppColors.primary,
                          fontSize: 13,
                          fontWeight: FontWeight.bold)),
                  if (m.formaCoincide || m.colorCoincide) ...[
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        if (m.formaCoincide) _etiqueta('Forma ideal'),
                        if (m.colorCoincide) _etiqueta('Color que favorece'),
                      ],
                    ),
                  ],
                ],
              ),
            ),
            const Icon(Icons.chevron_right, color: AppColors.textMuted),
          ],
        ),
      ),
    );
  }


  Future<void> _abrirDetalle(MonturaRecomendada m) async {
    final fotos = await CatalogoService().imagenesDe(m.id);
    final urls = fotos.isNotEmpty
        ? fotos
        : [if (m.imagenUrl != null) m.imagenUrl!];
    if (!mounted) return;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        constraints:
            BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.88),
        decoration: const BoxDecoration(
          color: AppColors.background,
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                height: 250,
                child: urls.isEmpty
                    ? _sinImagen()
                    : ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: PageView(
                          children: [
                            for (var i = 0; i < urls.length; i++)
                              GestureDetector(
                                onTap: () =>
                                    abrirVisorImagenes(ctx, urls, inicial: i),
                                child: Image.network(
                                  urls[i],
                                  fit: BoxFit.cover,
                                  errorBuilder: (_, __, ___) => _sinImagen(),
                                ),
                              ),
                          ],
                        ),
                      ),
              ),
              if (urls.isNotEmpty)
                const Padding(
                  padding: EdgeInsets.only(top: 6),
                  child: Center(
                    child: Text(
                        'Toca la foto para ampliarla · desliza para ver más',
                        style: TextStyle(
                            color: AppColors.textMuted, fontSize: 11)),
                  ),
                ),
              const SizedBox(height: 14),
              Text(m.marca.isEmpty ? 'Sin marca' : m.marca,
                  style: const TextStyle(
                      color: AppColors.textDark,
                      fontSize: 20,
                      fontWeight: FontWeight.bold)),
              const SizedBox(height: 4),
              Text('Modelo: ${m.modelo}',
                  style: const TextStyle(color: AppColors.textMuted)),
              Text('Color: ${m.color}',
                  style: const TextStyle(color: AppColors.textMuted)),
              if (m.descripcion.isNotEmpty)
                Text('Material: ${m.descripcion}',
                    style: const TextStyle(color: AppColors.textMuted)),
              const SizedBox(height: 10),
              Text('Bs ${m.precio.toStringAsFixed(2)}',
                  style: const TextStyle(
                      color: AppColors.primary,
                      fontSize: 22,
                      fontWeight: FontWeight.bold)),
              const SizedBox(height: 4),
              Text(
                  widget.idSucursal != null
                      ? 'En tu sucursal: ${m.stock} disponibles'
                      : 'Stock: ${m.stock}',
                  style: TextStyle(
                      color: Colors.green.shade700,
                      fontWeight: FontWeight.bold)),
              if (m.formaCoincide || m.colorCoincide) ...[
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    if (m.formaCoincide) _etiqueta('Forma ideal para ti'),
                    if (m.colorCoincide) _etiqueta('Color que te favorece'),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _etiqueta(String t) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        decoration: BoxDecoration(
          color: AppColors.primary.withOpacity(0.12),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(t,
            style: const TextStyle(color: AppColors.primary, fontSize: 11)),
      );

  Widget _sinImagen() => Container(
        color: AppColors.border.withOpacity(0.5),
        child: const Center(
          child: Icon(Icons.image_not_supported_outlined,
              color: AppColors.textMuted),
        ),
      );
}