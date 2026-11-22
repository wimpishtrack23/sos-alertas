import 'package:flutter/material.dart';

import '../controlador.dart';
import '../modelos.dart';
import 'editar_contacto_page.dart';

class ContactosTab extends StatelessWidget {
  const ContactosTab({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: ctrl,
      builder: (context, _) => ListView(padding: const EdgeInsets.fromLTRB(20, 20, 20, 110), children: [
        Text('Contactos', style: Theme.of(context).textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.bold)),
        const SizedBox(height: 4),
        Text('Elige a quién avisar cuando se active la alerta.', style: TextStyle(color: Colors.grey.shade700)),
        const SizedBox(height: 16),
        Card(
          child: Column(children: [
            for (final c in ctrl.contactos)
              ListTile(
                leading: CircleAvatar(
                  backgroundColor: Colors.grey.shade100,
                  child: Icon(c.categoria.icono, size: 20, color: Colors.black87),
                ),
                title: Text(c.categoria.nombre, style: const TextStyle(fontWeight: FontWeight.bold)),
                subtitle: Text(c.esLlamada ? '${c.nombre} · llamada al ${c.telefono}' : '${c.nombre} ${c.telefono}'),
                trailing: Switch(value: c.activo, onChanged: (v) => ctrl.activar(c, v)),
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => EditarContactoPage(contacto: c)),
                ),
              ),
          ]),
        ),
        const SizedBox(height: 8),
        Text('Toca un contacto para editar su nombre, teléfono y mensaje.',
            style: TextStyle(fontSize: 12, color: Colors.grey.shade700)),
        const SizedBox(height: 24),
        Card(
          child: SwitchListTile(
            value: ctrl.simulacro,
            onChanged: ctrl.setSimulacro,
            title: const Text('Modo simulacro'),
            subtitle: const Text(
              'Recorre todo el envío pero NO manda SMS ni llama al 911. '
              'Apágalo solo con números reales y para una prueba controlada.',
              style: TextStyle(fontSize: 12),
            ),
          ),
        ),
      ]),
    );
  }
}
