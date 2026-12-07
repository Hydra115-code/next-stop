class AvisoModel {
  final int avisoId;
  final String tipo;
  final String titulo;
  final String mensaje;
  final int? rutaId;
  final int? unidadId;
  final int vigentDesde;
  final int? vigentHasta;

  const AvisoModel({
    required this.avisoId,
    required this.tipo,
    required this.titulo,
    required this.mensaje,
    this.rutaId,
    this.unidadId,
    required this.vigentDesde,
    this.vigentHasta,
  });

  factory AvisoModel.fromJson(Map<String, dynamic> j) => AvisoModel(
        avisoId: j['aviso_id'] as int,
        tipo: j['tipo'] as String,
        titulo: j['titulo'] as String,
        mensaje: j['mensaje'] as String,
        rutaId: j['ruta_id'] as int?,
        unidadId: j['unidad_id'] as int?,
        vigentDesde: j['vigente_desde'] as int,
        vigentHasta: j['vigente_hasta'] as int?,
      );

  String get tipoIcono {
    switch (tipo) {
      case 'retraso':    return '⏱';
      case 'horario':    return '🕐';
      case 'suspension': return '🚫';
      case 'incidencia': return 'ℹ️';
      default:           return '📢';
    }
  }
}
