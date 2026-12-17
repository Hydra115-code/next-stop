/// Constantes globales de la aplicación NextStop.
class AppConstants {
  AppConstants._();

  // ── API ──────────────────────────────────────────────────────────────────
  /// Cambia esta URL cuando el backend esté desplegado.
  /// Para Android Emulator usa 10.0.2.2; para dispositivo físico usa la IP de tu máquina.
  static const String baseUrl = 'http://192.168.1.70:3000';

  // ── Storage keys ─────────────────────────────────────────────────────────
  static const String keyToken = 'nextstop_token';
  static const String keyUserId = 'nextstop_user_id';
  static const String keyUserName = 'nextstop_user_name';
  static const String keyUserUsername = 'nextstop_user_username';
  static const String keyUserEmail = 'nextstop_user_email';
  static const String keyUserRol = 'nextstop_user_rol';
  static const String keyUnidadAsignada = 'nextstop_unidad_id';

  // ── Intervalos de refresco ────────────────────────────────────────────────
  static const Duration refrescoPosicion = Duration(seconds: 15);
  static const Duration refrescoEstado = Duration(seconds: 20);
}
