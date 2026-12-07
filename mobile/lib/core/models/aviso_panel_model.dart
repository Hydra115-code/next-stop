class AvisoPanelModel {
  final int avisoId;
  final String tipo;
  final String titulo;
  final String mensaje;
  final int? rutaId;
  final int? unidadId;
  final bool estaPublicado;
  final int vigenteDesde;
  final int? vigenteHasta;
  final String situacion;

  const AvisoPanelModel({
    required this.avisoId,
    required this.tipo,
    required this.titulo,
    required this.mensaje,
    this.rutaId,
    this.unidadId,
    required this.estaPublicado,
    required this.vigenteDesde,
    this.vigenteHasta,
    required this.situacion,
  });

  factory AvisoPanelModel.fromJson(Map<String, dynamic> json) =>
      AvisoPanelModel(
        avisoId: json['aviso_id'] as int,
        tipo: json['tipo'] as String,
        titulo: json['titulo'] as String,
        mensaje: json['mensaje'] as String,
        rutaId: json['ruta_id'] as int?,
        unidadId: json['unidad_id'] as int?,
        estaPublicado: (json['esta_publicado'] as int) == 1,
        vigenteDesde: json['vigente_desde'] as int,
        vigenteHasta: json['vigente_hasta'] as int?,
        situacion: json['situacion'] as String,
      );
}
