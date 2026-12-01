import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/arqueo.dart';
import '../models/catalogos.dart';

class ArqueoService {
  final SupabaseClient _client = Supabase.instance.client;
  static const int _tamPagina = 1000;

  /// Pide páginas de 1000 filas hasta traerlo todo.
  Future<List<Map<String, dynamic>>> _todas(
    Future<List<Map<String, dynamic>>> Function(int desde, int hasta) pagina,
  ) async {
    final salida = <Map<String, dynamic>>[];
    var desde = 0;
    while (true) {
      final lote = await pagina(desde, desde + _tamPagina - 1);
      salida.addAll(lote);
      if (lote.length < _tamPagina) break;
      desde += _tamPagina;
    }
    return salida;
  }

  /// Stock actual de los productos activos con stock > 0 de una sucursal.
  Future<Map<int, int>> _stockActual(int idSucursal) async {
    final filas = await _todas((d, h) async {
      final r = await _client
          .from('inventario_sucursal')
          .select('id_producto, stock, productos!inner(id, is_active)')
          .eq('id_sucursal', idSucursal)
          .gt('stock', 0)
          .eq('productos.is_active', true)
          .order('id_producto')
          .range(d, h);
      return List<Map<String, dynamic>>.from(r);
    });
    final salida = <int, int>{};
    for (final f in filas) {
      salida[f['id_producto'] as int] = (f['stock'] as num?)?.toInt() ?? 0;
    }
    return salida;
  }

  // ── Sucursales ──────────────────────────────────────────────────────────

  Future<List<Sucursal>> getSucursales() async {
    final data = await _client
        .from('sucursales')
        .select('id, nombre')
        .eq('is_active', true)
        .order('nombre');
    return (data as List)
        .map((m) => Sucursal.fromMap(m as Map<String, dynamic>))
        .toList();
  }

  // ── Arqueos (cabecera) ──────────────────────────────────────────────────

  Future<Arqueo> crearArqueo({
    required int idSucursal,
    String? idUsuario,
  }) async {
    final cabecera = await _client
        .from('arqueos')
        .insert({'id_sucursal': idSucursal, 'creado_por': idUsuario})
        .select()
        .single();
    final idArqueo = cabecera['id'] as int;

    try {
      final stock = await _stockActual(idSucursal);
      final detalles = stock.entries
          .map((e) => {
                'id_arqueo': idArqueo,
                'id_producto': e.key,
                'stock_sistema': e.value,
                'stock_inicial': e.value,
              })
          .toList();

      for (var i = 0; i < detalles.length; i += 500) {
        final fin = i + 500 > detalles.length ? detalles.length : i + 500;
        await _client.from('arqueo_detalles').insert(detalles.sublist(i, fin));
      }
    } catch (e) {
      // Si falla a la mitad, no dejamos un arqueo incompleto en la base.
      try {
        await _client.from('arqueos').delete().eq('id', idArqueo);
      } catch (_) {}
      rethrow;
    }

    return Arqueo.fromMap(cabecera);
  }

  Future<List<Arqueo>> getArqueos(int idSucursal) async {
    final data = await _client
        .from('arqueos')
        .select(
          'id, id_sucursal, fecha_inicio, fecha_cierre, estado, '
          'observaciones, creado_por, sucursales(nombre)',
        )
        .eq('id_sucursal', idSucursal)
        .order('fecha_inicio', ascending: false);
    return (data as List)
        .map((m) => Arqueo.fromMap(m as Map<String, dynamic>))
        .toList();
  }

  Future<Arqueo?> getArqueo(int idArqueo) async {
    final data = await _client
        .from('arqueos')
        .select('*, sucursales(nombre)')
        .eq('id', idArqueo)
        .maybeSingle();
    if (data == null) return null;
    return Arqueo.fromMap(data);
  }

  // ── Detalle ─────────────────────────────────────────────────────────────

  Future<List<ArqueoDetalle>> getDetalle(int idArqueo) async {
    final filas = await _todas((d, h) async {
      final r = await _client
          .from('arqueo_detalles')
          .select(
            'id, id_arqueo, id_producto, stock_inicial, stock_sistema, '
            'stock_contado, diferencia, notas, '
            'productos(nombre, codigo_producto, codigo_barra, marca, modelo, '
            'color, categorias(nombre), imagenes_productos(url, imagen_principal))',
          )
          .eq('id_arqueo', idArqueo)
          .order('id')
          .range(d, h);
      return List<Map<String, dynamic>>.from(r);
    });
    return filas.map(ArqueoDetalle.fromMap).toList();
  }

  /// Guarda lo contado físicamente. Solo si el arqueo está 'en_proceso'.
  /// Devuelve false si el arqueo ya está cerrado o el detalle no existe.
  Future<bool> actualizarConteo({
    required int idDetalle,
    required int? stockContado,
    String? notas,
  }) async {
    final check = await _client
        .from('arqueo_detalles')
        .select('id, arqueos(estado)')
        .eq('id', idDetalle)
        .maybeSingle();
    if (check == null) return false;
    final estado = (check['arqueos'] as Map<String, dynamic>?)?['estado'];
    if (estado != 'en_proceso') return false;

    await _client
        .from('arqueo_detalles')
        .update({'stock_contado': stockContado, 'notas': notas})
        .eq('id', idDetalle);
    return true;
  }

  Future<bool> cerrarArqueo(int idArqueo, {String observaciones = ''}) async {
    final r = await _client
        .from('arqueos')
        .update({
          'estado': 'cerrado',
          'fecha_cierre': DateTime.now().toUtc().toIso8601String(),
          'observaciones': observaciones,
        })
        .eq('id', idArqueo)
        .eq('estado', 'en_proceso')
        .select();
    return (r as List).isNotEmpty;
  }

  /// Elimina un arqueo en proceso (sus detalles se borran en cascada).
  Future<bool> eliminarArqueo(int idArqueo) async {
    final r = await _client
        .from('arqueos')
        .delete()
        .eq('id', idArqueo)
        .eq('estado', 'en_proceso')
        .select();
    return (r as List).isNotEmpty;
  }

  /// Sincroniza stock_sistema con el stock real de ahora y agrega los
  /// productos nuevos. stock_inicial NUNCA se toca; conteos y notas se
  /// conservan. Devuelve cuántos se agregaron y cuántos se actualizaron.
  Future<Map<String, int>> actualizarSnapshot(int idArqueo) async {
    final arqueo = await _client
        .from('arqueos')
        .select('id_sucursal, estado')
        .eq('id', idArqueo)
        .maybeSingle();
    if (arqueo == null || arqueo['estado'] != 'en_proceso') {
      throw Exception('El arqueo no existe o ya está cerrado.');
    }

    final stockAhora = await _stockActual(arqueo['id_sucursal'] as int);

    final existentesFilas = await _todas((d, h) async {
      final r = await _client
          .from('arqueo_detalles')
          .select('id, id_producto, stock_sistema')
          .eq('id_arqueo', idArqueo)
          .order('id')
          .range(d, h);
      return List<Map<String, dynamic>>.from(r);
    });
    final existentes = <int, Map<String, dynamic>>{
      for (final f in existentesFilas) f['id_producto'] as int: f,
    };

    final nuevos = <Map<String, dynamic>>[];
    final cambios = <(int, int)>[]; // (id del detalle, nuevo stock_sistema)

    stockAhora.forEach((idProducto, stock) {
      final det = existentes[idProducto];
      if (det == null) {
        nuevos.add({
          'id_arqueo': idArqueo,
          'id_producto': idProducto,
          'stock_sistema': stock,
          'stock_inicial': stock,
        });
      } else if ((det['stock_sistema'] as num?)?.toInt() != stock) {
        cambios.add((det['id'] as int, stock));
      }
    });

    for (var i = 0; i < nuevos.length; i += 500) {
      final fin = i + 500 > nuevos.length ? nuevos.length : i + 500;
      await _client.from('arqueo_detalles').insert(nuevos.sublist(i, fin));
    }

    // Actualizaciones de a 10 en paralelo, para que no tarde una eternidad.
    for (var i = 0; i < cambios.length; i += 10) {
      final fin = i + 10 > cambios.length ? cambios.length : i + 10;
      await Future.wait(
        cambios.sublist(i, fin).map((c) async {
          await _client
              .from('arqueo_detalles')
              .update({'stock_sistema': c.$2})
              .eq('id', c.$1);
        }),
      );
    }

    return {'nuevos': nuevos.length, 'actualizados': cambios.length};
  }
}