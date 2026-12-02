import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'modelos.dart';
import 'red.dart';
import 'serial.dart';

enum Fase { inicio, enviando, enviada, cancelada }

/// Un solo controlador para toda la app (suficiente para un proyecto escolar).
final ctrl = Controlador();

class Controlador extends ChangeNotifier {
  // ---- Ajustes guardados ----
  bool cargado = false;
  bool consentimiento = false; // RNF-04
  bool simulacro = true; // true = no se mandan SMS ni llamadas reales
  List<Contacto> contactos = [];

  // ---- Estado del sistema (RF-01, RF-12) ----
  bool btEncendido = false;
  bool gpsActivo = false;
  bool hayDatos = true;
  double? lat;
  double? lon;

  // ---- Botón SOS por Bluetooth (RF-02, RF-03) ----
  bool conectado = false;
  String estadoBt = 'Empareja tu botón en Ajustes > Bluetooth y elígelo aquí';
  String? ultimaDireccion;
  String? ultimoNombre;
  String? nombreConectado;
  String ultimaLinea = '';
  List<Map<String, String>> emparejados = [];

  // ---- Alerta ----
  Fase fase = Fase.inicio;
  String origenAlerta = 'app';
  int _sesion = 0; // sube cada vez que se inicia o cancela: corta envíos viejos

  final _avisos = StreamController<String>.broadcast();
  Stream<String> get avisos => _avisos.stream;

  // Bluetooth clásico (SPP) con código nativo en MainActivity.kt
  static const _canal = MethodChannel('sos/bt');
  static const _canalEventos = EventChannel('sos/bt_eventos');

  Timer? _timerBt;
  Timer? _timerEstado;
  StreamSubscription? _subBt;
  bool _ocupado = false;
  bool _arrancado = false;
  bool _refrescando = false;
  bool _quiereConexion = false; // busca el llavero solo si esta activada la búsqueda automática
  bool get buscarSiempre => _quiereConexion;

  List<Contacto> get activos => contactos.where((c) => c.activo).toList();

  Future<void> iniciar() async {
    final p = await SharedPreferences.getInstance();
    consentimiento = p.getBool('consentimiento') ?? false;
    simulacro = p.getBool('simulacro') ?? true;
    ultimaDireccion = p.getString('btDireccion');
    ultimoNombre = p.getString('btNombre');
    // Búsqueda automática: activa por defecto en cuanto ya hay un llavero guardado.
    _quiereConexion = ultimaDireccion != null && (p.getBool('btAuto') ?? true);
    final js = p.getString('contactos');
    if (js != null) {
      try {
        contactos = (jsonDecode(js) as List)
            .map((e) => Contacto.fromJson(e as Map<String, dynamic>))
            .toList();
      } catch (_) {}
    }
    if (contactos.isEmpty) contactos = Contacto.predeterminados();
    if (ultimaDireccion != null) {
      estadoBt = _quiereConexion ? 'Buscando el llavero...' : 'Búsqueda en pausa';
    }
    cargado = true;
    notifyListeners();
    if (consentimiento) _arrancar();
  }

  @override
  void dispose() {
    _timerBt?.cancel();
    _timerEstado?.cancel();
    _subBt?.cancel();
    super.dispose();
  }

  // ---------- Consentimiento y permisos (RNF-04) ----------
  Future<void> aceptarPrivacidad() async {
    consentimiento = true;
    (await SharedPreferences.getInstance()).setBool('consentimiento', true);
    notifyListeners();
    try {
      await Geolocator.requestPermission();
    } catch (_) {}
    if (!kIsWeb) {
      try {
        await _canal.invokeMethod<bool>('permiso');
      } catch (_) {}
    }
    _arrancar();
  }

  void _arrancar() {
    if (_arrancado) return;
    _arrancado = true;
    refrescarEstado();
    _timerEstado = Timer.periodic(const Duration(seconds: 20), (_) => refrescarEstado());
    if (!kIsWeb) {
      _subBt = _canalEventos.receiveBroadcastStream().listen(_llegoDelBoton, onError: (_) {});
      _timerBt = Timer.periodic(const Duration(seconds: 6), (_) => _reconectar()); // RNF-02
      _reconectar();
      _iniciarServicio(); // RNF-07: sigue escuchando el botón con la pantalla apagada
    }
  }

  /// Servicio en primer plano (notificación fija "SOS Alertas activo").
  Future<void> _iniciarServicio() async {
    try {
      await _canal.invokeMethod('iniciarServicio');
    } catch (e) {
      debugPrint('Servicio: $e');
    }
  }

  // ---------- Estado del sistema ----------
  Future<void> refrescarEstado() async {
    if (!consentimiento || _refrescando) return;
    _refrescando = true;
    try {
      if (!kIsWeb) {
        try {
          btEncendido = await _canal.invokeMethod<bool>('encendido') ?? false;
        } catch (_) {
          btEncendido = false;
        }
      }
      try {
        final servicio = await Geolocator.isLocationServiceEnabled();
        final permiso = await Geolocator.checkPermission();
        gpsActivo = servicio &&
            permiso != LocationPermission.denied &&
            permiso != LocationPermission.deniedForever;
      } catch (_) {
        gpsActivo = false;
      }
      if (gpsActivo) {
        final p = await _posicion(seg: 6, pedir: false);
        if (p != null) {
          lat = p.latitude;
          lon = p.longitude;
        }
      }
      hayDatos = await hayInternet();
    } finally {
      _refrescando = false;
      notifyListeners();
    }
  }

  Future<Position?> _posicion({int seg = 8, bool pedir = true}) async {
    try {
      var permiso = await Geolocator.checkPermission();
      if (permiso == LocationPermission.denied && pedir) {
        permiso = await Geolocator.requestPermission();
      }
      if (permiso == LocationPermission.denied || permiso == LocationPermission.deniedForever) {
        return null;
      }
      return await Geolocator.getCurrentPosition(
        locationSettings: LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: seg),
        ),
      );
    } catch (_) {
      try {
        return await Geolocator.getLastKnownPosition();
      } catch (_) {
        return null;
      }
    }
  }

  /// Botón "Activar" de los avisos del sistema.
  Future<void> activarUbicacion() async {
    try {
      final permiso = await Geolocator.checkPermission();
      if (permiso == LocationPermission.denied) {
        await Geolocator.requestPermission();
      } else if (permiso == LocationPermission.deniedForever) {
        await Geolocator.openAppSettings();
      } else if (!await Geolocator.isLocationServiceEnabled()) {
        await Geolocator.openLocationSettings();
      }
    } catch (_) {}
    await refrescarEstado();
  }

  // ---------- Contactos (RF-04, RF-05) ----------
  Future<void> _guardarContactos() async {
    (await SharedPreferences.getInstance())
        .setString('contactos', jsonEncode(contactos.map((c) => c.toJson()).toList()));
  }

  void activar(Contacto c, bool v) {
    c.activo = v;
    _guardarContactos();
    notifyListeners();
  }

  int get extras => contactos.where((c) => c.esExtra).length;
  bool get puedeAgregarFamiliar => extras < maxFamiliaresExtra && fase != Fase.enviando;

  /// Agrega un familiar extra (máximo [maxFamiliaresExtra]). Devuelve null si no se pudo.
  Contacto? agregarFamiliar({required String nombre, required String telefono, required String mensaje}) {
    if (!puedeAgregarFamiliar) return null;
    final usados = contactos.where((c) => c.esExtra).map((c) => c.extra).toSet();
    final c = Contacto(
      categoria: Categoria.familiar,
      nombre: nombre,
      telefono: telefono,
      mensaje: mensaje,
      extra: usados.contains(1) ? 2 : 1,
    );
    contactos.add(c);
    _guardarContactos();
    notifyListeners();
    return c;
  }

  /// Solo se pueden quitar los familiares extra; los 3 contactos fijos se quedan.
  void eliminarContacto(Contacto c) {
    if (!c.esExtra || fase == Fase.enviando) return;
    contactos.remove(c);
    _guardarContactos();
    notifyListeners();
  }

  /// Abre la lista de contactos del celular y devuelve {nombre, telefono}, o null si se cancela.
  Future<Map<String, String>?> elegirDeContactos() async {
    if (kIsWeb) return null;
    try {
      final r = await _canal.invokeMethod<Map<dynamic, dynamic>>('elegirContacto');
      if (r == null) return null;
      return {
        'nombre': (r['nombre'] ?? '').toString(),
        'telefono': (r['telefono'] ?? '').toString(),
      };
    } catch (e) {
      debugPrint('Elegir contacto: $e');
      return null;
    }
  }

  void guardarContacto(Contacto c, {required String nombre, required String telefono, required String mensaje}) {
    c.nombre = nombre;
    c.telefono = telefono;
    c.mensaje = mensaje;
    _guardarContactos();
    notifyListeners();
  }

  /// Simulacro: la alerta se recorre completa pero sin mandar SMS ni llamar.
  Future<void> setSimulacro(bool v) async {
    if (!v && !kIsWeb) {
      var ok = false;
      try {
        ok = await _canal.invokeMethod<bool>('permisosEnvio') ?? false;
      } catch (_) {}
      if (!ok) {
        _avisos.add('Faltan los permisos de SMS y llamadas: el modo simulacro sigue activo.');
        return;
      }
    }
    if (!v && kIsWeb) {
      _avisos.add('En la web solo se puede simular: los SMS y llamadas salen del celular.');
      return;
    }
    simulacro = v;
    (await SharedPreferences.getInstance()).setBool('simulacro', v);
    notifyListeners();
  }

  // ---------- Alerta (RF-06 a RF-11) ----------
  String get enlaceMapa => lat == null ? '(ubicación no disponible)' : 'https://www.google.com/maps?q=$lat,$lon';

  String _textoAlerta(Contacto c) => c.mensaje.replaceAll('[enlace al mapa]', enlaceMapa);

  String _numero(String t) {
    final d = t.replaceAll(RegExp(r'[^0-9+]'), '');
    return RegExp(r'^[0-9]{10}$').hasMatch(d) ? '+52$d' : d; // México por defecto
  }

  Future<void> iniciarAlerta(String origen) async {
    if (fase == Fase.enviando || !consentimiento) return;
    final lista = activos;
    if (lista.isEmpty) {
      _avisos.add('No hay contactos activos. Activa al menos uno en Contactos.');
      return;
    }
    final sesion = ++_sesion;
    origenAlerta = origen;
    fase = Fase.enviando;
    for (final c in contactos) {
      c.envio = Envio.espera;
    }
    notifyListeners();
    HapticFeedback.heavyImpact();
    comando('4'); // luz de alerta en el botón físico

    final pos = await _posicion(seg: 4); // RNF-01: no esperar más de unos segundos
    if (sesion != _sesion) return;
    if (pos != null) {
      lat = pos.latitude;
      lon = pos.longitude;
      notifyListeners();
    }
    _publicarAlerta(); // avisa a la app del llavero (colección "eventos")

    // Primero los mensajes y al final la llamada (la llamada abre el marcador).
    final orden = [
      ...lista.where((c) => !c.esLlamada),
      ...lista.where((c) => c.esLlamada),
    ];
    for (final c in orden) {
      if (sesion != _sesion) return;
      await _enviarA(c, sesion);
    }
    _revisarFin(sesion);
  }

  Future<void> _enviarA(Contacto c, int sesion) async {
    c.envio = Envio.enviando;
    notifyListeners();
    var ok = false;
    for (var i = 0; i < 3 && !ok; i++) {
      ok = await _entregar(c, _textoAlerta(c));
      if (sesion != _sesion) return;
      if (!ok) {
        await Future.delayed(const Duration(seconds: 2)); // RNF-09: reintenta
        if (sesion != _sesion) return;
      }
    }
    c.envio = ok ? Envio.enviado : Envio.error;
    notifyListeners();
  }

  Future<bool> _entregar(Contacto c, String texto) async {
    if (simulacro || kIsWeb) {
      await Future.delayed(const Duration(milliseconds: 1400));
      return true;
    }
    try {
      if (c.esLlamada) {
        await _canal.invokeMethod('llamar', {'numero': _numero(c.telefono)});
      } else {
        await _canal.invokeMethod('sms', {'numero': _numero(c.telefono), 'texto': texto});
      }
      return true;
    } catch (e) {
      debugPrint('Envio a ${c.nombre}: $e');
      return false;
    }
  }

  void _revisarFin(int sesion) {
    if (sesion != _sesion || fase != Fase.enviando) return;
    if (activos.every((c) => c.envio == Envio.enviado)) {
      fase = Fase.enviada;
      HapticFeedback.vibrate();
      notifyListeners();
      _guardarHistorial('enviada');
    }
  }

  /// Botón "Reintentar" de un contacto con error (RNF-09).
  Future<void> reintentar(Contacto c) async {
    if (fase != Fase.enviando || c.envio != Envio.error) return;
    final s = _sesion;
    await _enviarA(c, s);
    _revisarFin(s);
  }

  /// RF-10: detiene el envío y avisa "Falsa alarma" a quienes ya recibieron mensaje.
  Future<void> cancelarAlerta() async {
    if (fase != Fase.enviando) return;
    _sesion++;
    final avisar = <Contacto>[];
    for (final c in activos) {
      if (c.envio == Envio.enviado) {
        c.envio = Envio.avisado;
        if (!c.esLlamada) avisar.add(c);
      } else {
        c.envio = Envio.detenido;
      }
    }
    fase = Fase.cancelada;
    comando('9');
    notifyListeners();
    _guardarHistorial('cancelada');
    _marcarAlertaCancelada();
    for (final c in avisar) {
      await _entregar(c, 'Falsa alarma, estoy bien');
    }
  }

  // ---------- Aviso a la app de emociones (llavero_emociones) ----------
  Future<DocumentReference<Map<String, dynamic>>>? _alertaPublicada;

  /// Escribe la alerta en la colección "eventos" con el mismo formato que usa el llavero,
  /// así aparece en su pestaña Eventos con la ubicación y el botón del mapa.
  void _publicarAlerta() {
    try {
      final f = FirebaseFirestore.instance.collection('eventos').add({
        'tipo': 'alerta',
        'ts': Timestamp.now(),
        'origen': 'sos_alertas',
        'simulacro': simulacro,
        if (lat != null) 'lat': lat,
        if (lon != null) 'lon': lon,
      });
      _alertaPublicada = f;
      f.then((_) {}, onError: (e) => debugPrint('Eventos: $e'));
    } catch (e) {
      debugPrint('Eventos: $e');
    }
  }

  void _marcarAlertaCancelada() {
    _alertaPublicada?.then(
          (r) => r.update({'cancelada': true}),
      onError: (e) => debugPrint('Eventos: $e'),
    );
    _alertaPublicada = null;
  }

  /// Guarda el resultado de la alerta en Firestore (colección "alertas").
  Future<void> _guardarHistorial(String resultado) async {
    try {
      await FirebaseFirestore.instance.collection('alertas').add({
        'fecha': FieldValue.serverTimestamp(),
        'resultado': resultado, // enviada | cancelada
        'origen': origenAlerta, // app | boton
        'simulacro': simulacro,
        'lat': lat,
        'lon': lon,
        'contactos': [
          for (final c in activos) {'nombre': c.nombre, 'categoria': c.categoria.name, 'envio': c.envio.name}
        ],
      });
    } catch (e) {
      debugPrint('Historial: $e');
    }
  }

  void volverAlInicio() {
    fase = Fase.inicio;
    for (final c in contactos) {
      c.envio = Envio.espera;
    }
    notifyListeners();
  }

  // ---------- Comunicación con el botón SOS (ESP32) ----------
  void _estado(String t, {bool? con}) {
    estadoBt = t;
    if (con != null) conectado = con;
    notifyListeners();
  }

  Future<bool> _preparar() async {
    try {
      final permiso = await _canal.invokeMethod<bool>('permiso') ?? false;
      if (!permiso) {
        _estado('Faltan permisos: activa "Dispositivos cercanos" para la app');
        return false;
      }
      final encendido = await _canal.invokeMethod<bool>('encendido') ?? false;
      btEncendido = encendido;
      if (!encendido) {
        _estado('Bluetooth apagado: enciéndelo');
        return false;
      }
      return true;
    } catch (e) {
      _estado('Error de Bluetooth: $e');
      return false;
    }
  }

  Future<void> cargarEmparejados() async {
    if (!await _preparar()) return;
    try {
      final lista = await _canal.invokeMethod<List<dynamic>>('emparejados') ?? [];
      emparejados = [
        for (final e in lista)
          {
            'nombre': ((e as Map)['nombre'] ?? '').toString(),
            'direccion': (e['direccion'] ?? '').toString(),
          }
      ];
      if (emparejados.isEmpty) {
        _estado('No hay dispositivos emparejados: empareja tu botón en Ajustes > Bluetooth');
      } else if (!conectado) {
        _estado('Toca tu botón en la lista');
      }
      notifyListeners();
    } catch (e) {
      _estado('Error al leer emparejados: $e');
    }
  }

  Future<void> abrirAjustesBt() async {
    try {
      await _canal.invokeMethod('ajustes');
    } catch (_) {}
  }

  Future<void> conectarA(String direccion, String nombre) async {
    if (conectado || _ocupado) return;
    _ocupado = true;
    try {
      if (!await _preparar()) return;
      _estado('Conectando con $nombre...');
      await _canal.invokeMethod('conectar', {'direccion': direccion});
      ultimaDireccion = direccion;
      ultimoNombre = nombre;
      nombreConectado = nombre;
      _quiereConexion = true;
      final p = await SharedPreferences.getInstance();
      p.setBool('btAuto', true);
      p.setString('btDireccion', direccion);
      p.setString('btNombre', nombre);
      _estado('Botón conectado', con: true);
      await _enviar('S');
    } on PlatformException catch (e) {
      _estado('No se pudo conectar: ${e.message ?? e.code} (¿está encendido y cerca?)');
    } catch (e) {
      _estado('Error al conectar: $e');
    } finally {
      _ocupado = false;
    }
  }

  Future<void> _reconectar() async {
    if (conectado || _ocupado) return;
    final d = _quiereConexion ? ultimaDireccion : null;
    if (d == null) return;
    await conectarA(d, ultimoNombre ?? 'Botón SOS');
    if (!conectado && _quiereConexion) {
      estadoBt = btEncendido ? 'Buscando el llavero (¿está encendido y cerca?)...' : 'Bluetooth apagado: enciéndelo para buscar el llavero';
      notifyListeners();
    }
  }

  /// SOLO WEB: conecta con el puerto COM Bluetooth que crea Windows al emparejar el botón.
  Future<void> conectarWeb() async {
    if (conectado || _ocupado) return;
    _ocupado = true;
    try {
      _estado('Elige el puerto del botón en la ventana del navegador...');
      await serialWeb.conectar(
        alLinea: _llegoDelBoton,
        alCerrar: () => _llegoDelBoton('#DESCONECTADO'),
      );
      nombreConectado = 'Botón SOS (puerto COM)';
      _estado('Botón conectado', con: true);
      await _enviar('S');
    } catch (e) {
      _estado('No se pudo conectar: $e');
    } finally {
      _ocupado = false;
    }
  }

  /// Activa o pausa la búsqueda automática del llavero (no apaga el Bluetooth del celular).
  Future<void> buscarAuto(bool activa) async {
    if (activa && ultimaDireccion == null) {
      _estado('Primero conecta tu llavero una vez desde "Buscar dispositivos"');
      return;
    }
    _quiereConexion = activa;
    (await SharedPreferences.getInstance()).setBool('btAuto', activa);
    if (activa) {
      _estado('Buscando el llavero...');
      _reconectar();
    } else {
      await _cerrarConexion();
      _estado('Búsqueda en pausa', con: false);
    }
  }

  Future<void> _cerrarConexion() async {
    try {
      if (kIsWeb) {
        await serialWeb.cerrar();
      } else {
        await _canal.invokeMethod('desconectar');
      }
    } catch (_) {}
  }

  /// Pide prender el Bluetooth (Android muestra un aviso y tú aceptas con un toque).
  Future<void> encenderBluetooth() async {
    try {
      final ok = await _canal.invokeMethod<bool>('encenderBt') ?? false;
      btEncendido = ok;
      if (ok) {
        _estado(_quiereConexion ? 'Bluetooth encendido, buscando el llavero...' : 'Bluetooth encendido');
        _reconectar();
      } else {
        _estado('Bluetooth sigue apagado');
      }
    } on PlatformException catch (e) {
      _estado('No se pudo encender el Bluetooth: ${e.message ?? e.code}');
    }
    notifyListeners();
  }

  Future<void> desconectar() async {
    _quiereConexion = false;
    (await SharedPreferences.getInstance()).setBool('btAuto', false);
    try {
      if (kIsWeb) {
        await serialWeb.cerrar();
      } else {
        await _canal.invokeMethod('desconectar');
      }
    } catch (_) {}
    _estado('Botón desconectado', con: false);
  }

  Future<bool> _enviar(String t) async {
    if (kIsWeb) return serialWeb.enviar('$t\n');
    try {
      return await _canal.invokeMethod<bool>('enviar', {'texto': '$t\n'}) ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Órdenes al botón: "4" luz de alerta, "9" apagar.
  Future<bool> comando(String c) async {
    if (!conectado) return false;
    return _enviar(c);
  }

  /// Líneas que manda el botón: "A,seg" (o "SOS") cuando se mantuvo 3 segundos.
  void _llegoDelBoton(dynamic v) {
    final l = v.toString().trim();
    if (l == '#DESCONECTADO') {
      _estado('Botón desconectado, buscando...', con: false);
      return;
    }
    ultimaLinea = l;
    notifyListeners();
    if (RegExp(r'^\W*(A|SOS)(?:\s*,\s*\d+)?\W*$', caseSensitive: false).hasMatch(l)) {
      iniciarAlerta('boton');
    }
  }
}