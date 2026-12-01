import 'package:flutter/material.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import '../models/catalogos.dart';
import '../services/producto_service.dart';
import '../theme/app_colors.dart';

/// Genera etiquetas de código de barras (Code 39) en formato tabla —
/// una fila por código, con el texto en una columna y el código de
/// barras dibujado al lado, igual que la planilla que ya usa la óptica.
/// Dos códigos por fila (dos pares de columnas) para aprovechar la hoja.
/// Cada hoja carta lleva 25 filas x 2 = 50 códigos.
///
/// Dos modos:
/// - "Rango": arma una secuencia (ej: CEN-0002000-MO..CEN-0002100-MO).
/// - "Lista manual": pegás o escribís códigos ya existentes, uno por
///   línea, tal cual salen en tus planillas actuales.
///
/// En ningún modo se escribe nada en la base de datos — es una
/// herramienta de impresión pura.
class GeneradorCodigosScreen extends StatefulWidget {
  const GeneradorCodigosScreen({super.key});

  @override
  State<GeneradorCodigosScreen> createState() =>
      _GeneradorCodigosScreenState();
}

enum _Modo { rango, lista }

class _GeneradorCodigosScreenState extends State<GeneradorCodigosScreen> {
  final _productoService = ProductoService();
  final _inicioCtrl = TextEditingController();
  final _finCtrl = TextEditingController();
  final _listaCtrl = TextEditingController();

  List<Sucursal> _sucursales = [];
  List<Categoria> _categorias = [];
  Sucursal? _sucursal;
  Categoria? _categoria;
  _Modo _modo = _Modo.rango;

  bool _cargando = true;
  bool _generando = false;
  String? _error;

  static const int _maxEtiquetas = 500;

  static const double _alturaFila = 29;

  @override
  void initState() {
    super.initState();
    _cargarCatalogos();
  }

  @override
  void dispose() {
    _inicioCtrl.dispose();
    _finCtrl.dispose();
    _listaCtrl.dispose();
    super.dispose();
  }

  Future<void> _cargarCatalogos() async {
    try {
      final sucursales = await _productoService.getSucursalesConPrefijo();
      final categorias = await _productoService.getCategorias();
      setState(() {
        _sucursales = sucursales;
        _categorias = categorias;
        _cargando = false;
      });
    } catch (e) {
      setState(() {
        _error = 'No se pudieron cargar los catálogos: $e';
        _cargando = false;
      });
    }
  }

  List<String> _generarCodigosRango() {
    final prefijo = _sucursal?.codigoPrefijo ?? '';
    final sufijo = _categoria?.codigoSufijo ?? '';
    final inicio = int.tryParse(_inicioCtrl.text.trim());
    final fin = int.tryParse(_finCtrl.text.trim());

    if (inicio == null || fin == null || fin < inicio) return [];

    final codigos = <String>[];
    for (var n = inicio; n <= fin; n++) {
      final numeroFmt = n.toString().padLeft(7, '0');
      final partes = [prefijo, numeroFmt, sufijo]
          .where((p) => p.isNotEmpty)
          .toList();
      codigos.add(partes.join('-'));
    }
    return codigos;
  }

  List<String> _generarCodigosLista() {
    return _listaCtrl.text
        .split('\n')
        .map((linea) => linea.trim())
        .where((linea) => linea.isNotEmpty)
        .toList();
  }

  List<String> _codigosActuales() {
    return _modo == _Modo.rango ? _generarCodigosRango() : _generarCodigosLista();
  }

  /// Celda de texto (código legible).
  pw.Widget _celdaTexto(String? codigo) {
    return pw.Container(
      height: _alturaFila,
      padding: const pw.EdgeInsets.symmetric(horizontal: 6),
      alignment: pw.Alignment.centerLeft,
      child: pw.Text(
        codigo ?? '',
        style: const pw.TextStyle(fontSize: 10),
      ),
    );
  }

  pw.Widget _celdaBarcode(String? codigo) {
    if (codigo == null || codigo.isEmpty) {
      return pw.Container(height: _alturaFila);
    }
    return pw.Container(
      height: _alturaFila,
      padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 3),
      alignment: pw.Alignment.centerLeft,
      child: pw.BarcodeWidget(
        barcode: pw.Barcode.code39(),
        data: codigo,
        width: 130,
        height: 23,
        drawText: false,
      ),
    );
  }

  Future<void> _generarPdf() async {
    setState(() => _error = null);

    if (_modo == _Modo.rango && (_sucursal == null || _categoria == null)) {
      setState(() => _error = 'Elegí sucursal y categoría');
      return;
    }

    final codigos = _codigosActuales();
    if (codigos.isEmpty) {
      setState(() => _error = _modo == _Modo.rango
          ? 'Revisá el rango de números (inicio ≤ fin)'
          : 'Pegá o escribí al menos un código, uno por línea');
      return;
    }
    if (codigos.length > _maxEtiquetas) {
      setState(() {
        _error =
            'Hay ${codigos.length} códigos — máximo $_maxEtiquetas por tanda. Achicá la lista o el rango.';
      });
      return;
    }

    setState(() => _generando = true);

    try {
      final pdf = pw.Document();

      // Dos códigos por fila (como en la planilla): [texto|barra|texto|barra]
      final filas = <pw.TableRow>[];
      for (var i = 0; i < codigos.length; i += 2) {
        final c1 = codigos[i];
        final c2 = (i + 1 < codigos.length) ? codigos[i + 1] : null;
        filas.add(
          pw.TableRow(
            children: [
              _celdaTexto(c1),
              _celdaBarcode(c1),
              _celdaTexto(c2),
              _celdaBarcode(c2),
            ],
          ),
        );
      }

      pdf.addPage(
        pw.MultiPage(
          pageFormat: PdfPageFormat.letter,
          margin: const pw.EdgeInsets.symmetric(horizontal: 24, vertical: 20),
          build: (context) => [
            pw.Table(
              border: pw.TableBorder.all(color: PdfColors.grey400, width: 0.5),
              columnWidths: const {
                0: pw.FlexColumnWidth(2.2),
                1: pw.FlexColumnWidth(2.4),
                2: pw.FlexColumnWidth(2.2),
                3: pw.FlexColumnWidth(2.4),
              },
              children: filas,
            ),
          ],
        ),
      );

      final nombreArchivo = _modo == _Modo.rango
          ? 'etiquetas_${_sucursal!.codigoPrefijo}_${_categoria!.codigoSufijo}.pdf'
          : 'etiquetas_lista.pdf';

      await Printing.layoutPdf(
        onLayout: (format) async => pdf.save(),
        name: nombreArchivo,
      );
    } catch (e) {
      setState(() => _error = 'Error al generar el PDF: $e');
    } finally {
      if (mounted) setState(() => _generando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cantidad = _codigosActuales().length;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('Generar códigos para imprimir'),
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
      ),
      body: _cargando
          ? const Center(child: CircularProgressIndicator())
          : Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SegmentedButton<_Modo>(
                    segments: const [
                      ButtonSegment(
                        value: _Modo.rango,
                        label: Text('Rango'),
                        icon: Icon(Icons.linear_scale),
                      ),
                      ButtonSegment(
                        value: _Modo.lista,
                        label: Text('Lista manual'),
                        icon: Icon(Icons.format_list_bulleted),
                      ),
                    ],
                    selected: {_modo},
                    onSelectionChanged: (s) => setState(() {
                      _modo = s.first;
                      _error = null;
                    }),
                  ),
                  const SizedBox(height: 16),
                  if (_modo == _Modo.rango) ..._buildModoRango(),
                  if (_modo == _Modo.lista) ..._buildModoLista(),
                  const SizedBox(height: 10),
                  if (cantidad > 0)
                    Text(
                      'Se van a generar $cantidad etiquetas.',
                      style: const TextStyle(
                        color: AppColors.primary,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  const SizedBox(height: 16),
                  if (_error != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Text(
                        _error!,
                        style: const TextStyle(color: AppColors.error),
                      ),
                    ),
                  SizedBox(
                    height: 48,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: _generando ? null : AppColors.buttonGradient,
                        color: _generando ? const Color(0xFFF0C8A0) : null,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: ElevatedButton.icon(
                        onPressed: _generando ? null : _generarPdf,
                        icon: const Icon(Icons.print, color: Colors.white),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.transparent,
                          shadowColor: Colors.transparent,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        label: Text(
                          _generando ? 'Generando...' : 'GENERAR E IMPRIMIR',
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
    );
  }

  List<Widget> _buildModoRango() {
    return [
      const Text(
        'Genera un rango secuencial de códigos con el mismo prefijo y sufijo.',
        style: TextStyle(color: AppColors.textMuted, fontSize: 12),
      ),
      const SizedBox(height: 16),
      DropdownButtonFormField<Sucursal>(
        initialValue: _sucursal,
        decoration: const InputDecoration(labelText: 'Sucursal'),
        items: _sucursales
            .where((s) => (s.codigoPrefijo ?? '').isNotEmpty)
            .map((s) => DropdownMenuItem(
                  value: s,
                  child: Text('${s.nombre} (${s.codigoPrefijo})'),
                ))
            .toList(),
        onChanged: (s) => setState(() => _sucursal = s),
      ),
      const SizedBox(height: 12),
      DropdownButtonFormField<Categoria>(
        initialValue: _categoria,
        decoration: const InputDecoration(labelText: 'Categoría'),
        items: _categorias
            .where((c) => (c.codigoSufijo ?? '').isNotEmpty)
            .map((c) => DropdownMenuItem(
                  value: c,
                  child: Text('${c.nombre} (${c.codigoSufijo})'),
                ))
            .toList(),
        onChanged: (c) => setState(() => _categoria = c),
      ),
      const SizedBox(height: 12),
      Row(
        children: [
          Expanded(
            child: TextField(
              controller: _inicioCtrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Número inicial'),
              onChanged: (_) => setState(() {}),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: TextField(
              controller: _finCtrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Número final'),
              onChanged: (_) => setState(() {}),
            ),
          ),
        ],
      ),
    ];
  }

  List<Widget> _buildModoLista() {
    return [
      const Text(
        'Pegá o escribí los códigos exactos, uno por línea — igual que '
        'en tu planilla actual (podés mezclar sufijos y números salteados).',
        style: TextStyle(color: AppColors.textMuted, fontSize: 12),
      ),
      const SizedBox(height: 12),
      TextField(
        controller: _listaCtrl,
        maxLines: 10,
        decoration: const InputDecoration(
          labelText: 'Códigos (uno por línea)',
          hintText: 'CEN-0000551-SO\nCEN-0001676-MO\nCEN-0000884-GA',
          alignLabelWithHint: true,
        ),
        onChanged: (_) => setState(() {}),
      ),
    ];
  }
}