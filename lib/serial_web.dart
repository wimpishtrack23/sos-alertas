import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:typed_data';

// ---- Web Serial API (Chrome y Edge) ----
extension type _Serial(JSObject _) implements JSObject {
  external JSPromise<_Port> requestPort();
}

extension type _Port(JSObject _) implements JSObject {
  external JSPromise<JSAny?> open(JSObject opciones);
  external JSPromise<JSAny?> close();
  external _Readable? get readable;
  external _Writable? get writable;
}

extension type _Readable(JSObject _) implements JSObject {
  external _Reader getReader();
}

extension type _Reader(JSObject _) implements JSObject {
  external JSPromise<_Resultado> read();
  external JSPromise<JSAny?> cancel();
  external void releaseLock();
}

extension type _Resultado(JSObject _) implements JSObject {
  external bool get done;
  external JSUint8Array? get value;
}

extension type _Writable(JSObject _) implements JSObject {
  external _Writer getWriter();
}

extension type _Writer(JSObject _) implements JSObject {
  external JSPromise<JSAny?> write(JSUint8Array datos);
  external void releaseLock();
}

_Serial? _navegadorSerial() {
  final nav = globalContext.getProperty<JSAny?>('navigator'.toJS);
  if (nav == null || nav.isUndefinedOrNull) return null;
  final s = (nav as JSObject).getProperty<JSAny?>('serial'.toJS);
  if (s == null || s.isUndefinedOrNull) return null;
  return _Serial(s as JSObject);
}

// El navegador no suelta el puerto si recargas con "R" (hot restart): lo guardamos
// en la ventana para poder cerrarlo la proxima vez que se conecte.
const _clave = '__llaveroSerial';

Future<void> _cerrarAnterior() async {
  final h = globalContext.getProperty<JSAny?>(_clave.toJS);
  if (h == null || h.isUndefinedOrNull) return;
  globalContext.setProperty(_clave.toJS, null);
  final o = h as JSObject;
  JSAny? campo(String n) => o.getProperty<JSAny?>(n.toJS);
  final escritor = campo('writer');
  final lector = campo('reader');
  final puerto = campo('port');
  try {
    if (escritor != null && !escritor.isUndefinedOrNull) _Writer(escritor as JSObject).releaseLock();
  } catch (_) {}
  try {
    if (lector != null && !lector.isUndefinedOrNull) await _Reader(lector as JSObject).cancel().toDart;
  } catch (_) {}
  try {
    if (lector != null && !lector.isUndefinedOrNull) _Reader(lector as JSObject).releaseLock();
  } catch (_) {}
  try {
    if (puerto != null && !puerto.isUndefinedOrNull) await _Port(puerto as JSObject).close().toDart;
  } catch (_) {}
}

void _guardar({_Port? puerto, _Reader? lector, _Writer? escritor}) {
  final actual = globalContext.getProperty<JSAny?>(_clave.toJS);
  final h = (actual == null || actual.isUndefinedOrNull) ? JSObject() : actual as JSObject;
  if (puerto != null) h.setProperty('port'.toJS, puerto);
  if (lector != null) h.setProperty('reader'.toJS, lector);
  if (escritor != null) h.setProperty('writer'.toJS, escritor);
  globalContext.setProperty(_clave.toJS, h);
}

class SerialWeb {
  _Port? _puerto;
  _Reader? _lector;
  _Writer? _escritor;
  String _resto = '';

  bool get disponible => _navegadorSerial() != null;

  /// Abre la ventana del navegador para elegir el puerto COM del llavero.
  /// Debe llamarse desde un toque de boton.
  Future<void> conectar({
    required void Function(String linea) alLinea,
    required void Function() alCerrar,
  }) async {
    final serial = _navegadorSerial();
    if (serial == null) {
      throw UnsupportedError('Este navegador no tiene Web Serial. Usa Chrome o Edge.');
    }
    await _limpiar();
    await _cerrarAnterior();
    final puerto = await serial.requestPort().toDart;
    final opciones = JSObject();
    opciones.setProperty('baudRate'.toJS, 115200.toJS);
    try {
      await puerto.open(opciones).toDart.timeout(const Duration(seconds: 25));
    } on TimeoutException {
      throw Exception('El puerto no respondio. Prueba el otro puerto COM del llavero.');
    }

    _puerto = puerto;
    _resto = '';
    _escritor = puerto.writable!.getWriter();
    _guardar(puerto: puerto, escritor: _escritor);
    _leer(puerto, alLinea, alCerrar);
  }

  Future<void> _leer(_Port puerto, void Function(String) alLinea, void Function() alCerrar) async {
    final lector = puerto.readable!.getReader();
    _lector = lector;
    _guardar(lector: lector);
    try {
      while (true) {
        final r = await lector.read().toDart;
        if (r.done) break;
        final v = r.value;
        if (v == null) continue;
        _resto += utf8.decode(v.toDart, allowMalformed: true).replaceAll('\r', '\n');
        while (true) {
          final i = _resto.indexOf('\n');
          if (i < 0) break;
          final linea = _resto.substring(0, i).trim();
          _resto = _resto.substring(i + 1);
          if (linea.isNotEmpty) alLinea(linea);
        }
      }
    } catch (_) {
      // el puerto se cerro o se desconecto el llavero
    }
    if (identical(_puerto, puerto)) {
      await _limpiar();
      alCerrar();
    }
  }

  Future<bool> enviar(String texto) async {
    final e = _escritor;
    if (e == null) return false;
    try {
      await e.write(Uint8List.fromList(utf8.encode(texto)).toJS).toDart;
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> _limpiar() async {
    final puerto = _puerto;
    final lector = _lector;
    final escritor = _escritor;
    _puerto = null;
    _lector = null;
    _escritor = null;
    globalContext.setProperty(_clave.toJS, null);
    try {
      escritor?.releaseLock();
    } catch (_) {}
    try {
      await lector?.cancel().toDart;
    } catch (_) {}
    try {
      lector?.releaseLock();
    } catch (_) {}
    try {
      await puerto?.close().toDart;
    } catch (_) {}
  }

  Future<void> cerrar() => _limpiar();
}

final serialWeb = SerialWeb();