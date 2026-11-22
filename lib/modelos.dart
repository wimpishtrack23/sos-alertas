import 'package:flutter/material.dart';

const rojoSos = Color(0xFFD93A32);
const verdeOk = Color(0xFF2E7D6B);
const oscuroCancel = Color(0xFF27313B);
const fondoApp = Color(0xFFF3F4F6);

const mensajeBase = 'Necesito ayuda. Esta es mi ubicación actual: [enlace al mapa]';

/// Cuántos familiares extra se pueden agregar (además de los 3 contactos fijos).
const maxFamiliaresExtra = 2;

enum Categoria { familiar, policia, central }

extension CategoriaX on Categoria {
  String get nombre => switch (this) {
    Categoria.familiar => 'Familiar',
    Categoria.policia => 'Policía',
    Categoria.central => 'Central de alarmas',
  };

  IconData get icono => switch (this) {
    Categoria.familiar => Icons.favorite_border,
    Categoria.policia => Icons.shield_outlined,
    Categoria.central => Icons.headset_mic_outlined,
  };
}

enum Envio { espera, enviando, enviado, error, detenido, avisado }

extension EnvioX on Envio {
  String get texto => switch (this) {
    Envio.espera => 'En espera',
    Envio.enviando => 'Enviando',
    Envio.enviado => 'Enviado',
    Envio.error => 'Error',
    Envio.detenido => 'Envío detenido',
    Envio.avisado => 'Avisado',
  };
}

class Contacto {
  Contacto({
    required this.categoria,
    required this.nombre,
    required this.telefono,
    required this.mensaje,
    this.activo = true,
    this.extra = 0,
  });

  final Categoria categoria;
  String nombre;
  String telefono;
  String mensaje;
  bool activo;
  final int extra; // 0 = contacto fijo; 1 o 2 = familiar extra agregado por la persona
  Envio envio = Envio.espera; // estado del envío durante una alerta (no se guarda)

  bool get esExtra => extra > 0;

  /// Nombre que se muestra: "Familiar", "Familiar 2", "Familiar 3", "Policía"...
  String get titulo => esExtra ? 'Familiar ${extra + 1}' : categoria.nombre;

  /// A la policía se le avisa con una llamada, no con un mensaje.
  bool get esLlamada => categoria == Categoria.policia;

  Map<String, dynamic> toJson() => {
    'categoria': categoria.name,
    'nombre': nombre,
    'telefono': telefono,
    'mensaje': mensaje,
    'activo': activo,
    'extra': extra,
  };

  factory Contacto.fromJson(Map<String, dynamic> j) => Contacto(
    categoria: Categoria.values.byName(j['categoria'] as String),
    nombre: (j['nombre'] ?? '') as String,
    telefono: (j['telefono'] ?? '') as String,
    mensaje: (j['mensaje'] ?? mensajeBase) as String,
    activo: (j['activo'] ?? true) as bool,
    extra: (j['extra'] ?? 0) as int,
  );

  static List<Contacto> predeterminados() => [
    Contacto(categoria: Categoria.familiar, nombre: 'Ana Martínez', telefono: '618 123 4567', mensaje: mensajeBase),
    Contacto(categoria: Categoria.policia, nombre: 'Policía Municipal', telefono: '911', mensaje: mensajeBase),
    Contacto(categoria: Categoria.central, nombre: 'Central de monitoreo', telefono: '618 555 0100', mensaje: mensajeBase),
  ];
}