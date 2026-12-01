import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:image_picker/image_picker.dart';
import '../models/catalogos.dart';
import '../models/usuario.dart';
import '../services/cloudinary_service.dart';
import '../services/producto_service.dart';
import '../theme/app_colors.dart';
import '../widgets/fila_stock_sucursal.dart';
import '../widgets/generador_codigo.dart';

class AgregarProductoScreen extends StatefulWidget {
  final Usuario usuario;
  const AgregarProductoScreen({super.key, required this.usuario});

  @override
  State<AgregarProductoScreen> createState() => _AgregarProductoScreenState();
}

class _AgregarProductoScreenState extends State<AgregarProductoScreen> {
  final _formKey = GlobalKey<FormState>();
  final _productoService = ProductoService();
  late final CloudinaryService _cloudinaryService;
  final _codigoKey = GlobalKey<GeneradorCodigoWidgetState>();

  final _nombreCtrl = TextEditingController();
  final _marcaCtrl = TextEditingController();
  final _modeloCtrl = TextEditingController();
  final _colorCtrl = TextEditingController();
  final _descripcionCtrl = TextEditingController();
  final _precioCtrl = TextEditingController();
  final _codigoBarraCtrl = TextEditingController();

  // Una GlobalKey por sucursal, para leer stock/min_stock de cada fila
  // al momento de guardar (igual que _filas_stock en el escritorio).
  final Map<int, GlobalKey<FilaStockSucursalWidgetState>> _filasStockKeys = {};

  List<Categoria> _categorias = [];
  List<Proveedor> _proveedores = [];
  List<Sucursal> _sucursales = [];
  Categoria? _categoriaSeleccionada;
  Proveedor? _proveedorSeleccionado;

  File? _foto;
  File? _fotoSecundaria;
  bool _cargandoCatalogos = true;
  bool _guardando = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _cloudinaryService = CloudinaryService(
      cloudName: dotenv.env['CLOUDINARY_CLOUD_NAME'] ?? '',
      uploadPreset: dotenv.env['CLOUDINARY_UPLOAD_PRESET'] ?? '',
    );
    _cargarCatalogos();
  }

  @override
  void dispose() {
    _nombreCtrl.dispose();
    _marcaCtrl.dispose();
    _modeloCtrl.dispose();
    _colorCtrl.dispose();
    _descripcionCtrl.dispose();
    _precioCtrl.dispose();
    _codigoBarraCtrl.dispose();
    super.dispose();
  }

  Future<void> _cargarCatalogos() async {
    try {
      final categorias = await _productoService.getCategorias();
      final proveedores = await _productoService.getProveedores();
      final sucursales = await _productoService.getSucursalesConPrefijo();

      for (final s in sucursales) {
        _filasStockKeys[s.id] = GlobalKey<FilaStockSucursalWidgetState>();
      }

      setState(() {
        _categorias = categorias;
        _proveedores = proveedores;
        _sucursales = sucursales;
        _cargandoCatalogos = false;
      });
    } catch (e) {
      setState(() {
        _error = 'No se pudieron cargar los catálogos: $e';
        _cargandoCatalogos = false;
      });
    }
  }

  /// Abre la cámara directamente (no la galería) — es el paso clave
  /// para evitar el doble proceso: se toma la foto en el momento en
  /// vez de tener que sacarla antes y después ir a buscarla.
  Future<void> _tomarFoto({required bool esPrincipal}) async {
    final picker = ImagePicker();
    final xfile = await picker.pickImage(
      source: ImageSource.camera,
      imageQuality: 80, // comprime un poco, sube más rápido sin perder nitidez útil
      maxWidth: 1600,
    );
    if (xfile != null) {
      setState(() {
        if (esPrincipal) {
          _foto = File(xfile.path);
        } else {
          _fotoSecundaria = File(xfile.path);
        }
      });
    }
  }

  Future<void> _guardar() async {
    if (!_formKey.currentState!.validate()) return;
    if (_categoriaSeleccionada == null) {
      setState(() => _error = 'Elegí una categoría');
      return;
    }

    final codigo = _codigoKey.currentState?.getCodigo() ?? '';
    if (codigo.isEmpty) {
      setState(() {
        _error = '⚠  Selecciona sucursal, categoría y escribe el número';
      });
      return;
    }

    setState(() {
      _guardando = true;
      _error = null;
    });

    try {
      // 1) Insertar el producto primero (sin imagen todavía).
      final datos = {
        'codigo_producto': codigo,
        'codigo_barra': _codigoBarraCtrl.text.trim().isEmpty
            ? null
            : _codigoBarraCtrl.text.trim(),
        'nombre': _nombreCtrl.text.trim(),
        'descripcion': _descripcionCtrl.text.trim().isEmpty
            ? null
            : _descripcionCtrl.text.trim(),
        'id_categoria': _categoriaSeleccionada!.id,
        'id_proveedor': _proveedorSeleccionado?.id,
        'precio': double.tryParse(_precioCtrl.text.trim()) ?? 0,
        'marca': _marcaCtrl.text.trim(),
        'modelo': _modeloCtrl.text.trim(),
        'color': _colorCtrl.text.trim(),
        'is_active': true,
        'eliminado': false,
      };

      final inventarioSucursales = _filasStockKeys.values
          .map((key) => key.currentState?.getValores())
          .whereType<Map<String, dynamic>>()
          .toList();

      final producto = await _productoService.crearProducto(
        datos: datos,
        inventarioSucursales: inventarioSucursales,
      );

      // 2) Si hay fotos, subirlas a Cloudinary y guardar sus referencias.
      if (_foto != null) {
        final url = await _cloudinaryService.subirImagen(_foto!);
        await _productoService.guardarImagen(
          productoId: producto['id'] as int,
          url: url,
          esPrincipal: true,
        );
      }
      if (_fotoSecundaria != null) {
        final url = await _cloudinaryService.subirImagen(_fotoSecundaria!);
        await _productoService.guardarImagen(
          productoId: producto['id'] as int,
          url: url,
          esPrincipal: false,
        );
      }

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Producto guardado correctamente')),
      );
      Navigator.of(context).pop(true);
    } catch (e) {
      setState(() => _error = 'Error al guardar: $e');
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('Nuevo producto'),
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
      ),
      body: _cargandoCatalogos
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _buildFotoPicker(),
                    const SizedBox(height: 20),
                    _campoTexto(_nombreCtrl, 'Nombre / Tipo', requerido: true),
                    const SizedBox(height: 12),
                    _campoTexto(_marcaCtrl, 'Marca'),
                    const SizedBox(height: 12),
                    _campoTexto(_modeloCtrl, 'Modelo'),
                    const SizedBox(height: 12),
                    _campoTexto(_colorCtrl, 'Color'),
                    const SizedBox(height: 12),
                    _campoTexto(_descripcionCtrl, 'Descripción', lineas: 3),
                    const SizedBox(height: 12),
                    _campoTexto(
                      _precioCtrl,
                      'Precio',
                      teclado: TextInputType.number,
                      requerido: true,
                    ),
                    const SizedBox(height: 12),
                    _campoTexto(_codigoBarraCtrl, 'Código de barra (se autocompleta, editable)'),
                    const SizedBox(height: 20),
                    _dropdownCategoria(),
                    const SizedBox(height: 12),
                    _dropdownProveedor(),
                    const SizedBox(height: 20),
                    const Text(
                      'CÓDIGO INTERNO',
                      style: TextStyle(
                        color: AppColors.primary,
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 1,
                      ),
                    ),
                    const SizedBox(height: 8),
                    GeneradorCodigoWidget(
                      key: _codigoKey,
                      sucursales: _sucursales,
                      categorias: _categorias,
                      sufijoPreseleccionado: _categoriaSeleccionada?.codigoSufijo,
                      // Igual que _sync_barcode en el escritorio: cada vez
                      // que cambia el código interno, se refleja en el
                      // campo de código de barras.
                      onCambio: (codigo) {
                        _codigoBarraCtrl.text = codigo;
                      },
                    ),
                    const SizedBox(height: 20),
                    const Text(
                      'INVENTARIO POR SUCURSAL',
                      style: TextStyle(
                        color: AppColors.primary,
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 1,
                      ),
                    ),
                    const Padding(
                      padding: EdgeInsets.only(top: 4),
                      child: Text(
                        'Solo se guardan las sucursales con stock > 0',
                        style: TextStyle(
                          color: AppColors.textMuted,
                          fontSize: 11,
                          fontStyle: FontStyle.italic,
                        ),
                      ),
                    ),
                    const Divider(color: AppColors.border, height: 20),
                    ..._sucursales.map((s) => Column(
                          children: [
                            FilaStockSucursalWidget(
                              key: _filasStockKeys[s.id],
                              sucursal: s,
                              stockInicial: 0,
                              minStockInicial: 5,
                            ),
                            const Divider(color: AppColors.border, height: 1),
                          ],
                        )),
                    const SizedBox(height: 20),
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
                          gradient:
                              _guardando ? null : AppColors.buttonGradient,
                          color: _guardando
                              ? const Color(0xFFF0C8A0)
                              : null,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: ElevatedButton(
                          onPressed: _guardando ? null : _guardar,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.transparent,
                            shadowColor: Colors.transparent,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                          child: Text(
                            _guardando ? 'Guardando...' : 'GUARDAR PRODUCTO',
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                              letterSpacing: 1,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
    );
  }

  Widget _buildFotoPicker() {
    return Row(
      children: [
        Expanded(
          child: _fotoSelector(
            label: 'Principal',
            foto: _foto,
            onTomar: () => _tomarFoto(esPrincipal: true),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: _fotoSelector(
            label: 'Secundaria',
            foto: _fotoSecundaria,
            onTomar: () => _tomarFoto(esPrincipal: false),
          ),
        ),
      ],
    );
  }

  Widget _fotoSelector({
    required String label,
    required File? foto,
    required VoidCallback onTomar,
  }) {
    return Column(
      children: [
        Text(
          label,
          style: const TextStyle(color: AppColors.textMuted, fontSize: 11),
        ),
        const SizedBox(height: 6),
        Container(
          height: 140,
          decoration: BoxDecoration(
            color: const Color(0xFFFFF0E8),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppColors.border, width: 1.5),
          ),
          child: foto == null
              ? const Center(
                  child: Icon(
                    Icons.photo_camera_outlined,
                    size: 36,
                    color: AppColors.textMuted,
                  ),
                )
              : ClipRRect(
                  borderRadius: BorderRadius.circular(11),
                  child: Image.file(foto, fit: BoxFit.cover, width: double.infinity),
                ),
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: onTomar,
          icon: const Icon(Icons.camera_alt, color: AppColors.primary, size: 18),
          label: Text(
            foto == null ? 'Tomar foto' : 'Cambiar',
            style: const TextStyle(color: AppColors.primary, fontSize: 12),
          ),
          style: OutlinedButton.styleFrom(
            side: const BorderSide(color: AppColors.primary, width: 1.5),
            padding: const EdgeInsets.symmetric(vertical: 8),
          ),
        ),
      ],
    );
  }

  Widget _campoTexto(
    TextEditingController controller,
    String label, {
    bool requerido = false,
    TextInputType teclado = TextInputType.text,
    int lineas = 1,
  }) {
    return TextFormField(
      controller: controller,
      keyboardType: teclado,
      maxLines: lineas,
      decoration: InputDecoration(
        labelText: label,
        labelStyle: const TextStyle(color: AppColors.textMuted),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: const BorderSide(color: AppColors.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: const BorderSide(color: AppColors.primary, width: 2),
        ),
      ),
      validator: requerido
          ? (v) => (v == null || v.trim().isEmpty) ? 'Requerido' : null
          : null,
    );
  }

  Widget _dropdownCategoria() {
    return DropdownButtonFormField<Categoria>(
      initialValue: _categoriaSeleccionada,
      decoration: const InputDecoration(labelText: 'Categoría'),
      items: _categorias
          .map((c) => DropdownMenuItem(value: c, child: Text(c.nombre)))
          .toList(),
      onChanged: (c) => setState(() => _categoriaSeleccionada = c),
    );
  }

  Widget _dropdownProveedor() {
    return DropdownButtonFormField<Proveedor>(
      initialValue: _proveedorSeleccionado,
      decoration: const InputDecoration(labelText: 'Proveedor (opcional)'),
      items: _proveedores
          .map((p) => DropdownMenuItem(value: p, child: Text(p.nombre)))
          .toList(),
      onChanged: (p) => setState(() => _proveedorSeleccionado = p),
    );
  }

}