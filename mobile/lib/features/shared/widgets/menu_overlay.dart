import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../core/services/api_service.dart';
import '../../../core/theme/app_theme.dart';

/// Menú de cuenta con acciones reales para perfil, tema y contraseña.
class MenuOverlay extends StatelessWidget {
  static final ValueNotifier<String?> fotoActualizada = ValueNotifier<String?>(null);
  final String nombreUsuario;
  final String token;
  final VoidCallback onCerrarSesion;
  final ValueChanged<bool> onToggleTema;
  final bool modoOscuro;

  const MenuOverlay({super.key, required this.nombreUsuario, required this.token,
    required this.onCerrarSesion, required this.onToggleTema, required this.modoOscuro});

  static Future<void> mostrar(BuildContext context, {required String nombreUsuario,
    required String token, required VoidCallback onCerrarSesion,
    required ValueChanged<bool> onToggleTema, required bool modoOscuro}) async {
    await showDialog<void>(context: context, barrierColor: Colors.black38,
      builder: (dialogContext) => Dialog(
        alignment: Alignment.topRight,
        insetPadding: const EdgeInsets.fromLTRB(16, 70, 16, 16),
      child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 340),
          child: MenuOverlay(nombreUsuario: nombreUsuario, token: token,
            onCerrarSesion: onCerrarSesion, onToggleTema: onToggleTema, modoOscuro: modoOscuro)),
      ));
  }

  Future<void> _elegirFoto(BuildContext context) async {
    try {
      final imagen = await ImagePicker().pickImage(source: ImageSource.gallery, imageQuality: 82, maxWidth: 900);
      if (imagen == null) return;
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('foto_perfil_${nombreUsuario.toLowerCase()}', imagen.path);
      fotoActualizada.value = imagen.path;
      if (context.mounted) {
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Foto de perfil actualizada')));
      }
    } on PlatformException {
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No se pudo abrir la galería. Revisa los permisos de fotos.')));
    }
  }

  Future<void> _cambiarContrasena(BuildContext context) async {
    final formKey = GlobalKey<FormState>();
    final actual = TextEditingController();
    final nueva = TextEditingController();
    final confirmar = TextEditingController();
    var cargando = false;
    try {
      await showDialog<void>(context: context, builder: (ctx) => StatefulBuilder(builder: (ctx, setDialogState) => AlertDialog(
        scrollable: true,
        title: const Text('Cambiar contraseña'),
        content: Form(key: formKey, child: Column(mainAxisSize: MainAxisSize.min, children: [
          TextFormField(controller: actual, obscureText: true, decoration: const InputDecoration(labelText: 'Contraseña actual'), validator: (v) => (v == null || v.isEmpty) ? 'Ingresa tu contraseña actual' : null),
          const SizedBox(height: 10),
          TextFormField(controller: nueva, obscureText: true, decoration: const InputDecoration(labelText: 'Nueva contraseña'), validator: (v) => (v == null || v.length < 6) ? 'Usa al menos 6 caracteres' : null),
          const SizedBox(height: 10),
          TextFormField(controller: confirmar, obscureText: true, decoration: const InputDecoration(labelText: 'Confirmar contraseña'), validator: (v) => v != nueva.text ? 'Las contraseñas no coinciden' : null),
        ])),
        actions: [TextButton(onPressed: cargando ? null : () async {
          FocusManager.instance.primaryFocus?.unfocus();
          await Future<void>.delayed(const Duration(milliseconds: 250));
          if (ctx.mounted) Navigator.of(ctx).pop();
        }, child: const Text('Cancelar')),
          FilledButton(onPressed: cargando ? null : () async {
            if (!formKey.currentState!.validate()) return;
            setDialogState(() => cargando = true);
            FocusManager.instance.primaryFocus?.unfocus();
            try {
              await ApiService().cambiarContrasena(token, actual.text, nueva.text);
              if (ctx.mounted) Navigator.pop(ctx);
              if (context.mounted) { Navigator.pop(context); ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Contraseña actualizada'))); }
            } on ApiException catch (e) {
              setDialogState(() => cargando = false);
              ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(content: Text(e.mensaje)));
            } catch (_) {
              setDialogState(() => cargando = false);
              ScaffoldMessenger.of(ctx).showSnackBar(const SnackBar(content: Text('No se pudo conectar con el servidor')));
            }
          }, child: cargando ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Text('Guardar'))],
      )));
    } finally { actual.dispose(); nueva.dispose(); confirmar.dispose(); }
  }

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.onSurface;
    return Material(color: Theme.of(context).colorScheme.surface, borderRadius: BorderRadius.circular(22), child: Padding(padding: const EdgeInsets.fromLTRB(12, 8, 12, 12), child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
      Padding(padding: const EdgeInsets.fromLTRB(10, 8, 10, 6), child: Text('MI CUENTA', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: color.withOpacity(.6), letterSpacing: 1))),
      ListTile(leading: const Icon(Icons.camera_alt_outlined), title: const Text('Cambiar foto'), onTap: () => _elegirFoto(context)),
      SwitchListTile(secondary: const Icon(Icons.dark_mode_outlined), title: const Text('Tema claro/oscuro'), value: modoOscuro, activeColor: AppTheme.rojo, onChanged: (value) { onToggleTema(value); Navigator.pop(context); }),
      ListTile(leading: const Icon(Icons.lock_outline), title: const Text('Cambiar contraseña'), onTap: () => _cambiarContrasena(context)),
      ListTile(leading: const Icon(Icons.logout, color: AppTheme.rojo), title: const Text('Cerrar sesión', style: TextStyle(color: AppTheme.rojo)), onTap: onCerrarSesion),
    ])));
  }
}

/// Barra común que muestra la foto elegida y adapta sus colores al tema actual.
class NextStopAppBar extends StatefulWidget implements PreferredSizeWidget {
  final String nombreUsuario;
  final ValueChanged<BuildContext> onMenuPressed;
  const NextStopAppBar({super.key, required this.nombreUsuario, required this.onMenuPressed});
  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);
  @override
  State<NextStopAppBar> createState() => _NextStopAppBarState();
}

class _NextStopAppBarState extends State<NextStopAppBar> {
  String? _foto;
  @override
  void initState() { super.initState(); MenuOverlay.fotoActualizada.value = null; _cargarFoto(); }
  Future<void> _cargarFoto() async {
    final prefs = await SharedPreferences.getInstance();
    final path = prefs.getString('foto_perfil_${widget.nombreUsuario.toLowerCase()}');
    if (mounted) setState(() => _foto = path);
  }
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final iniciales = widget.nombreUsuario.trim().split(' ').take(2).map((w) => w.isEmpty ? '' : w[0]).join();
    return AppBar(
      backgroundColor: scheme.surface,
      elevation: 0,
      leadingWidth: 150,
      leading: Padding(padding: const EdgeInsets.only(left: 16), child: Center(child: RichText(text: TextSpan(children: [
        TextSpan(text: 'Next', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 24, color: scheme.onSurface)),
        const TextSpan(text: 'Stop', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 24, color: AppTheme.rojo)),
      ])))),
      actions: [
        ValueListenableBuilder<String?>(valueListenable: MenuOverlay.fotoActualizada, builder: (context, nuevaFoto, _) {
          final foto = nuevaFoto ?? _foto;
          return CircleAvatar(backgroundColor: scheme.surfaceVariant,
            backgroundImage: foto != null && File(foto).existsSync() ? FileImage(File(foto)) : null,
            child: foto == null ? Text(iniciales.toUpperCase(), style: TextStyle(color: scheme.onSurface, fontWeight: FontWeight.w700, fontSize: 12)) : null);
        }),
        const SizedBox(width: 12),
        Material(
          color: scheme.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(color: Theme.of(context).dividerColor),
          ),
          child: Builder(
            builder: (buttonContext) => InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: () => widget.onMenuPressed(buttonContext),
              child: SizedBox(
                width: 56,
                height: 52,
                child: Icon(Icons.menu_rounded, color: scheme.onSurface),
              ),
            ),
          ),
        ),
        const SizedBox(width: 20),
      ],
    );
  }
}
