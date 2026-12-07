import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import '../constants/app_constants.dart';
import '../models/usuario_model.dart';

/// Persiste y recupera la sesión del usuario usando almacenamiento seguro.
class AuthService {
  final _storage = const FlutterSecureStorage();

  Future<void> guardarSesion(UsuarioModel usuario) async {
    await _storage.write(key: AppConstants.keyToken,          value: usuario.token);
    await _storage.write(key: AppConstants.keyUserId,         value: usuario.usuarioId.toString());
    await _storage.write(key: AppConstants.keyUserName,       value: usuario.nombreCompleto);
    await _storage.write(key: AppConstants.keyUserRol,        value: usuario.rol);
    await _storage.write(
      key: AppConstants.keyUnidadAsignada,
      value: usuario.unidadAsignadaId?.toString(),
    );
  }

  Future<String?> obtenerToken() => _storage.read(key: AppConstants.keyToken);
  Future<String?> obtenerRol()   => _storage.read(key: AppConstants.keyUserRol);
  Future<String?> obtenerNombre() => _storage.read(key: AppConstants.keyUserName);

  Future<bool> haySesion() async {
    final token = await obtenerToken();
    return token != null && token.isNotEmpty;
  }

  Future<void> cerrarSesion() => _storage.deleteAll();
}
