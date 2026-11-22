import 'package:flutter/material.dart';

import '../controlador.dart';
import '../modelos.dart';

/// Se muestra la primera vez que se abre la app (RNF-04).
class PrivacidadPage extends StatelessWidget {
  const PrivacidadPage({super.key});

  void _completo(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (dc) => AlertDialog(
        title: const Text('Aviso de privacidad'),
        content: const SingleChildScrollView(
          child: Text(
            'Responsable: los autores de esta aplicación escolar.\n\n'
            'Datos que se usan: tu ubicación (solo al enviar una alerta y para mostrarte tus coordenadas) '
            'y los datos de tus contactos de emergencia (nombre, teléfono y mensaje).\n\n'
            'Para qué: avisar a tus contactos cuando mantengas presionado el botón SOS.\n\n'
            'Dónde se guardan: únicamente en este dispositivo.\n\n'
            'Tus contactos serán notificados cuando envíes una alerta. Puedes editar o borrar tus datos '
            'en cualquier momento desde la app.\n\n'
            '(Texto de ejemplo para el proyecto: debe revisarse conforme a la LFPDPPP antes de un uso real.)',
          ),
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(dc), child: const Text('Cerrar'))],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(
                  child: ListView(children: [
                    const SizedBox(height: 12),
                    CircleAvatar(
                      radius: 22,
                      backgroundColor: const Color(0xFFDDEFE9),
                      child: const Icon(Icons.shield_outlined, color: verdeOk),
                    ),
                    const SizedBox(height: 16),
                    Text('Aviso de privacidad',
                        style: Theme.of(context).textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.bold)),
                    const SizedBox(height: 8),
                    Text('Antes de usar la app, necesitamos tu consentimiento.', style: TextStyle(color: Colors.grey.shade700)),
                    const SizedBox(height: 8),
                    Text('Tus datos se tratan conforme a la Ley Federal de Protección de Datos Personales en Posesión de los Particulares (LFPDPPP).',
                        style: TextStyle(fontSize: 12, color: Colors.grey.shade700)),
                    const SizedBox(height: 16),
                    const Card(
                      child: Column(children: [
                        ListTile(
                          leading: Icon(Icons.location_on_outlined),
                          title: Text('Ubicación', style: TextStyle(fontWeight: FontWeight.bold)),
                          subtitle: Text('Se envía solo cuando activas una alerta.'),
                        ),
                        Divider(height: 1),
                        ListTile(
                          leading: Icon(Icons.people_outline),
                          title: Text('Datos de contacto', style: TextStyle(fontWeight: FontWeight.bold)),
                          subtitle: Text('Nombre, teléfono y mensaje de tus contactos.'),
                        ),
                      ]),
                    ),
                    const SizedBox(height: 12),
                    Text('Tus datos se guardan solo en este dispositivo. Tus contactos serán notificados cuando envíes una alerta.',
                        style: TextStyle(fontSize: 12, color: Colors.grey.shade700)),
                    TextButton(
                      onPressed: () => _completo(context),
                      child: const Align(alignment: Alignment.centerLeft, child: Text('Leer aviso completo')),
                    ),
                  ]),
                ),
                SizedBox(
                  width: double.infinity,
                  height: 54,
                  child: FilledButton(
                    style: FilledButton.styleFrom(backgroundColor: oscuroCancel),
                    onPressed: ctrl.aceptarPrivacidad,
                    child: const Text('Acepto'),
                  ),
                ),
                const SizedBox(height: 8),
                Center(
                  child: Text('Sin tu consentimiento no se activan la ubicación ni el envío de alertas.',
                      textAlign: TextAlign.center, style: TextStyle(fontSize: 11, color: Colors.grey.shade700)),
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}
