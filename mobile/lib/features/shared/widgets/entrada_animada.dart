import 'dart:async';
import 'package:flutter/material.dart';

/// Entrada breve de desvanecido y desplazamiento para contenido que aparece en listas.
class EntradaAnimada extends StatefulWidget {
  final Widget child;
  final int index;
  const EntradaAnimada({super.key, required this.child, this.index = 0});

  @override
  State<EntradaAnimada> createState() => _EntradaAnimadaState();
}

class _EntradaAnimadaState extends State<EntradaAnimada>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _fade;
  late final Animation<Offset> _slide;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: const Duration(milliseconds: 380));
    final curve = CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic);
    _fade = curve;
    _slide = Tween<Offset>(begin: const Offset(0, .045), end: Offset.zero).animate(curve);
    _iniciar();
  }

  void _iniciar() {
    final retraso = Duration(milliseconds: (widget.index * 55).clamp(0, 220).toInt());
    unawaited(Future<void>.delayed(retraso, () {
      if (mounted) _controller.forward();
    }));
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.of(context).disableAnimations) return widget.child;
    return FadeTransition(
      opacity: _fade,
      child: SlideTransition(position: _slide, child: widget.child),
    );
  }
}
