import 'package:flutter/material.dart';
import '../models/usuario.dart';
import '../services/catalogo_service.dart';
import '../theme/app_colors.dart';
import '../widgets/solicitar_traspaso_dialog.dart';
import '../widgets/visor_imagenes.dart';

class CatalogoScreen extends StatefulWidget {
  /// Usuario actual: se resalta el stock de su sucursal y puede pedir traspasos.
  final Usuario? usuario;

  const CatalogoScreen({super.key, this.usuario});

  int? get idSucursal => usuario?.idSucursal;

  @override
  State<CatalogoScreen> createState() => _CatalogoScreenState();
}

class _CatalogoScreenState extends State<CatalogoScreen> {
  final _servicio = CatalogoService();
  final _busquedaCtrl = TextEditingController();

  List<ProductoCatalogo> _todos = [];
  List<SucursalInfo> _sucursales = [];
  List<CategoriaInfo> _categorias = [];
  bool _cargando = true;
  String? _error;

  int? _categoria; // null = todas
  String? _genero; // null = todos
  int? _sucursal; // null = todas
  bool _soloConStock = true;

  // Paginación: se muestran de a _tamPagina productos.
  static const int _tamPagina = 20;
  int _limite = _tamPagina;
  int _totalVisibles = 0;
  String _firmaFiltros = '';
  final _scroll = ScrollController();
  final Set<int> _hidratando = {};

  @override
  void initState() {
    super.initState();
    _sucursal = widget.idSucursal; // el catálogo es de SU sucursal
    _scroll.addListener(_alScrollear);
    _cargar();
  }

  @override
  void dispose() {
    _busquedaCtrl.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _cargar() async {
    setState(() {
      _cargando = true;
      _error = null;
    });
    try {
      final r = await Future.wait([
        _servicio.cargarProductos(),
        _servicio.cargarSucursales(),
        _servicio.cargarCategorias(),
      ]);
      if (!mounted) return;
      setState(() {
        _todos = r[0] as List<ProductoCatalogo>;
        _sucursales = r[1] as List<SucursalInfo>;
        _categorias = r[2] as List<CategoriaInfo>;
        _cargando = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = 'No se pudo cargar el catálogo:\n$e';
          _cargando = false;
        });
      }
    }
  }

  void _alScrollear() {
    if (!_scroll.hasClients) return;
    final pos = _scroll.position;
    if (pos.pixels >= pos.maxScrollExtent - 400 && _limite < _totalVisibles) {
      setState(() => _limite += _tamPagina);
    }
  }

  /// Pide las fotos de los productos de la página visible que aún no las tienen.
  Future<void> _hidratar(List<ProductoCatalogo> pagina) async {
    final pend = pagina
        .where((p) => !p.imagenesCargadas && !_hidratando.contains(p.id))
        .toList();
    if (pend.isEmpty) return;
    _hidratando.addAll(pend.map((p) => p.id));
    await _servicio.cargarImagenes(pend);
    _hidratando.removeAll(pend.map((p) => p.id));
    if (mounted) setState(() {});
  }

  List<ResultadoBusqueda> get _visibles {
    final res = CatalogoService.buscar(_todos, _busquedaCtrl.text);
    return res.where((r) {
      final p = r.producto;
      if (_categoria != null && p.idCategoria != _categoria) return false;
      if (_genero != null && p.genero != _genero) return false;
      if (_soloConStock) {
        final s = _sucursal == null ? p.stockTotal : p.stockEn(_sucursal!);
        if (s <= 0) return false;
      }
      return true;
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('Catálogo digital'),
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            tooltip: 'Actualizar',
            icon: const Icon(Icons.refresh),
            onPressed: _cargando ? null : _cargar,
          ),
        ],
      ),
      body: _cargando
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(_error!,
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: AppColors.error)),
                  ),
                )
              : _contenido(),
    );
  }

  Widget _contenido() {
    // Si cambió algún filtro o la búsqueda, se vuelve a la primera página.
    final firma =
        '$_categoria|$_genero|$_sucursal|$_soloConStock|${_busquedaCtrl.text}';
    if (firma != _firmaFiltros) {
      _firmaFiltros = firma;
      _limite = _tamPagina;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scroll.hasClients) _scroll.jumpTo(0);
      });
    }

    final lista = _visibles;
    _totalVisibles = lista.length;
    final pagina = lista.take(_limite).toList();
    WidgetsBinding.instance.addPostFrameCallback(
        (_) => _hidratar(pagina.map((r) => r.producto).toList()));

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: TextField(
            controller: _busquedaCtrl,
            onChanged: (_) => setState(() {}),
            style: const TextStyle(color: AppColors.textDark, fontSize: 14),
            decoration: InputDecoration(
              hintText: 'Ej: redonda negra dama, aviador dorado…',
              hintStyle: const TextStyle(color: AppColors.textPlaceholder),
              prefixIcon: const Icon(Icons.search, color: AppColors.primary),
              suffixIcon: _busquedaCtrl.text.isEmpty
                  ? null
                  : IconButton(
                      icon: const Icon(Icons.close),
                      onPressed: () => setState(_busquedaCtrl.clear),
                    ),
              filled: true,
              fillColor: Colors.white,
              contentPadding: const EdgeInsets.symmetric(vertical: 10),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: const BorderSide(color: AppColors.border, width: 1.5),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: const BorderSide(color: AppColors.primary, width: 2),
              ),
            ),
          ),
        ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            children: [
              _chip('Todo', _categoria == null, () => setState(() => _categoria = null)),
              for (final c in _categorias)
                _chip(c.nombre, _categoria == c.id,
                    () => setState(() => _categoria = c.id)),
              const SizedBox(width: 12),
              _chip('Dama', _genero == 'dama',
                  () => setState(() => _genero = _genero == 'dama' ? null : 'dama')),
              _chip('Varón', _genero == 'varon',
                  () => setState(() => _genero = _genero == 'varon' ? null : 'varon')),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
          child: Row(
            children: [
              Expanded(
                child: widget.idSucursal != null
                    ? Row(
                        children: [
                          const Icon(Icons.store_outlined,
                              size: 18, color: AppColors.primary),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              _nombreSucursal(widget.idSucursal!),
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                  color: AppColors.textDark,
                                  fontSize: 13,
                                  fontWeight: FontWeight.bold),
                            ),
                          ),
                        ],
                      )
                    : DropdownButton<int?>(
                        isExpanded: true,
                        value: _sucursal,
                        underline: const SizedBox.shrink(),
                        style: const TextStyle(
                            color: AppColors.textDark, fontSize: 13),
                        items: [
                          const DropdownMenuItem<int?>(
                              value: null, child: Text('Todas las sucursales')),
                          for (final s in _sucursales)
                            DropdownMenuItem<int?>(
                                value: s.id, child: Text(s.nombre)),
                        ],
                        onChanged: (v) => setState(() => _sucursal = v),
                      ),
              ),
              const Text('Solo con stock',
                  style: TextStyle(color: AppColors.textMuted, fontSize: 12)),
              Switch(
                value: _soloConStock,
                activeColor: AppColors.primary,
                onChanged: (v) => setState(() => _soloConStock = v),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Align(
            alignment: Alignment.centerLeft,
            child: Text('${lista.length} productos',
                style: const TextStyle(color: AppColors.textMuted, fontSize: 12)),
          ),
        ),
        Expanded(
          child: lista.isEmpty
              ? const Center(
                  child: Text('No se encontraron productos.',
                      style: TextStyle(color: AppColors.textMuted)))
              : CustomScrollView(
                  controller: _scroll,
                  slivers: [
                    SliverPadding(
                      padding: const EdgeInsets.all(16),
                      sliver: SliverGrid(
                        gridDelegate:
                            const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 2,
                          mainAxisSpacing: 12,
                          crossAxisSpacing: 12,
                          childAspectRatio: 0.66,
                        ),
                        delegate: SliverChildBuilderDelegate(
                          (_, i) => _tarjeta(pagina[i]),
                          childCount: pagina.length,
                        ),
                      ),
                    ),
                    if (pagina.length < lista.length)
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: const EdgeInsets.only(bottom: 24),
                          child: Center(
                            child: TextButton(
                              onPressed: () =>
                                  setState(() => _limite += _tamPagina),
                              child: Text(
                                  'Ver más (${lista.length - pagina.length} restantes)'),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
        ),
      ],
    );
  }

  Widget _chip(String texto, bool activo, VoidCallback onTap) {
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ChoiceChip(
        label: Text(texto),
        selected: activo,
        selectedColor: AppColors.primary.withOpacity(0.2),
        onSelected: (_) => onTap(),
      ),
    );
  }

  Widget _tarjeta(ResultadoBusqueda r) {
    final p = r.producto;
    final stock = _sucursal == null ? p.stockTotal : p.stockEn(_sucursal!);
    final nSuc = p.stocks.where((s) => s.stock > 0).length;
    final parcial = r.total > 0 && r.coincidencias < r.total;

    final mi = widget.idSucursal;
    final String disponibilidad;
    final Color colorDisp;
    if (stock <= 0) {
      disponibilidad = mi != null ? 'Sin stock en tu sucursal' : 'Sin stock';
      colorDisp = AppColors.error;
    } else if (_sucursal != null) {
      disponibilidad = mi != null ? 'En tu sucursal: $stock' : 'Stock: $stock';
      colorDisp = Colors.green.shade700;
    } else if (mi != null && p.stockEn(mi) > 0) {
      disponibilidad = 'En tu sucursal: ${p.stockEn(mi)}';
      colorDisp = Colors.green.shade700;
    } else if (mi != null) {
      disponibilidad = 'Solo en otras sucursales ($nSuc)';
      colorDisp = Colors.orange.shade800;
    } else {
      disponibilidad = 'En $nSuc sucursal${nSuc == 1 ? '' : 'es'}';
      colorDisp = Colors.green.shade700;
    }

    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () => _abrirDetalle(p),
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppColors.border, width: 1.5),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: ClipRRect(
                borderRadius:
                    const BorderRadius.vertical(top: Radius.circular(10)),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    _Foto(url: p.imagenPrincipal, cargando: !p.imagenesCargadas),
                    if (r.total > 0)
                      Positioned(
                        top: 6,
                        left: 6,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 2),
                          decoration: BoxDecoration(
                            color: parcial ? Colors.orange : Colors.green,
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            parcial
                                ? 'Parecido ${r.coincidencias}/${r.total}'
                                : 'Coincide',
                            style: const TextStyle(
                                color: Colors.white, fontSize: 10),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(p.marca.isEmpty ? 'Sin marca' : p.marca,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          color: AppColors.textDark,
                          fontSize: 13,
                          fontWeight: FontWeight.bold)),
                  Text('${p.modelo} · ${p.color}',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          color: AppColors.textMuted, fontSize: 11)),
                  const SizedBox(height: 4),
                  Text('Bs ${p.precio.toStringAsFixed(2)}',
                      style: const TextStyle(
                          color: AppColors.primary,
                          fontSize: 13,
                          fontWeight: FontWeight.bold)),
                  Text(
                    disponibilidad,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: colorDisp, fontSize: 11),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _nombreSucursal(int id) {
    for (final x in _sucursales) {
      if (x.id == id) return x.nombre;
    }
    return widget.usuario?.sucursal ?? 'Mi sucursal';
  }

  /// Dónde hay stock de un producto, visto desde la sucursal del usuario.
  String _dondeHay(ProductoCatalogo p) {
    final mi = widget.idSucursal;
    if (mi != null && p.stockEn(mi) > 0) return 'En tu sucursal: ${p.stockEn(mi)}';
    final otras = p.stocks.where((s) => s.stock > 0 && s.idSucursal != mi).toList()
      ..sort((a, b) => b.stock.compareTo(a.stock));
    if (otras.isEmpty) return 'Sin stock';
    return otras.length == 1
        ? 'En ${otras.first.nombre}'
        : 'En ${otras.first.nombre} +${otras.length - 1}';
  }

  Widget _tituloSeccion(String t) => Text(t,
      style: const TextStyle(
          color: AppColors.primary,
          fontSize: 11,
          fontWeight: FontWeight.bold,
          letterSpacing: 1.5));

  /// Los similares aparecen solo dentro del producto: primero los de tu
  /// sucursal y después los que están en otras sucursales.
  List<Widget> _seccionesSimilares(
      BuildContext ctx, List<ProductoCatalogo> similares) {
    if (similares.isEmpty) return [];
    final mi = widget.idSucursal;
    if (mi == null) {
      return [
        const SizedBox(height: 18),
        _tituloSeccion('SIMILARES'),
        const SizedBox(height: 8),
        _carruselSimilares(ctx, similares),
      ];
    }
    final propios = similares.where((s) => s.stockEn(mi) > 0).toList();
    final otros = similares.where((s) => s.stockEn(mi) <= 0).toList();
    return [
      if (propios.isNotEmpty) ...[
        const SizedBox(height: 18),
        _tituloSeccion('SIMILARES EN TU SUCURSAL'),
        const SizedBox(height: 8),
        _carruselSimilares(ctx, propios),
      ],
      if (otros.isNotEmpty) ...[
        const SizedBox(height: 18),
        _tituloSeccion('SIMILARES EN OTRAS SUCURSALES'),
        const SizedBox(height: 8),
        _carruselSimilares(ctx, otros),
      ],
    ];
  }

  Widget _carruselSimilares(BuildContext ctx, List<ProductoCatalogo> lista) {
    final mi = widget.idSucursal;
    return SizedBox(
      height: 195,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: lista.length,
        separatorBuilder: (_, __) => const SizedBox(width: 10),
        itemBuilder: (_, i) {
          final s = lista[i];
          final aqui = mi != null && s.stockEn(mi) > 0;
          return InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: () {
              Navigator.of(ctx).pop();
              _abrirDetalle(s);
            },
            child: Container(
              width: 135,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AppColors.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: ClipRRect(
                      borderRadius:
                          const BorderRadius.vertical(top: Radius.circular(9)),
                      child: SizedBox(
                        width: double.infinity,
                        child: _Foto(
                            url: s.imagenPrincipal,
                            cargando: !s.imagenesCargadas),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.all(8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(s.marca.isEmpty ? s.modelo : s.marca,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                                color: AppColors.textDark)),
                        Text(s.color,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                fontSize: 10, color: AppColors.textMuted)),
                        Text('Bs ${s.precio.toStringAsFixed(2)}',
                            style: const TextStyle(
                                fontSize: 12,
                                color: AppColors.primary,
                                fontWeight: FontWeight.bold)),
                        Text(_dondeHay(s),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                fontSize: 10,
                                color: aqui
                                    ? Colors.green.shade700
                                    : Colors.orange.shade800)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  // ───────── Detalle ─────────

  Future<void> _abrirDetalle(ProductoCatalogo p) async {
    final similares = CatalogoService.similares(p, _todos, max: 16);
    // Las fotos del producto y de sus similares se piden en una sola consulta.
    await _servicio.cargarImagenes([p, ...similares]);
    if (!mounted) return;
    final mi = widget.idSucursal;
    final stocks = [...p.stocks]..sort((a, b) {
        if (mi != null) {
          final ma = a.idSucursal == mi ? 0 : 1;
          final mb = b.idSucursal == mi ? 0 : 1;
          if (ma != mb) return ma.compareTo(mb);
        }
        return b.stock.compareTo(a.stock);
      });

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => DraggableScrollableSheet(
        initialChildSize: 0.9,
        minChildSize: 0.5,
        maxChildSize: 0.95,
        expand: false,
        builder: (_, scroll) => Container(
          decoration: const BoxDecoration(
            color: AppColors.background,
            borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
          ),
          child: ListView(
            controller: scroll,
            padding: const EdgeInsets.all(20),
            children: [
              SizedBox(
                height: 240,
                child: p.imagenes.isEmpty
                    ? const _Foto(url: null)
                    : ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: PageView(
                          children: [
                            for (var i = 0; i < p.imagenes.length; i++)
                              GestureDetector(
                                onTap: () => abrirVisorImagenes(ctx, p.imagenes,
                                    inicial: i),
                                child: _Foto(url: p.imagenes[i]),
                              ),
                          ],
                        ),
                      ),
              ),
              if (p.imagenes.isNotEmpty)
                const Padding(
                  padding: EdgeInsets.only(top: 6),
                  child: Text('Toca la foto para ampliarla · desliza para ver más',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: AppColors.textMuted, fontSize: 11)),
                ),
              const SizedBox(height: 14),
              Text(p.marca.isEmpty ? 'Sin marca' : p.marca,
                  style: const TextStyle(
                      color: AppColors.textDark,
                      fontSize: 20,
                      fontWeight: FontWeight.bold)),
              const SizedBox(height: 4),
              Text('${p.nombre} · ${p.modelo}',
                  style: const TextStyle(color: AppColors.textMuted)),
              Text('Color: ${p.color}',
                  style: const TextStyle(color: AppColors.textMuted)),
              if (p.descripcion.isNotEmpty)
                Text('Material: ${p.descripcion}',
                    style: const TextStyle(color: AppColors.textMuted)),
              if (p.codigo.isNotEmpty)
                Text('Código: ${p.codigo}',
                    style: const TextStyle(
                        color: AppColors.textMuted, fontSize: 11)),
              const SizedBox(height: 10),
              Text('Bs ${p.precio.toStringAsFixed(2)}',
                  style: const TextStyle(
                      color: AppColors.primary,
                      fontSize: 22,
                      fontWeight: FontWeight.bold)),
              const SizedBox(height: 18),
              const Text('DISPONIBILIDAD POR SUCURSAL',
                  style: TextStyle(
                      color: AppColors.primary,
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 1.5)),
              const SizedBox(height: 8),
              if (stocks.isEmpty)
                const Text('Sin registro de inventario.',
                    style: TextStyle(color: AppColors.textMuted)),
              for (final s in stocks)
                Container(
                  margin: const EdgeInsets.only(bottom: 6),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.store_outlined,
                          size: 18,
                          color: s.stock > 0 ? Colors.green[700] : AppColors.textMuted),
                      const SizedBox(width: 10),
                      Expanded(
                          child: Text(
                              s.idSucursal == mi
                                  ? '${s.nombre} (tu sucursal)'
                                  : s.nombre,
                              style: TextStyle(
                                  color: AppColors.textDark,
                                  fontWeight: s.idSucursal == mi
                                      ? FontWeight.bold
                                      : FontWeight.normal))),
                      Text(
                        s.stock > 0 ? '${s.stock} disp.' : 'Sin stock',
                        style: TextStyle(
                            color: s.stock > 0 ? Colors.green[700] : AppColors.error,
                            fontWeight: FontWeight.bold,
                            fontSize: 12),
                      ),
                    ],
                  ),
                ),
              if (mi != null &&
                  widget.usuario != null &&
                  stocks.any((s) => s.idSucursal != mi && s.stock > 0))
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: SizedBox(
                    width: double.infinity,
                    height: 44,
                    child: OutlinedButton.icon(
                      onPressed: () async {
                        final ok = await mostrarSolicitudTraspaso(ctx,
                            producto: p, usuario: widget.usuario!);
                        if (ok && mounted) {
                          Navigator.of(ctx).pop();
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                                content: Text(
                                    'Traspaso solicitado. Síguelo en Traspasos.')),
                          );
                        }
                      },
                      icon: const Icon(Icons.swap_horiz),
                      label: const Text('Solicitar traspaso a mi sucursal'),
                    ),
                  ),
                ),
              ..._seccionesSimilares(ctx, similares),
            ],
          ),
        ),
      ),
    );
  }
}

class _Foto extends StatelessWidget {
  final String? url;
  final bool cargando;
  const _Foto({required this.url, this.cargando = false});

  @override
  Widget build(BuildContext context) {
    Widget vacio() => Container(
          color: AppColors.border.withOpacity(0.5),
          child: const Center(
            child: Icon(Icons.image_not_supported_outlined,
                color: AppColors.textMuted),
          ),
        );
    if (url == null) {
      return cargando
          ? const Center(child: CircularProgressIndicator(strokeWidth: 2))
          : vacio();
    }
    return Image.network(
      url!,
      fit: BoxFit.cover,
      width: double.infinity,
      height: double.infinity,
      errorBuilder: (_, __, ___) => vacio(),
      loadingBuilder: (_, child, progreso) => progreso == null
          ? child
          : const Center(child: CircularProgressIndicator(strokeWidth: 2)),
    );
  }
}