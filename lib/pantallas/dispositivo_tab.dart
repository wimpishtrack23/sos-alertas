import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../controlador.dart';
import '../modelos.dart';

class DispositivoTab extends StatelessWidget {
  const DispositivoTab({super.key});

  /// "4" = enciende la luz de alerta del botón, "9" = la apaga.
  Future<void> _luz(BuildContext context, String orden) async {
    final ok = await ctrl.comando(orden);
    if (!ok && context.mounted) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('No se pudo mandar la orden al botón')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: ctrl,
      builder: (context, _) => ListView(padding: const EdgeInsets.fromLTRB(20, 20, 20, 110), children: [
        Text('Dispositivo', style: Theme.of(context).textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.bold)),
        const SizedBox(height: 16),
        Card(
          child: ListTile(
            leading: CircleAvatar(
              backgroundColor: ctrl.conectado ? const Color(0xFFDDEFE9) : Colors.grey.shade200,
              child: Icon(Icons.bluetooth, color: ctrl.conectado ? verdeOk : Colors.grey),
            ),
            title: Text(ctrl.conectado ? (ctrl.nombreConectado ?? 'Botón SOS') : 'Sin botón conectado',
                style: const TextStyle(fontWeight: FontWeight.bold)),
            subtitle: Text(ctrl.conectado ? 'Conectado' : ctrl.estadoBt,
                style: TextStyle(color: ctrl.conectado ? verdeOk : null, fontSize: 12)),
            trailing: ctrl.conectado
                ? TextButton(onPressed: ctrl.desconectar, child: const Text('Desconectar', style: TextStyle(color: rojoSos)))
                : null,
          ),
        ),
        if (!kIsWeb) ...[
          const SizedBox(height: 12),
          Card(
            child: Column(children: [
              SwitchListTile(
                secondary: const Icon(Icons.bluetooth_searching),
                title: const Text('Buscar el llavero siempre', style: TextStyle(fontWeight: FontWeight.bold)),
                subtitle: Text(
                    'Se conecta solo en cuanto lo enciendes, también con la app cerrada. Apágalo para pausar la búsqueda.',
                    style: const TextStyle(fontSize: 12)),
                value: ctrl.buscarSiempre,
                onChanged: ctrl.ultimaDireccion == null && !ctrl.buscarSiempre ? null : ctrl.buscarAuto,
              ),
              ListTile(
                leading: Icon(Icons.bluetooth, color: ctrl.btEncendido ? verdeOk : Colors.grey),
                title: Text(ctrl.btEncendido ? 'Bluetooth del celular: encendido' : 'Bluetooth del celular: apagado'),
                trailing: ctrl.btEncendido
                    ? TextButton(onPressed: ctrl.abrirAjustesBt, child: const Text('Apagar'))
                    : FilledButton(onPressed: ctrl.encenderBluetooth, child: const Text('Encender')),
              ),
            ]),
          ),
        ],
        const SizedBox(height: 12),
        SizedBox(
          height: 52,
          child: FilledButton(
            style: FilledButton.styleFrom(backgroundColor: oscuroCancel),
            onPressed: ctrl.conectado ? null : (kIsWeb ? ctrl.conectarWeb : ctrl.cargarEmparejados),
            child: Text(kIsWeb ? 'Conectar (puerto serie Bluetooth)' : 'Buscar dispositivos'),
          ),
        ),
        if (!kIsWeb)
          TextButton(onPressed: ctrl.abrirAjustesBt, child: const Text('Abrir Ajustes Bluetooth (para emparejar)')),
        if (kIsWeb)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              'En Windows: empareja "Boton SOS" en Configuración > Bluetooth, revisa que exista un puerto COM '
                  'saliente y elígelo en la ventana del navegador. Cierra la app del celular: el botón acepta una sola conexión.',
              style: TextStyle(fontSize: 12, color: Colors.grey.shade700),
            ),
          ),
        if (!ctrl.conectado && ctrl.emparejados.isNotEmpty) ...[
          const SizedBox(height: 16),
          const Text('Cerca de ti', style: TextStyle(fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          Card(
            child: Column(children: [
              for (final d in ctrl.emparejados)
                ListTile(
                  leading: const Icon(Icons.bluetooth),
                  title: Text(d['nombre']!.isEmpty ? '(sin nombre)' : d['nombre']!),
                  subtitle: const Text('Emparejado'),
                  trailing: OutlinedButton(
                    onPressed: () => ctrl.conectarA(d['direccion']!, d['nombre']!),
                    child: const Text('Conectar'),
                  ),
                ),
            ]),
          ),
        ],
        if (ctrl.conectado) ...[
          const SizedBox(height: 16),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('Prueba de conexión', style: TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(height: 4),
                Text('Enciende y apaga la luz del botón para comprobar que sí se conectó.',
                    style: TextStyle(fontSize: 12, color: Colors.grey.shade700)),
                const SizedBox(height: 12),
                Row(children: [
                  Expanded(
                    child: FilledButton.icon(
                      icon: const Icon(Icons.lightbulb),
                      label: const Text('Encender'),
                      style: FilledButton.styleFrom(backgroundColor: verdeOk),
                      onPressed: () => _luz(context, '4'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: OutlinedButton.icon(
                      icon: const Icon(Icons.lightbulb_outline),
                      label: const Text('Apagar'),
                      onPressed: () => _luz(context, '9'),
                    ),
                  ),
                ]),
              ]),
            ),
          ),
        ],
        if (ctrl.ultimaLinea.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 16),
            child: Text('Último dato del botón: ${ctrl.ultimaLinea}',
                style: TextStyle(fontSize: 12, color: Colors.grey.shade700)),
          ),
      ]),
    );
  }
}