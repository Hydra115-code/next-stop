class UnidadPublicaModel {
  final int unidadId;
  final String numeroEconomico;
  final String estado;
  final int estadoActualizadoEn;
  final bool esSimulada;
  final int? rutaId;
  final String? rutaClave;
  final String? rutaNombre;
  final double? latitud;
  final double? longitud;
  final int? posicionCapturadaEn;
  final int? posicionAntiguedadSegundos;
  final bool posicionEstaDesactualizada;

  const UnidadPublicaModel({
    required this.unidadId,
    required this.numeroEconomico,
    required this.estado,
    required this.estadoActualizadoEn,
    required this.esSimulada,
    this.rutaId,
    this.rutaClave,
    this.rutaNombre,
    this.latitud,
    this.longitud,
    this.posicionCapturadaEn,
    this.posicionAntiguedadSegundos,
    required this.posicionEstaDesactualizada,
  });

  factory UnidadPublicaModel.fromJson(Map<String, dynamic> j) =>
      UnidadPublicaModel(
        unidadId: j['unidad_id'] as int,
        numeroEconomico: j['numero_economico'] as String,
        estado: j['estado'] as String,
        estadoActualizadoEn: j['estado_actualizado_en'] as int,
        esSimulada: (j['es_simulada'] as int) == 1,
        rutaId: j['ruta_id'] as int?,
        rutaClave: j['ruta_clave'] as String?,
        rutaNombre: j['ruta_nombre'] as String?,
        latitud: (j['latitud'] as num?)?.toDouble(),
        longitud: (j['longitud'] as num?)?.toDouble(),
        posicionCapturadaEn: j['posicion_capturada_en'] as int?,
        posicionAntiguedadSegundos: j['posicion_antiguedad_segundos'] as int?,
        posicionEstaDesactualizada:
            (j['posicion_esta_desactualizada'] as int?) == 1,
      );

  bool get tieneUbicacion => latitud != null && longitud != null;

  /// Texto legible del estado para mostrar en la UI.
  String get estadoTexto {
    switch (estado) {
      case 'en_ruta':
        return 'En recorrido';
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

class UnidadChoferModel {
  final int unidadId;
  final String numeroEconomico;
  final String estado;
  final int estadoActualizadoEn;
  final int? rutaId;
  final String? rutaClave;
  final String? rutaNombre;
  final String? turno;
  final String? horaSalida;

  const UnidadChoferModel({
    required this.unidadId,
    required this.numeroEconomico,
    required this.estado,
    required this.estadoActualizadoEn,
    this.rutaId,
    this.rutaClave,
    this.rutaNombre,
    this.turno,
    this.horaSalida,
  });

  factory UnidadChoferModel.fromJson(Map<String, dynamic> j) =>
      UnidadChoferModel(
        unidadId: j['unidad_id'] as int,
        numeroEconomico: j['numero_economico'] as String,
        estado: j['estado'] as String,
        estadoActualizadoEn: j['estado_actualizado_en'] as int,
        rutaId: j['ruta_id'] as int?,
        rutaClave: j['ruta_clave'] as String?,
        rutaNombre: j['ruta_nombre'] as String?,
        turno: j['turno'] as String?,
        horaSalida: j['hora_salida'] as String?,
      );
}

class EtaModel {
  final int unidadId;
  final int paradaId;
  final String? paradaNombre;
  final String disponibilidad;
  final double? distanciaRestanteMetros;
  final int? minutosEstimados;

  const EtaModel({
    required this.unidadId,
    required this.paradaId,
    this.paradaNombre,
    required this.disponibilidad,
    this.distanciaRestanteMetros,
    this.minutosEstimados,
  });

  factory EtaModel.fromJson(Map<String, dynamic> j) => EtaModel(
        unidadId: j['unidad_id'] as int,
        paradaId: j['parada_id'] as int,
        paradaNombre: j['parada_nombre'] as String?,
        disponibilidad: j['disponibilidad'] as String,
        distanciaRestanteMetros:
            (j['distancia_restante_metros'] as num?)?.toDouble(),
        minutosEstimados: j['minutos_estimados'] as int?,
      );
}
