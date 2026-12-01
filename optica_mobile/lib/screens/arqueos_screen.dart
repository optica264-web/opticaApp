import 'package:flutter/material.dart';

import '../models/arqueo.dart';
import '../models/catalogos.dart';
import '../models/usuario.dart';
import '../services/arqueo_service.dart';
import '../theme/app_colors.dart';
import 'arqueo_detalle_screen.dart';

/// Lista de arqueos de una sucursal, con botón para crear uno nuevo.
/// Se preselecciona la sucursal del usuario; si no tiene (por ejemplo, un
/// administrador general), se puede elegir cualquiera.
class ArqueosScreen extends StatefulWidget {
  final Usuario usuario;
  const ArqueosScreen({super.key, required this.usuario});

  @override
  State<ArqueosScreen> createState() => _ArqueosScreenState();
}

class _ArqueosScreenState extends State<ArqueosScreen> {
  final _service = ArqueoService();
  List<Sucursal> _sucursales = [];
  Sucursal? _sucursal;
  List<Arqueo> _arqueos = [];
  bool _cargando = true;
  bool _creando = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _iniciar();
  }

  Future<void> _iniciar() async {
    try {
      final sucursales = await _service.getSucursales();
      Sucursal? inicial;
      for (final s in sucursales) {
        if (s.id == widget.usuario.idSucursal) inicial = s;
      }
      inicial ??= sucursales.isNotEmpty ? sucursales.first : null;
      if (!mounted) return;
      setState(() {
        _sucursales = sucursales;
        _sucursal = inicial;
      });
      await _cargarArqueos();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'No se pudieron cargar las sucursales: $e';
        _cargando = false;
      });
    }
  }

  Future<void> _cargarArqueos() async {
    final suc = _sucursal;
    if (suc == null) {
      setState(() => _cargando = false);
      return;
    }
    setState(() {
      _cargando = true;
      _error = null;
    });
    try {
      final arqueos = await _service.getArqueos(suc.id);
      if (!mounted) return;
      setState(() {
        _arqueos = arqueos;
        _cargando = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'No se pudieron cargar los arqueos: $e';
        _cargando = false;
      });
    }
  }

  void _snack(String texto) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(texto)));
  }

  Future<void> _abrir(Arqueo a) async {
    await Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => ArqueoDetalleScreen(arqueo: a),
    ));
    if (mounted) _cargarArqueos();
  }

  Future<void> _nuevoArqueo() async {
    final suc = _sucursal;
    if (suc == null) return;
    final hayEnProceso = _arqueos.any((a) => a.enProceso);

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Nuevo arqueo'),
        content: Text(
          hayEnProceso
              ? 'Ya hay un arqueo en proceso en ${suc.nombre}. ¿Crear otro igualmente?\n\n'
                  'Se toma una foto del stock actual (productos activos con stock mayor a 0).'
              : 'Se toma una foto del stock actual de ${suc.nombre} '
                  '(productos activos con stock mayor a 0). ¿Crear el arqueo?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Crear'),
          ),
        ],
      ),
    );
    if (ok != true) return;

    setState(() => _creando = true);
    try {
      final arqueo = await _service.crearArqueo(
        idSucursal: suc.id,
        idUsuario: widget.usuario.id,
      );
      if (!mounted) return;
      setState(() => _creando = false);
      await _abrir(arqueo);
    } catch (e) {
      _snack('No se pudo crear el arqueo: $e');
      if (mounted) setState(() => _creando = false);
    }
  }

  Future<void> _eliminar(Arqueo a) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Eliminar arqueo'),
        content: Text('¿Eliminar el arqueo #${a.id} y todos sus conteos? No se puede deshacer.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Eliminar', style: TextStyle(color: AppColors.error)),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      final borrado = await _service.eliminarArqueo(a.id);
      _snack(borrado ? 'Arqueo eliminado' : 'No se pudo eliminar (¿ya está cerrado?)');
      await _cargarArqueos();
    } catch (e) {
      _snack('No se pudo eliminar: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('Arqueos de inventario'),
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: (_creando || _sucursal == null) ? null : _nuevoArqueo,
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add),
        label: const Text('Nuevo arqueo'),
      ),
      body: Column(
        children: [
          if (_creando) const LinearProgressIndicator(),
          if (_sucursales.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: DropdownButtonFormField<Sucursal>(
                initialValue: _sucursal,
                decoration: const InputDecoration(labelText: 'Sucursal'),
                items: _sucursales
                    .map((s) => DropdownMenuItem(value: s, child: Text(s.nombre)))
                    .toList(),
                onChanged: (s) {
                  if (s == null) return;
                  setState(() => _sucursal = s);
                  _cargarArqueos();
                },
              ),
            ),
          Expanded(child: _contenido()),
        ],
      ),
    );
  }

  Widget _contenido() {
    if (_cargando) return const Center(child: CircularProgressIndicator());
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(_error!, style: const TextStyle(color: AppColors.error)),
        ),
      );
    }
    if (_arqueos.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            'Todavía no hay arqueos en esta sucursal.\nCreá uno con «Nuevo arqueo».',
            textAlign: TextAlign.center,
            style: TextStyle(color: AppColors.textMuted),
          ),
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: _cargarArqueos,
      child: ListView.separated(
        padding: const EdgeInsets.only(bottom: 90),
        itemCount: _arqueos.length,
        separatorBuilder: (_, __) => const Divider(height: 1, color: AppColors.border),
        itemBuilder: (_, i) => _fila(_arqueos[i]),
      ),
    );
  }

  Widget _fila(Arqueo a) {
    final enProceso = a.enProceso;
    final color = enProceso ? AppColors.primary : const Color(0xFF2E7D32);
    return ListTile(
      onTap: () => _abrir(a),
      leading: Icon(
        enProceso ? Icons.pending_actions : Icons.task_alt,
        color: color,
        size: 30,
      ),
      title: Text(
        'Arqueo #${a.id}',
        style: const TextStyle(
          color: AppColors.textDark,
          fontWeight: FontWeight.bold,
        ),
      ),
      subtitle: Text(
        'Inicio: ${formatearFecha(a.fechaInicio)}'
        '${a.fechaCierre != null ? '\nCierre: ${formatearFecha(a.fechaCierre!)}' : ''}',
        style: const TextStyle(color: AppColors.textMuted, fontSize: 12),
      ),
      isThreeLine: a.fechaCierre != null,
      trailing: enProceso
          ? IconButton(
              icon: const Icon(Icons.delete_outline, color: AppColors.error),
              tooltip: 'Eliminar',
              onPressed: () => _eliminar(a),
            )
          : const Icon(Icons.chevron_right, color: AppColors.textMuted),
    );
  }
}