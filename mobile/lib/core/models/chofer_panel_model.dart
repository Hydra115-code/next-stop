class ChoferPanelModel {
  final int usuarioId;
  final String nombreCompleto;
  final String correo;
  final int? unidadAsignadaId;
  final String? unidadAsignada;

  const ChoferPanelModel({
    required this.usuarioId,
    required this.nombreCompleto,
    required this.correo,
    this.unidadAsignadaId,
    this.unidadAsignada,
  });

  factory ChoferPanelModel.fromJson(Map<String, dynamic> json) => ChoferPanelModel(
        usuarioId: json['usuario_id'] as int,
        nombreCompleto: json['nombre_completo'] as String,
        correo: json['correo'] as String,
        unidadAsignadaId: json['unidad_asignada_id'] as int?,
        unidadAsignada: json['unidad_asignada'] as String?,
      );
}
