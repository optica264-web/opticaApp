import 'package:supabase_flutter/supabase_flutter.dart';

class Traspaso {
  final int id, idOrigen, idDestino, idProducto, cantidad;
  final String status, producto, notas;
  final DateTime? creado;

  Traspaso({
    required this.id,
    required this.idOrigen,
    required this.idDestino,
    required this.idProducto,
    required this.cantidad,
    required this.status,
    required this.producto,
    required this.notas,
    required this.creado,
  });
}

/// Extrae un mensaje legible de cualquier error (incluye los RAISE del SQL).
String mensajeError(Object e) {
  if (e is PostgrestException) return e.message;
  return e.toString().replaceFirst('Exception: ', '');
}

class TraspasoService {
  final _db = Supabase.instance.client;

  Future<void> solicitar({
    required int idOrigen,
    required int idDestino,
    required int idProducto,
    required int cantidad,
    required String idUsuario,
    String? notas,
  }) async {
    await _db.from('transferencias').insert({
      'id_sucursal_origen': idOrigen,
      'id_sucursal_destino': idDestino,
      'id_producto': idProducto,
      'cantidad': cantidad,
      'status': 'solicitada',
      'notas': notas,
      'created_by': idUsuario,
    });
  }

  /// Traspasos donde participa la sucursal. Con idSucursal null trae todos.
  Future<List<Traspaso>> listar({int? idSucursal}) async {
    var q = _db.from('transferencias').select(
        'id, id_sucursal_origen, id_sucursal_destino, id_producto, cantidad, '
        'status, notas, created_at, productos(marca, modelo, color)');
    if (idSucursal != null) {
      q = q.or('id_sucursal_origen.eq.$idSucursal,id_sucursal_destino.eq.$idSucursal');
    }
    final data = await q.order('created_at', ascending: false).limit(100);

    return [
      for (final raw in data)
        () {
          final m = raw as Map<String, dynamic>;
          final p = m['productos'];
          final txt = p is Map
              ? '${p['marca'] ?? ''} ${p['modelo'] ?? ''} · ${p['color'] ?? ''}'.trim()
              : 'Producto ${m['id_producto']}';
          return Traspaso(
            id: (m['id'] as num).toInt(),
            idOrigen: (m['id_sucursal_origen'] as num).toInt(),
            idDestino: (m['id_sucursal_destino'] as num).toInt(),
            idProducto: (m['id_producto'] as num).toInt(),
            cantidad: (m['cantidad'] as num?)?.toInt() ?? 0,
            status: (m['status'] ?? '').toString(),
            producto: txt,
            notas: (m['notas'] ?? '').toString(),
            creado: DateTime.tryParse((m['created_at'] ?? '').toString())?.toLocal(),
          );
        }()
    ];
  }

  Future<void> despachar(int id) =>
      _db.rpc('despachar_traspaso', params: {'p_id': id});

  Future<void> recibir(int id) =>
      _db.rpc('recibir_traspaso', params: {'p_id': id});

  Future<void> cancelar(int id) =>
      _db.rpc('cancelar_traspaso', params: {'p_id': id});
}