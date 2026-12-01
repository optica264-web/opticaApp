import 'package:flutter/material.dart';
import '../app_router.dart';
import '../models/producto_detalle.dart';
import '../services/producto_service.dart';
import '../theme/app_colors.dart';
import '../widgets/scanner_view.dart';
import 'detalle_producto_screen.dart';

/// Equivalente mobile de BarcodeScanner (Python): en vez de escuchar un
/// lector USB que actúa como teclado, usa la cámara del celular. Mismo
/// criterio de coincidencia que el escritorio (exacta → normalizada →
/// parcial). La lectura la hace ScannerView, que confirma cada código con
/// varias lecturas seguidas para evitar falsos positivos.
class BuscarProductoScreen extends StatefulWidget {
  const BuscarProductoScreen({super.key});

  @override
  State<BuscarProductoScreen> createState() => _BuscarProductoScreenState();
}

class _BuscarProductoScreenState extends State<BuscarProductoScreen> {
  final _productoService = ProductoService();
  final _manualCtrl = TextEditingController();

  bool _buscando = false;
  bool _pausa = false; // true mientras hay otra pantalla encima
  String? _codigoNoEncontrado;
  List<ProductoDetalle> _multiples = [];

  @override
  void dispose() {
    _manualCtrl.dispose();
    super.dispose();
  }

  Future<void> _buscar(String codigo) async {
    if (_buscando) return;
    setState(() {
      _buscando = true;
      _codigoNoEncontrado = null;
      _multiples = [];
    });
    try {
      final resultados = await _productoService.buscarPorCodigo(codigo);
      if (!mounted) return;
      if (resultados.isEmpty) {
        setState(() => _codigoNoEncontrado = codigo);
      } else if (resultados.length == 1) {
        await _abrirDetalle(resultados.first);
      } else {
        setState(() => _multiples = resultados);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _codigoNoEncontrado = codigo);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error al buscar: $e')),
      );
    } finally {
      if (mounted) setState(() => _buscando = false);
    }
  }

  Future<void> _abrirDetalle(ProductoDetalle producto) async {
    setState(() => _pausa = true);
    await Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => DetalleProductoScreen(producto: producto),
    ));
    if (mounted) setState(() => _pausa = false);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        title: const Text('Escanear producto'),
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            icon: const Icon(Icons.logout),
            tooltip: 'Cerrar sesión',
            onPressed: () => cerrarSesionYVolverALogin(context),
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            flex: 3,
            child: Stack(
              fit: StackFit.expand,
              children: [
                ScannerView(onCodigo: _buscar, pausado: _pausa),
                if (_buscando)
                  const Positioned(
                    top: 40,
                    left: 0,
                    right: 0,
                    child: Center(
                      child: CircularProgressIndicator(color: Colors.white),
                    ),
                  ),
              ],
            ),
          ),
          Expanded(
            flex: 2,
            child: Container(
              color: AppColors.background,
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'También podés escribir el código a mano:',
                    style: TextStyle(color: AppColors.textMuted, fontSize: 12),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _manualCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Código interno o de barras',
                          ),
                          onSubmitted: (v) {
                            if (v.trim().isNotEmpty) _buscar(v.trim());
                          },
                        ),
                      ),
                      const SizedBox(width: 8),
                      IconButton(
                        icon: const Icon(Icons.search, color: AppColors.primary),
                        onPressed: () {
                          final v = _manualCtrl.text.trim();
                          if (v.isNotEmpty) _buscar(v);
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Expanded(
                    child: SingleChildScrollView(child: _resultado()),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _resultado() {
    if (_codigoNoEncontrado != null) {
      return Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: const Color(0xFFFCE8E6),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: const Color(0xFFF0B8B4)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              '❓ Código no encontrado',
              style: TextStyle(
                color: Color(0xFF8C1A10),
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Escaneado: $_codigoNoEncontrado',
              style: const TextStyle(color: Color(0xFF8C1A10), fontSize: 12),
            ),
          ],
        ),
      );
    }

    if (_multiples.isNotEmpty) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Varias coincidencias — elegí una:',
            style: TextStyle(color: AppColors.textMuted, fontSize: 12),
          ),
          const SizedBox(height: 8),
          ..._multiples.map((p) => Card(
                child: ListTile(
                  title: Text(p.nombre),
                  subtitle: Text(p.codigoProducto ?? ''),
                  onTap: () => _abrirDetalle(p),
                ),
              )),
        ],
      );
    }

    return const SizedBox.shrink();
  }
}