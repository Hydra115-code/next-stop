import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'core/models/usuario_model.dart';
import 'core/services/auth_service.dart';
import 'core/services/api_service.dart';
import 'core/theme/app_theme.dart';
import 'features/auth/screens/login_screen.dart';
import 'features/chofer/screens/chofer_screen.dart';
import 'features/pasajero/screens/pasajero_screen.dart';
import 'features/panel/screens/panel_personal_screen.dart';
import 'features/auth/screens/welcome_screen.dart';

const _bienvenidaCompletadaKey = 'nextstop_bienvenida_completada';

void main() {
  runApp(const NextStopApp());
}

class NextStopApp extends StatelessWidget {
  const NextStopApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'NextStop',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      home: const _SplashRouter(),
    );
  }
}

/// Decide hacia qué pantalla redirigir al abrir la app según el estado de sesión.
class _SplashRouter extends StatefulWidget {
  const _SplashRouter();

  @override
  State<_SplashRouter> createState() => _SplashRouterState();
}

class _SplashRouterState extends State<_SplashRouter> {
  final _auth = AuthService();
  final _api = ApiService();

  @override
  void initState() {
    super.initState();
    _verificarSesion();
  }

  Future<void> _verificarSesion() async {
    await Future.delayed(const Duration(milliseconds: 800));

    final preferencias = await SharedPreferences.getInstance();
    if (preferencias.getBool(_bienvenidaCompletadaKey) != true) {
      if (mounted) _ir(BienvenidaScreen(onCompletar: _completarBienvenida));
      return;
    }

    await _abrirSegunSesion();
  }

  Future<void> _completarBienvenida() async {
    final preferencias = await SharedPreferences.getInstance();
    await preferencias.setBool(_bienvenidaCompletadaKey, true);
  }

  Future<void> _abrirSegunSesion() async {
    final haySesion = await _auth.haySesion();
    if (!haySesion || !mounted) {
      _ir(const LoginScreen());
      return;
    }

    final token = (await _auth.obtenerToken())!;
    final rol = (await _auth.obtenerRol()) ?? 'operador';
    final nombre = (await _auth.obtenerNombre()) ?? '';
    final nombreUsuario = await _auth.obtenerNombreUsuario();
    final correo = await _auth.obtenerCorreo();

    if (rol == 'chofer') {
      try {
        final unidad = await _api.obtenerMiUnidad(token);
        final usuario = UsuarioModel(
          usuarioId: 0,
          nombreCompleto: nombre,
          nombreUsuario: nombreUsuario,
          correo: correo,
          rol: rol,
          unidadAsignadaId: unidad.unidadId,
          token: token,
        );
        if (!mounted) return;
        _ir(ChoferScreen(usuario: usuario));
      } catch (_) {
        await _auth.cerrarSesion();
        if (mounted) _ir(const LoginScreen());
      }
    } else if (rol == 'administrador' || rol == 'operador') {
      final usuario = UsuarioModel(
        usuarioId: 0,
        nombreCompleto: nombre,
        nombreUsuario: nombreUsuario,
        correo: correo,
        rol: rol,
        token: token,
      );
      if (!mounted) return;
      _ir(PanelPersonalScreen(usuario: usuario));
    } else {
      final usuario = UsuarioModel(
        usuarioId: 0,
        nombreCompleto: nombre,
        nombreUsuario: nombreUsuario,
        correo: correo,
        rol: rol,
        token: token,
      );
      if (!mounted) return;
      _ir(PasajeroScreen(usuario: usuario));
    }
  }

  void _ir(Widget pantalla) {
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(builder: (_) => pantalla),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 70,
              height: 70,
              decoration: const BoxDecoration(
                color: AppTheme.rojo,
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.directions_bus,
                  color: Colors.white, size: 40),
            ),
            const SizedBox(height: 14),
            RichText(
              text: const TextSpan(
                children: [
                  TextSpan(
                    text: 'Next',
                    style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 32,
                        color: AppTheme.negro),
                  ),
                  TextSpan(
                    text: 'Stop',
                    style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 32,
                        color: AppTheme.rojo),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 40),
            const SizedBox(
              width: 24,
              height: 24,
              child: CircularProgressIndicator(
                  color: AppTheme.rojo, strokeWidth: 2.5),
            ),
          ],
        ),
      ),
    );
  }
}
