import 'package:flutter/material.dart';

import '../controlador.dart';
import '../modelos.dart';

class EditarContactoPage extends StatefulWidget {
  const EditarContactoPage({super.key, required this.contacto});
  final Contacto contacto;

  @override
  State<EditarContactoPage> createState() => _EditarContactoPageState();
}

class _EditarContactoPageState extends State<EditarContactoPage> {
  final _clave = GlobalKey<FormState>();
  late final _nombre = TextEditingController(text: widget.contacto.nombre);
  late final _telefono = TextEditingController(text: widget.contacto.telefono);
  late final _mensaje = TextEditingController(text: widget.contacto.mensaje);

  @override
  void dispose() {
    _nombre.dispose();
    _telefono.dispose();
    _mensaje.dispose();
    super.dispose();
  }

  String? _validarTelefono(String? v) {
    final d = (v ?? '').replaceAll(RegExp(r'[^0-9]'), '');
    if (widget.contacto.esLlamada) {
      return d.length >= 3 ? null : 'Escribe un número válido (por ejemplo 911)';
    }
    return d.length >= 10 ? null : 'Escribe un teléfono de 10 dígitos';
  }

  void _guardar() {
    if (!_clave.currentState!.validate()) return;
    ctrl.guardarContacto(
      widget.contacto,
      nombre: _nombre.text.trim(),
      telefono: _telefono.text.trim(),
      mensaje: _mensaje.text.trim().isEmpty ? mensajeBase : _mensaje.text.trim(),
    );
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.contacto;
    return Scaffold(
      appBar: AppBar(title: const Text('Contactos'), backgroundColor: fondoApp),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: Form(
            key: _clave,
            child: ListView(padding: const EdgeInsets.all(20), children: [
              Text('Editar contacto', style: Theme.of(context).textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.bold)),
              Text(c.categoria.nombre, style: TextStyle(color: Colors.grey.shade700)),
              const SizedBox(height: 20),
              TextFormField(
                controller: _nombre,
                decoration: const InputDecoration(labelText: 'Nombre', border: OutlineInputBorder(), filled: true, fillColor: Colors.white),
                validator: (v) => (v == null || v.trim().isEmpty) ? 'Escribe un nombre' : null,
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _telefono,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(labelText: 'Teléfono', border: OutlineInputBorder(), filled: true, fillColor: Colors.white),
                validator: _validarTelefono,
              ),
              const SizedBox(height: 14),
              if (c.esLlamada)
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(8)),
                  child: const Text('A la policía se le avisa con una llamada, no con un mensaje automático.'),
                )
              else
                TextFormField(
                  controller: _mensaje,
                  maxLines: 4,
                  decoration: const InputDecoration(
                    labelText: 'Mensaje de alerta',
                    helperText: 'Usa [enlace al mapa] donde quieras poner la ubicación.',
                    border: OutlineInputBorder(),
                    filled: true,
                    fillColor: Colors.white,
                  ),
                ),
              const SizedBox(height: 12),
              Text(
                c.esLlamada
                    ? '${c.nombre} recibirá una llamada cuando se envíe una alerta.'
                    : '${c.nombre} será notificada cuando se envíe una alerta.',
                style: TextStyle(fontSize: 12, color: Colors.grey.shade700),
              ),
              const SizedBox(height: 28),
              SizedBox(
                height: 52,
                child: FilledButton(
                  style: FilledButton.styleFrom(backgroundColor: oscuroCancel),
                  onPressed: _guardar,
                  child: const Text('Guardar'),
                ),
              ),
              const SizedBox(height: 10),
              SizedBox(
                height: 52,
                child: OutlinedButton(onPressed: () => Navigator.pop(context), child: const Text('Cancelar')),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}
