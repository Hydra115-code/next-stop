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

  final _formKey = GlobalKey<FormState>();
  final _correo = TextEditingController();
  final _contrasena = TextEditingController();

  // Solo para Crear cuenta
  final _nombre = TextEditingController();
  final _nombreUsuario = TextEditingController();

  bool _cargando = false;
  bool _verPass = false;
  bool _aceptaTerminos = false;

  final _api = ApiService();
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
    if (!_aceptaTerminos) {
      _mostrarError(
          'Debes aceptar los términos y condiciones para crear tu cuenta.');
      return;
    }
    setState(() => _cargando = true);
    try {
      final usuario = await _api.registro(
        nombreCompleto: _nombre.text.trim(),
        nombreUsuario: _nombreUsuario.text.trim(),
        correo: _correo.text.trim(),
        contrasena: _contrasena.text,
        aceptaTerminos: true,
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

  Future<void> _verTerminos() async {
    await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
              title: const Text('Términos y condiciones'),
              content: const SingleChildScrollView(
                  child: Text(
                      'NextStop es una aplicación informativa para consultar rutas, paradas, avisos y estimaciones de llegada.\n\n'
                      'La disponibilidad de rutas y tiempos depende de la información que reporten las unidades. Los datos de demostración pueden ser simulados; una estimación no garantiza la hora exacta de llegada ni sustituye los avisos oficiales del servicio.\n\n'
                      'Por seguridad, la ubicación de las unidades se muestra de forma aproximada y con retraso. NextStop no ofrece reservaciones, pagos ni transporte privado.\n\n'
                      'Usaremos tu nombre, correo y nombre de usuario para crear y administrar tu cuenta. No compartas tu contraseña. Puedes solicitar la eliminación de tu cuenta desde el menú de Mi cuenta.')),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(ctx),
                    child: const Text('Cerrar'))
              ],
            ));
  }

  Future<void> _recuperarContrasena() async {
    final identificador = _correo.text.trim();
    if (identificador.isEmpty) {
      _mostrarError('Escribe primero tu correo o nombre de usuario.');
      return;
    }
    setState(() => _cargando = true);
    try {
      await _api.solicitarRecuperacion(identificador);
    } on ApiException catch (e) {
      _mostrarError(e.mensaje);
      return;
    } catch (_) {
      _mostrarError('No se pudo conectar con el servidor.');
      return;
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
    if (!mounted) return;
    final restablecida = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _DialogoRecuperacionContrasena(
        api: _api,
        identificador: identificador,
      ),
    );
    if (restablecida == true && mounted) {
      _mostrarError('Contraseña restablecida. Ya puedes iniciar sesión.');
    }
  }

  void _mostrarError(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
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
                        _TabBtn(
                            label: 'Iniciar sesión',
                            activo: _tab == 0,
                            onTap: () => setState(() {
                                  _tab = 0;
                                  _formKey.currentState?.reset();
                                })),
                        _TabBtn(
                            label: 'Crear cuenta',
                            activo: _tab == 1,
                            onTap: () => setState(() {
                                  _tab = 1;
                                  _formKey.currentState?.reset();
                                })),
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
                              decoration: const InputDecoration(
                                  hintText: 'Ej. Ana López'),
                              validator: (v) => (v == null || v.trim().isEmpty)
                                  ? 'Ingresa tu nombre'
                                  : null,
                            ),
                            const SizedBox(height: 16),
                            _Label('Nombre de usuario'),
                            TextFormField(
                              controller: _nombreUsuario,
                              autocorrect: false,
                              enableSuggestions: false,
                              textInputAction: TextInputAction.next,
                              decoration: const InputDecoration(
                                  hintText: 'Ej. ana.lopez'),
                              validator: (v) {
                                final usuario = v?.trim() ?? '';
                                if (usuario.isEmpty)
                                  return 'Elige un nombre de usuario';
                                if (!RegExp(r'^[a-zA-Z0-9._]{3,30}$')
                                    .hasMatch(usuario)) {
                                  return 'Usa 3–30 letras, números, puntos o guiones bajos';
                                }
                                return null;
                              },
                            ),
                            const SizedBox(height: 16),
                            _Label('Correo electrónico'),
                          ] else ...[
                            _Label(_tab == 0
                                ? 'Correo o nombre de usuario'
                                : 'Correo electrónico'),
                          ],
                          TextFormField(
                            controller: _correo,
                            keyboardType: TextInputType.emailAddress,
                            textInputAction: TextInputAction.next,
                            autocorrect: false,
                            enableSuggestions: false,
                            decoration: InputDecoration(
                              hintText: _tab == 0
                                  ? 'tucorreo@ejemplo.com o ana.lopez'
                                  : 'tucorreo@ejemplo.com',
                            ),
                            validator: (v) {
                              final correo = v?.trim() ?? '';
                              if (correo.isEmpty) return 'Ingresa tu correo';
                              if (_tab == 1 &&
                                  !RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$')
                                      .hasMatch(correo)) {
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
                              hintText: _tab == 0
                                  ? 'Ingresa tu contraseña'
                                  : 'Crea una contraseña',
                              suffixIcon: IconButton(
                                icon: Icon(_verPass
                                    ? Icons.visibility_off
                                    : Icons.visibility),
                                onPressed: () =>
                                    setState(() => _verPass = !_verPass),
                              ),
                            ),
                            validator: (v) {
                              if (v == null || v.isEmpty)
                                return 'Ingresa tu contraseña';
                              if (_tab == 1 && v.length < 6)
                                return 'Mínimo 6 caracteres';
                              return null;
                            },
                          ),
                          if (_tab == 0)
                            Align(
                              alignment: Alignment.centerRight,
                              child: TextButton(
                                onPressed:
                                    _cargando ? null : _recuperarContrasena,
                                child: const Text('¿Olvidaste tu contraseña?'),
                              ),
                            ),
                          if (_tab == 1)
                            Padding(
                              padding: const EdgeInsets.only(top: 12),
                              child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    SizedBox(
                                      width: 28,
                                      height: 28,
                                      child: Checkbox(
                                        value: _aceptaTerminos,
                                        activeColor: AppTheme.rojo,
                                        onChanged: (value) => setState(() =>
                                            _aceptaTerminos = value ?? false),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Wrap(
                                          crossAxisAlignment:
                                              WrapCrossAlignment.center,
                                          children: [
                                            const Text('Acepto los ',
                                                style: TextStyle(fontSize: 12)),
                                            GestureDetector(
                                              onTap: _verTerminos,
                                              child: const Text(
                                                  'términos y condiciones',
                                                  style: TextStyle(
                                                      color: AppTheme.rojo,
                                                      fontSize: 12,
                                                      fontWeight:
                                                          FontWeight.w600)),
                                            ),
                                            const Text(' de NextStop.',
                                                style: TextStyle(fontSize: 12)),
                                          ]),
                                    ),
                                  ]),
                            ),
                          const SizedBox(height: 22),
                          SizedBox(
                            width: double.infinity,
                            child: ElevatedButton(
                              onPressed: _cargando
                                  ? null
                                  : (_tab == 0 ? _entrar : _registrarse),
                              child: _cargando
                                  ? const SizedBox(
                                      height: 20,
                                      width: 20,
                                      child: CircularProgressIndicator(
                                          color: Colors.white, strokeWidth: 2))
                                  : Text(_tab == 0 ? 'Entrar' : 'Registrarme'),
                            ),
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
                              style: TextStyle(
                                  fontWeight: FontWeight.w600, fontSize: 13)),
                          SizedBox(height: 4),
                          Text('Chofer: usa el correo de tu agencia.',
                              style: TextStyle(
                                  fontSize: 12, color: AppTheme.negro)),
                          Text('Pasajero: entra con tu correo habitual.',
                              style: TextStyle(
                                  fontSize: 12, color: AppTheme.negro)),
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

class _DialogoRecuperacionContrasena extends StatefulWidget {
  final ApiService api;
  final String identificador;

  const _DialogoRecuperacionContrasena({
    required this.api,
    required this.identificador,
  });

  @override
  State<_DialogoRecuperacionContrasena> createState() =>
      _DialogoRecuperacionContrasenaState();
}

class _DialogoRecuperacionContrasenaState
    extends State<_DialogoRecuperacionContrasena> {
  final _codigo = TextEditingController();
  final _nueva = TextEditingController();
  final _confirmar = TextEditingController();
  bool _cargando = false;

  @override
  void dispose() {
    _codigo.dispose();
    _nueva.dispose();
    _confirmar.dispose();
    super.dispose();
  }

  void _mostrarMensaje(String mensaje) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(mensaje)));
  }

  Future<void> _restablecer() async {
    if (_nueva.text.length < 6 || _nueva.text != _confirmar.text) {
      _mostrarMensaje(
        'Revisa que las contraseñas coincidan y tengan al menos 6 caracteres.',
      );
      return;
    }
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _cargando = true);
    try {
      await widget.api.restablecerContrasena(
        identificador: widget.identificador,
        codigo: _codigo.text.trim(),
        nueva: _nueva.text,
      );
      if (mounted) Navigator.of(context).pop(true);
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() => _cargando = false);
      _mostrarMensaje(error.mensaje);
    } catch (_) {
      if (!mounted) return;
      setState(() => _cargando = false);
      _mostrarMensaje('No se pudo conectar con el servidor.');
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        scrollable: true,
        title: const Text('Restablecer contraseña'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'Se envió un código al correo registrado.',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppTheme.grisTexto),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _codigo,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Código de 6 dígitos',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _nueva,
              obscureText: true,
              decoration: const InputDecoration(
                labelText: 'Nueva contraseña (mínimo 6 caracteres)',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _confirmar,
              obscureText: true,
              decoration: const InputDecoration(
                labelText: 'Confirma la nueva contraseña',
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'En pruebas locales, revisa la terminal del backend para ver el código.',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppTheme.grisTexto, fontSize: 12),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed:
                _cargando ? null : () => Navigator.of(context).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: _cargando ? null : _restablecer,
            child: _cargando
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Text('Cambiar contraseña'),
          ),
        ],
      );
}

class _TabBtn extends StatelessWidget {
  final String label;
  final bool activo;
  final VoidCallback onTap;
  const _TabBtn(
      {required this.label, required this.activo, required this.onTap});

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
