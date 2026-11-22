// Elige la version correcta segun la plataforma:
//  - en Chrome/Edge (web) usa serial_web.dart (Web Serial)
//  - en el celular usa serial_stub.dart (no hace nada)
export 'serial_stub.dart' if (dart.library.js_interop) 'serial_web.dart';