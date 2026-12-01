
String normalizarCodigo(String texto) =>
    texto.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');


DateTime parseFechaUtc(String texto) {
  final tieneZona = RegExp(r'(Z|[+-]\d{2}(:?\d{2})?)$').hasMatch(texto);
  return DateTime.parse(tieneZona ? texto : '${texto}Z').toLocal();
}

String formatearFecha(DateTime d) {
  String dos(int n) => n.toString().padLeft(2, '0');
  return '${dos(d.day)}/${dos(d.month)}/${d.year} ${dos(d.hour)}:${dos(d.minute)}';
}

String miniaturaCloudinary(String url, {int lado = 120}) {
  if (!url.contains('res.cloudinary.com') || !url.contains('/upload/')) {
    return url;
  }
  return url.replaceFirst(
    '/upload/',
    '/upload/w_$lado,h_$lado,c_fill,q_auto,f_auto/',
  );
}

class Arqueo {
  final int id;
  final int idSucursal;
  final String? nombreSucursal;
  final DateTime fechaInicio;
  final DateTime? fechaCierre;
  final String estado;
  final String? observaciones;

  const Arqueo({
    required this.id,
    required this.idSucursal,
    required this.nombreSucursal,
    required this.fechaInicio,
    required this.fechaCierre,
    required this.estado,
    required this.observaciones,
  });

  bool get enProceso => estado == 'en_proceso';

  factory Arqueo.fromMap(Map<String, dynamic> m) {
    final suc = m['sucursales'] as Map<String, dynamic>?;
    final cierre = m['fecha_cierre'] as String?;
    return Arqueo(
      id: m['id'] as int,
      idSucursal: m['id_sucursal'] as int,
      nombreSucursal: suc?['nombre'] as String?,
      fechaInicio: parseFechaUtc(m['fecha_inicio'] as String),
      fechaCierre: cierre == null ? null : parseFechaUtc(cierre),
      estado: m['estado'] as String? ?? 'en_proceso',
      observaciones: m['observaciones'] as String?,
    );
  }
}

class ArqueoDetalle {
  final int id;
  final int idArqueo;
  final int idProducto;
  final int stockInicial;
  int stockSistema;
  int? stockContado;
  String? notas;

  final String nombre;
  final String? codigoProducto;
  final String? codigoBarra;
  final String? marca;
  final String? modelo;
  final String? color;
  final String? categoria;
  final String? imagenUrl;

  ArqueoDetalle({
    required this.id,
    required this.idArqueo,
    required this.idProducto,
    required this.stockInicial,
    required this.stockSistema,
    required this.stockContado,
    required this.notas,
    required this.nombre,
    required this.codigoProducto,
    required this.codigoBarra,
    required this.marca,
    required this.modelo,
    required this.color,
    required this.categoria,
    required this.imagenUrl,
  });

  bool get contado => stockContado != null;

  /// Misma fórmula que la columna generada de la base:
  /// COALESCE(stock_contado, 0) - stock_sistema
  int get diferencia => (stockContado ?? 0) - stockSistema;

  String get descripcion =>
      [marca, modelo, color].where((s) => s != null && s.isNotEmpty).join(' · ');

  factory ArqueoDetalle.fromMap(Map<String, dynamic> m) {
    final prod = (m['productos'] as Map<String, dynamic>?) ?? <String, dynamic>{};
    final cat = (prod['categorias'] as Map<String, dynamic>?) ?? <String, dynamic>{};
    final imgs = (prod['imagenes_productos'] as List?) ?? const [];

    // Preferimos la imagen principal; si no hay, la primera que exista.
    String? url;
    for (final i in imgs) {
      final mapa = i as Map<String, dynamic>;
      if (mapa['imagen_principal'] == true && mapa['url'] != null) {
        url = mapa['url'] as String;
        break;
      }
    }
    if (url == null && imgs.isNotEmpty) {
      url = (imgs.first as Map<String, dynamic>)['url'] as String?;
    }

    return ArqueoDetalle(
      id: m['id'] as int,
      idArqueo: m['id_arqueo'] as int,
      idProducto: m['id_producto'] as int,
      stockInicial: (m['stock_inicial'] as num?)?.toInt() ?? 0,
      stockSistema: (m['stock_sistema'] as num?)?.toInt() ?? 0,
      stockContado: (m['stock_contado'] as num?)?.toInt(),
      notas: m['notas'] as String?,
      nombre: prod['nombre'] as String? ?? '—',
      codigoProducto: prod['codigo_producto'] as String?,
      codigoBarra: prod['codigo_barra'] as String?,
      marca: prod['marca'] as String?,
      modelo: prod['modelo'] as String?,
      color: prod['color'] as String?,
      categoria: cat['nombre'] as String?,
      imagenUrl: url,
    );
  }
}

class ArqueoResumen {
  final int total;
  final int contados;
  final int sinContar;
  final int conDiferencia;
  final int faltantes;
  final int sobrantes;

  const ArqueoResumen({
    required this.total,
    required this.contados,
    required this.sinContar,
    required this.conDiferencia,
    required this.faltantes,
    required this.sobrantes,
  });

  /// Con el arqueo en proceso, lo que todavía no se contó NO se suma a
  /// faltantes (todavía no se sabe). Al cerrar sí: la base lo toma como 0,
  /// igual que get_resumen() del escritorio.
  factory ArqueoResumen.de(List<ArqueoDetalle> detalles, {required bool enProceso}) {
    var contados = 0;
    var conDif = 0;
    var faltantes = 0;
    var sobrantes = 0;
    for (final d in detalles) {
      if (d.contado) contados++;
      if (!d.contado && enProceso) continue;
      final dif = d.diferencia;
      if (dif != 0) conDif++;
      if (dif < 0) faltantes += -dif;
      if (dif > 0) sobrantes += dif;
    }
    return ArqueoResumen(
      total: detalles.length,
      contados: contados,
      sinContar: detalles.length - contados,
      conDiferencia: conDif,
      faltantes: faltantes,
      sobrantes: sobrantes,
    );
  }
}