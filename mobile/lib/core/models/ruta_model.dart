class RutaModel {
  final int rutaId;
  final String clave;
  final String nombre;
  final String? descripcion;
  final bool esSimulada;
  final int unidadesEnServicio;

  const RutaModel({
    required this.rutaId,
    required this.clave,
    required this.nombre,
    this.descripcion,
    required this.esSimulada,
    required this.unidadesEnServicio,
  });

  factory RutaModel.fromJson(Map<String, dynamic> j) => RutaModel(
        rutaId: j['ruta_id'] as int,
        clave: j['clave'] as String,
        nombre: j['nombre'] as String,
        descripcion: j['descripcion'] as String?,
        esSimulada: (j['es_simulada'] as int) == 1,
        unidadesEnServicio: (j['unidades_en_servicio'] as int?) ?? 0,
      );
}

class ParadaModel {
  final int paradaId;
  final int orden;
  final String nombre;
  final double latitud;
  final double longitud;
  final double distanciaDesdeInicio;

  const ParadaModel({
    required this.paradaId,
    required this.orden,
    required this.nombre,
    required this.latitud,
    required this.longitud,
    required this.distanciaDesdeInicio,
  });

  factory ParadaModel.fromJson(Map<String, dynamic> j) => ParadaModel(
        paradaId: j['parada_id'] as int,
        orden: j['orden'] as int,
        nombre: j['nombre'] as String,
        latitud: (j['latitud'] as num).toDouble(),
        longitud: (j['longitud'] as num).toDouble(),
        distanciaDesdeInicio:
            (j['distancia_desde_inicio_metros'] as num).toDouble(),
      );
}

class PuntoTrazo {
  final int secuencia;
  final double latitud;
  final double longitud;

  const PuntoTrazo({
    required this.secuencia,
    required this.latitud,
    required this.longitud,
  });

  factory PuntoTrazo.fromJson(Map<String, dynamic> j) => PuntoTrazo(
        secuencia: j['secuencia'] as int,
        latitud: (j['latitud'] as num).toDouble(),
        longitud: (j['longitud'] as num).toDouble(),
      );
}
