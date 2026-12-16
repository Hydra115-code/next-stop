import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';
import '../../../core/models/aviso_panel_model.dart';
import '../../../core/models/unidad_panel_model.dart';
import '../../../core/models/usuario_model.dart';
import '../../../core/services/api_service.dart';
import '../../../core/services/auth_service.dart';
import '../../../core/theme/app_theme.dart';
import '../../auth/screens/login_screen.dart';
import '../../shared/widgets/menu_overlay.dart';
import '../../shared/widgets/entrada_animada.dart';

class PanelPersonalScreen extends StatefulWidget {
  final UsuarioModel usuario;

  const PanelPersonalScreen({super.key, required this.usuario});

  @override
  State<PanelPersonalScreen> createState() => _PanelPersonalScreenState();
}

class _PanelPersonalScreenState extends State<PanelPersonalScreen>
    with SingleTickerProviderStateMixin {
  final _api = ApiService();
  final _auth = AuthService();
  List<UnidadPanelModel> _unidades = [];
  List<AvisoPanelModel> _avisos = [];
  List<Map<String, dynamic>> _rutasAdmin = [];
  List<Map<String, dynamic>> _choferesAdmin = [];
  int _tabIndex = 0;
  bool _cargando = true;
  bool _modoOscuro = false;
  String? _error;
  late TabController _tabs;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(
      length: widget.usuario.esAdministrador ? 4 : 2,
      vsync: this,
    )..addListener(_actualizarTabSeleccionada);
    _recargar();
  }

  void _actualizarTabSeleccionada() {
    if (_tabs.indexIsChanging || _tabIndex == _tabs.index) return;
    setState(() => _tabIndex = _tabs.index);
  }

  @override
  void dispose() {
    _tabs.removeListener(_actualizarTabSeleccionada);
    _tabs.dispose();
    super.dispose();
  }

  Future<void> _recargar() async {
    setState(() {
      _cargando = true;
      _error = null;
    });
    try {
      final unidades = await _api.listarUnidadesPanel(widget.usuario.token);
      final avisos = await _api.listarAvisosPanel(widget.usuario.token);
      final rutasAdmin = widget.usuario.esAdministrador
          ? await _api.listarRutasAdmin(widget.usuario.token)
          : <Map<String, dynamic>>[];
      final choferesAdmin = widget.usuario.esAdministrador
          ? (await _api.listarUsuariosAdmin(widget.usuario.token))
              .where((u) => u['rol'] == 'chofer')
              .toList()
          : <Map<String, dynamic>>[];
      if (!mounted) return;
      setState(() {
        _unidades = unidades;
        _avisos = avisos;
        _rutasAdmin = rutasAdmin;
        _choferesAdmin = choferesAdmin;
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.mensaje);
    } catch (_) {
      if (mounted) setState(() => _error = 'No se pudo cargar el panel.');
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  Future<void> _crearChofer() async {
    final datos = await showDialog<Map<String, String>>(
      context: context,
      builder: (_) => const _DialogoNuevoChofer(),
    );
    if (datos == null) return;
    try {
      await _api.crearChoferAdmin(
        token: widget.usuario.token,
        nombre: datos['nombre']!,
        correo: datos['correo']!,
        contrasena: datos['contrasena']!,
      );
      await _recargar();
      _mensaje('Cuenta de chofer creada.');
    } on ApiException catch (e) {
      _mensaje(e.mensaje);
    } catch (_) {
      _mensaje('No se pudo crear la cuenta.');
    }
  }

  Future<void> _cambiarEstadoChofer(Map<String, dynamic> chofer) async {
    final activo = (chofer['esta_activo'] as int) == 1;
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(activo ? 'Retirar chofer' : 'Reactivar chofer'),
        content: Text(activo
            ? 'Se desactivará el acceso de ${chofer['nombre_completo']}. Si tiene una unidad, quedará liberada.'
            : 'Se permitirá que ${chofer['nombre_completo']} vuelva a iniciar sesión.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancelar')),
          FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: Text(activo ? 'Retirar' : 'Reactivar')),
        ],
      ),
    );
    if (confirmar != true) return;
    try {
      await _api.cambiarActivacionUsuarioAdmin(
        widget.usuario.token,
        chofer['usuario_id'] as int,
        !activo,
      );
      await _recargar();
      _mensaje(activo ? 'Chofer retirado.' : 'Chofer reactivado.');
    } on ApiException catch (e) {
      _mensaje(e.mensaje);
    } catch (_) {
      _mensaje('No se pudo cambiar el estado del chofer.');
    }
  }

  Future<void> _crearRuta() async {
    final datos = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => const _DialogoNuevaRuta(),
    );
    if (datos == null) return;
    try {
      await _api.crearRutaAdmin(datos, widget.usuario.token);
      await _recargar();
      _mensaje('Ruta creada con ${(datos['paradas'] as List).length} paradas.');
    } on ApiException catch (e) {
      _mensaje(e.mensaje);
    } catch (_) {
      _mensaje('No se pudo crear la ruta.');
    }
  }

  Future<void> _cambiarEstadoRuta(Map<String, dynamic> ruta) async {
    final activa = (ruta['esta_activa'] as int) == 1;
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(activa
            ? 'Retirar ruta ${ruta['clave']}'
            : 'Activar ruta ${ruta['clave']}'),
        content: Text(activa
            ? 'La ruta dejará de aparecer a los pasajeros y se conservará en el historial. Sus unidades y choferes quedarán libres. No se puede retirar mientras haya camiones en recorrido.'
            : 'La ruta volverá a estar disponible para los pasajeros.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancelar')),
          FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: Text(activa ? 'Retirar ruta' : 'Activar')),
        ],
      ),
    );
    if (confirmar != true) return;
    try {
      await _api.cambiarEstadoRutaAdmin(
          widget.usuario.token, ruta['ruta_id'] as int, !activa);
      await _recargar();
      _mensaje(activa ? 'Ruta retirada.' : 'Ruta activada.');
    } on ApiException catch (e) {
      _mensaje(e.mensaje);
    } catch (_) {
      _mensaje('No se pudo cambiar el estado de la ruta.');
    }
  }

  Future<void> _eliminarRuta(Map<String, dynamic> ruta) async {
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('Eliminar ruta ${ruta['clave']}'),
        content: const Text(
          'Se eliminarán la ruta, sus paradas, su trazo y los avisos vinculados. Sus unidades y choferes quedarán libres. No se puede eliminar mientras una unidad esté en recorrido.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Eliminar ruta'),
          ),
        ],
      ),
    );
    if (confirmar != true) return;
    try {
      await _api.eliminarRutaAdmin(
          widget.usuario.token, ruta['ruta_id'] as int);
      await _recargar();
      _mensaje('Ruta eliminada; sus unidades y choferes quedaron libres.');
    } on ApiException catch (e) {
      _mensaje(e.mensaje);
    } catch (_) {
      _mensaje('No se pudo eliminar la ruta.');
    }
  }

  Future<void> _crearUnidad() async {
    final datos = await showDialog<_DatosNuevaUnidad>(
      context: context,
      builder: (_) => const _DialogoNuevaUnidad(),
    );
    if (datos == null) return;
    try {
      await _api.crearUnidadAdmin(
        token: widget.usuario.token,
        numero: datos.numero,
        placa: datos.placa,
        numeroSerie: datos.numeroSerie,
      );
      await _recargar();
      _mensaje('Unidad creada.');
    } on ApiException catch (e) {
      _mensaje(e.mensaje);
    } catch (_) {
      _mensaje('No se pudo crear la unidad.');
    }
  }

  Future<void> _asignarUnidadARuta(Map<String, dynamic> ruta,
      {int? unidadInicialId}) async {
    final rutaId = ruta['ruta_id'] as int;
    if ((ruta['esta_activa'] as int) != 1) {
      _mensaje('Activa la ruta antes de asignarle unidades.');
      return;
    }
    final unidadesDisponibles = _unidades
        .where((u) =>
            (u.rutaId == null ||
                (unidadInicialId != null && u.unidadId == unidadInicialId)) &&
            !['en_ruta', 'retrasada'].contains(u.estado))
        .toList()
      ..sort((a, b) =>
          (a.rutaId == null ? 0 : 1).compareTo(b.rutaId == null ? 0 : 1));
    final choferesDisponibles = _choferesAdmin
        .where((c) =>
            (c['esta_activo'] as int) == 1 ||
            (unidadInicialId != null &&
                c['unidad_asignada_id'] == unidadInicialId))
        .toList();
    if (unidadesDisponibles.isEmpty) {
      _mensaje('Primero crea una unidad o libera una de su ruta actual.');
      return;
    }
    final datos = await showDialog<_DatosAsignacionRuta>(
      context: context,
      builder: (_) => _DialogoAsignacionRuta(
        rutaNombre: '${ruta['clave']} · ${ruta['nombre']}',
        unidades: unidadesDisponibles,
        unidadesRuta: _unidades.where((u) => u.rutaId == rutaId).toList(),
        choferes: choferesDisponibles,
        unidadInicialId: unidadInicialId,
      ),
    );
    if (datos == null) return;
    try {
      await _api.asignarUnidadARutaAdmin(
        token: widget.usuario.token,
        rutaId: rutaId,
        unidadId: datos.unidadId,
        choferId: datos.choferId,
        horaSalida: datos.horaSalida,
      );
      await _recargar();
      _mensaje('Unidad y asignación actualizadas en ${ruta['clave']}.');
    } on ApiException catch (e) {
      _mensaje(e.mensaje);
    } catch (_) {
      _mensaje('No se pudo asignar la unidad a la ruta.');
    }
  }

  Future<void> _retirarUnidadDeRuta(
      Map<String, dynamic> ruta, UnidadPanelModel unidad) async {
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('Quitar ${unidad.numeroEconomico} de ${ruta['clave']}'),
        content: const Text(
            'Se quitarán de esta ruta la unidad, el chofer y el turno asignados. La unidad seguirá registrada.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancelar')),
          FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Quitar de la ruta')),
        ],
      ),
    );
    if (confirmar != true) return;
    try {
      await _api.retirarUnidadDeRutaAdmin(
        widget.usuario.token,
        ruta['ruta_id'] as int,
        unidad.unidadId,
      );
      await _recargar();
      _mensaje('${unidad.numeroEconomico} quedó sin ruta ni chofer asignado.');
    } on ApiException catch (e) {
      _mensaje(e.mensaje);
    } catch (_) {
      _mensaje('No se pudo quitar la unidad de la ruta.');
    }
  }

  Future<void> _editarIdentificacionUnidad(UnidadPanelModel unidad) async {
    final datos = await showDialog<_DatosIdentificacionUnidad>(
      context: context,
      builder: (_) => _DialogoIdentificacionUnidad(unidad: unidad),
    );
    if (datos == null) return;
    try {
      await _api.actualizarIdentificacionUnidadAdmin(
        widget.usuario.token,
        unidad.unidadId,
        datos.numeroEconomico,
        datos.placa,
        datos.numeroSerie,
      );
      await _recargar();
      _mensaje('Datos de ${datos.numeroEconomico} actualizados.');
    } on ApiException catch (e) {
      _mensaje(e.mensaje);
    } catch (_) {
      _mensaje('No se pudieron actualizar los datos de la unidad.');
    }
  }

  Future<void> _crearAviso() async {
    final datos = await showDialog<Map<String, String>>(
      context: context,
      builder: (_) => const _DialogoNuevoAviso(),
    );
    if (datos == null) return;

    try {
      await _api.crearAvisoPanel(
        token: widget.usuario.token,
        tipo: datos['tipo']!,
        titulo: datos['titulo']!,
        mensaje: datos['mensaje']!,
      );
      await _recargar();
      _mensaje('Aviso guardado como borrador.');
    } on ApiException catch (e) {
      _mensaje(e.mensaje);
    } catch (_) {
      _mensaje('No se pudo guardar el aviso.');
    }
  }

  Future<void> _cambiarPublicacion(AvisoPanelModel aviso, bool publicar) async {
    try {
      await _api.publicarAvisoPanel(
          widget.usuario.token, aviso.avisoId, publicar);
      await _recargar();
      _mensaje(publicar ? 'Aviso publicado.' : 'Aviso despublicado.');
    } on ApiException catch (e) {
      _mensaje(e.mensaje);
    } catch (_) {
      _mensaje('No se pudo actualizar el aviso.');
    }
  }

  Future<void> _eliminarAviso(AvisoPanelModel aviso) async {
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Eliminar aviso'),
        content: Text('¿Quieres eliminar “${aviso.titulo}”?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Eliminar'),
          ),
        ],
      ),
    );
    if (confirmar != true) return;
    try {
      await _api.eliminarAvisoPanel(widget.usuario.token, aviso.avisoId);
      await _recargar();
      _mensaje('Aviso eliminado.');
    } on ApiException catch (e) {
      _mensaje(e.mensaje);
    } catch (_) {
      _mensaje('No se pudo eliminar el aviso.');
    }
  }

  Future<void> _cerrarSesion() async {
    await _auth.cerrarSesion();
    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const LoginScreen()),
      (_) => false,
    );
  }

  void _mensaje(String texto) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(texto), behavior: SnackBarBehavior.floating),
    );
  }

  @override
  Widget build(BuildContext context) {
    final esAdmin = widget.usuario.esAdministrador;
    return Theme(
      data: _modoOscuro ? AppTheme.dark() : AppTheme.light(),
      child: Scaffold(
        appBar: NextStopAppBar(
          usuario: widget.usuario,
          onMenuPressed: (menuContext) => MenuOverlay.mostrar(
            menuContext,
            nombreUsuario: widget.usuario.nombreCompleto,
            token: widget.usuario.token,
            onCerrarSesion: _cerrarSesion,
            onToggleTema: (value) => setState(() => _modoOscuro = value),
            modoOscuro: _modoOscuro,
          ),
        ),
        body: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(22, 20, 22, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    esAdmin ? 'ADMINISTRACIÓN' : 'PANEL DEL PERSONAL',
                    style: TextStyle(
                      color: AppTheme.grisTexto,
                      fontWeight: FontWeight.w700,
                      fontSize: 11,
                      letterSpacing: 1.1,
                    ),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    esAdmin ? 'Gestión de NextStop' : 'Servicio y avisos',
                    style: TextStyle(fontSize: 25, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 14),
                  Container(
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.surface,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: AppTheme.borde),
                    ),
                    child: TabBar(
                      controller: _tabs,
                      // Reparte las pestañas por igual para que el grupo
                      // quede centrado y no se acumule hacia la izquierda.
                      isScrollable: false,
                      tabs: esAdmin
                          ? const [
                              Tab(
                                  icon: Icon(Icons.directions_bus_outlined),
                                  text: 'Unidades'),
                              Tab(icon: Icon(Icons.alt_route), text: 'Rutas'),
                              Tab(
                                  icon: Icon(Icons.people_outline),
                                  text: 'Choferes'),
                              Tab(
                                  icon: Icon(Icons.campaign_outlined),
                                  text: 'Avisos'),
                            ]
                          : const [
                              Tab(
                                  icon: Icon(Icons.directions_bus_outlined),
                                  text: 'Unidades'),
                              Tab(
                                  icon: Icon(Icons.campaign_outlined),
                                  text: 'Avisos'),
                            ],
                    ),
                  ),
                ],
              ),
            ),
            if (_error != null)
              MaterialBanner(
                content: Text(_error!),
                actions: [
                  TextButton(
                      onPressed: _recargar, child: const Text('Reintentar')),
                ],
              ),
            Expanded(
              child: _cargando &&
                      _unidades.isEmpty &&
                      _avisos.isEmpty &&
                      _rutasAdmin.isEmpty &&
                      _choferesAdmin.isEmpty
                  ? const Center(
                      child: CircularProgressIndicator(color: AppTheme.rojo))
                  : TabBarView(
                      controller: _tabs,
                      children: esAdmin
                          ? [
                              _listaUnidades(),
                              _listaRutasAdmin(),
                              _listaChoferesAdmin(),
                              _listaAvisos()
                            ]
                          : [_listaUnidades(), _listaAvisos()],
                    ),
            ),
          ],
        ),
        floatingActionButton: FloatingActionButton.extended(
          onPressed: !esAdmin || _tabIndex == 3
              ? _crearAviso
              : _tabIndex == 0
                  ? _crearUnidad
                  : _tabIndex == 1
                      ? _crearRuta
                      : _crearChofer,
          icon: const Icon(Icons.add),
          label: Text(!esAdmin || _tabIndex == 3
              ? 'Nuevo aviso'
              : _tabIndex == 0
                  ? 'Agregar unidad'
                  : _tabIndex == 1
                      ? 'Agregar ruta'
                      : 'Agregar chofer'),
        ),
      ),
    );
  }

  Widget _listaUnidades() {
    if (_unidades.isEmpty) {
      return _estadoVacio(
          Icons.directions_bus_outlined, 'No hay unidades registradas.');
    }
    return RefreshIndicator(
      onRefresh: _recargar,
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 96),
        itemCount: _unidades.length,
        separatorBuilder: (_, __) => const SizedBox(height: 10),
        itemBuilder: (context, index) {
          final unidad = _unidades[index];
          final turnoLabel = unidad.horaSalida == null
              ? 'Sin horario'
              : 'Salida ${unidad.horaSalida}';
          final estadoColor = switch (unidad.estado) {
            'en_ruta' => AppTheme.verde,
            'retrasada' => AppTheme.rojo,
            'recorrido_finalizado' => AppTheme.grisTexto,
            _ => AppTheme.grisTexto,
          };
          return EntradaAnimada(
              index: index,
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 42,
                            height: 42,
                            decoration: BoxDecoration(
                              color: AppTheme.rojoClarito,
                              borderRadius: BorderRadius.circular(13),
                            ),
                            child: const Icon(Icons.directions_bus,
                                color: AppTheme.rojo),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(unidad.numeroEconomico,
                                    style: const TextStyle(
                                        fontWeight: FontWeight.w700,
                                        fontSize: 16)),
                                Text(
                                  unidad.rutaClave == null
                                      ? 'Sin ruta asignada'
                                      : 'Ruta ${unidad.rutaClave}${unidad.horaSalida == null || unidad.choferNombre == null ? '' : ' · $turnoLabel'}',
                                  style: const TextStyle(
                                      color: AppTheme.grisTexto, fontSize: 13),
                                ),
                                Text(
                                  'Placa ${unidad.placa ?? 'Sin placa'} · Serie ${unidad.numeroSerie ?? 'Sin dato'}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                      color: AppTheme.grisTexto, fontSize: 11),
                                ),
                              ],
                            ),
                          ),
                          if (widget.usuario.esAdministrador)
                            IconButton(
                              tooltip: 'Editar placa y serie',
                              onPressed: () =>
                                  _editarIdentificacionUnidad(unidad),
                              icon: const Icon(Icons.edit_outlined,
                                  color: AppTheme.rojo),
                            ),
                          if (unidad.esSimulada)
                            const _EtiquetaEstado(
                                texto: 'Simulada', color: AppTheme.grisTexto),
                        ],
                      ),
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          const Icon(Icons.person_outline,
                              size: 17, color: AppTheme.grisTexto),
                          const SizedBox(width: 7),
                          Expanded(
                            child: Text(
                              unidad.choferNombre ?? 'Sin chofer asignado',
                              style: const TextStyle(
                                  color: AppTheme.grisTexto, fontSize: 13),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          const Text('Estado',
                              style: TextStyle(fontWeight: FontWeight.w600)),
                          const Spacer(),
                          _EtiquetaEstado(
                            texto: unidad.estadoTexto,
                            color: estadoColor,
                          ),
                        ],
                      ),
                      const SizedBox(height: 5),
                      const Text(
                        'El estado se actualiza cuando el chofer inicia o finaliza su recorrido.',
                        style:
                            TextStyle(color: AppTheme.grisTexto, fontSize: 11),
                      ),
                    ],
                  ),
                ),
              ));
        },
      ),
    );
  }

  Widget _listaRutasAdmin() {
    if (_rutasAdmin.isEmpty)
      return _estadoVacio(Icons.alt_route, 'Aún no hay rutas registradas.');
    return RefreshIndicator(
      onRefresh: _recargar,
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 96),
        itemCount: _rutasAdmin.length,
        separatorBuilder: (_, __) => const SizedBox(height: 10),
        itemBuilder: (context, index) {
          final ruta = _rutasAdmin[index];
          final activa = (ruta['esta_activa'] as int) == 1;
          final rutaId = ruta['ruta_id'] as int;
          final unidadesRuta =
              _unidades.where((u) => u.rutaId == rutaId).toList();
          return EntradaAnimada(
              index: index,
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(children: [
                          Container(
                              width: 42,
                              height: 42,
                              decoration: BoxDecoration(
                                  color: AppTheme.rojoClarito,
                                  borderRadius: BorderRadius.circular(13)),
                              child: const Icon(Icons.alt_route,
                                  color: AppTheme.rojo)),
                          const SizedBox(width: 12),
                          Expanded(
                              child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                Text('${ruta['clave']} · ${ruta['nombre']}',
                                    style: const TextStyle(
                                        fontSize: 15,
                                        fontWeight: FontWeight.w700)),
                                Text(
                                    ruta['descripcion'] as String? ??
                                        'Sin descripción',
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                        color: AppTheme.grisTexto,
                                        fontSize: 12)),
                              ])),
                          _EtiquetaEstado(
                            texto: activa ? 'Activa' : 'Retirada',
                            color: activa ? AppTheme.verde : AppTheme.grisTexto,
                          ),
                        ]),
                        const SizedBox(height: 12),
                        Text(
                            '${ruta['total_paradas']} paradas · ${unidadesRuta.length} unidades asignadas',
                            style: const TextStyle(
                                color: AppTheme.grisTexto, fontSize: 13)),
                        const SizedBox(height: 8),
                        if (unidadesRuta.isEmpty)
                          const Padding(
                            padding: EdgeInsets.symmetric(vertical: 8),
                            child: Text('Aún no hay unidades en esta ruta.',
                                style: TextStyle(color: AppTheme.grisTexto)),
                          )
                        else
                          ...unidadesRuta.map((unidad) => Container(
                                margin: const EdgeInsets.only(bottom: 6),
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 10, vertical: 7),
                                decoration: BoxDecoration(
                                  color: Theme.of(context).colorScheme.surface,
                                  borderRadius: BorderRadius.circular(14),
                                ),
                                child: Row(children: [
                                  const Icon(Icons.directions_bus,
                                      color: AppTheme.rojo, size: 20),
                                  const SizedBox(width: 8),
                                  Expanded(
                                      child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(unidad.numeroEconomico,
                                          style: const TextStyle(
                                              fontWeight: FontWeight.w700)),
                                      Text(
                                        '${unidad.choferNombre ?? 'Sin chofer'} · ${unidad.horaSalida == null ? 'Sin horario' : 'Salida ${unidad.horaSalida}'}',
                                        style: const TextStyle(
                                            color: AppTheme.grisTexto,
                                            fontSize: 12),
                                      ),
                                      Text('Estado: ${unidad.estadoTexto}',
                                          style: const TextStyle(
                                              color: AppTheme.grisTexto,
                                              fontSize: 11)),
                                    ],
                                  )),
                                  IconButton(
                                    tooltip:
                                        'Editar unidad, chofer y hora de salida',
                                    onPressed: activa
                                        ? () => _asignarUnidadARuta(ruta,
                                            unidadInicialId: unidad.unidadId)
                                        : null,
                                    icon: const Icon(Icons.edit_outlined,
                                        color: AppTheme.rojo),
                                  ),
                                  IconButton(
                                    tooltip: 'Quitar unidad de la ruta',
                                    onPressed: activa
                                        ? () =>
                                            _retirarUnidadDeRuta(ruta, unidad)
                                        : null,
                                    icon: const Icon(Icons.link_off,
                                        color: AppTheme.grisTexto),
                                  ),
                                ]),
                              )),
                        if (activa)
                          Align(
                            alignment: Alignment.centerLeft,
                            child: TextButton.icon(
                              onPressed: () => _asignarUnidadARuta(ruta),
                              icon: const Icon(Icons.add),
                              label: const Text('Asignar unidad y chofer'),
                            ),
                          ),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            IconButton(
                              tooltip: 'Eliminar ruta',
                              onPressed: () => _eliminarRuta(ruta),
                              icon: const Icon(Icons.delete_outline,
                                  color: AppTheme.rojo),
                            ),
                            TextButton.icon(
                              onPressed: () => _cambiarEstadoRuta(ruta),
                              icon: Icon(activa
                                  ? Icons.pause_circle_outline
                                  : Icons.play_circle_outline),
                              label: Text(
                                  activa ? 'Retirar ruta' : 'Reactivar ruta'),
                            ),
                          ],
                        ),
                      ]),
                ),
              ));
        },
      ),
    );
  }

  Widget _listaChoferesAdmin() {
    if (_choferesAdmin.isEmpty)
      return _estadoVacio(
          Icons.people_outline, 'Aún no hay choferes registrados.');
    return RefreshIndicator(
      onRefresh: _recargar,
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 96),
        itemCount: _choferesAdmin.length,
        separatorBuilder: (_, __) => const SizedBox(height: 10),
        itemBuilder: (context, index) {
          final chofer = _choferesAdmin[index];
          final activo = (chofer['esta_activo'] as int) == 1;
          final unidad = chofer['unidad_asignada'] as String?;
          return EntradaAnimada(
              index: index,
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(children: [
                    CircleAvatar(
                      backgroundColor:
                          activo ? AppTheme.rojoClarito : AppTheme.borde,
                      child: Icon(Icons.person_outline,
                          color: activo ? AppTheme.rojo : AppTheme.grisTexto),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                          Text(chofer['nombre_completo'] as String,
                              style:
                                  const TextStyle(fontWeight: FontWeight.w700)),
                          Text(chofer['correo'] as String,
                              style: const TextStyle(
                                  color: AppTheme.grisTexto, fontSize: 12)),
                          Text(
                              unidad == null
                                  ? 'Sin unidad asignada'
                                  : 'Unidad $unidad',
                              style: const TextStyle(
                                  color: AppTheme.grisTexto, fontSize: 12)),
                        ])),
                    IconButton(
                      tooltip: activo ? 'Retirar chofer' : 'Reactivar chofer',
                      onPressed: () => _cambiarEstadoChofer(chofer),
                      icon: Icon(
                          activo
                              ? Icons.person_off_outlined
                              : Icons.person_add_alt_1,
                          color: activo ? AppTheme.rojo : AppTheme.verde),
                    ),
                  ]),
                ),
              ));
        },
      ),
    );
  }

  Widget _listaAvisos() {
    if (_avisos.isEmpty) {
      return _estadoVacio(Icons.campaign_outlined, 'Aún no hay avisos.');
    }
    return RefreshIndicator(
      onRefresh: _recargar,
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 96),
        itemCount: _avisos.length,
        separatorBuilder: (_, __) => const SizedBox(height: 10),
        itemBuilder: (context, index) {
          final aviso = _avisos[index];
          return EntradaAnimada(
              index: index,
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(aviso.titulo,
                                style: const TextStyle(
                                    fontWeight: FontWeight.w700, fontSize: 16)),
                          ),
                          _EtiquetaEstado(
                            texto: _situacion(aviso),
                            color: aviso.estaPublicado
                                ? AppTheme.verde
                                : AppTheme.grisTexto,
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(aviso.mensaje,
                          style: const TextStyle(color: AppTheme.grisTexto)),
                      const SizedBox(height: 10),
                      Text(
                        '${_tipo(aviso.tipo)} · ${_alcance(aviso)}',
                        style: const TextStyle(
                            fontSize: 12, color: AppTheme.grisTexto),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: () => _cambiarPublicacion(
                                  aviso, !aviso.estaPublicado),
                              icon: Icon(aviso.estaPublicado
                                  ? Icons.visibility_off
                                  : Icons.publish),
                              label: Text(aviso.estaPublicado
                                  ? 'Despublicar'
                                  : 'Publicar'),
                            ),
                          ),
                          const SizedBox(width: 10),
                          IconButton(
                            tooltip: 'Eliminar aviso',
                            onPressed: () => _eliminarAviso(aviso),
                            icon: const Icon(Icons.delete_outline,
                                color: AppTheme.rojo),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ));
        },
      ),
    );
  }

  Widget _estadoVacio(IconData icono, String texto) => RefreshIndicator(
        onRefresh: _recargar,
        child: ListView(
          children: [
            const SizedBox(height: 150),
            Icon(icono, size: 42, color: AppTheme.grisTexto),
            const SizedBox(height: 12),
            Center(
                child: Text(texto,
                    style: const TextStyle(color: AppTheme.grisTexto))),
          ],
        ),
      );

  String _situacion(AvisoPanelModel aviso) {
    if (aviso.situacion == 'visible') return 'Publicado';
    if (aviso.situacion == 'programado') return 'Programado';
    if (aviso.situacion == 'vencido') return 'Vencido';
    return 'Borrador';
  }

  String _tipo(String tipo) {
    switch (tipo) {
      case 'retraso':
        return 'Retraso';
      case 'horario':
        return 'Horario';
      case 'suspension':
        return 'Suspensión';
      default:
        return 'Incidencia';
    }
  }

  String _alcance(AvisoPanelModel aviso) {
    if (aviso.unidadId != null) return 'Unidad ${aviso.unidadId}';
    if (aviso.rutaId != null) return 'Ruta ${aviso.rutaId}';
    return 'Todas las rutas';
  }
}

class _EtiquetaEstado extends StatelessWidget {
  final String texto;
  final Color color;

  const _EtiquetaEstado({required this.texto, required this.color});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: color.withOpacity(.1),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(
          texto,
          style: TextStyle(
              color: color, fontSize: 11, fontWeight: FontWeight.w700),
        ),
      );
}

class _ParadaForm {
  _ParadaForm(
      {String? nombreInicial,
      double? latitudInicial,
      double? longitudInicial}) {
    nombre.text = nombreInicial ?? '';
    if (latitudInicial != null)
      latitud.text = latitudInicial.toStringAsFixed(6);
    if (longitudInicial != null)
      longitud.text = longitudInicial.toStringAsFixed(6);
  }

  final nombre = TextEditingController();
  final latitud = TextEditingController();
  final longitud = TextEditingController();

  Map<String, dynamic> toJson() => {
        'nombre': nombre.text.trim(),
        'latitud': double.tryParse(latitud.text.trim()),
        'longitud': double.tryParse(longitud.text.trim()),
      };

  void dispose() {
    nombre.dispose();
    latitud.dispose();
    longitud.dispose();
  }
}

class _DialogoNuevoChofer extends StatefulWidget {
  const _DialogoNuevoChofer();

  @override
  State<_DialogoNuevoChofer> createState() => _DialogoNuevoChoferState();
}

class _DialogoNuevoChoferState extends State<_DialogoNuevoChofer> {
  final _nombre = TextEditingController();
  final _correo = TextEditingController();
  final _contrasena = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _nombre.dispose();
    _correo.dispose();
    _contrasena.dispose();
    super.dispose();
  }

  void _guardar() {
    if (_nombre.text.trim().isEmpty ||
        !_correo.text.contains('@') ||
        _contrasena.text.length < 8) {
      setState(() => _error =
          'Completa el nombre, un correo válido y una contraseña de al menos 8 caracteres.');
      return;
    }
    _cerrarDialogoConTeclado(context, {
      'nombre': _nombre.text.trim(),
      'correo': _correo.text.trim(),
      'contrasena': _contrasena.text,
    });
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('Agregar chofer'),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(
                controller: _nombre,
                textCapitalization: TextCapitalization.words,
                decoration:
                    const InputDecoration(labelText: 'Nombre completo')),
            const SizedBox(height: 10),
            TextField(
                controller: _correo,
                keyboardType: TextInputType.emailAddress,
                decoration:
                    const InputDecoration(labelText: 'Correo electrónico')),
            const SizedBox(height: 10),
            TextField(
                controller: _contrasena,
                obscureText: true,
                decoration:
                    const InputDecoration(labelText: 'Contraseña inicial')),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(_error!, style: const TextStyle(color: AppTheme.rojo)),
            ],
          ]),
        ),
        actions: [
          TextButton(
              onPressed: () => _cerrarDialogoConTeclado(context),
              child: const Text('Cancelar')),
          FilledButton(onPressed: _guardar, child: const Text('Crear cuenta')),
        ],
      );
}

class _DialogoNuevaRuta extends StatefulWidget {
  const _DialogoNuevaRuta();

  @override
  State<_DialogoNuevaRuta> createState() => _DialogoNuevaRutaState();
}

class _DialogoNuevaRutaState extends State<_DialogoNuevaRuta> {
  static const _ubicacionPredeterminada = LatLng(25.7572, -102.9839);
  final MapController _mapController = MapController();
  final _clave = TextEditingController();
  final _nombre = TextEditingController();
  final _descripcion = TextEditingController();
  final List<_ParadaForm> _paradas = [];
  Future<void> _colaGeocodificacion = Future<void>.value();
  DateTime? _ultimaSolicitudGeocodificacion;
  LatLng _centroMapa = _ubicacionPredeterminada;
  bool _mapaListo = false;
  bool _obteniendoUbicacion = false;
  bool _ubicacionEnAjustesApp = false;
  bool _ubicacionEnAjustesSistema = false;
  String? _avisoUbicacion;
  String? _error;

  @override
  void initState() {
    super.initState();
  }

  Future<void> _centrarEnUbicacionActual() async {
    if (mounted) {
      setState(() {
        _obteniendoUbicacion = true;
        _avisoUbicacion = null;
        _ubicacionEnAjustesApp = false;
        _ubicacionEnAjustesSistema = false;
      });
    }
    try {
      var permiso = await Geolocator.checkPermission();
      if (permiso == LocationPermission.denied) {
        permiso = await Geolocator.requestPermission();
      }
      if (permiso == LocationPermission.deniedForever) {
        if (mounted) {
          setState(() {
            _avisoUbicacion =
                'El permiso está bloqueado. Activa Ubicación en los ajustes de NextStop.';
            _ubicacionEnAjustesApp = true;
          });
        }
        return;
      }
      if (permiso == LocationPermission.denied) {
        if (mounted) {
          setState(() => _avisoUbicacion =
              'Permite el acceso a tu ubicación para centrar el mapa.');
        }
        return;
      }
      if (!await Geolocator.isLocationServiceEnabled()) {
        if (mounted) {
          setState(() {
            _avisoUbicacion =
                'La ubicación del dispositivo está apagada. Actívala y vuelve a tocar el botón.';
            _ubicacionEnAjustesSistema = true;
          });
        }
        return;
      }
      final posicion = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.medium,
          timeLimit: Duration(seconds: 8),
        ),
      );
      final centro = LatLng(posicion.latitude, posicion.longitude);
      if (!mounted) return;
      setState(() => _centroMapa = centro);
      if (_mapaListo) _mapController.move(centro, 15);
    } catch (_) {
      if (mounted) {
        setState(() => _avisoUbicacion =
            'No se pudo obtener tu ubicación. Verifica los permisos y vuelve a intentarlo.');
      }
    } finally {
      if (mounted) setState(() => _obteniendoUbicacion = false);
    }
  }

  void _agregarParada(LatLng punto) {
    FocusScope.of(context).unfocus();
    final parada = _ParadaForm(
      nombreInicial: 'Buscando dirección…',
      latitudInicial: punto.latitude,
      longitudInicial: punto.longitude,
    );
    setState(() {
      _paradas.add(parada);
      _error = null;
    });
    _colaGeocodificacion = _colaGeocodificacion
        .then((_) => _nombrarParadaDesdeCoordenadas(parada))
        .catchError((Object _) {});
  }

  Future<void> _nombrarParadaDesdeCoordenadas(_ParadaForm parada) async {
    if (!mounted || !_paradas.contains(parada)) return;
    final ultima = _ultimaSolicitudGeocodificacion;
    if (ultima != null) {
      final espera =
          const Duration(seconds: 1) - DateTime.now().difference(ultima);
      if (espera > Duration.zero) await Future<void>.delayed(espera);
    }
    _ultimaSolicitudGeocodificacion = DateTime.now();

    String? nombreSugerido;
    try {
      final respuesta = await http
          .get(
            Uri.https('nominatim.openstreetmap.org', '/reverse', {
              'lat': parada.latitud.text,
              'lon': parada.longitud.text,
              'format': 'jsonv2',
              'addressdetails': '1',
            }),
            headers: const {
              'User-Agent': 'NextStop/1.0 (route stop naming)',
              'Accept-Language': 'es-MX,es',
            },
          )
          .timeout(const Duration(seconds: 6));
      if (respuesta.statusCode == 200) {
        final datos = jsonDecode(respuesta.body) as Map<String, dynamic>;
        final direccion = datos['address'];
        final address = direccion is Map<String, dynamic>
            ? direccion
            : <String, dynamic>{};
        String? elegir(List<String> campos) {
          for (final campo in campos) {
            final valor = address[campo]?.toString().trim();
            if (valor != null && valor.isNotEmpty) return valor;
          }
          return null;
        }

        final nombreOsm = datos['name']?.toString().trim();
        final lugar = nombreOsm != null && nombreOsm.isNotEmpty
            ? nombreOsm
            : elegir([
                'amenity',
                'shop',
                'tourism',
                'leisure',
                'office',
                'road',
                'pedestrian',
                'footway',
                'residential',
                'path',
              ]);
        final zona = elegir([
          'neighbourhood',
          'suburb',
          'quarter',
          'village',
          'town',
          'city',
          'municipality',
        ]);
        final nombreCompleto = lugar != null && zona != null &&
                lugar.toLowerCase() != zona.toLowerCase()
            ? '$lugar, $zona'
            : lugar ?? zona;
        final nombreDireccion = datos['display_name']?.toString().trim();
        nombreSugerido = nombreCompleto ??
            (nombreDireccion == null || nombreDireccion.isEmpty
                ? null
                : nombreDireccion.split(',').take(2).join(',').trim());
      }
    } catch (_) {
      // Si no responde el servicio de direcciones, dejamos un nombre editable.
    }

    if (!mounted || !_paradas.contains(parada)) return;
    if (parada.nombre.text != 'Buscando dirección…') return;
    final indice = _paradas.indexOf(parada) + 1;
    final nombre = nombreSugerido?.isNotEmpty == true
        ? nombreSugerido!
        : 'Parada $indice';
    parada.nombre.value = TextEditingValue(
      text: nombre,
      selection: TextSelection.collapsed(offset: nombre.length),
    );
    setState(() {});
  }

  void _quitarParada(_ParadaForm parada) {
    setState(() => _paradas.remove(parada));
    WidgetsBinding.instance.addPostFrameCallback((_) => parada.dispose());
  }

  @override
  void dispose() {
    _clave.dispose();
    _nombre.dispose();
    _descripcion.dispose();
    for (final parada in _paradas) {
      parada.dispose();
    }
    super.dispose();
  }

  void _guardar() {
    final puntos = _paradas.asMap().entries.map((entrada) {
      final punto = entrada.value.toJson();
      if (punto['nombre'] == 'Buscando dirección…') {
        punto['nombre'] = 'Parada ${entrada.key + 1}';
      }
      return punto;
    }).toList();
    final validos = puntos.every((p) {
      final latitud = p['latitud'] as double?;
      final longitud = p['longitud'] as double?;
      return p['nombre']!.isNotEmpty &&
          latitud != null &&
          longitud != null &&
          latitud.isFinite &&
          longitud.isFinite &&
          latitud >= -90 &&
          latitud <= 90 &&
          longitud >= -180 &&
          longitud <= 180;
    });
    if (_clave.text.trim().isEmpty ||
        _nombre.text.trim().isEmpty ||
        _paradas.length < 2 ||
        !validos) {
      setState(() => _error =
          'Completa clave, nombre y marca al menos dos paradas en el mapa.');
      return;
    }
    _cerrarDialogoConTeclado(context, {
      'clave': _clave.text.trim().toUpperCase(),
      'nombre': _nombre.text.trim(),
      'descripcion': _descripcion.text.trim(),
      'paradas': puntos,
    });
  }

  Widget _mapaParadas() {
    final colorRuta = Theme.of(context).colorScheme.primary;
    final puntos = _paradas
        .map((parada) => LatLng(
              double.tryParse(parada.latitud.text) ?? 0,
              double.tryParse(parada.longitud.text) ?? 0,
            ))
        .toList();
    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: Stack(children: [
        FlutterMap(
          options: MapOptions(
            initialCenter: _centroMapa,
            initialZoom: 15,
            onMapReady: () {
              _mapaListo = true;
              _mapController.move(_centroMapa, 15);
            },
            onTap: (_, punto) => _agregarParada(punto),
          ),
          mapController: _mapController,
          children: [
            TileLayer(
              urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
              userAgentPackageName: 'com.nextstop.nextstop',
            ),
            if (puntos.length > 1)
              PolylineLayer(polylines: [
                Polyline(points: puntos, color: colorRuta, strokeWidth: 4),
              ]),
            MarkerLayer(markers: [
              for (var i = 0; i < puntos.length; i++)
                Marker(
                  point: puntos[i],
                  width: 38,
                  height: 44,
                  child: Column(children: [
                    Container(
                      width: 30,
                      height: 30,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: colorRuta,
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white, width: 2),
                        boxShadow: const [
                          BoxShadow(color: Colors.black26, blurRadius: 4)
                        ],
                      ),
                      child: Text('${i + 1}',
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w800,
                            fontSize: 13,
                          )),
                    ),
                    Icon(Icons.arrow_drop_down, size: 14, color: colorRuta),
                  ]),
                ),
            ]),
          ],
        ),
        Positioned(
          left: 8,
          top: 8,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color:
                  Theme.of(context).colorScheme.surface.withValues(alpha: .94),
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Padding(
              padding: EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              child: Text('Toca el mapa para añadir una parada',
                  style: TextStyle(fontSize: 11)),
            ),
          ),
        ),
        Positioned(
          right: 8,
          top: 8,
          child: IconButton.filled(
            tooltip: 'Centrar en mi ubicación',
            onPressed: _obteniendoUbicacion ? null : _centrarEnUbicacionActual,
            icon: _obteniendoUbicacion
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.my_location),
            style: IconButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.surface,
              foregroundColor: Theme.of(context).colorScheme.primary,
            ),
          ),
        ),
        const Positioned(
          right: 5,
          bottom: 3,
          child: DecoratedBox(
            decoration: BoxDecoration(
                color: Colors.white70,
                borderRadius: BorderRadius.all(Radius.circular(4))),
            child: Padding(
                padding: EdgeInsets.symmetric(horizontal: 4),
                child: Text('© OpenStreetMap', style: TextStyle(fontSize: 9))),
          ),
        ),
      ]),
    );
  }

  Widget _listaParadas() => ListView.separated(
        shrinkWrap: true,
        itemCount: _paradas.length,
        separatorBuilder: (_, __) => const SizedBox(height: 6),
        itemBuilder: (context, index) {
          final parada = _paradas[index];
          return Row(children: [
            CircleAvatar(
              radius: 13,
              backgroundColor: AppTheme.rojoClarito,
              child: Text('${index + 1}',
                  style: const TextStyle(
                      color: AppTheme.rojo,
                      fontSize: 12,
                      fontWeight: FontWeight.w700)),
            ),
            const SizedBox(width: 8),
            Expanded(
                child: TextField(
              controller: parada.nombre,
              decoration: InputDecoration(
                labelText: 'Nombre de parada ${index + 1}',
                isDense: true,
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
              ),
            )),
            IconButton(
              tooltip: 'Quitar parada',
              onPressed: () => _quitarParada(parada),
              icon: const Icon(Icons.close, size: 19),
            ),
          ]);
        },
      );

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('Agregar ruta'),
        content: SizedBox(
          width: 460,
          height: MediaQuery.sizeOf(context).height * .68,
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            TextField(
                controller: _clave,
                textCapitalization: TextCapitalization.characters,
                decoration: const InputDecoration(
                    labelText: 'Clave (ej. R4)', isDense: true)),
            const SizedBox(height: 7),
            TextField(
                controller: _nombre,
                decoration: const InputDecoration(
                    labelText: 'Nombre de la ruta', isDense: true)),
            const SizedBox(height: 7),
            TextField(
                controller: _descripcion,
                decoration: const InputDecoration(
                    labelText: 'Descripción (opcional)', isDense: true)),
            const SizedBox(height: 10),
            SizedBox(height: 230, child: _mapaParadas()),
            if (_avisoUbicacion != null)
              Row(
                children: [
                  Expanded(
                    child: Text(_avisoUbicacion!,
                        style: const TextStyle(
                            color: AppTheme.grisTexto, fontSize: 11)),
                  ),
                  if (_ubicacionEnAjustesApp || _ubicacionEnAjustesSistema)
                    TextButton(
                      onPressed: () => _ubicacionEnAjustesApp
                          ? Geolocator.openAppSettings()
                          : Geolocator.openLocationSettings(),
                      child: const Text('Ajustes'),
                    ),
                ],
              ),
            const SizedBox(height: 8),
            Row(children: [
              Expanded(
                  child: Text('Paradas en orden · ${_paradas.length}',
                      style: const TextStyle(fontWeight: FontWeight.w700))),
              if (_paradas.isNotEmpty)
                TextButton.icon(
                  onPressed: () => _quitarParada(_paradas.last),
                  icon: const Icon(Icons.undo, size: 18),
                  label: const Text('Deshacer'),
                ),
            ]),
            if (_paradas.isNotEmpty)
              const Padding(
                padding: EdgeInsets.only(bottom: 5),
                child: Text(
                  'Sugerimos el nombre del lugar desde el mapa; puedes editarlo.',
                  style: TextStyle(color: AppTheme.grisTexto, fontSize: 11),
                ),
              ),
            Expanded(
                child: _paradas.isEmpty
                    ? const Center(
                        child: Text(
                            'Aún no hay paradas. Toca el mapa en orden.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                                color: AppTheme.grisTexto, fontSize: 13)))
                    : _listaParadas()),
            if (_error != null)
              Padding(
                  padding: const EdgeInsets.only(top: 5),
                  child: Text(_error!,
                      style:
                          const TextStyle(color: AppTheme.rojo, fontSize: 12))),
          ]),
        ),
        actions: [
          TextButton(
              onPressed: () => _cerrarDialogoConTeclado(context),
              child: const Text('Cancelar')),
          FilledButton(onPressed: _guardar, child: const Text('Crear ruta')),
        ],
      );
}

class _DialogoNuevoAviso extends StatefulWidget {
  const _DialogoNuevoAviso();

  @override
  State<_DialogoNuevoAviso> createState() => _DialogoNuevoAvisoState();
}

class _DialogoNuevoAvisoState extends State<_DialogoNuevoAviso> {
  final _titulo = TextEditingController();
  final _mensaje = TextEditingController();
  String _tipo = 'incidencia';
  String? _error;

  @override
  void dispose() {
    _titulo.dispose();
    _mensaje.dispose();
    super.dispose();
  }

  void _guardar() {
    if (_titulo.text.trim().isEmpty || _mensaje.text.trim().isEmpty) {
      setState(() => _error = 'Escribe un título y un mensaje.');
      return;
    }
    _cerrarDialogoConTeclado(context, {
      'tipo': _tipo,
      'titulo': _titulo.text.trim(),
      'mensaje': _mensaje.text.trim(),
    });
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('Nuevo aviso'),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            DropdownButtonFormField<String>(
              value: _tipo,
              decoration: const InputDecoration(labelText: 'Tipo de aviso'),
              items: const [
                DropdownMenuItem(value: 'retraso', child: Text('Retraso')),
                DropdownMenuItem(
                    value: 'horario', child: Text('Cambio de horario')),
                DropdownMenuItem(
                    value: 'suspension', child: Text('Cambio o suspensión')),
                DropdownMenuItem(
                    value: 'incidencia', child: Text('Incidencia')),
              ],
              onChanged: (value) {
                if (value != null) setState(() => _tipo = value);
              },
            ),
            const SizedBox(height: 12),
            TextField(
                controller: _titulo,
                maxLength: 80,
                decoration: const InputDecoration(labelText: 'Título')),
            const SizedBox(height: 8),
            TextField(
                controller: _mensaje,
                minLines: 2,
                maxLines: 4,
                maxLength: 500,
                decoration: const InputDecoration(labelText: 'Mensaje')),
            const SizedBox(height: 4),
            const Align(
                alignment: Alignment.centerLeft,
                child: Text(
                    'Se guardará como borrador. Publícalo para que lo vean los pasajeros.',
                    style: TextStyle(fontSize: 12, color: AppTheme.grisTexto))),
            if (_error != null)
              Align(
                  alignment: Alignment.centerLeft,
                  child: Text(_error!,
                      style: const TextStyle(color: AppTheme.rojo))),
          ]),
        ),
        actions: [
          TextButton(
              onPressed: () => _cerrarDialogoConTeclado(context),
              child: const Text('Cancelar')),
          FilledButton(
              onPressed: _guardar, child: const Text('Guardar borrador')),
        ],
      );
}

class _DatosNuevaUnidad {
  final String numero;
  final String placa;
  final String numeroSerie;

  const _DatosNuevaUnidad(
      {required this.numero, required this.placa, required this.numeroSerie});
}

class _DatosAsignacionRuta {
  final int unidadId;
  final int? choferId;
  final String? horaSalida;
  const _DatosAsignacionRuta(
      {required this.unidadId,
      required this.choferId,
      required this.horaSalida});
}

class _DialogoAsignacionRuta extends StatefulWidget {
  final String rutaNombre;
  final int? unidadInicialId;
  final List<UnidadPanelModel> unidades;
  final List<UnidadPanelModel> unidadesRuta;
  final List<Map<String, dynamic>> choferes;

  const _DialogoAsignacionRuta({
    required this.rutaNombre,
    required this.unidades,
    required this.unidadesRuta,
    required this.choferes,
    this.unidadInicialId,
  });

  @override
  State<_DialogoAsignacionRuta> createState() => _DialogoAsignacionRutaState();
}

class _DialogoAsignacionRutaState extends State<_DialogoAsignacionRuta> {
  late int _unidadId;
  int _choferId = 0;
  TimeOfDay _horaSalida = const TimeOfDay(hour: 6, minute: 0);
  String? _errorHorario;

  @override
  void initState() {
    super.initState();
    _unidadId = widget.unidades.any((u) => u.unidadId == widget.unidadInicialId)
        ? widget.unidadInicialId!
        : widget.unidades.first.unidadId;
    _cargarAsignacionActual();
  }

  void _cargarAsignacionActual() {
    final unidad = widget.unidades.firstWhere((u) => u.unidadId == _unidadId);
    final horaActual = unidad.horaSalida?.split(':');
    if (horaActual != null && horaActual.length == 2) {
      _horaSalida = TimeOfDay(
        hour: int.tryParse(horaActual[0]) ?? 6,
        minute: int.tryParse(horaActual[1]) ?? 0,
      );
    } else {
      _horaSalida = const TimeOfDay(hour: 6, minute: 0);
    }
    final choferActual = widget.choferes
        .where(
          (c) => c['unidad_asignada_id'] == _unidadId,
        )
        .firstOrNull;
    _choferId = choferActual?['usuario_id'] as int? ?? 0;
  }

  void _guardar() {
    final horaSalida =
        '${_horaSalida.hour.toString().padLeft(2, '0')}:${_horaSalida.minute.toString().padLeft(2, '0')}';
    if (_choferId != 0) {
      final minutosSolicitados = _horaSalida.hour * 60 + _horaSalida.minute;
      for (final unidad in widget.unidadesRuta) {
        if (unidad.unidadId == _unidadId || unidad.choferNombre == null) {
          continue;
        }
        final hora = unidad.horaSalida?.split(':');
        if (hora == null || hora.length != 2) continue;
        final minutosExistentes =
            (int.tryParse(hora[0]) ?? 0) * 60 + (int.tryParse(hora[1]) ?? 0);
        final diferencia = (minutosSolicitados - minutosExistentes).abs();
        if (diferencia < 31 || 1440 - diferencia < 31) {
          setState(() => _errorHorario =
              'Deja al menos 31 minutos entre salidas. ${unidad.numeroEconomico} sale a las ${unidad.horaSalida}.');
          return;
        }
      }
    }
    _cerrarDialogoConTeclado(
      context,
      _DatosAsignacionRuta(
        unidadId: _unidadId,
        choferId: _choferId == 0 ? null : _choferId,
        horaSalida: _choferId == 0 ? null : horaSalida,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final choferesDisponibles = widget.choferes
        .where((c) =>
            c['unidad_asignada_id'] == null ||
            c['unidad_asignada_id'] == _unidadId)
        .toList();
    return AlertDialog(
      title: Text('Asignar a ${widget.rutaNombre}'),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        DropdownButtonFormField<int>(
          value: _unidadId,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Unidad'),
          items: widget.unidades
              .map((u) => DropdownMenuItem<int>(
                    value: u.unidadId,
                    child: Text(u.numeroEconomico,
                        overflow: TextOverflow.ellipsis),
                  ))
              .toList(),
          onChanged: (value) {
            if (value == null) return;
            setState(() {
              _unidadId = value;
              _errorHorario = null;
              _cargarAsignacionActual();
            });
          },
        ),
        const SizedBox(height: 10),
        DropdownButtonFormField<int>(
          value: _choferId,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Chofer'),
          items: [
            const DropdownMenuItem(value: 0, child: Text('Sin chofer')),
            ...choferesDisponibles.map((c) => DropdownMenuItem<int>(
                  value: c['usuario_id'] as int,
                  child: Text(c['nombre_completo'] as String,
                      overflow: TextOverflow.ellipsis),
                )),
          ],
          onChanged: (value) => setState(() {
            _choferId = value ?? 0;
            _errorHorario = null;
          }),
        ),
        if (_choferId != 0) ...[
          const SizedBox(height: 10),
          InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () async {
              final seleccionada = await showTimePicker(
                context: context,
                initialTime: _horaSalida,
                helpText: 'Hora de salida de esta unidad',
              );
              if (seleccionada != null) {
                setState(() {
                  _horaSalida = seleccionada;
                  _errorHorario = null;
                });
              }
            },
            child: InputDecorator(
              decoration: const InputDecoration(labelText: 'Hora de salida'),
              child: Row(children: [
                const Icon(Icons.schedule, size: 20),
                const SizedBox(width: 10),
                Text(_horaSalida.format(context)),
                const Spacer(),
                const Icon(Icons.edit_outlined, size: 18),
              ]),
            ),
          ),
        ],
        if (_errorHorario != null)
          Align(
            alignment: Alignment.centerLeft,
            child: Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(_errorHorario!,
                  style: const TextStyle(color: AppTheme.rojo, fontSize: 12)),
            ),
          ),
        const SizedBox(height: 8),
        const Text('Deja al menos 31 minutos entre salidas de esta ruta.',
            style: TextStyle(color: AppTheme.grisTexto, fontSize: 12)),
      ]),
      actions: [
        TextButton(
            onPressed: () => _cerrarDialogoConTeclado(context),
            child: const Text('Cancelar')),
        FilledButton(
            onPressed: _guardar, child: const Text('Guardar asignación')),
      ],
    );
  }
}

class _DialogoNuevaUnidad extends StatefulWidget {
  const _DialogoNuevaUnidad();

  @override
  State<_DialogoNuevaUnidad> createState() => _DialogoNuevaUnidadState();
}

class _DialogoNuevaUnidadState extends State<_DialogoNuevaUnidad> {
  final _numero = TextEditingController();
  final _placa = TextEditingController();
  final _numeroSerie = TextEditingController();

  @override
  void dispose() {
    _numero.dispose();
    _placa.dispose();
    _numeroSerie.dispose();
    super.dispose();
  }

  void _cancelar() {
    _cerrarDialogoConTeclado(context);
  }

  void _guardar() {
    final numero = _numero.text.trim();
    final placa = _placa.text.trim();
    final numeroSerie = _numeroSerie.text.trim();
    if (numero.isEmpty || placa.isEmpty || numeroSerie.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text(
                'Completa el número económico, la placa y el número de serie.')),
      );
      return;
    }
    _cerrarDialogoConTeclado(
        context,
        _DatosNuevaUnidad(
          numero: numero,
          placa: placa,
          numeroSerie: numeroSerie,
        ));
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('Agregar unidad'),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(
              controller: _numero,
              textCapitalization: TextCapitalization.characters,
              decoration: const InputDecoration(
                  labelText: 'Número económico (ej. U-07)'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _placa,
              textCapitalization: TextCapitalization.characters,
              maxLength: 10,
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[A-Za-z0-9-]')),
              ],
              decoration: const InputDecoration(
                labelText: 'Placa',
                helperText: 'Hasta 10 caracteres: letras, números y guion',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _numeroSerie,
              textCapitalization: TextCapitalization.characters,
              maxLength: 17,
              inputFormatters: [
                FilteringTextInputFormatter.allow(
                  RegExp(r'[A-HJ-NPR-Z0-9a-hj-npr-z]'),
                ),
              ],
              decoration:
                  const InputDecoration(
                labelText: 'Número de serie / VIN',
                helperText: 'Máximo 17 caracteres; VIN sin I, O ni Q',
              ),
            ),
            const SizedBox(height: 12),
            const Text(
              'Después podrás asignar esta unidad a una ruta desde la pestaña Rutas.',
              style: TextStyle(color: AppTheme.grisTexto, fontSize: 12),
            ),
          ]),
        ),
        actions: [
          TextButton(onPressed: _cancelar, child: const Text('Cancelar')),
          FilledButton(onPressed: _guardar, child: const Text('Crear unidad')),
        ],
      );
}

class _DatosIdentificacionUnidad {
  final String numeroEconomico;
  final String placa;
  final String numeroSerie;
  const _DatosIdentificacionUnidad(
      this.numeroEconomico, this.placa, this.numeroSerie);
}

class _DialogoIdentificacionUnidad extends StatefulWidget {
  final UnidadPanelModel unidad;
  const _DialogoIdentificacionUnidad({required this.unidad});
  @override
  State<_DialogoIdentificacionUnidad> createState() =>
      _DialogoIdentificacionUnidadState();
}

class _DialogoIdentificacionUnidadState
    extends State<_DialogoIdentificacionUnidad> {
  late final TextEditingController _numeroEconomico;
  late final TextEditingController _placa;
  late final TextEditingController _serie;

  @override
  void initState() {
    super.initState();
    _numeroEconomico =
        TextEditingController(text: widget.unidad.numeroEconomico);
    _placa = TextEditingController(text: widget.unidad.placa ?? '');
    _serie = TextEditingController(text: widget.unidad.numeroSerie ?? '');
  }

  @override
  void dispose() {
    _numeroEconomico.dispose();
    _placa.dispose();
    _serie.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text('Identificación ${widget.unidad.numeroEconomico}'),
        content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(
              controller: _numeroEconomico,
              textCapitalization: TextCapitalization.characters,
              decoration: const InputDecoration(labelText: 'Número económico')),
          const SizedBox(height: 12),
          TextField(
              controller: _placa,
              textCapitalization: TextCapitalization.characters,
              maxLength: 10,
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[A-Za-z0-9-]')),
              ],
              decoration: const InputDecoration(
                labelText: 'Placa',
                helperText: 'Hasta 10 caracteres: letras, números y guion',
              )),
          const SizedBox(height: 12),
          TextField(
              controller: _serie,
              textCapitalization: TextCapitalization.characters,
              maxLength: 17,
              inputFormatters: [
                FilteringTextInputFormatter.allow(
                  RegExp(r'[A-HJ-NPR-Z0-9a-hj-npr-z]'),
                ),
              ],
              decoration: const InputDecoration(
                labelText: 'Número de serie / VIN',
                helperText: 'Máximo 17 caracteres; VIN sin I, O ni Q',
              )),
        ])),
        actions: [
          TextButton(
              onPressed: () => _cerrarDialogoConTeclado(context),
              child: const Text('Cancelar')),
          FilledButton(
              onPressed: () {
                if (_numeroEconomico.text.trim().isEmpty ||
                    _placa.text.trim().isEmpty ||
                    _serie.text.trim().isEmpty) {
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                      content: Text(
                          'Completa el número económico, la placa y el número de serie.')));
                  return;
                }
                _cerrarDialogoConTeclado(
                    context,
                    _DatosIdentificacionUnidad(
                        _numeroEconomico.text.trim().toUpperCase(),
                        _placa.text.trim(),
                        _serie.text.trim()));
              },
              child: const Text('Guardar')),
        ],
      );
}

void _cerrarDialogoConTeclado(BuildContext dialogContext, [Object? resultado]) {
  FocusScope.of(dialogContext).unfocus();
  final route = ModalRoute.of(dialogContext);
  WidgetsBinding.instance.addPostFrameCallback((_) {
    if (dialogContext.mounted && route?.isCurrent == true) {
      Navigator.of(dialogContext).pop(resultado);
    }
  });
}
