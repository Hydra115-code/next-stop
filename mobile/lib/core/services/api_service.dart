import 'dart:convert';
import 'dart:async';
import 'dart:io';
import 'package:http/http.dart' as http;
import '../constants/app_constants.dart';
import '../models/ruta_model.dart';
import '../models/unidad_model.dart';
import '../models/aviso_model.dart';
import '../models/usuario_model.dart';
import '../models/unidad_panel_model.dart';
import '../models/aviso_panel_model.dart';

/// Excepción tipada para errores de la API.
class ApiException implements Exception {
  final int statusCode;
  final String mensaje;
  const ApiException(this.statusCode, this.mensaje);

  @override
  String toString() => 'ApiException($statusCode): $mensaje';
}

class ApiService {
  final String _base = AppConstants.baseUrl;
  static const Duration _timeout = Duration(seconds: 12);

  Future<http.Response> _post(
    Uri uri, {
    required Map<String, String> headers,
    required String body,
  }) async {
    try {
      return await http
          .post(uri, headers: headers, body: body)
          .timeout(_timeout);
    } on SocketException {
      throw const ApiException(
        0,
        'No se encuentra el servidor. Inicia el backend y verifica la conexión.',
      );
    } on TimeoutException {
      throw const ApiException(
        0,
        'El servidor tardó demasiado. Verifica que el backend esté activo.',
      );
    } on HttpException {
      throw const ApiException(
          0, 'No se pudo completar la conexión con el servidor.');
    }
  }

  // ── Helpers ──────────────────────────────────────────────────────────────

  Map<String, String> _headers([String? token]) => {
        'Content-Type': 'application/json',
        if (token != null) 'Authorization': 'Bearer $token',
      };

  dynamic _parse(http.Response r) {
    final body = jsonDecode(r.body);
    if (r.statusCode >= 200 && r.statusCode < 300) return body;
    final msg = (body is Map && body['error'] != null)
        ? body['error'] as String
        : r.body;
    throw ApiException(r.statusCode, msg);
  }

  // ── AUTH ─────────────────────────────────────────────────────────────────

  Future<UsuarioModel> login(String correo, String contrasena) async {
    final r = await _post(
      Uri.parse('$_base/auth/login'),
      headers: _headers(),
      body: jsonEncode({'correo': correo, 'contrasena': contrasena}),
    );
    final data = _parse(r) as Map<String, dynamic>;
    return UsuarioModel.fromJson(
      data['usuario'] as Map<String, dynamic>,
      data['token'] as String,
    );
  }

  Future<UsuarioModel> obtenerPerfil(String token) async {
    final r = await http
        .get(Uri.parse('$_base/auth/perfil'), headers: _headers(token))
        .timeout(_timeout);
    return UsuarioModel.fromJson(
      _parse(r) as Map<String, dynamic>,
      token,
    );
  }

  Future<void> cambiarContrasena(
      String token, String actual, String nueva) async {
    final r = await http.patch(Uri.parse('$_base/auth/contrasena'),
        headers: _headers(token),
        body: jsonEncode(
            {'contrasena_actual': actual, 'contrasena_nueva': nueva}));
    _parse(r);
  }

  Future<void> solicitarRecuperacion(String identificador) async {
    final r = await _post(Uri.parse('$_base/auth/recuperar'),
        headers: _headers(),
        body: jsonEncode({'identificador': identificador}));
    _parse(r);
  }

  Future<void> restablecerContrasena(
      {required String identificador,
      required String codigo,
      required String nueva}) async {
    final r = await _post(Uri.parse('$_base/auth/restablecer'),
        headers: _headers(),
        body: jsonEncode({
          'identificador': identificador,
          'codigo': codigo,
          'contrasena_nueva': nueva
        }));
    _parse(r);
  }

  Future<void> eliminarCuenta(String token, String contrasena) async {
    final r = await http.delete(Uri.parse('$_base/auth/cuenta'),
        headers: _headers(token), body: jsonEncode({'contrasena': contrasena}));
    if (r.statusCode != 204) _parse(r);
  }

  Future<UsuarioModel> registro({
    required String nombreCompleto,
    required String nombreUsuario,
    required String correo,
    required String contrasena,
    required bool aceptaTerminos,
  }) async {
    final r = await _post(
      Uri.parse('$_base/auth/registro'),
      headers: _headers(),
      body: jsonEncode({
        'nombre_completo': nombreCompleto,
        'nombre_usuario': nombreUsuario,
        'correo': correo,
        'contrasena': contrasena,
        'acepta_terminos': aceptaTerminos,
      }),
    );
    // El registro devuelve el usuario sin token; hacemos login acto seguido
    _parse(r); // lanza si hay error
    return login(correo, contrasena);
  }

  // ── PÚBLICO ───────────────────────────────────────────────────────────────

  Future<List<RutaModel>> listarRutas() async {
    final r = await http.get(Uri.parse('$_base/rutas'), headers: _headers());
    final list = _parse(r) as List<dynamic>;
    return list
        .map((e) => RutaModel.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<List<ParadaModel>> listarParadas(int rutaId) async {
    final r = await http.get(
      Uri.parse('$_base/rutas/$rutaId/paradas'),
      headers: _headers(),
    );
    final list = _parse(r) as List<dynamic>;
    return list
        .map((e) => ParadaModel.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<List<PuntoTrazo>> obtenerTrazo(int rutaId) async {
    final r = await http.get(
      Uri.parse('$_base/rutas/$rutaId/trazo'),
      headers: _headers(),
    );
    final list = _parse(r) as List<dynamic>;
    return list
        .map((e) => PuntoTrazo.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<List<UnidadPublicaModel>> listarUnidadesDeRuta(int rutaId) async {
    final r = await http.get(
      Uri.parse('$_base/rutas/$rutaId/unidades'),
      headers: _headers(),
    );
    final list = _parse(r) as List<dynamic>;
    return list
        .map((e) => UnidadPublicaModel.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<List<AvisoModel>> listarAvisosDeRuta(int rutaId) async {
    final r = await http.get(
      Uri.parse('$_base/rutas/$rutaId/avisos'),
      headers: _headers(),
    );
    final list = _parse(r) as List<dynamic>;
    return list
        .map((e) => AvisoModel.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<EtaModel> obtenerEta(int unidadId, int paradaId) async {
    final r = await http.get(
      Uri.parse('$_base/unidades/$unidadId/eta?parada_id=$paradaId'),
      headers: _headers(),
    );
    return EtaModel.fromJson(_parse(r) as Map<String, dynamic>);
  }

  // ── CHOFER ────────────────────────────────────────────────────────────────

  Future<UnidadChoferModel> obtenerMiUnidad(String token) async {
    final r = await http.get(
      Uri.parse('$_base/chofer/unidad'),
      headers: _headers(token),
    );
    return UnidadChoferModel.fromJson(_parse(r) as Map<String, dynamic>);
  }

  Future<void> enviarPosicion({
    required String token,
    required double latitud,
    required double longitud,
    required int capturadaEn,
    double? velocidadKmh,
  }) async {
    final r = await http.post(
      Uri.parse('$_base/chofer/posiciones'),
      headers: _headers(token),
      body: jsonEncode({
        'latitud': latitud,
        'longitud': longitud,
        'capturada_en': capturadaEn,
        if (velocidadKmh != null) 'velocidad_kmh': velocidadKmh,
      }),
    );
    _parse(r);
  }

  Future<Map<String, dynamic>> cambiarEstadoChofer(
      String token, String estado) async {
    final r = await http.patch(
      Uri.parse('$_base/chofer/unidad/estado'),
      headers: _headers(token),
      body: jsonEncode({'estado': estado}),
    );
    return _parse(r) as Map<String, dynamic>;
  }

  // ── PANEL DE PERSONAL ────────────────────────────────────────────────────

  Future<List<UnidadPanelModel>> listarUnidadesPanel(String token) async {
    final r = await http.get(
      Uri.parse('$_base/panel/unidades'),
      headers: _headers(token),
    );
    final list = _parse(r) as List<dynamic>;
    return list
        .map((e) => UnidadPanelModel.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<List<AvisoPanelModel>> listarAvisosPanel(String token) async {
    final r = await http.get(
      Uri.parse('$_base/panel/avisos'),
      headers: _headers(token),
    );
    final list = _parse(r) as List<dynamic>;
    return list
        .map((e) => AvisoPanelModel.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<void> crearAvisoPanel({
    required String token,
    required String tipo,
    required String titulo,
    required String mensaje,
    int? rutaId,
    int? unidadId,
  }) async {
    final r = await http.post(
      Uri.parse('$_base/panel/avisos'),
      headers: _headers(token),
      body: jsonEncode({
        'tipo': tipo,
        'titulo': titulo,
        'mensaje': mensaje,
        'ruta_id': rutaId,
        'unidad_id': unidadId,
        'vigente_desde': DateTime.now().millisecondsSinceEpoch ~/ 1000,
      }),
    );
    _parse(r);
  }

  Future<void> publicarAvisoPanel(
      String token, int avisoId, bool publicar) async {
    final r = await http.patch(
      Uri.parse('$_base/panel/avisos/$avisoId/publicacion'),
      headers: _headers(token),
      body: jsonEncode({'esta_publicado': publicar ? 1 : 0}),
    );
    _parse(r);
  }

  Future<void> eliminarAvisoPanel(String token, int avisoId) async {
    final r = await http.delete(
      Uri.parse('$_base/panel/avisos/$avisoId'),
      headers: _headers(token),
    );
    if (r.statusCode != 204) _parse(r);
  }

  // ── ADMINISTRACIÓN ────────────────────────────────────────────────────────

  Future<List<Map<String, dynamic>>> listarRutasAdmin(String token) async {
    final r = await http.get(Uri.parse('$_base/admin/rutas'),
        headers: _headers(token));
    return (_parse(r) as List<dynamic>).cast<Map<String, dynamic>>();
  }

  Future<List<Map<String, dynamic>>> listarUsuariosAdmin(String token) async {
    final r = await http.get(Uri.parse('$_base/admin/usuarios'),
        headers: _headers(token));
    return (_parse(r) as List<dynamic>).cast<Map<String, dynamic>>();
  }

  Future<void> crearChoferAdmin({
    required String token,
    required String nombre,
    required String correo,
    required String contrasena,
  }) async {
    final r = await http.post(
      Uri.parse('$_base/admin/usuarios'),
      headers: _headers(token),
      body: jsonEncode({
        'nombre_completo': nombre,
        'correo': correo,
        'contrasena': contrasena,
        'rol': 'chofer',
      }),
    );
    _parse(r);
  }

  Future<void> cambiarActivacionUsuarioAdmin(
      String token, int id, bool activo) async {
    final r = await http.patch(
      Uri.parse('$_base/admin/usuarios/$id'),
      headers: _headers(token),
      body: jsonEncode({'esta_activo': activo ? 1 : 0}),
    );
    _parse(r);
  }

  Future<void> crearRutaAdmin(Map<String, dynamic> datos, String token) async {
    final r = await http.post(
      Uri.parse('$_base/admin/rutas'),
      headers: _headers(token),
      body: jsonEncode(datos),
    );
    _parse(r);
  }

  Future<void> cambiarEstadoRutaAdmin(String token, int id, bool activa) async {
    final r = await http.patch(
      Uri.parse('$_base/admin/rutas/$id/estado'),
      headers: _headers(token),
      body: jsonEncode({'esta_activa': activa ? 1 : 0}),
    );
    _parse(r);
  }

  Future<void> eliminarRutaAdmin(String token, int id) async {
    final r = await http.delete(
      Uri.parse('$_base/admin/rutas/$id'),
      headers: _headers(token),
    );
    if (r.statusCode != 204) _parse(r);
  }

  Future<void> asignarUnidadARutaAdmin({
    required String token,
    required int rutaId,
    required int unidadId,
    int? choferId,
    String? horaSalida,
  }) async {
    final r = await http.patch(
      Uri.parse('$_base/admin/rutas/$rutaId/asignaciones'),
      headers: _headers(token),
      body: jsonEncode({
        'unidad_id': unidadId,
        'chofer_asignado_id': choferId,
        'hora_salida': horaSalida,
      }),
    );
    _parse(r);
  }

  Future<void> retirarUnidadDeRutaAdmin(
      String token, int rutaId, int unidadId) async {
    final r = await http.delete(
      Uri.parse('$_base/admin/rutas/$rutaId/unidades/$unidadId'),
      headers: _headers(token),
    );
    _parse(r);
  }

  Future<void> crearUnidadAdmin({
    required String token,
    required String numero,
    required String placa,
    required String numeroSerie,
  }) async {
    final r = await http.post(
      Uri.parse('$_base/admin/unidades'),
      headers: _headers(token),
      body: jsonEncode({
        'numero_economico': numero,
        'placa': placa,
        'numero_serie': numeroSerie,
        'es_simulada': 1,
      }),
    );
    _parse(r);
  }

  Future<void> actualizarIdentificacionUnidadAdmin(String token, int id,
      String numeroEconomico, String placa, String numeroSerie) async {
    final r =
        await http.patch(Uri.parse('$_base/admin/unidades/$id/identificacion'),
            headers: _headers(token),
            body: jsonEncode({
              'numero_economico': numeroEconomico,
              'placa': placa,
              'numero_serie': numeroSerie,
            }));
    _parse(r);
  }
}
