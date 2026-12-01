import 'package:flutter/material.dart';
import '../services/catalogo_service.dart' show CatalogoService;
import '../services/reconocimiento_facial_service.dart';
import '../services/recomendar_service.dart';
import '../theme/app_colors.dart';
import '../widgets/gustos_sheet.dart';
import '../widgets/visor_imagenes.dart';

const Map<String, String> _tendencia = {
  'agatado': 'dama',
};

class RecomendacionesScreen extends StatefulWidget {
  final ResultadoFacial resultado;
  final int? idSucursal;
  final String? generoInicial;
  final Gustos gustos;

  const RecomendacionesScreen({
    super.key,
    required this.resultado,
    this.idSucursal,
    this.generoInicial,
    this.gustos = const Gustos(),
  });

  @override
  State<RecomendacionesScreen> createState() => _RecomendacionesScreenState();
}

class _RecomendacionesScreenState extends State<RecomendacionesScreen> {
  late Future<List<MonturaRecomendada>> _futuro;
  String? _genero;
  String? _forma;
  String? _color;
  late Gustos _gustos;
  bool _verTodoPresupuesto = false;
  String _orden = 'compat'; // 'compat' | 'precio'

  @override
  void initState() {
    super.initState();
    _genero = widget.generoInicial;
    _gustos = widget.gustos;
    _cargar();
  }

  void _cargar() {
    _futuro = RecomendadorService().recomendar(widget.resultado,
        idSucursal: widget.idSucursal, gustos: _gustos);
  }

  Future<void> _editarGustos() async {
    final nuevos = await mostrarGustos(context, _gustos);
    if (nuevos == null || !mounted) return;
    setState(() {
      _gustos = nuevos;
      _verTodoPresupuesto = false;
      _cargar();
    });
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

  // ───────────────────────────── Filtros ─────────────────────────────

  bool _generoOk(MonturaRecomendada m) {
    if (_genero == null) return true;
    if (m.genero.isNotEmpty) return m.genero == _genero;
    final t = _tendencia[m.forma];
    return t == null || t == _genero;
  }

  double _puntajeAjustado(MonturaRecomendada m) {
    var p = m.puntaje;
    if (_genero == null) return p;
    if (m.genero == _genero) {
      p += 1.5;
    } else if (m.genero.isEmpty && _tendencia[m.forma] == _genero) {
      p += 1;
    }
    return p;
  }

  bool _formaOk(MonturaRecomendada m, String? f) => f == null || m.forma == f;

  bool _colorOk(MonturaRecomendada m, String? c) {
    if (c == null) return true;
    final t = normalizar(m.color);
    return (kGruposColor[c] ?? const <String>[]).any(t.contains);
  }

  // ───────────────────────────── Build ─────────────────────────────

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
            return const Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircularProgressIndicator(),
                  SizedBox(height: 14),
                  Text('Buscando las monturas que mejor te quedan…',
                      style: TextStyle(color: AppColors.textMuted)),
                ],
              ),
            );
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
          final deGenero = todas.where(_generoOk).toList();
          final ocultas = deGenero.where((m) => m.fueraPresupuesto).length;
          final porGenero = _verTodoPresupuesto
              ? deGenero
              : deGenero.where((m) => !m.fueraPresupuesto).toList();
          final recomendadas = porGenero
              .where((m) =>
                  m.formaCoincide || m.colorCoincide || m.gustoCoincide)
              .toList();
          final hayCoincidencias = recomendadas.isNotEmpty;

          final activo = _forma != null || _color != null;
          final base = activo
              ? porGenero
              : (hayCoincidencias ? recomendadas : porGenero);
          final lista = base
              .where((m) => _formaOk(m, _forma) && _colorOk(m, _color))
              .toList()
            ..sort((a, b) => _orden == 'precio'
                ? a.precio.compareTo(b.precio)
                : _puntajeAjustado(b).compareTo(_puntajeAjustado(a)));

          return ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: lista.length + 2,
            itemBuilder: (_, i) {
              if (i == 0) return _resumen(widget.resultado, porGenero);
              if (i == 1) {
                return _filtroGenero(
                    hayCoincidencias: hayCoincidencias,
                    cantidad: lista.length,
                    activo: activo,
                    ocultas: ocultas);
              }
              final idx = i - 2;
              final m = lista[idx];
              // Podio: solo cuando hay coincidencias reales.
              final rank =
                  (idx < 3 && m.puntaje > 0 && _orden == 'compat')
                      ? idx + 1
                      : null;
              return Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: _tarjeta(m, rank),
              );
            },
          );
        },
      ),
    );
  }

  // ───────────────────────────── Perfil + filtros ─────────────────────────────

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
          _subtitulo('TU PERFIL ANALIZADO POR IA'),
          const SizedBox(height: 10),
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
              Expanded(child: _dato('ROSTRO', r.rostro.forma.nombre)),
              Expanded(child: _dato('PIEL', r.piel.claridad.nombre)),
              Expanded(child: _dato('SUBTONO', r.piel.subtono.nombre)),
            ],
          ),
          const SizedBox(height: 6),
          Text(_consejo(r.piel.claridad),
              style: const TextStyle(color: AppColors.textMuted, fontSize: 12)),
          const Divider(height: 24),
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
          _panelIA(r),
        ],
      ),
    );
  }

  Widget _dato(String etiqueta, String valor) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(etiqueta,
              style: const TextStyle(
                  color: AppColors.textMuted,
                  fontSize: 10,
                  letterSpacing: 1,
                  fontWeight: FontWeight.bold)),
          const SizedBox(height: 2),
          Text(valor,
              style: const TextStyle(
                  color: AppColors.textDark,
                  fontSize: 14,
                  fontWeight: FontWeight.bold)),
        ],
      );

  Widget _subtitulo(String t) => Text(t,
      style: const TextStyle(
          color: AppColors.primary,
          fontSize: 11,
          fontWeight: FontWeight.bold,
          letterSpacing: 1.5));

  // ───────────────────────────── Panel "Cómo funciona la IA" ─────────────────

  Widget _panelIA(ResultadoFacial r) {
    return Theme(
      data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
      child: ExpansionTile(
        tilePadding: EdgeInsets.zero,
        childrenPadding: EdgeInsets.zero,
        leading: const Icon(Icons.psychology_alt_outlined,
            color: AppColors.primary),
        title: _subtitulo('¿CÓMO LLEGAMOS A ESTE RESULTADO?'),
        children: [
          _paso(
            '1',
            'Detección facial (Inteligencia Artificial)',
            'Google ML Kit, un modelo de aprendizaje automático que corre '
                'en tu dispositivo, detecta tu rostro y ubica '
                '${r.puntosContorno} puntos de contorno, además de ojos, '
                'nariz, boca y mejillas.',
            esIA: true,
          ),
          _paso(
            '2',
            'Forma del rostro',
            'Con el contorno se miden tres proporciones: largo/ancho '
                '${r.rostro.largoSobreAncho.toStringAsFixed(2)}, '
                'frente/pómulos '
                '${r.rostro.frenteSobrePomulo.toStringAsFixed(2)} y '
                'mandíbula/pómulos '
                '${r.rostro.mandibulaSobrePomulo.toStringAsFixed(2)} → '
                '${r.rostro.forma.nombre}.',
          ),
          _paso(
            '3',
            'Color de piel',
            'Se toma el color de tus mejillas (mediana de píxeles, sin '
                'sombras ni brillos) y se convierte al espacio CIELAB: '
                'luminosidad L* ${r.piel.luminosidad.toStringAsFixed(0)} → '
                'piel ${r.piel.claridad.nombre.toLowerCase()}; tono '
                '${r.piel.tono.toStringAsFixed(0)}° → subtono '
                '${r.piel.subtono.nombre.toLowerCase()}.',
          ),
          _paso(
            '4',
            'Motor de recomendación',
            'Cada montura del inventario de tu sucursal recibe puntos: '
                'forma ideal (+$kPtsForma), color que favorece (+$kPtsColor) '
                'o negro neutro (+$kPtsNegro).'
                '${_gustos.vacio ? '' : ' Además suma por tus gustos: color +$kPtsGustoColor, forma +$kPtsGustoForma.'}'
                ' Ese puntaje se convierte en el porcentaje de compatibilidad.',
          ),
          const SizedBox(height: 4),
          Text(
            'Paso 1: aprendizaje automático (ML Kit). Pasos 2 a 4: geometría, '
            'análisis de color y reglas de negocio calculadas a partir de '
            'esa detección. Análisis completado en ${r.tiempoMs} ms.',
            style: TextStyle(color: AppColors.textMuted, fontSize: 11),
          ),
          const SizedBox(height: 6),
        ],
      ),
    );
  }

  Widget _paso(String n, String titulo, String detalle, {bool esIA = false}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CircleAvatar(
            radius: 11,
            backgroundColor: esIA ? AppColors.primary : AppColors.textMuted,
            child: Text(n,
                style: const TextStyle(color: Colors.white, fontSize: 11)),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  Flexible(
                    child: Text(titulo,
                        style: const TextStyle(
                            color: AppColors.textDark,
                            fontSize: 13,
                            fontWeight: FontWeight.bold)),
                  ),
                  if (esIA) ...[const SizedBox(width: 6), _etiqueta('IA')],
                ]),
                const SizedBox(height: 2),
                Text(detalle,
                    style: const TextStyle(
                        color: AppColors.textMuted, fontSize: 12)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ───────────────────────────── Género + estado ─────────────────────────────

  Widget _filtroGenero({
    required bool hayCoincidencias,
    required int cantidad,
    required bool activo,
    required int ocultas,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Gustos
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.primary.withOpacity(0.07),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                const Icon(Icons.favorite_border, color: AppColors.primary),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _subtitulo('TUS GUSTOS'),
                      const SizedBox(height: 2),
                      Text(
                        _gustos.vacio
                            ? 'Cuéntanos qué te gusta para afinar las '
                                'recomendaciones.'
                            : _gustos.resumen,
                        style: const TextStyle(
                            color: AppColors.textDark, fontSize: 13),
                      ),
                    ],
                  ),
                ),
                TextButton(
                  onPressed: _editarGustos,
                  child: Text(_gustos.vacio ? 'Elegir' : 'Editar'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              _chipGenero('Todos', null),
              const SizedBox(width: 8),
              _chipGenero('Dama', 'dama'),
              const SizedBox(width: 8),
              _chipGenero('Varón', 'varon'),
              const Spacer(),
              PopupMenuButton<String>(
                tooltip: 'Ordenar',
                initialValue: _orden,
                onSelected: (v) => setState(() => _orden = v),
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'compat', child: Text('Mejor para ti')),
                  PopupMenuItem(value: 'precio', child: Text('Menor precio')),
                ],
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.sort, size: 18, color: AppColors.primary),
                    const SizedBox(width: 4),
                    Text(_orden == 'compat' ? 'Mejor para ti' : 'Menor precio',
                        style: const TextStyle(
                            color: AppColors.primary, fontSize: 12)),
                  ],
                ),
              ),
            ],
          ),
          if (ocultas > 0 || _verTodoPresupuesto && _gustos.precioMax != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      _verTodoPresupuesto
                          ? 'Mostrando también monturas fuera de tu '
                              'presupuesto.'
                          : 'Ocultamos $ocultas '
                              '${ocultas == 1 ? 'montura' : 'monturas'} '
                              'fuera de tu presupuesto.',
                      style: const TextStyle(
                          color: AppColors.textMuted, fontSize: 12),
                    ),
                  ),
                  TextButton(
                    onPressed: () => setState(
                        () => _verTodoPresupuesto = !_verTodoPresupuesto),
                    child: Text(_verTodoPresupuesto ? 'Ocultar' : 'Mostrar',
                        style: const TextStyle(fontSize: 12)),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 6),
          if (cantidad == 0)
            Text(
              activo
                  ? 'No hay monturas con esa selección en tu sucursal.'
                  : 'No hay monturas con stock en tu sucursal.',
              style: const TextStyle(color: AppColors.textMuted),
            )
          else ...[
            _subtitulo(hayCoincidencias || activo
                ? '$cantidad MONTURAS PARA TI'
                : '$cantidad MONTURAS DISPONIBLES'),
            if (!hayCoincidencias && !activo)
              const Padding(
                padding: EdgeInsets.only(top: 6),
                child: Text(
                  'No hay coincidencias exactas en tu sucursal; '
                  'se muestra lo disponible.',
                  style: TextStyle(color: AppColors.textMuted, fontSize: 12),
                ),
              ),
          ],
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

  // ───────────────────────────── Tarjeta ─────────────────────────────

  Widget _barraCompatibilidad(MonturaRecomendada m) {
    final pct = m.compatibilidad;
    return Row(
      children: [
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: pct / 100,
              minHeight: 7,
              backgroundColor: AppColors.border.withOpacity(0.6),
              valueColor: const AlwaysStoppedAnimation(AppColors.primary),
            ),
          ),
        ),
        const SizedBox(width: 8),
        Text('$pct%',
            style: const TextStyle(
                color: AppColors.primary,
                fontSize: 12,
                fontWeight: FontWeight.bold)),
      ],
    );
  }

  Widget _insigniaRanking(int rank) {
    final texto = rank == 1 ? '★ Mejor opción' : '★ Top $rank';
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: rank == 1 ? AppColors.primary : Colors.amber.shade700,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(texto,
          style: const TextStyle(
              color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold)),
    );
  }

  Widget _tarjeta(MonturaRecomendada m, int? rank) {
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () => _abrirDetalle(m),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
              color: rank == 1 ? AppColors.primary : AppColors.border,
              width: rank == 1 ? 2.5 : 1.5),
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
                  if (rank != null) _insigniaRanking(rank),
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
                  if (m.puntaje > 0) ...[
                    const SizedBox(height: 8),
                    _barraCompatibilidad(m),
                  ],
                  if (m.formaCoincide || m.colorCoincide || m.gustoCoincide) ...[
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        if (m.gustoCoincide) _etiqueta('♥ Tu gusto'),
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

  // ───────────────────────────── Detalle ─────────────────────────────

  Future<void> _abrirDetalle(MonturaRecomendada m) async {
    final fotos = await CatalogoService().imagenesDe(m.id);
    final urls =
        fotos.isNotEmpty ? fotos : [if (m.imagenUrl != null) m.imagenUrl!];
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
              const SizedBox(height: 16),
              _subtitulo('COMPATIBILIDAD CON TU ROSTRO'),
              const SizedBox(height: 6),
              _barraCompatibilidad(m),
              const SizedBox(height: 12),
              _subtitulo('POR QUÉ TE LA RECOMENDAMOS'),
              const SizedBox(height: 6),
              for (final t in m.razones)
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(Icons.check_circle,
                          size: 16, color: AppColors.primary),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(t,
                            style: const TextStyle(
                                color: AppColors.textMuted, fontSize: 13)),
                      ),
                    ],
                  ),
                ),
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