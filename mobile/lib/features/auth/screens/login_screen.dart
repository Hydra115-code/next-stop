import 'package:flutter/material.dart';
import '../../../core/services/api_service.dart';
import '../../../core/services/auth_service.dart';
import '../../../core/theme/app_theme.dart';
import '../../shared/widgets/nextstop_logo.dart';
import '../../chofer/screens/chofer_screen.dart';
import '../../pasajero/screens/pasajero_screen.dart';
import '../../panel/screens/panel_personal_screen.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  // 0 = Iniciar sesión  |  1 = Crear cuenta
  int _tab = 0;

  final _formKey   = GlobalKey<FormState>();
  final _correo    = TextEditingController();
  final _contrasena = TextEditingController();

  // Solo para Crear cuenta
  final _nombre   = TextEditingController();
  final _nombreUsuario = TextEditingController();

  bool _cargando = false;
  bool _verPass  = false;

  final _api  = ApiService();
  final _auth = AuthService();

  @override
  void dispose() {
    _correo.dispose();
    _contrasena.dispose();
    _nombre.dispose();
    _nombreUsuario.dispose();
    super.dispose();
  }

  Future<void> _entrar() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _cargando = true);
    try {
      final usuario = await _api.login(_correo.text.trim(), _contrasena.text);
      await _auth.guardarSesion(usuario);

      if (!mounted) return;
      if (usuario.esChofer) {
        Navigator.of(context).pushReplacement(
          MaterialPageRoute(
            builder: (_) => ChoferScreen(usuario: usuario),
          ),
        );
      } else if (usuario.esOperador || usuario.esAdministrador) {
        Navigator.of(context).pushReplacement(
          MaterialPageRoute(
            builder: (_) => PanelPersonalScreen(usuario: usuario),
          ),
        );
      } else {
        Navigator.of(context).pushReplacement(
          MaterialPageRoute(
            builder: (_) => PasajeroScreen(usuario: usuario),
          ),
        );
      }
    } on ApiException catch (e) {
      _mostrarError(e.mensaje);
    } catch (_) {
      _mostrarError('No se pudo conectar con el servidor');
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  Future<void> _registrarse() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _cargando = true);
    try {
      final usuario = await _api.registro(
        nombreCompleto: _nombre.text.trim(),
        nombreUsuario: _nombreUsuario.text.trim(),
        correo: _correo.text.trim(),
        contrasena: _contrasena.text,
      );
      await _auth.guardarSesion(usuario);

      if (!mounted) return;
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(
          builder: (_) => PasajeroScreen(usuario: usuario),
        ),
      );
    } on ApiException catch (e) {
      _mostrarError(e.mensaje);
    } catch (_) {
      _mostrarError('No se pudo conectar con el servidor');
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  void _mostrarError(String msg) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: AppTheme.negro,
          margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          content: Row(
            children: [
              const Icon(Icons.info_outline, color: Colors.white),
              const SizedBox(width: 10),
              Expanded(child: Text(msg)),
            ],
          ),
        ));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(24, _tab == 1 ? 20 : 32, 24, 24),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Column(
            children: [
              const NextStopLogo(size: 92),
              SizedBox(height: _tab == 1 ? 22 : 28),
              const Text(
                '¡Bienvenido a NextStop!',
                style: TextStyle(fontSize: 27, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 4),
              Text(
                'Tu próxima parada comienza aquí.',
                style: TextStyle(color: AppTheme.grisTexto),
              ),
              const SizedBox(height: 24),

              // ── Tabs ────────────────────────────────────────────────────
              Container(
                decoration: BoxDecoration(
                  color: AppTheme.grisFondo,
                  borderRadius: BorderRadius.circular(18),
                ),
                padding: const EdgeInsets.all(4),
                child: Row(
                  children: [
                    _TabBtn(label: 'Iniciar sesión', activo: _tab == 0,
                        onTap: () => setState(() { _tab = 0; _formKey.currentState?.reset(); })),
                    _TabBtn(label: 'Crear cuenta',   activo: _tab == 1,
                        onTap: () => setState(() { _tab = 1; _formKey.currentState?.reset(); })),
                  ],
                ),
              ),
              const SizedBox(height: 24),

              // ── Formulario ───────────────────────────────────────────────
              Container(
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: const Color(0xFFF8F9FA),
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(color: AppTheme.borde),
                ),
                child: Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (_tab == 1) ...[
                        _Label('Nombre y apellido'),
                        TextFormField(
                          controller: _nombre,
                          textCapitalization: TextCapitalization.words,
                          textInputAction: TextInputAction.next,
                          decoration: const InputDecoration(hintText: 'Ej. Ana López'),
                          validator: (v) => (v == null || v.trim().isEmpty)
                              ? 'Ingresa tu nombre' : null,
                        ),
                        const SizedBox(height: 16),
                        _Label('Nombre de usuario'),
                        TextFormField(
                          controller: _nombreUsuario,
                          autocorrect: false,
                          enableSuggestions: false,
                          textInputAction: TextInputAction.next,
                          decoration: const InputDecoration(hintText: 'Ej. ana.lopez'),
                          validator: (v) {
                            final usuario = v?.trim() ?? '';
                            if (usuario.isEmpty) return 'Elige un nombre de usuario';
                            if (!RegExp(r'^[a-zA-Z0-9._]{3,30}$').hasMatch(usuario)) {
                              return 'Usa 3–30 letras, números, puntos o guiones bajos';
                            }
                            return null;
                          },
                        ),
                        const SizedBox(height: 16),
                        _Label('Correo electrónico'),
                      ] else ...[
                        _Label(_tab == 0 ? 'Correo o nombre de usuario' : 'Correo electrónico'),
                      ],
                      TextFormField(
                        controller: _correo,
                        keyboardType: TextInputType.emailAddress,
                        textInputAction: TextInputAction.next,
                        autocorrect: false,
                        enableSuggestions: false,
                        decoration: InputDecoration(
                          hintText: _tab == 0 ? 'tucorreo@ejemplo.com o ana.lopez' : 'tucorreo@ejemplo.com',
                        ),
                        validator: (v) {
                          final correo = v?.trim() ?? '';
                          if (correo.isEmpty) return 'Ingresa tu correo';
                          if (_tab == 1 && !RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(correo)) {
                            return 'Escribe un correo válido';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 16),
                      _Label('Contraseña'),
                      TextFormField(
                        controller: _contrasena,
                        obscureText: !_verPass,
                        textInputAction: TextInputAction.done,
                        decoration: InputDecoration(
                          hintText: _tab == 0 ? 'Ingresa tu contraseña' : 'Crea una contraseña',
                          suffixIcon: IconButton(
                            icon: Icon(_verPass ? Icons.visibility_off : Icons.visibility),
                            onPressed: () => setState(() => _verPass = !_verPass),
                          ),
                        ),
                        validator: (v) {
                          if (v == null || v.isEmpty) return 'Ingresa tu contraseña';
                          if (_tab == 1 && v.length < 6) return 'Mínimo 6 caracteres';
                          return null;
                        },
                      ),
                      const SizedBox(height: 22),
                      ElevatedButton(
                        onPressed: _cargando ? null : (_tab == 0 ? _entrar : _registrarse),
                        child: _cargando
                            ? const SizedBox(
                                height: 20,
                                width: 20,
                                child: CircularProgressIndicator(
                                    color: Colors.white, strokeWidth: 2))
                            : Text(_tab == 0 ? 'Entrar' : 'Registrarme'),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 24),

              // ── Aviso informativo ────────────────────────────────────────
              if (_tab == 0)
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: AppTheme.rojoClarito,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: const Color(0xFFFFC4CA)),
                  ),
                  child: const Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Un acceso para cada recorrido',
                          style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                      SizedBox(height: 4),
                      Text('Chofer: usa el correo de tu agencia.',
                          style: TextStyle(fontSize: 12, color: AppTheme.negro)),
                      Text('Pasajero: entra con tu correo habitual.',
                          style: TextStyle(fontSize: 12, color: AppTheme.negro)),
                    ],
                  ),
                ),
              const SizedBox(height: 32),
              Text(
                _tab == 1
                    ? 'Crea tu cuenta y encuentra tu próxima ruta.'
                    : 'Viaja con más información. Llega con tranquilidad.',
                style: TextStyle(fontSize: 12, color: AppTheme.grisTexto),
                textAlign: TextAlign.center,
              ),
            ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _TabBtn extends StatelessWidget {
  final String label;
  final bool activo;
  final VoidCallback onTap;
  const _TabBtn({required this.label, required this.activo, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(vertical: 14),
          decoration: BoxDecoration(
            color: activo ? AppTheme.rojo : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
          ),
          alignment: Alignment.center,
          child: Text(
            label,
            style: TextStyle(
              fontWeight: FontWeight.w600,
              fontSize: 16,
              color: activo ? Colors.white : AppTheme.grisTexto,
            ),
          ),
        ),
      ),
    );
  }
}

class _Label extends StatelessWidget {
  final String text;
  const _Label(this.text);

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Text(text,
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w500)),
      );
}
