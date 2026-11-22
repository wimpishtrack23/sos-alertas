import 'dart:io';

Future<bool> hayInternet() async {
  try {
    final r = await InternetAddress.lookup('example.com').timeout(const Duration(seconds: 3));
    return r.isNotEmpty && r.first.rawAddress.isNotEmpty;
  } catch (_) {
    return false;
  }
}
