import 'package:flutter/material.dart';
import '../models/usuario.dart';
import '../services/catalogo_service.dart';
import '../services/traspaso_service.dart';
import '../theme/app_colors.dart';

class TraspasosScreen extends StatefulWidget {
  final Usuario usuario;
  const TraspasosScreen({super.key, required this.usuario});

  @override
  State<TraspasosScreen> createState() => _TraspasosScreenState();
}

class _TraspasosScreenState extends State<TraspasosScreen> {
  final _servicio = TraspasoService();
  List<Traspaso> _lista = [];
  Map<int, String> _sucursales = {};
  bool _cargando = true;
  String? _error;
  int? _ocupado;

  int? get _mi => widget.usuario.idSucursal;
  bool get _admin => widget.usuario.esAdministrador;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar({bool silencioso = false}) async {
    if (_mi == null && !_admin) {
      setState(() {
        _cargando = false;
        _error = 'Tu usuario no tiene una sucursal asignada.';
      });
      return;
    }
    if (!silencioso) setState(() => _cargando = true);
    try {
      final r = await Future.wait([
        _servicio.listar(idSucursal: _mi),
        CatalogoService().cargarSucursales(),
      ]);
      if (!mounted) return;
      setState(() {
        _lista = r[0] as List<Traspaso>;
        _sucursales = {
          for (final s in r[1] as List<SucursalInfo>) s.id: s.nombre
        };
        _error = null;
        _cargando = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = mensajeError(e);
          _cargando = false;
        });
      }
    }
  }

  Future<void> _ejecutar(Traspaso t, String titulo, String texto,
      Future<void> Function() accion, String exito) async {
    final si = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(titulo),
        content: Text(texto),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('No')),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary, foregroundColor: Colors.white),
            child: const Text('Sí, continuar'),
          ),
        ],
      ),
    );
    if (si != true) return;

    setState(() => _ocupado = t.id);
    try {
      await accion();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(exito)));
      await _cargar(silencioso: true);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(mensajeError(e))));
      }
    } finally {
      if (mounted) setState(() => _ocupado = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('Traspasos'),
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        actions: [
          IconButton(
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
              : _lista.isEmpty
                  ? const Center(
                      child: Text('Aún no hay traspasos.',
                          style: TextStyle(color: AppColors.textMuted)))
                  : RefreshIndicator(
                      onRefresh: () => _cargar(silencioso: true),
                      child: ListView.separated(
                        padding: const EdgeInsets.all(16),
                        itemCount: _lista.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 12),
                        itemBuilder: (_, i) => _tarjeta(_lista[i]),
                      ),
                    ),
    );
  }

  Widget _tarjeta(Traspaso t) {
    final origen = _sucursales[t.idOrigen] ?? 'Sucursal ${t.idOrigen}';
    final destino = _sucursales[t.idDestino] ?? 'Sucursal ${t.idDestino}';
    final soyOrigen = _admin || _mi == t.idOrigen;
    final soyDestino = _admin || _mi == t.idDestino;
    final ocupado = _ocupado == t.id;

    final acciones = <Widget>[];
    if (t.status == 'solicitada') {
      if (soyOrigen) {
        acciones.add(_boton(
          'Despachar',
          Icons.local_shipping_outlined,
          ocupado
              ? null
              : () => _ejecutar(
                  t,
                  'Despachar traspaso',
                  'Se descontarán ${t.cantidad} unidad(es) de $origen y se '
                      'marcará como enviado.',
                  () => _servicio.despachar(t.id),
                  'Traspaso despachado'),
        ));
      }
      if (soyOrigen || soyDestino) {
        acciones.add(_boton(
          soyOrigen && !soyDestino ? 'Rechazar' : 'Cancelar',
          Icons.close,
          ocupado
              ? null
              : () => _ejecutar(
                  t,
                  'Cancelar solicitud',
                  '¿Cancelar este traspaso? No se mueve stock.',
                  () => _servicio.cancelar(t.id),
                  'Solicitud cancelada'),
          peligro: true,
        ));
      }
    } else if (t.status == 'enviada' && soyDestino) {
      acciones.add(_boton(
        'Recibir',
        Icons.inventory_2_outlined,
        ocupado
            ? null
            : () => _ejecutar(
                t,
                'Recibir traspaso',
                'Se sumarán ${t.cantidad} unidad(es) al stock de $destino.',
                () => _servicio.recibir(t.id),
                'Traspaso recibido'),
      ));
    }

    String contexto = '';
    if (t.status == 'solicitada' && _mi == t.idOrigen) {
      contexto = 'Te piden enviar este producto';
    } else if (t.status == 'solicitada' && _mi == t.idDestino) {
      contexto = 'Tú lo solicitaste';
    } else if (t.status == 'enviada' && _mi == t.idDestino) {
      contexto = 'Viene en camino a tu sucursal';
    }

    return Container(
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
              Expanded(
                child: Text(t.producto,
                    style: const TextStyle(
                        color: AppColors.textDark,
                        fontSize: 14,
                        fontWeight: FontWeight.bold)),
              ),
              _estado(t.status),
            ],
          ),
          const SizedBox(height: 6),
          Text('${t.cantidad} unid.  ·  $origen → $destino',
              style: const TextStyle(color: AppColors.textMuted, fontSize: 12)),
          if (t.notas.isNotEmpty)
            Text('Nota: ${t.notas}',
                style: const TextStyle(color: AppColors.textMuted, fontSize: 12)),
          if (t.creado != null)
            Text(_fecha(t.creado!),
                style: const TextStyle(color: AppColors.textMuted, fontSize: 11)),
          if (contexto.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(contexto,
                  style: const TextStyle(
                      color: AppColors.primary,
                      fontSize: 12,
                      fontWeight: FontWeight.bold)),
            ),
          if (acciones.isNotEmpty) ...[
            const SizedBox(height: 10),
            Wrap(spacing: 8, children: acciones),
          ],
        ],
      ),
    );
  }

  Widget _boton(String texto, IconData icono, VoidCallback? onTap,
      {bool peligro = false}) {
    final color = peligro ? AppColors.error : AppColors.primary;
    return OutlinedButton.icon(
      onPressed: onTap,
      icon: Icon(icono, size: 16, color: color),
      label: Text(texto, style: TextStyle(color: color, fontSize: 12)),
      style: OutlinedButton.styleFrom(side: BorderSide(color: color)),
    );
  }

  Widget _estado(String s) {
    final (texto, color) = switch (s) {
      'solicitada' => ('Solicitada', Colors.orange.shade800),
      'enviada' => ('En camino', Colors.blue.shade700),
      'recibida' => ('Recibida', Colors.green.shade700),
      'cancelada' => ('Cancelada', Colors.grey.shade600),
      _ => (s, Colors.grey.shade600),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: color.withOpacity(0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(texto, style: TextStyle(color: color, fontSize: 11)),
    );
  }

  String _fecha(DateTime d) {
    String dos(int n) => n.toString().padLeft(2, '0');
    return '${dos(d.day)}/${dos(d.month)}/${d.year} ${dos(d.hour)}:${dos(d.minute)}';
  }
}