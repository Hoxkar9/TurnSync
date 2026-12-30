import 'package:flutter/widgets.dart';

enum Section {
  roster('Mi cuadrante', 'My schedule'),
  swaps('Cambios de turno', 'Shift swaps'),
  desturnes('Desturnes', 'Off-roster shifts'),
  leave('Vacaciones y permisos', 'Holidays and leave'),
  agreement('Convenio colectivo', 'Collective agreement'),
  alerts('Notificaciones', 'Notifications'),
  settings('Ajustes', 'Settings');

  const Section(this.es, this.en);
  final String es;
  final String en;
}

extension Strings on BuildContext {
  bool get spanish => Localizations.localeOf(this).languageCode == 'es';
  String tr(String es, String en) => spanish ? es : en;
  String label(Section section) => tr(section.es, section.en);
  String get login => tr('Iniciar sesión', 'Sign in');
  String get enter => tr('Entrar en la demo', 'Enter demo');
  String get welcome =>
      tr('Tus turnos, en un solo lugar.', 'Your shifts, all in one place.');
  String get account => tr('Cuenta de demostración', 'Demo account');
  String get notice => tr(
    'Acceso local con datos ficticios.',
    'Local access with fictional data.',
  );
  String get menu => tr('Menú principal', 'Main menu');
  String get logout => tr('Cerrar sesión', 'Sign out');
  String get placeholder => tr(
    'Sección de demostración. Sin datos disponibles.',
    'Demo section. No data available.',
  );
}
