class UsuarioModel {
  final int usuarioId;
  final String nombreCompleto;
  final String? nombreUsuario;
  final String? correo;
  final String rol;
  final int? unidadAsignadaId;
  final String token;

  const UsuarioModel({
    required this.usuarioId,
    required this.nombreCompleto,
    this.nombreUsuario,
    this.correo,
    required this.rol,
    this.unidadAsignadaId,
    required this.token,
  });

  factory UsuarioModel.fromJson(Map<String, dynamic> json, String token) {
    return UsuarioModel(
      usuarioId: json['usuario_id'] as int,
      nombreCompleto: json['nombre_completo'] as String,
      nombreUsuario: json['nombre_usuario'] as String?,
      correo: json['correo'] as String?,
      rol: json['rol'] as String,
      unidadAsignadaId: json['unidad_asignada_id'] as int?,
      token: token,
    );
  }

  bool get esChofer => rol == 'chofer';
  bool get esPasajero => rol == 'pasajero';
  bool get esOperador => rol == 'operador';
  bool get esAdministrador => rol == 'administrador';
}
