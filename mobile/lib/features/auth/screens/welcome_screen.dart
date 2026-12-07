import 'dart:async';
import 'package:flutter/material.dart';
import '../../../core/theme/app_theme.dart';
import '../../shared/widgets/nextstop_logo.dart';
import 'login_screen.dart';

/// Introducción que se muestra una sola vez al abrir la app por primera vez.
class BienvenidaScreen extends StatefulWidget {
  final Future<void> Function() onCompletar;
  const BienvenidaScreen({super.key, required this.onCompletar});

  @override
  State<BienvenidaScreen> createState() => _BienvenidaScreenState();
}

class _BienvenidaScreenState extends State<BienvenidaScreen> {
  final _pageController = PageController();
  int _pagina = 0;
  bool _guardando = false;

  static const _pasos = <_PasoBienvenida>[
    _PasoBienvenida(
      icono: Icons.alt_route_rounded,
      etiqueta: 'ENCUENTRA TU RECORRIDO',
      titulo: 'Tu ruta, de un vistazo',
      descripcion: 'Consulta las rutas, sus paradas y horarios para saber cómo llegar a tu destino.',
    ),
    _PasoBienvenida(
      icono: Icons.directions_bus_filled_rounded,
      etiqueta: 'SIGUE LAS LLEGADAS',
      titulo: 'Ubica tu próxima parada',
      descripcion: 'Cuando una unidad comparte su ubicación, verás la parada próxima y el tiempo estimado de llegada.',
    ),
    _PasoBienvenida(
      icono: Icons.shield_outlined,
      etiqueta: 'INFORMACIÓN CONFIABLE',
      titulo: 'Viaja con más claridad',
      descripcion: 'Revisa avisos del servicio. La ubicación se muestra de forma aproximada y con retraso por seguridad.',
    ),
  ];

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  Future<void> _continuar() async {
    if (_pagina < _pasos.length - 1) {
      await _pageController.nextPage(duration: const Duration(milliseconds: 280), curve: Curves.easeOutCubic);
      return;
    }
    _finalizar();
  }

  void _omitir() {
    _finalizar();
  }

  void _finalizar() {
    setState(() => _guardando = true);
    unawaited(widget.onCompletar().catchError((_) {}));
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(builder: (_) => const LoginScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final altura = MediaQuery.sizeOf(context).height;
    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 18),
          child: Column(
            children: [
              SizedBox(
                height: 40,
                child: Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    onPressed: _guardando ? null : _omitir,
                    child: const Text('Omitir', style: TextStyle(color: AppTheme.grisTexto)),
                  ),
                ),
              ),
              SizedBox(height: altura < 740 ? 4 : 12),
              NextStopLogo(size: altura < 740 ? 58 : 68),
              SizedBox(height: altura < 740 ? 8 : 18),
              Expanded(
                child: PageView.builder(
                  controller: _pageController,
                  itemCount: _pasos.length,
                  onPageChanged: (index) => setState(() => _pagina = index),
                  itemBuilder: (context, index) => _ContenidoBienvenida(paso: _pasos[index]),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: List.generate(_pasos.length, (index) => AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  margin: const EdgeInsets.symmetric(horizontal: 4),
                  width: index == _pagina ? 24 : 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: index == _pagina ? AppTheme.rojo : const Color(0xFFD9DEE5),
                    borderRadius: BorderRadius.circular(8),
                  ),
                )),
              ),
              const SizedBox(height: 18),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: _guardando ? null : _continuar,
                  child: _guardando
                      ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                      : Text(_pagina == _pasos.length - 1 ? 'Comenzar' : 'Siguiente'),
                ),
              ),
              const SizedBox(height: 8),
              const Text('Tu próxima parada comienza aquí.', style: TextStyle(fontSize: 12, color: AppTheme.grisTexto)),
            ],
          ),
        ),
      ),
    );
  }
}

class _PasoBienvenida {
  final IconData icono;
  final String etiqueta;
  final String titulo;
  final String descripcion;
  const _PasoBienvenida({required this.icono, required this.etiqueta, required this.titulo, required this.descripcion});
}

class _ContenidoBienvenida extends StatelessWidget {
  final _PasoBienvenida paso;
  const _ContenidoBienvenida({required this.paso});

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        _IlustracionRuta(icono: paso.icono),
        const SizedBox(height: 26),
        Text(paso.etiqueta, textAlign: TextAlign.center,
          style: const TextStyle(color: AppTheme.rojo, fontWeight: FontWeight.w700, fontSize: 11, letterSpacing: 1.1)),
        const SizedBox(height: 10),
        Text(paso.titulo, textAlign: TextAlign.center,
          style: const TextStyle(color: AppTheme.negro, fontWeight: FontWeight.w800, fontSize: 26)),
        const SizedBox(height: 10),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Text(paso.descripcion, textAlign: TextAlign.center,
            style: const TextStyle(color: AppTheme.grisTexto, fontSize: 15, height: 1.5)),
        ),
      ],
    );
  }
}

class _IlustracionRuta extends StatelessWidget {
  final IconData icono;
  const _IlustracionRuta({required this.icono});

  @override
  Widget build(BuildContext context) {
    return Container(
      height: MediaQuery.sizeOf(context).height < 740 ? 180 : 218,
      width: double.infinity,
      decoration: BoxDecoration(color: AppTheme.grisFondo, borderRadius: BorderRadius.circular(28)),
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned(left: 40, right: 40, child: Container(height: 5, decoration: BoxDecoration(color: const Color(0xFFFFA8AE), borderRadius: BorderRadius.circular(8)))),
          Positioned(left: 58, child: _ParadaIlustrada(primaria: true)),
          const _ParadaIlustrada(primaria: false),
          Positioned(right: 58, child: _ParadaIlustrada(primaria: false)),
          Positioned(
            top: 28,
            child: Container(
              width: 68,
              height: 68,
              decoration: const BoxDecoration(color: AppTheme.rojoClarito, shape: BoxShape.circle),
              child: Icon(icono, color: AppTheme.rojo, size: 34),
            ),
          ),
          Positioned(
            bottom: 24,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18), border: Border.all(color: AppTheme.borde)),
              child: const Row(children: [
                Icon(Icons.schedule_rounded, size: 16, color: AppTheme.rojo),
                SizedBox(width: 7),
                Text('Información de tu recorrido', style: TextStyle(color: AppTheme.grisTexto, fontSize: 11, fontWeight: FontWeight.w600)),
              ]),
            ),
          ),
        ],
      ),
    );
  }
}

class _ParadaIlustrada extends StatelessWidget {
  final bool primaria;
  const _ParadaIlustrada({required this.primaria});
  @override
  Widget build(BuildContext context) => Container(
    width: 22,
    height: 22,
    decoration: BoxDecoration(color: primaria ? AppTheme.rojo : Colors.white, shape: BoxShape.circle,
      border: Border.all(color: AppTheme.rojo, width: 3),
      boxShadow: [BoxShadow(color: AppTheme.rojo.withOpacity(.16), blurRadius: 8, spreadRadius: 2)]),
  );
}
