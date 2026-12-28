import 'package:google_sign_in_web/web_only.dart' as web;
import 'package:material_ui/material_ui.dart';

/// Botón oficial de Google Identity Services, el único modo de obtener un ID token en web.
Widget render() => web.renderButton(
  configuration: web.GSIButtonConfiguration(
    size: web.GSIButtonSize.large,
    shape: web.GSIButtonShape.pill,
    text: web.GSIButtonText.continueWith,
  ),
);
