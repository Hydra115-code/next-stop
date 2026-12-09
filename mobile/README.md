# App móvil NextStop

## Ejecutar en Android

1. Inicia el backend desde la carpeta `backend` con `npm run dev`.
2. En Android Studio inicia un emulador; en `lib/core/constants/app_constants.dart` usa `http://10.0.2.2:3000`.
3. Desde `mobile`, ejecuta `flutter pub get` y `flutter run`.

En un teléfono físico, cambia `baseUrl` por la IP local de la PC, por ejemplo `http://192.168.1.20:3000`. Conecta ambos a la misma red y permite Node.js en el firewall de Windows. Comprueba antes `http://IP_DE_LA_PC:3000/health` desde el navegador del teléfono.

Para generar un APK de depuración: `flutter build apk --debug`. El archivo queda en `build/app/outputs/flutter-apk/app-debug.apk`.

## Roles de demostración

Las cuentas y la contraseña común están documentadas en el README de la raíz. La base con ejemplos se crea con `node scripts/crear_bd.mjs --con-datos`; el comando elimina la base actual. Detén primero el servidor y respalda `nextstop.db`.

## Límites que debe conocer quien evalúe

- El chofer comparte ubicación durante el recorrido mientras la app permanece abierta. Al ir a segundo plano, el envío se pausa.
- La vista pública oculta la posición reciente mediante el retraso de seguridad configurado; por eso el mapa puede no coincidir con el GPS en vivo.
- Las ETA son aproximadas y dependen de que la unidad tenga una ubicación pública reciente.
- Los datos con distintivo **Simulada** son de demostración, no un camión real.
