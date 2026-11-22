import 'package:flutter/material.dart';

import '../controlador.dart';
import '../modelos.dart';

/// Pantalla completa de la alerta: roja mientras se envía, verde al terminar,
/// oscura si se canceló. Se muestra desde cualquier sección de la app.
class AlertaPage extends StatelessWidget {
  const AlertaPage({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: ctrl,
      builder: (context, _) {
        final f = ctrl.fase;
        final (Color color, IconData icono, String titulo) = switch (f) {
          Fase.enviada => (verdeOk, Icons.check_circle_outline, 'Alerta enviada'),
          Fase.cancelada => (oscuroCancel, Icons.cancel_outlined, 'Alerta cancelada'),
          _ => (rojoSos, Icons.notifications_none, 'Enviando alerta'),
        };
        final subtitulo = f == Fase.cancelada
            ? 'El envío se detuvo.'
            : (ctrl.lat == null
                ? 'Ubicación no disponible'
                : 'Ubicación: ${ctrl.lat!.toStringAsFixed(4)}, ${ctrl.lon!.toStringAsFixed(4)}');
        final hayError = ctrl.activos.any((c) => c.envio == Envio.error);

        return Scaffold(
          backgroundColor: color,
          body: SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 520),
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Icon(icono, color: Colors.white, size: 30),
                    const SizedBox(height: 8),
                    Text(titulo, style: const TextStyle(color: Colors.white, fontSize: 32, fontWeight: FontWeight.w900)),
                    Text(subtitulo, style: TextStyle(color: Colors.white.withAlpha(210), fontSize: 13)),
                    if (ctrl.simulacro)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Text('(simulacro: no se mandó nada real)',
                            style: TextStyle(color: Colors.white.withAlpha(190), fontSize: 12)),
                      ),
                    const SizedBox(height: 20),
                    Expanded(
                      child: ListView(children: [
                        for (final c in ctrl.activos) _Fila(c: c, color: color, fase: f),
                        if (f == Fase.enviando && hayError)
                          Padding(
                            padding: const EdgeInsets.only(top: 8),
                            child: Text('Reintentando automáticamente. El envío a los demás contactos continúa.',
                                style: TextStyle(color: Colors.white.withAlpha(210), fontSize: 12)),
                          ),
                        if (f == Fase.cancelada && ctrl.activos.any((c) => c.envio == Envio.avisado && !c.esLlamada))
                          Container(
                            margin: const EdgeInsets.only(top: 16),
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(color: Colors.white.withAlpha(30), borderRadius: BorderRadius.circular(10)),
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text('Mensaje enviado a quienes ya recibieron el aviso',
                                  style: TextStyle(color: Colors.white.withAlpha(200), fontSize: 11)),
                              const SizedBox(height: 4),
                              const Text('"Falsa alarma, estoy bien"', style: TextStyle(color: Colors.white)),
                            ]),
                          ),
                      ]),
                    ),
                    SizedBox(
                      width: double.infinity,
                      height: 54,
                      child: FilledButton(
                        style: FilledButton.styleFrom(backgroundColor: Colors.white, foregroundColor: color),
                        onPressed: f == Fase.enviando ? ctrl.cancelarAlerta : ctrl.volverAlInicio,
                        child: Text(f == Fase.enviando ? 'Cancelar alerta' : 'Listo',
                            style: const TextStyle(fontWeight: FontWeight.bold)),
                      ),
                    ),
                  ]),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _Fila extends StatelessWidget {
  const _Fila({required this.c, required this.color, required this.fase});
  final Contacto c;
  final Color color;
  final Fase fase;

  @override
  Widget build(BuildContext context) {
    final Widget icono = c.envio == Envio.enviando
        ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white))
        : Icon(
            switch (c.envio) {
              Envio.enviado || Envio.avisado => Icons.check_circle_outline,
              Envio.error => Icons.error_outline,
              Envio.detenido => Icons.remove_circle_outline,
              _ => Icons.radio_button_unchecked,
            },
            color: Colors.white,
            size: 22,
          );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          icono,
          const SizedBox(width: 12),
          Expanded(
            child: Text(c.categoria.nombre,
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16)),
          ),
          if (c.envio == Envio.error)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(color: const Color(0xFF9E1F19), borderRadius: BorderRadius.circular(6)),
              child: const Text('Error', style: TextStyle(color: Colors.white, fontSize: 12)),
            )
          else
            Text(c.envio.texto, style: TextStyle(color: Colors.white.withAlpha(220), fontSize: 12)),
        ]),
        if (c.envio == Envio.error && fase == Fase.enviando)
          Padding(
            padding: const EdgeInsets.only(left: 34, top: 4),
            child: FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: Colors.white,
                foregroundColor: rojoSos,
                visualDensity: VisualDensity.compact,
              ),
              onPressed: () => ctrl.reintentar(c),
              child: const Text('Reintentar'),
            ),
          ),
      ]),
    );
  }
}
