import 'dart:async';

import 'package:flutter/material.dart';

import '../controlador.dart';
import '../sos_boton.dart';
import 'alerta_page.dart';
import 'contactos_tab.dart';
import 'dispositivo_tab.dart';
import 'inicio_tab.dart';
import 'privacidad_page.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  int _i = 0;
  StreamSubscription<String>? _sub;

  @override
  void initState() {
    super.initState();
    _sub = ctrl.avisos.listen((t) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));
    });
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: ctrl,
      builder: (context, _) {
        if (!ctrl.cargado) {
          return const Scaffold(body: Center(child: CircularProgressIndicator()));
        }
        if (!ctrl.consentimiento) return const PrivacidadPage();
        if (ctrl.fase != Fase.inicio) return const AlertaPage();

        final paginas = <Widget>[
          InicioTab(onBuscarBoton: () => setState(() => _i = 2)),
          const ContactosTab(),
          const DispositivoTab(),
        ];
        // Desde cualquier sección se puede disparar la alerta.
        final cuerpo = Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Stack(children: [
              Positioned.fill(child: paginas[_i]),
              if (_i != 0) const Positioned(right: 16, bottom: 16, child: SosBoton(tamano: 64)),
            ]),
          ),
        );

        if (MediaQuery.sizeOf(context).width >= 800) {
          return Scaffold(
            body: SafeArea(
              child: Row(children: [
                NavigationRail(
                  selectedIndex: _i,
                  onDestinationSelected: (v) => setState(() => _i = v),
                  labelType: NavigationRailLabelType.all,
                  destinations: const [
                    NavigationRailDestination(
                        icon: Icon(Icons.shield_outlined), selectedIcon: Icon(Icons.shield), label: Text('Inicio')),
                    NavigationRailDestination(
                        icon: Icon(Icons.people_outline), selectedIcon: Icon(Icons.people), label: Text('Contactos')),
                    NavigationRailDestination(
                        icon: Icon(Icons.bluetooth), selectedIcon: Icon(Icons.bluetooth_connected), label: Text('Dispositivo')),
                  ],
                ),
                const VerticalDivider(width: 1),
                Expanded(child: cuerpo),
              ]),
            ),
          );
        }

        return Scaffold(
          body: SafeArea(child: cuerpo),
          bottomNavigationBar: NavigationBar(
            selectedIndex: _i,
            onDestinationSelected: (v) => setState(() => _i = v),
            destinations: const [
              NavigationDestination(icon: Icon(Icons.shield_outlined), selectedIcon: Icon(Icons.shield), label: 'Inicio'),
              NavigationDestination(icon: Icon(Icons.people_outline), selectedIcon: Icon(Icons.people), label: 'Contactos'),
              NavigationDestination(icon: Icon(Icons.bluetooth), selectedIcon: Icon(Icons.bluetooth_connected), label: 'Dispositivo'),
            ],
          ),
        );
      },
    );
  }
}
