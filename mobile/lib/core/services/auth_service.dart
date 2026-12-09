import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import '../constants/app_constants.dart';
import '../models/usuario_model.dart';

/// Persiste y recupera la sesión del usuario usando almacenamiento seguro.
class AuthService {
  final _storage = const FlutterSecureStorage();

  Future<void> guardarSesion(UsuarioModel usuario) async {
    await _storage.write(key: AppConstants.keyToken, value: usuario.token);
    await _storage.write(
        key: AppConstants.keyUserId, value: usuario.usuarioId.toString());
    await _storage.write(
        key: AppConstants.keyUserName, value: usuario.nombreCompleto);
    if (usuario.nombreUsuario != null) {
      await _storage.write(
          key: AppConstants.keyUserUsername, value: usuario.nombreUsuario);
    }
    if (usuario.correo != null) {
      await _storage.write(
          key: AppConstants.keyUserEmail, value: usuario.correo);
    }
    await _storage.write(key: AppConstants.keyUserRol, value: usuario.rol);
    await _storage.write(
      key: AppConstants.keyUnidadAsignada,
      value: usuario.unidadAsignadaId?.toString(),
    );
  }

  Future<String?> obtenerToken() => _storage.read(key: AppConstants.keyToken);
  Future<String?> obtenerRol() => _storage.read(key: AppConstants.keyUserRol);
  Future<String?> obtenerNombre() =>
      _storage.read(key: AppConstants.keyUserName);
  Future<String?> obtenerNombreUsuario() =>
      _storage.read(key: AppConstants.keyUserUsername);
  Future<String?> obtenerCorreo() =>
      _storage.read(key: AppConstants.keyUserEmail);

  Future<bool> haySesion() async {
    final token = await obtenerToken();
    return token != null && token.isNotEmpty;
  }

  Future<void> cerrarSesion() => _storage.deleteAll();
}
