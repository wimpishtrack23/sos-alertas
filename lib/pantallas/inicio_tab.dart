import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../controlador.dart';
import '../modelos.dart';
import '../sos_boton.dart';

class _Problema {
  const _Problema(this.icono, this.titulo, this.estado, this.accion, this.alTocar);
  final IconData icono;
  final String titulo;
  final String estado;
  final String accion;
  final VoidCallback alTocar;
}

class InicioTab extends StatelessWidget {
  const InicioTab({super.key, required this.onBuscarBoton});
  final VoidCallback onBuscarBoton;

  // RF-12: qué falla antes de una emergencia.
  List<_Problema> _problemas() => [
        if (!kIsWeb && !ctrl.btEncendido)
          _Problema(Icons.bluetooth, 'Bluetooth', 'Desactivado', 'Activar', ctrl.abrirAjustesBt),
        if (!ctrl.gpsActivo)
          _Problema(Icons.location_on_outlined, 'Ubicación', 'GPS apagado', 'Activar', ctrl.activarUbicacion),
        if (!ctrl.hayDatos)
          _Problema(Icons.wifi_off, 'Datos', 'Sin conexión', 'Revisar', ctrl.refrescarEstado),
        if (!ctrl.conectado)
          _Problema(Icons.bluetooth_disabled, 'Botón SOS', 'Desconectado', 'Buscar', onBuscarBoton),
      ];

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: ctrl,
      builder: (context, _) {
        final problemas = _problemas();
        final ok = problemas.isEmpty;
        final aviso = ctrl.activos.isEmpty
            ? 'No hay contactos activos'
            : 'Se avisará a: ${ctrl.activos.map((c) => c.categoria.nombre).join(', ')}';
        return ListView(padding: const EdgeInsets.all(20), children: [
          Text(ok ? 'Estás protegido' : 'Revisa tu botón',
              style: Theme.of(context).textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.bold)),
          const SizedBox(height: 4),
          Text(ok ? 'Tu botón está listo para enviar una alerta.' : 'Corrige esto antes de una emergencia.',
              style: TextStyle(color: Colors.grey.shade700)),
          if (ctrl.simulacro) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(color: const Color(0xFFFFF6DD), borderRadius: BorderRadius.circular(10)),
              child: const Row(children: [
                Icon(Icons.science_outlined, size: 18, color: Color(0xFF9A6B00)),
                SizedBox(width: 8),
                Expanded(
                  child: Text('Modo simulacro: no se envían SMS ni llamadas reales.',
                      style: TextStyle(fontSize: 12, color: Color(0xFF9A6B00))),
                ),
              ]),
            ),
          ],
          const SizedBox(height: 16),
          if (ok)
            _TarjetaEstado()
          else
            Card(
              color: const Color(0xFFFFF6DD),
              child: Column(children: [
                for (final p in problemas)
                  ListTile(
                    leading: Icon(p.icono, color: const Color(0xFF9A6B00)),
                    title: Text(p.titulo, style: const TextStyle(fontWeight: FontWeight.bold)),
                    subtitle: Text(p.estado, style: const TextStyle(color: Color(0xFFB45F06), fontWeight: FontWeight.w600)),
                    trailing: OutlinedButton(onPressed: p.alTocar, child: Text(p.accion)),
                  ),
              ]),
            ),
          if (!ok)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text('Hasta que se resuelvan, la alerta podría no enviarse.',
                  style: TextStyle(fontSize: 12, color: Colors.grey.shade700)),
            ),
          const SizedBox(height: 28),
          Center(child: SosBoton(tamano: 190, gris: !ok)),
          const SizedBox(height: 8),
          const Center(child: Text('Mantén presionado', style: TextStyle(fontWeight: FontWeight.w600))),
          const SizedBox(height: 24),
          Center(child: Text(aviso, style: TextStyle(fontSize: 12, color: Colors.grey.shade700))),
        ]);
      },
    );
  }
}

class _TarjetaEstado extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final coords = ctrl.lat == null ? 'Buscando...' : '${ctrl.lat!.toStringAsFixed(4)}, ${ctrl.lon!.toStringAsFixed(4)}';
    return Card(
      child: Column(children: [
        _fila(Icons.bluetooth, 'Bluetooth', ctrl.nombreConectado ?? 'Botón SOS', verdeOk),
        const Divider(height: 1),
        _fila(Icons.location_on_outlined, 'Ubicación', 'Activa', verdeOk),
        const Divider(height: 1),
        _fila(Icons.my_location, 'Coordenadas', coords, null),
        const Divider(height: 1),
        _fila(Icons.notifications_none, 'Alerta', 'Sin enviar', null),
      ]),
    );
  }

  Widget _fila(IconData i, String etiqueta, String valor, Color? color) => ListTile(
        dense: true,
        leading: Icon(i, size: 20),
        title: Text(etiqueta),
        trailing: Text(valor, style: TextStyle(fontWeight: FontWeight.bold, color: color)),
      );
}
