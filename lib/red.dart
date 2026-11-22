// Revisa si hay internet: version del celular (dart:io) o de la web.
export 'red_web.dart' if (dart.library.io) 'red_io.dart';
