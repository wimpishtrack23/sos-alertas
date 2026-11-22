/// Version para el celular: no se usa (en Android la conexion la hace MainActivity.kt).
class SerialWeb {
  bool get disponible => false;

  Future<void> conectar({
    required void Function(String linea) alLinea,
    required void Function() alCerrar,
  }) async {
    throw UnsupportedError('Solo disponible en el navegador');
  }

  Future<bool> enviar(String texto) async => false;

  Future<void> cerrar() async {}
}

final serialWeb = SerialWeb();