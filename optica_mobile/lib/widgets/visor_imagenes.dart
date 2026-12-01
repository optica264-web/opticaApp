import 'package:flutter/material.dart';

/// Abre las fotos a pantalla completa: pellizcar para hacer zoom,
/// doble toque para acercar/alejar y deslizar para ver las demás.
Future<void> abrirVisorImagenes(
  BuildContext context,
  List<String> urls, {
  int inicial = 0,
}) {
  if (urls.isEmpty) return Future.value();
  return Navigator.of(context, rootNavigator: true).push(
    MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => _VisorImagenes(urls: urls, inicial: inicial),
    ),
  );
}

class _VisorImagenes extends StatefulWidget {
  final List<String> urls;
  final int inicial;
  const _VisorImagenes({required this.urls, required this.inicial});

  @override
  State<_VisorImagenes> createState() => _VisorImagenesState();
}

class _VisorImagenesState extends State<_VisorImagenes> {
  late final PageController _pagina;
  late int _actual;
  bool _conZoom = false; // con zoom, el deslizar mueve la foto y no cambia de página

  @override
  void initState() {
    super.initState();
    _actual = widget.inicial.clamp(0, widget.urls.length - 1);
    _pagina = PageController(initialPage: _actual);
  }

  @override
  void dispose() {
    _pagina.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          PageView.builder(
            controller: _pagina,
            itemCount: widget.urls.length,
            physics: _conZoom
                ? const NeverScrollableScrollPhysics()
                : const PageScrollPhysics(),
            onPageChanged: (i) => setState(() {
              _actual = i;
              _conZoom = false;
            }),
            itemBuilder: (_, i) => _PaginaZoom(
              key: ValueKey(widget.urls[i]),
              url: widget.urls[i],
              onZoom: (z) {
                if (z != _conZoom) setState(() => _conZoom = z);
              },
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              child: Row(
                children: [
                  IconButton(
                    icon: const Icon(Icons.close, color: Colors.white),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                  const Spacer(),
                  if (widget.urls.length > 1)
                    Text('${_actual + 1} / ${widget.urls.length}',
                        style: const TextStyle(color: Colors.white)),
                  const SizedBox(width: 12),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PaginaZoom extends StatefulWidget {
  final String url;
  final void Function(bool) onZoom;
  const _PaginaZoom({super.key, required this.url, required this.onZoom});

  @override
  State<_PaginaZoom> createState() => _PaginaZoomState();
}

class _PaginaZoomState extends State<_PaginaZoom> {
  final _ctrl = TransformationController();

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  bool get _acercada => _ctrl.value.getMaxScaleOnAxis() > 1.01;

  void _dobleToque(Size size) {
    if (_acercada) {
      _ctrl.value = Matrix4.identity();
      widget.onZoom(false);
    } else {
      const s = 2.5;
      _ctrl.value = Matrix4.diagonal3Values(s, s, 1)
        ..setTranslationRaw(
            -size.width * (s - 1) / 2, -size.height * (s - 1) / 2, 0);
      widget.onZoom(true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (_, c) => GestureDetector(
        onDoubleTap: () => _dobleToque(Size(c.maxWidth, c.maxHeight)),
        child: InteractiveViewer(
          transformationController: _ctrl,
          minScale: 1,
          maxScale: 5,
          onInteractionEnd: (_) => widget.onZoom(_acercada),
          child: SizedBox(
            width: c.maxWidth,
            height: c.maxHeight,
            child: Image.network(
              widget.url,
              fit: BoxFit.contain,
              loadingBuilder: (_, child, p) => p == null
                  ? child
                  : const Center(
                      child: CircularProgressIndicator(color: Colors.white)),
              errorBuilder: (_, __, ___) => const Center(
                child: Icon(Icons.broken_image_outlined,
                    color: Colors.white54, size: 48),
              ),
            ),
          ),
        ),
      ),
    );
  }
}