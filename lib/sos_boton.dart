import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'controlador.dart';
import 'modelos.dart';

/// Segundos que hay que mantener presionado el botón SOS de la pantalla.
const segundosSos = 5;

/// Botón SOS: hay que mantenerlo presionado [segundosSos] segundos. Un anillo muestra el avance.
class SosBoton extends StatefulWidget {
  const SosBoton({super.key, this.tamano = 200, this.gris = false});
  final double tamano;
  final bool gris;

  @override
  State<SosBoton> createState() => _SosBotonState();
}

class _SosBotonState extends State<SosBoton> with SingleTickerProviderStateMixin {
  late final AnimationController _c;

  @override
  void initState() {
    super.initState();
    _c = AnimationController(vsync: this, duration: const Duration(seconds: segundosSos))
      ..addStatusListener((s) {
        if (s == AnimationStatus.completed) {
          HapticFeedback.heavyImpact();
          ctrl.iniciarAlerta('app');
          _c.value = 0;
        }
      });
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _soltar() {
    if (_c.status != AnimationStatus.completed) {
      _c.animateBack(0, duration: const Duration(milliseconds: 200));
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.tamano;
    final color = widget.gris ? Colors.grey.shade400 : rojoSos;
    return Semantics(
      button: true,
      label: 'Botón SOS. Mantén presionado $segundosSos segundos para enviar una alerta',
      child: GestureDetector(
        onTapDown: (_) {
          _c.forward();
          HapticFeedback.mediumImpact();
        },
        onTapUp: (_) => _soltar(),
        onTapCancel: _soltar,
        child: AnimatedBuilder(
          animation: _c,
          builder: (context, _) => SizedBox(
            width: t * 1.2,
            height: t * 1.2,
            child: Stack(alignment: Alignment.center, children: [
              Container(
                width: t * 1.2,
                height: t * 1.2,
                decoration: BoxDecoration(shape: BoxShape.circle, color: color.withAlpha(40)),
              ),
              SizedBox(
                width: t * 1.2,
                height: t * 1.2,
                child: CircularProgressIndicator(
                  value: _c.value,
                  strokeWidth: t > 100 ? 8 : 5,
                  color: color,
                  backgroundColor: Colors.transparent,
                ),
              ),
              Container(
                width: t,
                height: t,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: color,
                  boxShadow: [BoxShadow(color: color.withAlpha(90), blurRadius: 18, offset: const Offset(0, 6))],
                ),
                child: Text(
                  _c.value > 0 ? '${(segundosSos - _c.value * segundosSos).ceil()}' : 'SOS',
                  style: TextStyle(color: Colors.white, fontSize: t * 0.28, fontWeight: FontWeight.w900),
                ),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}