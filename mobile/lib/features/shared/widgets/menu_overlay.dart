import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../core/services/api_service.dart';
import '../../../core/models/usuario_model.dart';
import '../../../core/services/auth_service.dart';
import '../../../core/theme/app_theme.dart';

/// Menú de cuenta con acciones reales para perfil, tema y contraseña.
class MenuOverlay extends StatelessWidget {
  static final ValueNotifier<String?> fotoActualizada =
      ValueNotifier<String?>(null);
  final String nombreUsuario;
  final String token;
  final VoidCallback onCerrarSesion;
  final ValueChanged<bool> onToggleTema;
  final bool modoOscuro;

  const MenuOverlay(
      {super.key,
      required this.nombreUsuario,
      required this.token,
      required this.onCerrarSesion,
      required this.onToggleTema,
      required this.modoOscuro});

  static Future<void> mostrar(BuildContext context,
      {required String nombreUsuario,
      required String token,
      required VoidCallback onCerrarSesion,
      required ValueChanged<bool> onToggleTema,
      required bool modoOscuro}) async {
    await showDialog<void>(
        context: context,
        barrierColor: Colors.black38,
        builder: (dialogContext) => Dialog(
              alignment: Alignment.topRight,
              insetPadding: const EdgeInsets.fromLTRB(16, 70, 16, 16),
              child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 340),
                  child: MenuOverlay(
                      nombreUsuario: nombreUsuario,
                      token: token,
                      onCerrarSesion: onCerrarSesion,
                      onToggleTema: onToggleTema,
                      modoOscuro: modoOscuro)),
            ));
  }

  Future<void> _elegirFoto(BuildContext context) async {
    try {
      final imagen = await ImagePicker().pickImage(
          source: ImageSource.gallery, imageQuality: 82, maxWidth: 900);
      if (imagen == null) return;
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
          'foto_perfil_${nombreUsuario.toLowerCase()}', imagen.path);
      fotoActualizada.value = imagen.path;
      if (context.mounted) {
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Foto de perfil actualizada')));
      }
    } on PlatformException {
      if (context.mounted)
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text(
                'No se pudo abrir la galería. Revisa los permisos de fotos.')));
    }
  }

  Future<void> _cambiarContrasena(BuildContext context) async {
    final formKey = GlobalKey<FormState>();
    final actual = TextEditingController();
    final nueva = TextEditingController();
    final confirmar = TextEditingController();
    var cargando = false;
    try {
      await showDialog<void>(
          context: context,
          builder: (ctx) => StatefulBuilder(
              builder: (ctx, setDialogState) => AlertDialog(
                    scrollable: true,
                    title: const Text('Cambiar contraseña'),
                    content: Form(
                        key: formKey,
                        child:
                            Column(mainAxisSize: MainAxisSize.min, children: [
                          TextFormField(
                              controller: actual,
                              obscureText: true,
                              decoration: const InputDecoration(
                                  labelText: 'Contraseña actual'),
                              validator: (v) => (v == null || v.isEmpty)
                                  ? 'Ingresa tu contraseña actual'
                                  : null),
                          const SizedBox(height: 10),
                          TextFormField(
                              controller: nueva,
                              obscureText: true,
                              decoration: const InputDecoration(
                                  labelText: 'Nueva contraseña'),
                              validator: (v) => (v == null || v.length < 6)
                                  ? 'Usa al menos 6 caracteres'
                                  : null),
                          const SizedBox(height: 10),
                          TextFormField(
                              controller: confirmar,
                              obscureText: true,
                              decoration: const InputDecoration(
                                  labelText: 'Confirmar contraseña'),
                              validator: (v) => v != nueva.text
                                  ? 'Las contraseñas no coinciden'
                                  : null),
                        ])),
                    actions: [
                      TextButton(
                          onPressed: cargando
                              ? null
                              : () async {
                                  FocusManager.instance.primaryFocus?.unfocus();
                                  await Future<void>.delayed(
                                      const Duration(milliseconds: 250));
                                  if (ctx.mounted) Navigator.of(ctx).pop();
                                },
                          child: const Text('Cancelar')),
                      FilledButton(
                          onPressed: cargando
                              ? null
                              : () async {
                                  if (!formKey.currentState!.validate()) return;
                                  setDialogState(() => cargando = true);
                                  FocusManager.instance.primaryFocus?.unfocus();
                                  try {
                                    await ApiService().cambiarContrasena(
                                        token, actual.text, nueva.text);
                                    if (ctx.mounted) Navigator.pop(ctx);
                                    if (context.mounted) {
                                      Navigator.pop(context);
                                      ScaffoldMessenger.of(context)
                                          .showSnackBar(const SnackBar(
                                              content: Text(
                                                  'Contraseña actualizada')));
                                    }
                                  } on ApiException catch (e) {
                                    setDialogState(() => cargando = false);
                                    ScaffoldMessenger.of(ctx).showSnackBar(
                                        SnackBar(content: Text(e.mensaje)));
                                  } catch (_) {
                                    setDialogState(() => cargando = false);
                                    ScaffoldMessenger.of(ctx).showSnackBar(
                                        const SnackBar(
                                            content: Text(
                                                'No se pudo conectar con el servidor')));
                                  }
                                },
                          child: cargando
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child:
                                      CircularProgressIndicator(strokeWidth: 2))
                              : const Text('Guardar'))
                    ],
                  )));
    } finally {
      actual.dispose();
      nueva.dispose();
      confirmar.dispose();
    }
  }

  Future<void> _eliminarCuenta(BuildContext context) async {
    final contrasena = TextEditingController();
    var cargando = false;
    try {
      await showDialog<void>(
          context: context,
          builder: (ctx) => StatefulBuilder(
                builder: (ctx, setDialogState) => AlertDialog(
                  scrollable: true,
                  title: const Text('Eliminar cuenta'),
                  content: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                            'Esta acción es permanente. Confirma tu contraseña para eliminar tu cuenta.'),
                        const SizedBox(height: 12),
                        TextField(
                            controller: contrasena,
                            obscureText: true,
                            decoration: const InputDecoration(
                                labelText: 'Contraseña actual')),
                      ]),
                  actions: [
                    TextButton(
                        onPressed: cargando
                            ? null
                            : () async {
                                FocusManager.instance.primaryFocus?.unfocus();
                                await Future<void>.delayed(
                                    const Duration(milliseconds: 200));
                                if (ctx.mounted) Navigator.pop(ctx);
                              },
                        child: const Text('Cancelar')),
                    TextButton(
                        onPressed: cargando
                            ? null
                            : () async {
                                if (contrasena.text.isEmpty) {
                                  ScaffoldMessenger.of(ctx).showSnackBar(
                                      const SnackBar(
                                          content: Text(
                                              'Escribe tu contraseña para confirmar.')));
                                  return;
                                }
                                FocusManager.instance.primaryFocus?.unfocus();
                                setDialogState(() => cargando = true);
                                try {
                                  await ApiService()
                                      .eliminarCuenta(token, contrasena.text);
                                  if (ctx.mounted) Navigator.pop(ctx);
                                  if (context.mounted) {
                                    Navigator.pop(context);
                                    onCerrarSesion();
                                  }
                                } on ApiException catch (e) {
                                  setDialogState(() => cargando = false);
                                  ScaffoldMessenger.of(ctx).showSnackBar(
                                      SnackBar(content: Text(e.mensaje)));
                                } catch (_) {
                                  setDialogState(() => cargando = false);
                                  ScaffoldMessenger.of(ctx).showSnackBar(
                                      const SnackBar(
                                          content: Text(
                                              'No se pudo conectar con el servidor.')));
                                }
                              },
                        child: cargando
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child:
                                    CircularProgressIndicator(strokeWidth: 2))
                            : const Text('Eliminar',
                                style: TextStyle(color: AppTheme.rojo))),
                  ],
                ),
              ));
    } finally {
      contrasena.dispose();
    }
  }

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.onSurface;
    return Material(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(22),
        child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
            child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                      padding: const EdgeInsets.fromLTRB(10, 8, 10, 6),
                      child: Text('MI CUENTA',
                          style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: color.withOpacity(.6),
                              letterSpacing: 1))),
                  ListTile(
                      leading: const Icon(Icons.camera_alt_outlined),
                      title: const Text('Cambiar foto'),
                      onTap: () => _elegirFoto(context)),
                  SwitchListTile(
                      secondary: const Icon(Icons.dark_mode_outlined),
                      title: const Text('Tema claro/oscuro'),
                      value: modoOscuro,
                      activeColor: AppTheme.rojo,
                      onChanged: (value) {
                        onToggleTema(value);
                        Navigator.pop(context);
                      }),
                  ListTile(
                      leading: const Icon(Icons.lock_outline),
                      title: const Text('Cambiar contraseña'),
                      onTap: () => _cambiarContrasena(context)),
                  ListTile(
                      leading: const Icon(Icons.delete_outline,
                          color: AppTheme.rojo),
                      title: const Text('Eliminar cuenta',
                          style: TextStyle(color: AppTheme.rojo)),
                      onTap: () => _eliminarCuenta(context)),
                  ListTile(
                      leading: const Icon(Icons.logout, color: AppTheme.rojo),
                      title: const Text('Cerrar sesión',
                          style: TextStyle(color: AppTheme.rojo)),
                      onTap: onCerrarSesion),
                ])));
  }
}

/// Barra común que muestra la foto elegida y adapta sus colores al tema actual.
class NextStopAppBar extends StatefulWidget implements PreferredSizeWidget {
  final UsuarioModel usuario;
  final ValueChanged<BuildContext> onMenuPressed;
  const NextStopAppBar(
      {super.key, required this.usuario, required this.onMenuPressed});
  @override
  Size get preferredSize => const Size.fromHeight(64);
  @override
  State<NextStopAppBar> createState() => _NextStopAppBarState();
}

class _NextStopAppBarState extends State<NextStopAppBar> {
  String? _foto;
  late UsuarioModel _usuario;
  @override
  void initState() {
    super.initState();
    _usuario = widget.usuario;
    MenuOverlay.fotoActualizada.value = null;
    _cargarFoto();
  }

  Future<void> _cargarFoto() async {
    final prefs = await SharedPreferences.getInstance();
    final path = prefs.getString(
        'foto_perfil_${widget.usuario.nombreCompleto.toLowerCase()}');
    if (mounted) setState(() => _foto = path);
  }

  Future<void> _mostrarPerfil(BuildContext context) async {
    var usuario = _usuario;
    if (usuario.correo == null || usuario.nombreUsuario == null) {
      try {
        usuario = await ApiService().obtenerPerfil(usuario.token);
        await AuthService().guardarSesion(usuario);
        if (mounted) setState(() => _usuario = usuario);
      } catch (_) {
        // El perfil guardado sigue siendo utilizable si no hay conexión.
      }
    }
    if (!mounted) return;
    final rol = switch (usuario.rol) {
      'administrador' => 'Administrador',
      'operador' => 'Personal',
      'chofer' => 'Chofer',
      'pasajero' => 'Pasajero',
      _ => usuario.rol,
    };
    final foto = MenuOverlay.fotoActualizada.value ?? _foto;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Mi perfil'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          CircleAvatar(
            radius: 34,
            backgroundColor: Theme.of(dialogContext).colorScheme.surfaceVariant,
            backgroundImage: foto != null && File(foto).existsSync()
                ? FileImage(File(foto))
                : null,
            child: foto == null
                ? Text(_iniciales(usuario.nombreCompleto),
                    style: const TextStyle(
                        fontWeight: FontWeight.w700, fontSize: 20))
                : null,
          ),
          const SizedBox(height: 12),
          Text(usuario.nombreCompleto,
              textAlign: TextAlign.center,
              style:
                  const TextStyle(fontWeight: FontWeight.w700, fontSize: 18)),
          const SizedBox(height: 16),
          _DatoPerfil(
              icono: Icons.alternate_email,
              etiqueta: 'Usuario',
              valor: usuario.nombreUsuario ?? 'No disponible'),
          const SizedBox(height: 12),
          _DatoPerfil(
              icono: Icons.email_outlined,
              etiqueta: 'Correo',
              valor: usuario.correo ?? 'No disponible'),
          const SizedBox(height: 12),
          _DatoPerfil(
              icono: Icons.badge_outlined,
              etiqueta: 'Tipo de cuenta',
              valor: rol),
        ]),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Cerrar'))
        ],
      ),
    );
  }

  String _iniciales(String nombre) => nombre
      .trim()
      .split(RegExp(r'\s+'))
      .take(2)
      .map((p) => p.isEmpty ? '' : p[0])
      .join()
      .toUpperCase();
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final iniciales = _iniciales(widget.usuario.nombreCompleto);
    return AppBar(
      toolbarHeight: 64,
      backgroundColor: scheme.surface,
      surfaceTintColor: Colors.transparent,
      shape: Border(
        bottom: BorderSide(
          color: Theme.of(context).dividerColor.withValues(alpha: .65),
        ),
      ),
      elevation: 0,
      leadingWidth: 154,
      leading: Padding(
          padding: const EdgeInsets.only(left: 16),
          child: Center(
              child: RichText(
                  text: TextSpan(children: [
            TextSpan(
                text: 'Next',
                style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 23,
                    color: scheme.onSurface)),
            const TextSpan(
                text: 'Stop',
                style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 23,
                    color: AppTheme.rojo)),
          ])))),
      actions: [
        ValueListenableBuilder<String?>(
            valueListenable: MenuOverlay.fotoActualizada,
            builder: (context, nuevaFoto, _) {
              final foto = nuevaFoto ?? _foto;
              return Tooltip(
                message: 'Ver mi perfil',
                child: InkWell(
                  customBorder: const CircleBorder(),
                  onTap: () => _mostrarPerfil(context),
                  child: CircleAvatar(
                      radius: 20,
                      backgroundColor: scheme.primaryContainer,
                      backgroundImage: foto != null && File(foto).existsSync()
                          ? FileImage(File(foto))
                          : null,
                      child: foto == null
                          ? Text(iniciales,
                              style: TextStyle(
                                  color: scheme.onPrimaryContainer,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 12))
                          : null),
                ),
              );
            }),
        const SizedBox(width: 12),
        Tooltip(
          message: 'Abrir menú',
          child: Material(
            color: scheme.surface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(15),
              side: BorderSide(color: Theme.of(context).dividerColor),
            ),
            child: Builder(
              builder: (buttonContext) => InkWell(
                borderRadius: BorderRadius.circular(15),
                onTap: () => widget.onMenuPressed(buttonContext),
                child: SizedBox(
                  width: 52,
                  height: 48,
                  child: Icon(Icons.menu_rounded, color: scheme.onSurface),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 20),
      ],
    );
  }
}

class _DatoPerfil extends StatelessWidget {
  final IconData icono;
  final String etiqueta;
  final String valor;
  const _DatoPerfil(
      {required this.icono, required this.etiqueta, required this.valor});

  @override
  Widget build(BuildContext context) => Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icono, size: 19, color: AppTheme.rojo),
          const SizedBox(width: 10),
          Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                Text(etiqueta,
                    style: TextStyle(
                        fontSize: 12,
                        color: Theme.of(context).colorScheme.onSurfaceVariant)),
                const SizedBox(height: 2),
                SelectableText(valor,
                    style: const TextStyle(fontWeight: FontWeight.w500)),
              ])),
        ],
      );
}
