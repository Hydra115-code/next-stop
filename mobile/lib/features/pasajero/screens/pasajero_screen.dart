import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../../core/models/usuario_model.dart';
import '../../../core/models/ruta_model.dart';
import '../../../core/models/unidad_model.dart';
import '../../../core/models/aviso_model.dart';
import '../../../core/services/api_service.dart';
import '../../../core/services/auth_service.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/constants/app_constants.dart';
import '../../shared/widgets/bus_illustration.dart';
import '../../shared/widgets/menu_overlay.dart';
import '../../shared/widgets/entrada_animada.dart';
import '../../auth/screens/login_screen.dart';

class PasajeroScreen extends StatefulWidget {
  final UsuarioModel usuario;
  const PasajeroScreen({super.key, required this.usuario});

  @override
  State<PasajeroScreen> createState() => _PasajeroScreenState();
}

class _PasajeroScreenState extends State<PasajeroScreen> {
  final _api = ApiService();
  final _auth = AuthService();

  List<RutaModel> _rutas = [];
  List<UnidadPublicaModel> _unidades = [];
  List<ParadaModel> _paradas = [];
  List<AvisoModel> _avisos = [];
  Map<String, int?> _etasPorParada = {}; // parada_id -> minutos
  Map<String, String> _estadoEtaPorParada = {}; // parada_id -> disponibilidad

  RutaModel? _rutaSeleccionada;
  bool _cargando = true;
  bool _actualizando = false;
  bool _actualizacionPendiente = false;
  bool _modoOscuro = false;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _cargarRutas();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _cargarRutas() async {
    try {
      final rutas = await _api.listarRutas();
      if (mounted) {
        setState(() {
          _rutas = rutas;
          _cargando = false;
        });
        if (rutas.isNotEmpty) await _seleccionarRuta(rutas.first);
      }
    } catch (_) {
      if (mounted) setState(() => _cargando = false);
    }
  }

  Future<void> _seleccionarRuta(RutaModel ruta) async {
    _timer?.cancel();
    _actualizacionPendiente = false;
    while (_actualizando && mounted) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    if (!mounted) return;
    setState(() {
      _rutaSeleccionada = ruta;
      _cargando = true;
    });

    await _actualizarDatosRuta(ruta.rutaId);

    _timer = Timer.periodic(AppConstants.refrescoPosicion, (_) {
      if (!mounted) return;
      if (_actualizando) {
        _actualizacionPendiente = true;
      } else {
        unawaited(_actualizarDatosRuta(ruta.rutaId));
      }
    });
  }

  Future<void> _actualizarDatosRuta(int rutaId) async {
    if (_actualizando) return;
    _actualizando = true;
    try {
      final results = await Future.wait([
        _api.listarUnidadesDeRuta(rutaId),
        _api.listarParadas(rutaId),
        _api.listarAvisosDeRuta(rutaId),
      ]);

      final unidades = results[0] as List<UnidadPublicaModel>;
      final paradas = results[1] as List<ParadaModel>;
      final avisos = results[2] as List<AvisoModel>;

      // Calcula la llegada más cercana entre todos los camiones con posición reciente.
      final unidadesEnRecorrido = unidades
          .where((u) =>
              (u.estado == 'en_ruta' || u.estado == 'retrasada') &&
              u.tieneUbicacion &&
              !u.posicionEstaDesactualizada)
          .toList();

      final etasMap = <String, int?>{};
      final estadosEtaMap = <String, String>{};
      if (unidadesEnRecorrido.isNotEmpty) {
        final estimates = await Future.wait(paradas.map((parada) async {
          try {
            final resultados = await Future.wait(unidadesEnRecorrido.map(
              (unidad) => _api.obtenerEta(unidad.unidadId, parada.paradaId),
            ));
            final disponibles = resultados
                .where((eta) =>
                    eta.disponibilidad == 'disponible' &&
                    eta.minutosEstimados != null)
                .toList()
              ..sort(
                  (a, b) => a.minutosEstimados!.compareTo(b.minutosEstimados!));
            if (disponibles.isNotEmpty) {
              estadosEtaMap[parada.paradaId.toString()] = 'disponible';
              return MapEntry(parada.paradaId.toString(),
                  disponibles.first.minutosEstimados);
            }
            final estado = resultados
                    .every((eta) => eta.disponibilidad == 'parada_ya_pasada')
                ? 'parada_ya_pasada'
                : resultados.any((eta) =>
                        eta.disponibilidad == 'posicion_desactualizada')
                    ? 'posicion_desactualizada'
                    : resultados
                            .any((eta) => eta.disponibilidad == 'sin_posicion')
                        ? 'sin_posicion'
                        : 'sin_dato';
            estadosEtaMap[parada.paradaId.toString()] = estado;
            return MapEntry<String, int?>(parada.paradaId.toString(), null);
          } catch (_) {
            estadosEtaMap[parada.paradaId.toString()] = 'sin_dato';
            return MapEntry<String, int?>(parada.paradaId.toString(), null);
          }
        }));
        etasMap.addEntries(estimates);
      } else if (paradas.isNotEmpty) {
        final unidadesEnServicio = unidades
            .where((u) => u.estado == 'en_ruta' || u.estado == 'retrasada');
        final estado = unidadesEnServicio.any((u) => u.tieneUbicacion)
            ? 'posicion_desactualizada'
            : 'sin_posicion';
        for (final parada in paradas) {
          estadosEtaMap[parada.paradaId.toString()] = estado;
          etasMap[parada.paradaId.toString()] = null;
        }
      }

      if (mounted) {
        setState(() {
          _unidades = unidades;
          _paradas = paradas;
          _avisos = avisos;
          _etasPorParada = etasMap;
          _estadoEtaPorParada = estadosEtaMap;
          _cargando = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _cargando = false);
    } finally {
      _actualizando = false;
      if (_actualizacionPendiente &&
          mounted &&
          _rutaSeleccionada?.rutaId == rutaId) {
        _actualizacionPendiente = false;
        unawaited(_actualizarDatosRuta(rutaId));
      }
    }
  }

  Future<void> _cerrarSesion() async {
    _timer?.cancel();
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
            usuario: widget.usuario,
            onMenuPressed: (menuContext) => MenuOverlay.mostrar(
              menuContext,
              nombreUsuario: widget.usuario.nombreCompleto,
              token: widget.usuario.token,
              onCerrarSesion: _cerrarSesion,
              onToggleTema: (v) => setState(() => _modoOscuro = v),
              modoOscuro: _modoOscuro,
            ),
          ),
          body: _cargando && _rutas.isEmpty
              ? const Center(
                  child: CircularProgressIndicator(color: AppTheme.rojo))
              : _buildBody(),
        );
      }),
    );
  }

  Widget _buildBody() {
    // Verificar si hay unidades activas
    final hayActivas =
        _unidades.any((u) => u.estado == 'en_ruta' || u.estado == 'retrasada');

    if (!hayActivas && !_cargando) {
      return _SinCamionesActivos(
        nombreUsuario: widget.usuario.nombreCompleto,
        rutas: _rutas,
        rutaSeleccionada: _rutaSeleccionada,
        onSeleccionarRuta: _seleccionarRuta,
        onCerrarSesion: _cerrarSesion,
        onToggleTema: (v) => setState(() => _modoOscuro = v),
        modoOscuro: _modoOscuro,
      );
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('PASAJERO',
              style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.2,
                  color: AppTheme.grisTexto)),
          const SizedBox(height: 4),
          const Text('Tu ruta, de un vistazo',
              style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
          const SizedBox(height: 2),
          const Text('Consulta las próximas llegadas.',
              style: TextStyle(color: AppTheme.grisTexto)),
          if (_rutas.length > 1) ...[
            const SizedBox(height: 14),
            _SelectorRuta(
              rutas: _rutas,
              seleccionada: _rutaSeleccionada,
              onSeleccionar: _seleccionarRuta,
            ),
          ],
          const SizedBox(height: 16),

          // ── Tarjeta del mapa / croquis ───────────────────────────────
          if (_rutaSeleccionada != null)
            EntradaAnimada(
              key: ValueKey('ruta-${_rutaSeleccionada!.rutaId}'),
              child: _TarjetaRuta(
                ruta: _rutaSeleccionada!,
                unidades: _unidades,
                paradas: _paradas,
              ),
            ),

          if (_avisos.isNotEmpty) ...[
            const SizedBox(height: 10),
            ..._avisos.take(2).map((a) => _AvisoChip(aviso: a)),
          ],

          const SizedBox(height: 20),

          // ── Llegadas estimadas ───────────────────────────────────────
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('Llegadas estimadas',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
              Text('MIN',
                  style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: Colors.grey.shade500,
                      letterSpacing: 1)),
            ],
          ),
          const SizedBox(height: 10),
          Card(
            child: Column(
              children: [
                ..._paradas.asMap().entries.map((entry) => EntradaAnimada(
                      index: entry.key,
                      child: _FilaParada(
                        parada: entry.value,
                        esLaProxima: entry.key == _indiceProximaParada(),
                        minutos:
                            _etasPorParada[entry.value.paradaId.toString()],
                        estadoEta: _estadoEtaPorParada[
                            entry.value.paradaId.toString()],
                        mostrarDivisor: entry.key < _paradas.length - 1,
                      ),
                    )),
              ],
            ),
          ),
          if (_indiceProximaParada() == null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                _mensajeSinEstimaciones(),
                style: TextStyle(
                    color: Theme.of(context)
                        .colorScheme
                        .onSurface
                        .withOpacity(.68),
                    fontSize: 12),
              ),
            ),

          const SizedBox(height: 8),
          Center(
            child: Text(
              'Solo consulta · Sin interacción en el croquis',
              style: TextStyle(fontSize: 11, color: Colors.grey.shade400),
            ),
          ),
          const SizedBox(height: 20),
          Center(
            child: Text(
              'NextStop · Portal del pasajero',
              style: TextStyle(fontSize: 11, color: Colors.grey.shade400),
            ),
          ),
        ],
      ),
    );
  }

  int? _indiceProximaParada() {
    int? indice;
    int? minimo;
    for (var i = 0; i < _paradas.length; i++) {
      final eta = _etasPorParada[_paradas[i].paradaId.toString()];
      if (eta != null && (minimo == null || eta < minimo)) {
        indice = i;
        minimo = eta;
      }
    }
    return indice;
  }

  String _mensajeSinEstimaciones() {
    if (_estadoEtaPorParada.values.contains('posicion_desactualizada')) {
      return 'ETA pausada: la última ubicación está desactualizada. Se reanudará cuando llegue una nueva posición.';
    }
    if (_estadoEtaPorParada.values.contains('sin_posicion')) {
      return 'ETA pendiente: el chofer debe iniciar el recorrido con el GPS activo para enviar la primera ubicación.';
    }
    if (_estadoEtaPorParada.values.isNotEmpty &&
        _estadoEtaPorParada.values.every((e) => e == 'parada_ya_pasada')) {
      return 'La unidad ya pasó por estas paradas en esta vuelta.';
    }
    if (_estadoEtaPorParada.values.contains('sin_dato')) {
      return 'No se pudo calcular la llegada. Se actualizará al recibir datos válidos de la unidad.';
    }
    return 'Las llegadas aparecerán cuando haya una unidad activa con ubicación reciente.';
  }
}

// ── Sin camiones activos ──────────────────────────────────────────────────────

class _SinCamionesActivos extends StatelessWidget {
  final String nombreUsuario;
  final List<RutaModel> rutas;
  final RutaModel? rutaSeleccionada;
  final ValueChanged<RutaModel> onSeleccionarRuta;
  final VoidCallback onCerrarSesion;
  final ValueChanged<bool> onToggleTema;
  final bool modoOscuro;

  const _SinCamionesActivos({
    required this.nombreUsuario,
    required this.rutas,
    required this.rutaSeleccionada,
    required this.onSeleccionarRuta,
    required this.onCerrarSesion,
    required this.onToggleTema,
    required this.modoOscuro,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Container(
          width: double.infinity,
          color: AppTheme.rojoClarito,
          padding: const EdgeInsets.symmetric(vertical: 10),
          alignment: Alignment.center,
          child: const Text(
            'SIN CAMIONES ACTIVOS',
            style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                letterSpacing: 1.2,
                color: AppTheme.rojo),
          ),
        ),
        if (rutas.length > 1)
          Padding(
            padding: const EdgeInsets.fromLTRB(22, 12, 22, 0),
            child: _SelectorRuta(
              rutas: rutas,
              seleccionada: rutaSeleccionada,
              onSeleccionar: onSeleccionarRuta,
            ),
          ),
        Expanded(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(32),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const BusIllustration(showX: true),
                  const SizedBox(height: 20),
                  const Text('Aún no hay recorridos',
                      style:
                          TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 8),
                  const Text(
                    'No hay camiones con un recorrido iniciado.\nEspere a que un camión inicie su recorrido',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: AppTheme.grisTexto),
                  ),
                  const SizedBox(height: 32),
                  const Text(
                    'Tu sesión permanece abierta.',
                    style: TextStyle(fontSize: 12, color: AppTheme.grisTexto),
                  ),
                ],
              ),
            ),
          ),
        ),
        const Divider(height: 1),
        const Padding(
          padding: EdgeInsets.all(12),
          child: Text('NextStop · Portal del pasajero',
              style: TextStyle(fontSize: 11, color: AppTheme.grisTexto)),
        ),
      ],
    );
  }
}

class _SelectorRuta extends StatelessWidget {
  final List<RutaModel> rutas;
  final RutaModel? seleccionada;
  final ValueChanged<RutaModel> onSeleccionar;

  const _SelectorRuta({
    required this.rutas,
    required this.seleccionada,
    required this.onSeleccionar,
  });

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppTheme.borde),
        ),
        child: Row(
          children: [
            const Icon(Icons.alt_route, color: AppTheme.rojo, size: 20),
            const SizedBox(width: 10),
            const Text('Ruta', style: TextStyle(color: AppTheme.grisTexto)),
            const SizedBox(width: 8),
            Expanded(
              child: DropdownButtonHideUnderline(
                child: DropdownButton<RutaModel>(
                  isExpanded: true,
                  value: seleccionada,
                  items: rutas
                      .map((ruta) => DropdownMenuItem<RutaModel>(
                            value: ruta,
                            child: Text(
                              '${ruta.clave} · ${ruta.nombre}',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ))
                      .toList(),
                  onChanged: (ruta) {
                    if (ruta != null && ruta.rutaId != seleccionada?.rutaId) {
                      onSeleccionar(ruta);
                    }
                  },
                ),
              ),
            ),
          ],
        ),
      );
}

// ── Tarjeta de la ruta con mapa ───────────────────────────────────────────────

class _TarjetaRuta extends StatelessWidget {
  final RutaModel ruta;
  final List<UnidadPublicaModel> unidades;
  final List<ParadaModel> paradas;

  const _TarjetaRuta({
    required this.ruta,
    required this.unidades,
    required this.paradas,
  });

  @override
  Widget build(BuildContext context) {
    final unidadesEnRecorrido = unidades
        .where((u) => u.estado == 'en_ruta' || u.estado == 'retrasada')
        .toList();
    final unidadesConUbicacionActual = unidadesEnRecorrido
        .where((u) => u.tieneUbicacion && !u.posicionEstaDesactualizada)
        .toList();
    final unidadesConUbicacionVieja = unidadesEnRecorrido
        .where((u) => u.tieneUbicacion && u.posicionEstaDesactualizada)
        .toList();
    final unidadesSinUbicacion =
        unidadesEnRecorrido.where((u) => !u.tieneUbicacion).length;
    final edadMaxima = unidadesConUbicacionVieja
        .map((u) => u.posicionAntiguedadSegundos ?? 0)
        .fold<int>(0, (mayor, edad) => edad > mayor ? edad : mayor);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${ruta.clave} · ${ruta.nombre}',
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 17),
            ),
            const SizedBox(height: 2),
            Text(
              unidadesEnRecorrido.isEmpty
                  ? 'No hay camiones en recorrido'
                  : '${unidadesEnRecorrido.length} unidad${unidadesEnRecorrido.length == 1 ? '' : 'es'} en recorrido',
              style: TextStyle(
                fontSize: 12,
                color: unidadesConUbicacionActual.isEmpty &&
                        unidadesEnRecorrido.isNotEmpty
                    ? AppTheme.rojo
                    : AppTheme.grisTexto,
              ),
            ),
            const SizedBox(height: 10),

            // Mapa
            _CroquisRuta(
                paradas: paradas, unidades: unidadesConUbicacionActual),

            const SizedBox(height: 8),
            if (ruta.esSimulada)
              const Padding(
                padding: EdgeInsets.only(bottom: 5),
                child: Text(
                    'Datos de demostración: las unidades pueden ser simuladas.',
                    style: TextStyle(fontSize: 11, color: AppTheme.grisTexto)),
              ),
            Text(
                _mensajeUbicacion(
                  unidadesEnRecorrido: unidadesEnRecorrido.length,
                  ubicacionesActuales: unidadesConUbicacionActual.length,
                  ubicacionesViejas: unidadesConUbicacionVieja.length,
                  sinUbicacion: unidadesSinUbicacion,
                  edadMaximaSegundos: edadMaxima,
                ),
                style:
                    const TextStyle(fontSize: 11, color: AppTheme.grisTexto)),
          ],
        ),
      ),
    );
  }

  String _mensajeUbicacion({
    required int unidadesEnRecorrido,
    required int ubicacionesActuales,
    required int ubicacionesViejas,
    required int sinUbicacion,
    required int edadMaximaSegundos,
  }) {
    if (unidadesEnRecorrido == 0)
      return 'No hay unidades activas en esta ruta.';
    if (ubicacionesActuales > 0) {
      return 'Ubicación aproximada por seguridad y con el retraso configurado.';
    }
    if (ubicacionesViejas > 0) {
      final minutos = (edadMaximaSegundos / 60).ceil();
      return 'La última ubicación pública tiene $minutos min; no se calcula ETA hasta recibir una nueva.';
    }
    if (sinUbicacion > 0) {
      return 'La unidad aún no ha enviado su ubicación; el chofer debe iniciar el recorrido con GPS activo.';
    }
    return 'Ubicación no disponible; no se puede calcular la llegada todavía.';
  }
}

// ── Fila de parada con ETA ────────────────────────────────────────────────────

class _CroquisRuta extends StatelessWidget {
  final List<ParadaModel> paradas;
  final List<UnidadPublicaModel> unidades;

  const _CroquisRuta({required this.paradas, required this.unidades});

  List<ParadaModel> _paradasPrincipales() {
    if (paradas.length <= 4) return paradas;
    final indices = <int>{
      0,
      ((paradas.length - 1) / 3).round(),
      ((paradas.length - 1) * 2 / 3).round(),
      paradas.length - 1,
    }.toList()
      ..sort();
    return indices.map((i) => paradas[i]).toList();
  }

  List<double> _progresosCamiones(List<ParadaModel> principales) {
    if (principales.length < 2) return const [];
    return unidades.where((u) => u.tieneUbicacion).map((camion) {
      var progreso = 0.0;
      var distanciaMenor = double.infinity;
      for (var i = 0; i < principales.length - 1; i++) {
        final a = principales[i];
        final b = principales[i + 1];
        final latitudMedia = (a.latitud + b.latitud + camion.latitud!) / 3;
        final escalaX = 111320 * math.cos(latitudMedia * math.pi / 180);
        final ax = a.longitud * escalaX;
        final ay = a.latitud * 110540;
        final bx = b.longitud * escalaX;
        final by = b.latitud * 110540;
        final px = camion.longitud! * escalaX;
        final py = camion.latitud! * 110540;
        final dx = bx - ax;
        final dy = by - ay;
        final largoCuadrado = dx * dx + dy * dy;
        final t = largoCuadrado == 0
            ? 0.0
            : (((px - ax) * dx + (py - ay) * dy) / largoCuadrado)
                .clamp(0.0, 1.0)
                .toDouble();
        final distancia = math.sqrt(
            math.pow(px - (ax + t * dx), 2) + math.pow(py - (ay + t * dy), 2));
        if (distancia < distanciaMenor) {
          distanciaMenor = distancia;
          progreso = i + t;
        }
      }
      return progreso;
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final principales = _paradasPrincipales();
    return ClipRRect(
      borderRadius: BorderRadius.circular(17),
      child: SizedBox(
        height: 176,
        width: double.infinity,
        child: CustomPaint(
          painter: _CroquisRutaPainter(
            paradas: principales,
            progresosCamiones: _progresosCamiones(principales),
            oscuro: Theme.of(context).brightness == Brightness.dark,
          ),
        ),
      ),
    );
  }
}

class _CroquisRutaPainter extends CustomPainter {
  final List<ParadaModel> paradas;
  final List<double> progresosCamiones;
  final bool oscuro;

  const _CroquisRutaPainter({
    required this.paradas,
    required this.progresosCamiones,
    required this.oscuro,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final fondo = oscuro ? const Color(0xFF252A34) : const Color(0xFFF0F3F5);
    final haloLinea =
        oscuro ? const Color(0xFF5B343B) : const Color(0xFFF7C9CD);
    final colorEtiqueta = oscuro ? const Color(0xFFD5DCE6) : AppTheme.grisTexto;
    final fondoParada = oscuro ? const Color(0xFF1A1D24) : Colors.white;
    canvas.drawRect(Offset.zero & size, Paint()..color = fondo);
    if (paradas.isEmpty) return;

    final posiciones = List<Offset>.generate(paradas.length, (i) {
      final x = paradas.length == 1 ? .5 : .10 + .80 * i / (paradas.length - 1);
      final y = paradas.length < 3
          ? .52
          : (i < (paradas.length / 2).ceil() ? .36 : .73);
      return Offset(size.width * x, size.height * y);
    });

    final path = Path()..moveTo(posiciones.first.dx, posiciones.first.dy);
    for (var i = 1; i < posiciones.length; i++) {
      final anterior = posiciones[i - 1];
      final actual = posiciones[i];
      if ((actual.dy - anterior.dy).abs() < 1) {
        path.lineTo(actual.dx, actual.dy);
      } else {
        final curvaX = (anterior.dx + actual.dx) / 2;
        path.cubicTo(
            curvaX, anterior.dy, curvaX, actual.dy, actual.dx, actual.dy);
      }
    }

    canvas.drawPath(
      path,
      Paint()
        ..color = haloLinea
        ..strokeWidth = 9
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..style = PaintingStyle.stroke,
    );
    canvas.drawPath(
      path,
      Paint()
        ..color = AppTheme.rojo
        ..strokeWidth = 4.5
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..style = PaintingStyle.stroke,
    );

    for (var i = 0; i < posiciones.length; i++) {
      final point = posiciones[i];
      canvas.drawCircle(point, 8.5, Paint()..color = fondoParada);
      canvas.drawCircle(
        point,
        8.5,
        Paint()
          ..color = AppTheme.rojo
          ..strokeWidth = 3
          ..style = PaintingStyle.stroke,
      );

      final name = _nombreCorto(paradas[i]);
      final label = TextPainter(
        text: TextSpan(
          text: '${paradas[i].orden} · $name',
          style: TextStyle(
            color: colorEtiqueta,
            fontSize: 10,
            fontWeight: FontWeight.w500,
          ),
        ),
        maxLines: 1,
        ellipsis: '…',
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: size.width * .24);
      final labelY =
          i < (posiciones.length / 2).ceil() ? point.dy + 15 : point.dy - 27;
      final labelX = (point.dx - label.width / 2)
          .clamp(4.0, size.width - label.width - 4.0)
          .toDouble();
      label.paint(canvas, Offset(labelX, labelY));
    }

    final busGlyph = TextPainter(
      text: TextSpan(
        text: String.fromCharCode(Icons.directions_bus.codePoint),
        style: TextStyle(
          fontFamily: Icons.directions_bus.fontFamily,
          package: Icons.directions_bus.fontPackage,
          color: Colors.white,
          fontSize: 19,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final centrosCamionesDibujados = <Offset>[];
    for (final progreso in progresosCamiones) {
      final segmento = progreso.floor().clamp(0, posiciones.length - 1).toInt();
      final fraccion = progreso - segmento;
      final siguiente = (segmento + 1).clamp(0, posiciones.length - 1).toInt();
      final inicio = posiciones[segmento];
      final fin = posiciones[siguiente];
      final punto = (fin.dy - inicio.dy).abs() < 1
          ? Offset(
              inicio.dx + (fin.dx - inicio.dx) * fraccion,
              inicio.dy + (fin.dy - inicio.dy) * fraccion,
            )
          : _puntoEnCurva(inicio, fin, fraccion);
      final posicionBase = Offset(punto.dx, punto.dy - 34);
      final iconosCercanos = centrosCamionesDibujados
          .where((centro) => (centro - posicionBase).distance < 34)
          .length;
      final busCenter = Offset(
        posicionBase.dx,
        posicionBase.dy - iconosCercanos * 22.0,
      );
      if (iconosCercanos > 0) {
        canvas.drawLine(
          punto,
          busCenter,
          Paint()
            ..color = AppTheme.rojo
            ..strokeWidth = 1.5,
        );
      }
      centrosCamionesDibujados.add(busCenter);
      canvas.drawCircle(
        busCenter,
        25,
        Paint()..color = oscuro ? haloLinea : AppTheme.rojoClarito,
      );
      canvas.drawCircle(busCenter, 17, Paint()..color = AppTheme.rojo);
      busGlyph.paint(
        canvas,
        Offset(busCenter.dx - busGlyph.width / 2,
            busCenter.dy - busGlyph.height / 2),
      );
    }
  }

  Offset _puntoEnCurva(Offset inicio, Offset fin, double t) {
    final curvaX = (inicio.dx + fin.dx) / 2;
    final inversa = 1 - t;
    final x = inversa * inversa * inversa * inicio.dx +
        3 * inversa * inversa * t * curvaX +
        3 * inversa * t * t * curvaX +
        t * t * t * fin.dx;
    final y = inversa * inversa * inversa * inicio.dy +
        3 * inversa * inversa * t * inicio.dy +
        3 * inversa * t * t * fin.dy +
        t * t * t * fin.dy;
    return Offset(x, y);
  }

  String _nombreCorto(ParadaModel parada) {
    final words = parada.nombre.split(' ');
    if (words.first.toLowerCase() == 'terminal' && words.length > 1) {
      return parada.orden == 1 ? 'Terminal' : words.last;
    }
    return words.first;
  }

  @override
  bool shouldRepaint(covariant _CroquisRutaPainter oldDelegate) =>
      oldDelegate.paradas != paradas ||
      oldDelegate.progresosCamiones != progresosCamiones ||
      oldDelegate.oscuro != oscuro;
}

class _FilaParada extends StatelessWidget {
  final ParadaModel parada;
  final bool esLaProxima;
  final int? minutos;
  final String? estadoEta;
  final bool mostrarDivisor;

  const _FilaParada({
    required this.parada,
    required this.esLaProxima,
    this.minutos,
    this.estadoEta,
    this.mostrarDivisor = false,
  });

  @override
  Widget build(BuildContext context) {
    final oscuro = Theme.of(context).brightness == Brightness.dark;
    final colorTexto = Theme.of(context).colorScheme.onSurface;
    return Column(
      children: [
        Container(
          margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: esLaProxima
                ? (oscuro ? const Color(0xFF3A2024) : AppTheme.rojoClarito)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            children: [
              Container(
                width: 16,
                height: 16,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: esLaProxima ? AppTheme.rojo : Colors.transparent,
                  border: Border.all(
                    color: esLaProxima
                        ? AppTheme.rojo
                        : (oscuro ? Colors.white54 : Colors.grey.shade400),
                    width: 2,
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Text(
                  parada.nombre,
                  style: TextStyle(
                    fontWeight: esLaProxima ? FontWeight.w700 : FontWeight.w400,
                  ),
                ),
              ),
              if (esLaProxima) ...[
                const SizedBox(width: 6),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                  decoration: BoxDecoration(
                      color: AppTheme.rojo,
                      borderRadius: BorderRadius.circular(10)),
                  child: const Text('PRÓXIMA',
                      style: TextStyle(
                          color: Colors.white,
                          fontSize: 9,
                          fontWeight: FontWeight.w700)),
                ),
                const SizedBox(width: 6),
              ],
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 240),
                switchInCurve: Curves.easeOutCubic,
                transitionBuilder: (child, animation) => FadeTransition(
                  opacity: animation,
                  child: SlideTransition(
                    position: Tween<Offset>(
                            begin: const Offset(0, .12), end: Offset.zero)
                        .animate(animation),
                    child: child,
                  ),
                ),
                child: minutos != null
                    ? Text(
                        '$minutos min',
                        key: ValueKey('eta-$minutos'),
                        style: TextStyle(
                            fontWeight: FontWeight.w700,
                            color: esLaProxima ? AppTheme.rojo : colorTexto),
                      )
                    : estadoEta == 'parada_ya_pasada'
                        ? const Row(
                            key: ValueKey('eta-pasada'),
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.check_circle_outline,
                                  size: 15, color: AppTheme.grisTexto),
                              SizedBox(width: 5),
                              Text('La unidad ya pasó',
                                  style: TextStyle(
                                      color: AppTheme.grisTexto, fontSize: 13)),
                            ],
                          )
                        : Text(
                            switch (estadoEta) {
                              'posicion_desactualizada' => 'Ubicación vieja',
                              'sin_posicion' => 'Esperando GPS',
                              'unidad_sin_servicio' => 'Sin servicio',
                              'sin_dato' => 'No disponible',
                              _ => '—',
                            },
                            key: ValueKey('eta-${estadoEta ?? 'sin-dato'}'),
                            style: TextStyle(
                                color: colorTexto.withOpacity(.62),
                                fontSize: 13),
                          ),
              ),
            ],
          ),
        ),
        if (mostrarDivisor)
          Padding(
            padding: const EdgeInsets.only(left: 58, right: 14),
            child: Divider(height: 1, color: Theme.of(context).dividerColor),
          ),
      ],
    );
  }
}

// ── Chip de aviso ─────────────────────────────────────────────────────────────

class _AvisoChip extends StatelessWidget {
  final AvisoModel aviso;
  const _AvisoChip({required this.aviso});

  @override
  Widget build(BuildContext context) {
    final oscuro = Theme.of(context).brightness == Brightness.dark;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: oscuro ? const Color(0xFF3A2024) : AppTheme.rojoClarito,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppTheme.rojo.withOpacity(0.3)),
      ),
      child: Row(
        children: [
          Text(aviso.tipoIcono, style: const TextStyle(fontSize: 18)),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(aviso.titulo,
                    style: const TextStyle(
                        fontWeight: FontWeight.w600, fontSize: 13)),
                Text(aviso.mensaje,
                    style: const TextStyle(
                        fontSize: 12, color: AppTheme.grisTexto),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
