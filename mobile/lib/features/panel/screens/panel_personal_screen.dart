import 'package:flutter/material.dart';
import '../../../core/models/aviso_panel_model.dart';
import '../../../core/models/chofer_panel_model.dart';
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
  final Set<int> _unidadesActualizando = {};
  int _tabIndex = 0;
  bool _cargando = true;
  bool _modoOscuro = false;
  String? _error;
  late TabController _tabs;

  static const _estados = <String, String>{
    'en_ruta': 'En ruta',
    'retrasada': 'Retrasada',
    'fuera_de_servicio': 'Fuera de servicio',
    'recorrido_finalizado': 'Recorrido finalizado',
  };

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

  Future<void> _cambiarEstado(UnidadPanelModel unidad, String estado) async {
    setState(() => _unidadesActualizando.add(unidad.unidadId));
    try {
      await _api.cambiarEstadoUnidadPanel(
        widget.usuario.token,
        unidad.unidadId,
        estado,
      );
      await _recargar();
      _mensaje('Estado de ${unidad.numeroEconomico} actualizado.');
    } on ApiException catch (e) {
      _mensaje(e.mensaje);
    } catch (_) {
      _mensaje('No se pudo actualizar la unidad.');
    } finally {
      if (mounted) setState(() => _unidadesActualizando.remove(unidad.unidadId));
    }
  }

  Future<void> _asignarChofer(UnidadPanelModel unidad) async {
    try {
      final choferes = await _api.listarChoferesPanel(widget.usuario.token);
      if (!mounted) return;
      final disponibles = choferes.where((chofer) =>
          chofer.unidadAsignadaId == null || chofer.unidadAsignadaId == unidad.unidadId).toList();
      if (disponibles.isEmpty) {
        _mensaje('No hay choferes disponibles.');
        return;
      }

      var seleccionado = choferes
          .where((chofer) => chofer.unidadAsignadaId == unidad.unidadId)
          .map((chofer) => chofer.usuarioId)
          .firstOrNull ?? 0;
      final seleccion = await showDialog<int>(
        context: context,
        builder: (dialogContext) => StatefulBuilder(
          builder: (context, setDialogState) => AlertDialog(
            title: Text('Chofer para ${unidad.numeroEconomico}'),
            content: DropdownButtonFormField<int>(
              value: seleccionado,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Chofer disponible'),
              items: [
                const DropdownMenuItem<int>(value: 0, child: Text('Sin chofer')),
                ...disponibles.map((chofer) => DropdownMenuItem<int>(
                      value: chofer.usuarioId,
                      child: Text(chofer.nombreCompleto, overflow: TextOverflow.ellipsis),
                    )),
              ],
              onChanged: (value) {
                if (value != null) setDialogState(() => seleccionado = value);
              },
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: const Text('Cancelar'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(dialogContext, seleccionado),
                child: const Text('Guardar'),
              ),
            ],
          ),
        ),
      );
      if (!mounted || seleccion == null) return;
      final int? choferId = seleccion == 0 ? null : seleccion;
      await _api.asignarChoferUnidadPanel(widget.usuario.token, unidad.unidadId, choferId);
      await _recargar();
      _mensaje(choferId == null
          ? 'Chofer retirado de ${unidad.numeroEconomico}.'
          : 'Chofer asignado a ${unidad.numeroEconomico}.');
    } on ApiException catch (e) {
      _mensaje(e.mensaje);
    } catch (_) {
      _mensaje('No se pudo asignar el chofer.');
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
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, true),
              child: Text(activo ? 'Retirar' : 'Reactivar')),
        ],
      ),
    );
    if (confirmar != true) return;
    try {
      await _api.cambiarActivacionUsuarioAdmin(
        widget.usuario.token, chofer['usuario_id'] as int, !activo,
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
      _mensaje('Ruta creada con ${ (datos['paradas'] as List).length } paradas.');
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
        title: Text(activa ? 'Retirar ruta ${ruta['clave']}' : 'Activar ruta ${ruta['clave']}'),
        content: Text(activa
            ? 'La ruta dejará de aparecer a los pasajeros. Se conserva en el historial. No se puede retirar mientras tenga camiones en recorrido.'
            : 'La ruta volverá a estar disponible para los pasajeros.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, true),
              child: Text(activa ? 'Retirar ruta' : 'Activar')),
        ],
      ),
    );
    if (confirmar != true) return;
    try {
      await _api.cambiarEstadoRutaAdmin(widget.usuario.token, ruta['ruta_id'] as int, !activa);
      await _recargar();
      _mensaje(activa ? 'Ruta retirada.' : 'Ruta activada.');
    } on ApiException catch (e) {
      _mensaje(e.mensaje);
    } catch (_) {
      _mensaje('No se pudo cambiar el estado de la ruta.');
    }
  }

  Future<void> _crearUnidad() async {
    final rutasActivas = _rutasAdmin.where((r) => (r['esta_activa'] as int) == 1).toList();
    final choferesDisponibles = _choferesAdmin.where((u) =>
        (u['esta_activo'] as int) == 1 && u['unidad_asignada_id'] == null).toList();
    final datos = await showDialog<_DatosNuevaUnidad>(
      context: context,
      builder: (_) => _DialogoNuevaUnidad(
        rutas: rutasActivas,
        choferes: choferesDisponibles,
      ),
    );
    if (datos == null) return;
    try {
      await _api.crearUnidadAdmin(
        token: widget.usuario.token,
        numero: datos.numero,
        rutaId: datos.rutaId,
        choferId: datos.choferId,
      );
      await _recargar();
      _mensaje('Unidad creada.');
    } on ApiException catch (e) {
      _mensaje(e.mensaje);
    } catch (_) {
      _mensaje('No se pudo crear la unidad.');
    }
  }

  Future<void> _cambiarRutaUnidad(UnidadPanelModel unidad) async {
    final opciones = _rutasAdmin.where((r) =>
        (r['esta_activa'] as int) == 1 || r['ruta_id'] == unidad.rutaId).toList();
    var seleccionada = unidad.rutaId ?? 0;
    final id = await showDialog<int>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text('Ruta para ${unidad.numeroEconomico}'),
          content: DropdownButtonFormField<int>(
            value: seleccionada, isExpanded: true,
            decoration: const InputDecoration(labelText: 'Ruta'),
            items: [const DropdownMenuItem(value: 0, child: Text('Sin ruta')), ...opciones.map((r) => DropdownMenuItem<int>(
              value: r['ruta_id'] as int, child: Text('${r['clave']} · ${r['nombre']}', overflow: TextOverflow.ellipsis)))],
            onChanged: (v) { if (v != null) setDialogState(() => seleccionada = v); },
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Cancelar')),
            FilledButton(onPressed: () => Navigator.pop(dialogContext, seleccionada), child: const Text('Guardar')),
          ],
        ),
      ),
    );
    if (id == null) return;
    try {
      await _api.cambiarRutaUnidadAdmin(widget.usuario.token, unidad.unidadId, id == 0 ? null : id);
      await _recargar();
      _mensaje('Ruta de ${unidad.numeroEconomico} actualizada.');
    } on ApiException catch (e) {
      _mensaje(e.mensaje);
    } catch (_) {
      _mensaje('No se pudo actualizar la ruta.');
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
      await _api.publicarAvisoPanel(widget.usuario.token, aviso.avisoId, publicar);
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
            nombreUsuario: widget.usuario.nombreCompleto,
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
                                Tab(icon: Icon(Icons.directions_bus_outlined), text: 'Unidades'),
                                Tab(icon: Icon(Icons.alt_route), text: 'Rutas'),
                                Tab(icon: Icon(Icons.people_outline), text: 'Choferes'),
                                Tab(icon: Icon(Icons.campaign_outlined), text: 'Avisos'),
                              ]
                            : const [
                                Tab(icon: Icon(Icons.directions_bus_outlined), text: 'Unidades'),
                                Tab(icon: Icon(Icons.campaign_outlined), text: 'Avisos'),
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
                    TextButton(onPressed: _recargar, child: const Text('Reintentar')),
                  ],
                ),
              Expanded(
                child: _cargando && _unidades.isEmpty && _avisos.isEmpty && _rutasAdmin.isEmpty && _choferesAdmin.isEmpty
                    ? const Center(child: CircularProgressIndicator(color: AppTheme.rojo))
                    : TabBarView(
                        controller: _tabs,
                        children: esAdmin
                            ? [_listaUnidades(), _listaRutasAdmin(), _listaChoferesAdmin(), _listaAvisos()]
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
      return _estadoVacio(Icons.directions_bus_outlined, 'No hay unidades registradas.');
    }
    return RefreshIndicator(
      onRefresh: _recargar,
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 96),
        itemCount: _unidades.length,
        separatorBuilder: (_, __) => const SizedBox(height: 10),
        itemBuilder: (context, index) {
          final unidad = _unidades[index];
          final actualizando = _unidadesActualizando.contains(unidad.unidadId);
          return EntradaAnimada(index: index, child: Card(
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
                        child: const Icon(Icons.directions_bus, color: AppTheme.rojo),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(unidad.numeroEconomico,
                                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                            Text(
                              unidad.rutaClave == null
                                  ? 'Sin ruta asignada'
                                  : 'Ruta ${unidad.rutaClave}',
                              style: const TextStyle(color: AppTheme.grisTexto, fontSize: 13),
                            ),
                          ],
                        ),
                      ),
                      if (widget.usuario.esAdministrador)
                        IconButton(
                          tooltip: 'Cambiar ruta',
                          onPressed: () => _cambiarRutaUnidad(unidad),
                          icon: const Icon(Icons.alt_route, color: AppTheme.rojo),
                        ),
                      if (unidad.esSimulada)
                        const _EtiquetaEstado(texto: 'Demo', color: AppTheme.grisTexto),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      const Icon(Icons.person_outline, size: 17, color: AppTheme.grisTexto),
                      const SizedBox(width: 7),
                      Expanded(
                        child: Text(
                          unidad.choferNombre ?? 'Sin chofer asignado',
                          style: const TextStyle(color: AppTheme.grisTexto, fontSize: 13),
                        ),
                      ),
                    ],
                  ),
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton.icon(
                      onPressed: actualizando ? null : () => _asignarChofer(unidad),
                      icon: const Icon(Icons.person_add_alt_1, size: 18),
                      label: Text(unidad.choferNombre == null ? 'Asignar chofer' : 'Cambiar chofer'),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      const Icon(Icons.location_searching, size: 17, color: AppTheme.grisTexto),
                      const SizedBox(width: 7),
                      Expanded(
                        child: Text(
                          unidad.posicionCapturadaEn == null
                              ? 'Sin posición registrada'
                              : unidad.posicionDesactualizada
                                  ? 'Posición desactualizada'
                                  : 'Ubicación disponible con retraso de seguridad',
                          style: const TextStyle(color: AppTheme.grisTexto, fontSize: 13),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      const Text('Estado', style: TextStyle(fontWeight: FontWeight.w600)),
                      const Spacer(),
                      if (actualizando)
                        const SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      else
                        DropdownButton<String>(
                          value: _estados.containsKey(unidad.estado) ? unidad.estado : null,
                          underline: const SizedBox.shrink(),
                          borderRadius: BorderRadius.circular(14),
                          items: _estados.entries
                              .map((entry) => DropdownMenuItem(
                                    value: entry.key,
                                    child: Text(entry.value, style: const TextStyle(fontSize: 13)),
                                  ))
                              .toList(),
                          onChanged: (estado) {
                            if (estado != null && estado != unidad.estado) {
                              _cambiarEstado(unidad, estado);
                            }
                          },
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

  Widget _listaRutasAdmin() {
    if (_rutasAdmin.isEmpty) return _estadoVacio(Icons.alt_route, 'Aún no hay rutas registradas.');
    return RefreshIndicator(
      onRefresh: _recargar,
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 96),
        itemCount: _rutasAdmin.length,
        separatorBuilder: (_, __) => const SizedBox(height: 10),
        itemBuilder: (context, index) {
          final ruta = _rutasAdmin[index];
          final activa = (ruta['esta_activa'] as int) == 1;
          return EntradaAnimada(index: index, child: Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Container(width: 42, height: 42,
                    decoration: BoxDecoration(color: AppTheme.rojoClarito, borderRadius: BorderRadius.circular(13)),
                    child: const Icon(Icons.alt_route, color: AppTheme.rojo)),
                  const SizedBox(width: 12),
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('${ruta['clave']} · ${ruta['nombre']}',
                        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                    Text(ruta['descripcion'] as String? ?? 'Sin descripción',
                        maxLines: 2, overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: AppTheme.grisTexto, fontSize: 12)),
                  ])),
                  _EtiquetaEstado(
                    texto: activa ? 'Activa' : 'Retirada',
                    color: activa ? AppTheme.verde : AppTheme.grisTexto,
                  ),
                ]),
                const SizedBox(height: 12),
                Text('${ruta['total_paradas']} paradas · ${ruta['total_unidades']} unidades asignadas',
                    style: const TextStyle(color: AppTheme.grisTexto, fontSize: 13)),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton.icon(
                    onPressed: () => _cambiarEstadoRuta(ruta),
                    icon: Icon(activa ? Icons.pause_circle_outline : Icons.play_circle_outline),
                    label: Text(activa ? 'Retirar ruta' : 'Reactivar ruta'),
                  ),
                ),
              ]),
            ),
          ));
        },
      ),
    );
  }

  Widget _listaChoferesAdmin() {
    if (_choferesAdmin.isEmpty) return _estadoVacio(Icons.people_outline, 'Aún no hay choferes registrados.');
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
          return EntradaAnimada(index: index, child: Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(children: [
                CircleAvatar(
                  backgroundColor: activo ? AppTheme.rojoClarito : AppTheme.borde,
                  child: Icon(Icons.person_outline, color: activo ? AppTheme.rojo : AppTheme.grisTexto),
                ),
                const SizedBox(width: 12),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(chofer['nombre_completo'] as String,
                      style: const TextStyle(fontWeight: FontWeight.w700)),
                  Text(chofer['correo'] as String,
                      style: const TextStyle(color: AppTheme.grisTexto, fontSize: 12)),
                  Text(unidad == null ? 'Sin unidad asignada' : 'Unidad $unidad',
                      style: const TextStyle(color: AppTheme.grisTexto, fontSize: 12)),
                ])),
                IconButton(
                  tooltip: activo ? 'Retirar chofer' : 'Reactivar chofer',
                  onPressed: () => _cambiarEstadoChofer(chofer),
                  icon: Icon(activo ? Icons.person_off_outlined : Icons.person_add_alt_1,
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
          return EntradaAnimada(index: index, child: Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(aviso.titulo,
                            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                      ),
                      _EtiquetaEstado(
                        texto: _situacion(aviso),
                        color: aviso.estaPublicado ? AppTheme.verde : AppTheme.grisTexto,
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(aviso.mensaje, style: const TextStyle(color: AppTheme.grisTexto)),
                  const SizedBox(height: 10),
                  Text(
                    '${_tipo(aviso.tipo)} · ${_alcance(aviso)}',
                    style: const TextStyle(fontSize: 12, color: AppTheme.grisTexto),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () => _cambiarPublicacion(aviso, !aviso.estaPublicado),
                          icon: Icon(aviso.estaPublicado ? Icons.visibility_off : Icons.publish),
                          label: Text(aviso.estaPublicado ? 'Despublicar' : 'Publicar'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      IconButton(
                        tooltip: 'Eliminar aviso',
                        onPressed: () => _eliminarAviso(aviso),
                        icon: const Icon(Icons.delete_outline, color: AppTheme.rojo),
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
            Center(child: Text(texto, style: const TextStyle(color: AppTheme.grisTexto))),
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
          style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w700),
        ),
      );
}

class _ParadaForm {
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
    if (_nombre.text.trim().isEmpty || !_correo.text.contains('@') || _contrasena.text.length < 8) {
      setState(() => _error = 'Completa el nombre, un correo válido y una contraseña de al menos 8 caracteres.');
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
            TextField(controller: _nombre, textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(labelText: 'Nombre completo')),
            const SizedBox(height: 10),
            TextField(controller: _correo, keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(labelText: 'Correo electrónico')),
            const SizedBox(height: 10),
            TextField(controller: _contrasena, obscureText: true,
                decoration: const InputDecoration(labelText: 'Contraseña inicial')),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(_error!, style: const TextStyle(color: AppTheme.rojo)),
            ],
          ]),
        ),
        actions: [
          TextButton(onPressed: () => _cerrarDialogoConTeclado(context), child: const Text('Cancelar')),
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
  final _clave = TextEditingController();
  final _nombre = TextEditingController();
  final _descripcion = TextEditingController();
  final List<_ParadaForm> _paradas = [_ParadaForm(), _ParadaForm()];
  String? _error;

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
    final puntos = _paradas.map((parada) => parada.toJson()).toList();
    final validos = puntos.every((p) {
      final latitud = p['latitud'] as double?;
      final longitud = p['longitud'] as double?;
      return p['nombre']!.isNotEmpty && latitud != null && longitud != null &&
          latitud.isFinite && longitud.isFinite && latitud >= -90 && latitud <= 90 &&
          longitud >= -180 && longitud <= 180;
    });
    if (_clave.text.trim().isEmpty || _nombre.text.trim().isEmpty || !validos) {
      setState(() => _error = 'Completa clave, nombre y coordenadas válidas para cada parada.');
      return;
    }
    _cerrarDialogoConTeclado(context, {
      'clave': _clave.text.trim().toUpperCase(),
      'nombre': _nombre.text.trim(),
      'descripcion': _descripcion.text.trim(),
      'paradas': puntos,
    });
  }

  Widget _campoParada(_ParadaForm parada, int index) => Card(
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Column(children: [
            Row(children: [
              Expanded(child: Text('Parada ${index + 1}', style: const TextStyle(fontWeight: FontWeight.w600))),
              if (_paradas.length > 2)
                IconButton(
                  onPressed: () {
                    FocusScope.of(context).unfocus();
                    setState(() => _paradas.remove(parada));
                    WidgetsBinding.instance.addPostFrameCallback((_) => parada.dispose());
                  },
                  icon: const Icon(Icons.close, size: 18),
                ),
            ]),
            TextField(controller: parada.nombre, decoration: const InputDecoration(labelText: 'Nombre')),
            Row(children: [
              Expanded(child: TextField(controller: parada.latitud,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
                  decoration: const InputDecoration(labelText: 'Latitud'))),
              const SizedBox(width: 10),
              Expanded(child: TextField(controller: parada.longitud,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
                  decoration: const InputDecoration(labelText: 'Longitud'))),
            ]),
          ]),
        ),
      );

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('Agregar ruta'),
        content: SizedBox(
          width: 440,
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextField(controller: _clave, textCapitalization: TextCapitalization.characters,
                  decoration: const InputDecoration(labelText: 'Clave (ej. R4)')),
              TextField(controller: _nombre, decoration: const InputDecoration(labelText: 'Nombre de la ruta')),
              TextField(controller: _descripcion, decoration: const InputDecoration(labelText: 'Descripción (opcional)')),
              const SizedBox(height: 14),
              const Align(alignment: Alignment.centerLeft,
                  child: Text('Paradas en orden', style: TextStyle(fontWeight: FontWeight.w700))),
              const SizedBox(height: 5),
              ..._paradas.asMap().entries.map((entry) => _campoParada(entry.value, entry.key)),
              Align(alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: () => setState(() => _paradas.add(_ParadaForm())),
                  icon: const Icon(Icons.add), label: const Text('Agregar parada'),
                ),
              ),
              if (_error != null)
                Align(alignment: Alignment.centerLeft,
                    child: Text(_error!, style: const TextStyle(color: AppTheme.rojo))),
              const Text('Usa coordenadas decimales. Se conectarán las paradas en el orden indicado.',
                  style: TextStyle(fontSize: 12, color: AppTheme.grisTexto)),
            ]),
          ),
        ),
        actions: [
          TextButton(onPressed: () => _cerrarDialogoConTeclado(context), child: const Text('Cancelar')),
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
                DropdownMenuItem(value: 'horario', child: Text('Cambio de horario')),
                DropdownMenuItem(value: 'suspension', child: Text('Cambio o suspensión')),
                DropdownMenuItem(value: 'incidencia', child: Text('Incidencia')),
              ],
              onChanged: (value) { if (value != null) setState(() => _tipo = value); },
            ),
            const SizedBox(height: 12),
            TextField(controller: _titulo, maxLength: 80,
                decoration: const InputDecoration(labelText: 'Título')),
            const SizedBox(height: 8),
            TextField(controller: _mensaje, minLines: 2, maxLines: 4, maxLength: 500,
                decoration: const InputDecoration(labelText: 'Mensaje')),
            const SizedBox(height: 4),
            const Align(alignment: Alignment.centerLeft,
                child: Text('Se guardará como borrador. Publícalo para que lo vean los pasajeros.',
                    style: TextStyle(fontSize: 12, color: AppTheme.grisTexto))),
            if (_error != null)
              Align(alignment: Alignment.centerLeft,
                  child: Text(_error!, style: const TextStyle(color: AppTheme.rojo))),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => _cerrarDialogoConTeclado(context), child: const Text('Cancelar')),
          FilledButton(onPressed: _guardar, child: const Text('Guardar borrador')),
        ],
      );
}

class _DatosNuevaUnidad {
  final String numero;
  final int? rutaId;
  final int? choferId;

  const _DatosNuevaUnidad({required this.numero, this.rutaId, this.choferId});
}

class _DialogoNuevaUnidad extends StatefulWidget {
  final List<Map<String, dynamic>> rutas;
  final List<Map<String, dynamic>> choferes;

  const _DialogoNuevaUnidad({required this.rutas, required this.choferes});

  @override
  State<_DialogoNuevaUnidad> createState() => _DialogoNuevaUnidadState();
}

class _DialogoNuevaUnidadState extends State<_DialogoNuevaUnidad> {
  final _numero = TextEditingController();
  int _rutaId = 0;
  int _choferId = 0;

  @override
  void dispose() {
    _numero.dispose();
    super.dispose();
  }

  void _cancelar() {
    _cerrarDialogoConTeclado(context);
  }

  void _guardar() {
    final numero = _numero.text.trim();
    if (numero.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Escribe un número económico.')),
      );
      return;
    }
    _cerrarDialogoConTeclado(context, _DatosNuevaUnidad(
      numero: numero,
      rutaId: _rutaId == 0 ? null : _rutaId,
      choferId: _choferId == 0 ? null : _choferId,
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
              decoration: const InputDecoration(labelText: 'Número económico (ej. U-07)'),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<int>(
              value: _rutaId,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Ruta'),
              items: [
                const DropdownMenuItem(value: 0, child: Text('Sin ruta')),
                ...widget.rutas.map((ruta) => DropdownMenuItem<int>(
                      value: ruta['ruta_id'] as int,
                      child: Text('${ruta['clave']} · ${ruta['nombre']}', overflow: TextOverflow.ellipsis),
                    )),
              ],
              onChanged: (value) {
                if (value != null) setState(() => _rutaId = value);
              },
            ),
            const SizedBox(height: 8),
            DropdownButtonFormField<int>(
              value: _choferId,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Chofer (opcional)'),
              items: [
                const DropdownMenuItem(value: 0, child: Text('Sin chofer')),
                ...widget.choferes.map((chofer) => DropdownMenuItem<int>(
                      value: chofer['usuario_id'] as int,
                      child: Text(chofer['nombre_completo'] as String, overflow: TextOverflow.ellipsis),
                    )),
              ],
              onChanged: (value) {
                if (value != null) setState(() => _choferId = value);
              },
            ),
          ]),
        ),
        actions: [
          TextButton(onPressed: _cancelar, child: const Text('Cancelar')),
          FilledButton(onPressed: _guardar, child: const Text('Crear unidad')),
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
