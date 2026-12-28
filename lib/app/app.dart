import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/ui/theme.dart';
import '../core/ui/theme_mode.dart';
import 'router.dart';

class HogarApp extends ConsumerWidget {
  const HogarApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return MaterialApp.router(
      title: 'Hogar',
      debugShowCheckedModeBanner: false,
      // La app solo está en español: calendarios, menús y lectores de pantalla también, sea cual sea el
      // idioma del dispositivo. En iOS hace falta además `CFBundleLocalizations` (Info.plist).
      locale: const Locale('es'),
      supportedLocales: const [Locale('es')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: ref.watch(themeModeProvider),
      routerConfig: ref.watch(routerProvider),
    );
  }
}
