import 'dart:async';
import 'package:flutter/material.dart';
import '../../../core/models/usuario_model.dart';
import '../../../core/models/unidad_model.dart';
import '../../../core/services/api_service.dart';
import '../../../core/services/auth_service.dart';
import '../../../core/theme/app_theme.dart';
import '../../shared/widgets/bus_illustration.dart';
import '../../shared/widgets/menu_overlay.dart';
import '../../shared/widgets/entrada_animada.dart';
import '../../auth/screens/login_screen.dart';

class ChoferScreen extends StatefulWidget {
  final UsuarioModel usuario;
  const ChoferScreen({super.key, required this.usuario});

  @override
  State<ChoferScreen> createState() => _ChoferScreenState();
}

class _ChoferScreenState extends State<ChoferScreen> {
  final _api  = ApiService();
  final _auth = AuthService();

  UnidadChoferModel? _unidad;
  bool _cargando    = true;
  bool _modoOscuro  = false;

  @override
  void initState() {
    super.initState();
    _cargarUnidad();
  }

  Future<void> _cargarUnidad() async {
    try {
      final u = await _api.obtenerMiUnidad(widget.usuario.token);
      if (mounted) setState(() { _unidad = u; _cargando = false; });
    } catch (_) {
      if (mounted) setState(() => _cargando = false);
    }
  }

  Future<void> _cambiarEstado(String nuevoEstado) async {
    try {
      await _api.cambiarEstadoChofer(widget.usuario.token, nuevoEstado);
      await _cargarUnidad();
    } on ApiException catch (e) {
      _mostrarError(e.mensaje);
    }
  }

  void _mostrarError(String msg) => ScaffoldMessenger.of(context)
      .showSnackBar(SnackBar(content: Text(msg), backgroundColor: AppTheme.rojo));

  Future<void> _cerrarSesion() async {
    await _auth.cerrarSesion();
    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const LoginScreen()),
      (_) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Theme(
      data: _modoOscuro ? AppTheme.dark() : AppTheme.light(),
      child: Builder(builder: (_) {
        return Scaffold(
          appBar: NextStopAppBar(
            nombreUsuario: widget.usuario.nombreCompleto,
            onMenuPressed: (menuContext) => MenuOverlay.mostrar(
              menuContext,
              nombreUsuario: widget.usuario.nombreCompleto,
              token: widget.usuario.token,
              onCerrarSesion: _cerrarSesion,
              onToggleTema: (v) => setState(() => _modoOscuro = v),
              modoOscuro: _modoOscuro,
            ),
          ),
          body: _cargando
              ? const Center(child: CircularProgressIndicator(color: AppTheme.rojo))
              : _buildBody(),
        );
      }),
    );
  }

  Widget _buildBody() {
    if (_unidad == null) {
      return _SinUnidad(onCerrarSesion: _cerrarSesion);
    }

    final estado = _unidad!.estado;

    if (estado == 'recorrido_finalizado') {
      return _PanelFinalizado(
        unidad: _unidad!,
        onCerrarSesion: _cerrarSesion,
      );
    }

    if (estado == 'en_ruta' || estado == 'retrasada') {
      return _PanelEnRecorrido(
        unidad: _unidad!,
        onDetener: () => _cambiarEstado('recorrido_finalizado'),
      );
    }

    // fuera_de_servicio → listo para salir
    return _PanelDetenido(
      unidad: _unidad!,
      onIniciar: () => _cambiarEstado('en_ruta'),
    );
  }
}

// ─── ESTADO: Detenido / listo para salir ─────────────────────────────────────

class _PanelDetenido extends StatelessWidget {
  final UnidadChoferModel unidad;
  final VoidCallback onIniciar;
  const _PanelDetenido({required this.unidad, required this.onIniciar});

  @override
  Widget build(BuildContext context) {
    return _PanelBase(
      titulo: 'Tu próximo destino',
      subtitulo: 'Todo listo para un nuevo recorrido.',
      unidad: unidad,
      estadoLabel: 'Detenido',
      estadoActivo: false,
      progreso: 0.0,
      descripcionRecorrido: 'Listo para salir',
      subtituloRecorrido: null,
      boton: ElevatedButton.icon(
        onPressed: onIniciar,
        icon: const Icon(Icons.play_arrow),
        label: const Text('Iniciar recorrido'),
      ),
      notaBoton: 'Inicia tu recorrido cuando estés listo.',
      notaSecundaria: 'Las pausas en parada no finalizan tu turno.',
    );
  }
}

// ─── ESTADO: En recorrido ─────────────────────────────────────────────────────

class _PanelEnRecorrido extends StatelessWidget {
  final UnidadChoferModel unidad;
  final VoidCallback onDetener;
  const _PanelEnRecorrido({required this.unidad, required this.onDetener});

  @override
  Widget build(BuildContext context) {
    return _PanelBase(
      titulo: 'Tu próximo destino',
      subtitulo: 'Tu recorrido está en curso.',
      unidad: unidad,
      estadoLabel: 'En recorrido',
      estadoActivo: true,
      progreso: 0.5,
      descripcionRecorrido: 'Recorrido en curso',
      subtituloRecorrido: 'Pausas en cada parada',
      boton: ElevatedButton.icon(
        style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFB71C1C)),
        onPressed: onDetener,
        icon: const Icon(Icons.stop),
        label: const Text('Detener recorrido'),
      ),
      notaBoton: null,
      notaSecundaria: null,
    );
  }
}

// ─── ESTADO: Finalizado ───────────────────────────────────────────────────────

class _PanelFinalizado extends StatelessWidget {
  final UnidadChoferModel unidad;
  final VoidCallback onCerrarSesion;
  const _PanelFinalizado({required this.unidad, required this.onCerrarSesion});

  @override
  Widget build(BuildContext context) {
    return _PanelBase(
      titulo: 'Turno completado',
      subtitulo: 'Gracias por llevarnos a nuestro destino.',
      unidad: unidad,
      estadoLabel: 'Finalizado',
      estadoActivo: false,
      progreso: 1.0,
      descripcionRecorrido: 'Recorrido finalizado',
      subtituloRecorrido: null,
      boton: ElevatedButton.icon(
        style: ElevatedButton.styleFrom(
          backgroundColor: Colors.grey.shade300,
          foregroundColor: Colors.grey.shade600,
        ),
        onPressed: null, // bloqueado
        icon: const Icon(Icons.lock),
        label: const Text('Iniciar recorrido'),
      ),
      notaBoton: 'Recorrido finalizado. Cierra sesión para comenzar tu próximo turno.',
      notaSecundaria: null,
      extraBottom: TextButton(
        onPressed: onCerrarSesion,
        child: const Text('Cerrar sesión',
            style: TextStyle(color: AppTheme.rojo, fontWeight: FontWeight.w600)),
      ),
    );
  }
}

// ─── Pantalla sin unidad asignada ─────────────────────────────────────────────

class _SinUnidad extends StatelessWidget {
  final VoidCallback onCerrarSesion;
  const _SinUnidad({required this.onCerrarSesion});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const BusIllustration(showX: true),
            const SizedBox(height: 20),
            const Text('Sin unidad asignada',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            const Text(
              'No tienes una unidad asignada. Contacta a tu administrador.',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppTheme.grisTexto),
            ),
            const SizedBox(height: 24),
            TextButton(
              onPressed: onCerrarSesion,
              child: const Text('Cerrar sesión',
                  style: TextStyle(color: AppTheme.rojo)),
            ),
          ],
        ),
      ),
    );
  }
}

// ─── Widget base del panel del chofer ────────────────────────────────────────

class _PanelBase extends StatelessWidget {
  final String titulo;
  final String subtitulo;
  final UnidadChoferModel unidad;
  final String estadoLabel;
  final bool estadoActivo;
  final double progreso; // 0..1
  final String descripcionRecorrido;
  final String? subtituloRecorrido;
  final Widget boton;
  final String? notaBoton;
  final String? notaSecundaria;
  final Widget? extraBottom;

  const _PanelBase({
    required this.titulo,
    required this.subtitulo,
    required this.unidad,
    required this.estadoLabel,
    required this.estadoActivo,
    required this.progreso,
    required this.descripcionRecorrido,
    this.subtituloRecorrido,
    required this.boton,
    this.notaBoton,
    this.notaSecundaria,
    this.extraBottom,
  });

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('PANEL DEL CHOFER',
              style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.2,
                  color: AppTheme.grisTexto)),
          const SizedBox(height: 6),
          Text(titulo,
              style: const TextStyle(
                  fontSize: 26, fontWeight: FontWeight.w800)),
          const SizedBox(height: 4),
          Text(subtitulo,
              style: const TextStyle(color: AppTheme.grisTexto)),
          const SizedBox(height: 20),

          // ── Tarjeta del recorrido ─────────────────────────────────────
          EntradaAnimada(
            key: ValueKey('recorrido-${estadoLabel}'),
            child: Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('TU RECORRIDO',
                          style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 1,
                              color: AppTheme.grisTexto)),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 5),
                        decoration: BoxDecoration(
                          color: estadoActivo
                              ? AppTheme.verde.withOpacity(0.1)
                              : Colors.grey.shade100,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (estadoActivo) ...[
                              Container(
                                width: 8,
                                height: 8,
                                decoration: const BoxDecoration(
                                    color: AppTheme.verde,
                                    shape: BoxShape.circle),
                              ),
                              const SizedBox(width: 6),
                            ],
                            Text(estadoLabel,
                                style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: estadoActivo
                                        ? AppTheme.verde
                                        : AppTheme.grisTexto)),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  const BusIllustration(width: 300),
                  const SizedBox(height: 16),

                  // Barra de progreso con icono del bus
                  _ProgresoBarra(progreso: progreso),
                  const SizedBox(height: 14),

                  Text(descripcionRecorrido,
                      style: const TextStyle(
                          fontSize: 16, fontWeight: FontWeight.w700)),
                  if (subtituloRecorrido != null) ...[
                    const SizedBox(height: 2),
                    Text(subtituloRecorrido!,
                        style: const TextStyle(
                            fontSize: 12, color: AppTheme.grisTexto)),
                  ],
                ],
              ),
            ),
            ),
          ),
          const SizedBox(height: 20),

          boton,

          if (notaBoton != null) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                const Icon(Icons.info_outline, size: 14, color: AppTheme.grisTexto),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(notaBoton!,
                      style: const TextStyle(
                          fontSize: 12, color: AppTheme.grisTexto)),
                ),
              ],
            ),
          ],
          if (notaSecundaria != null) ...[
            const SizedBox(height: 4),
            Text(notaSecundaria!,
                style: const TextStyle(
                    fontSize: 12, color: AppTheme.grisTexto)),
          ],
          if (extraBottom != null) ...[
            const SizedBox(height: 8),
            Center(child: extraBottom!),
          ],
          const SizedBox(height: 32),
          Center(
            child: Text('NextStop · Portal del chofer',
                style: TextStyle(
                    fontSize: 11, color: Colors.grey.shade400)),
          ),
        ],
      ),
    );
  }
}

class _ProgresoBarra extends StatelessWidget {
  final double progreso; // 0..1
  const _ProgresoBarra({required this.progreso});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (ctx, constraints) {
      final w = constraints.maxWidth;
      return SizedBox(
        height: 24,
        child: Stack(
          alignment: Alignment.centerLeft,
          children: [
            // Línea base
            Container(
              height: 3,
              color: Colors.grey.shade200,
            ),
            // Progreso
            Container(
              height: 3,
              width: w * progreso,
              color: AppTheme.rojo,
            ),
            // Círculos de paradas
            for (final frac in [0.0, 0.5, 1.0])
              Positioned(
                left: w * frac - 6,
                child: Container(
                  width: 12,
                  height: 12,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: frac <= progreso ? AppTheme.rojo : Colors.grey.shade300,
                    border: Border.all(color: Colors.white, width: 2),
                  ),
                ),
              ),
            // Icono del bus
            if (progreso > 0 && progreso < 1)
              Positioned(
                left: w * progreso - 10,
                child: const Icon(Icons.directions_bus,
                    size: 20, color: AppTheme.rojo),
              ),
          ],
        ),
      );
    });
  }
}
