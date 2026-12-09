class UnidadPanelModel {
  final int unidadId;
  final String numeroEconomico;
  final String? placa;
  final String? numeroSerie;
  final String estado;
  final bool esSimulada;
  final int? rutaId;
  final String? rutaClave;
  final String? turno;
  final String? horaSalida;
  final String? choferNombre;
  final int? posicionCapturadaEn;
  final bool posicionDesactualizada;

  const UnidadPanelModel({
    required this.unidadId,
    required this.numeroEconomico,
    this.placa,
    this.numeroSerie,
    required this.estado,
    required this.esSimulada,
    this.rutaId,
    this.rutaClave,
    this.turno,
    this.horaSalida,
    this.choferNombre,
    this.posicionCapturadaEn,
    required this.posicionDesactualizada,
  });

  factory UnidadPanelModel.fromJson(Map<String, dynamic> json) =>
      UnidadPanelModel(
        unidadId: json['unidad_id'] as int,
        numeroEconomico: json['numero_economico'] as String,
        placa: json['placa'] as String?,
        numeroSerie: json['numero_serie'] as String?,
        estado: json['estado'] as String,
        esSimulada: (json['es_simulada'] as int) == 1,
        rutaId: json['ruta_id'] as int?,
        rutaClave: json['ruta_clave'] as String?,
        turno: json['turno'] as String?,
        horaSalida: json['hora_salida'] as String?,
        choferNombre: json['chofer_nombre'] as String?,
        posicionCapturadaEn: json['posicion_capturada_en'] as int?,
        posicionDesactualizada:
            (json['posicion_esta_desactualizada'] as int?) == 1,
      );

  String get estadoTexto {
    switch (estado) {
      case 'en_ruta':
        return 'En ruta';
      case 'retrasada':
        return 'Retrasada';
      case 'fuera_de_servicio':
        return 'Fuera de servicio';
      case 'recorrido_finalizado':
        return 'Recorrido finalizado';
      default:
        return estado;
    }
  }
}
