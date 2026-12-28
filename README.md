# Hogar · app

Cliente Flutter de [Hogar](https://github.com/Sechuam/hogar), una API para parejas y compañeros de
piso: gastos comunes con reparto, saldos y "quién debe a quién", y tareas de casa. La app **no mueve
dinero**: solo registra y calcula.

| Pieza | Elección |
|---|---|
| Framework | Flutter 3.50 (Android, iOS y web) |
| Estado / DI | Riverpod 3, sin generación de código |
| Navegación | go_router, con redirección según la sesión |
| HTTP | Dio, con renovación de sesión compartida ante 401 |
| Interfaz | Material 3 con tema propio (claro y oscuro), componentes, animaciones y gráficos propios en `core/ui` |
| Dinero | `Decimal`; nunca `double`. Se envía a la API como texto (`"42.50"`) |
| Tests | `flutter_test`; widgets probados contra una API falsa (sin mocks de repositorios) |

## Qué hace

- Registro e inicio de sesión con email; la sesión se recupera al arrancar.
- Hogares: crear, unirse con un código de invitación, invitar y salir.
- Plan FREE/PREMIUM con el uso frente a sus límites (miembros, espacio, historial visible).
- Gastos: listar, crear y borrar; resumen del mes con el reparto por categorías; avisos de la API
  sobre el reparto.
- Facturas: adjuntar un PDF o una foto a un gasto, verla o descargarla y quitarla.
- Ingresos: los propios (puntuales o recurrentes) y el reparto de cada mes entre los miembros; el
  propietario elige si los gastos se reparten a partes iguales o según ingresos.
- Saldos (con barra a favor/en contra) y pagos sugeridos para quedar en paz; "Registrar" anota el pago tras confirmarlo.
- Tareas: resumen (vencidas, para hoy, más adelante), crear (con periodicidad y asignado), completar y
  deshacer si era puntual.
- Apariencia: tema del sistema, claro u oscuro (menú de la cuenta); se guarda en el dispositivo.

Cuenta: recuperar la contraseña y verificar el email por enlace, entrar con Google y Apple (si se
configuran), y borrar la cuenta desde la propia app.

### Google y Apple

Sin configurar no se muestran. Los identificadores no son secretos y se pasan al compilar:

| `--dart-define` | Valor |
|---|---|
| `GOOGLE_WEB_CLIENT_ID` | Client ID de tipo *web* (lo usan las tres plataformas) |
| `GOOGLE_IOS_CLIENT_ID` | Client ID de tipo *iOS*; su versión invertida va además en `CFBundleURLTypes` de `Info.plist` |
| `APPLE_CLIENT_ID` | Bundle ID de iOS, con la capacidad *Sign in with Apple* activada en Xcode |

En Android hay que registrar además en Google Cloud un client ID *Android* con la huella SHA-1 de la clave
de firma. La API debe aceptar los mismos identificadores (`GOOGLE_CLIENT_IDS`, `APPLE_CLIENT_IDS`).

## Arrancar

Necesita la API en marcha (ver el README del backend). Para la versión web, la API debe permitir el
origen de la app:

```bash
# en el repo del backend
CORS_ALLOWED_ORIGINS=http://localhost:5000 docker compose up --build
```

```bash
flutter pub get
flutter run -d chrome --web-port 5000
```

Para servir la versión compilada: `flutter build web && python3 tool/serve_web.py 5000`.

Otra URL de API: `--dart-define=API_BASE_URL=https://api.ejemplo.test`. En el emulador de Android,
`localhost` es el propio emulador: usa `--dart-define=API_BASE_URL=http://10.0.2.2:8080`.

## Tests

```bash
flutter analyze
flutter test
```

- `test/core`: cliente HTTP (un único refresh entre 401 concurrentes, sesión caducada, errores
  ProblemDetail) y dinero.
- `test/app`: redirecciones del router (incluida la vuelta a la ruta pedida tras restaurar la sesión).
- `test/features`: pantallas reales con providers y repositorios reales; solo se sustituye el
  `ApiClient` por uno con un adaptador HTTP falso (`test/support/fake_api.dart`), y se comprueba
  el cuerpo exacto de lo que se envía.

## Estructura

```
lib/
├── app/            # MaterialApp y rutas
├── core/           # api/ (cliente, errores), auth/ (tokens), money/, ui/ (vistas comunes)
└── features/<f>/   # data/ (modelos, repositorio, providers) y presentation/ (pantallas)
```

Decisiones de diseño en [docs/DECISIONS.md](docs/DECISIONS.md).
