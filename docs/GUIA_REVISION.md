# Guía de revisión manual

Usa la misma base de datos y backend que la app. Las cuentas de muestra tienen la contraseña `nextstop2026`; sus correos están en la sección “Cuentas de prueba” del README principal. Esta guía sirve para recorrer los flujos antes de entregar el proyecto.

## Preparación

- [ ] Revisar `backend/.env` y confirmar que `DB_PATH` apunte a la base que se quiere probar.
- [ ] Iniciar el backend y confirmar `http://localhost:3000/health` (o la IP de la PC desde el teléfono).
- [ ] Asegurar que `mobile/lib/core/constants/app_constants.dart` apunte al host correcto: emulador Android `10.0.2.2`; dispositivo físico, IP local de la PC.
- [ ] Verificar la versión compilada después de cambios de código (hot restart o reinstalar APK).

## Pasajero

- [ ] Iniciar sesión y verificar que aparezcan solo rutas disponibles.
- [ ] Seleccionar una ruta que tenga una unidad activa y recorrer el croquis y sus paradas.
- [ ] Confirmar que la parada más próxima se distinga y que las ETA se actualicen.
- [ ] Confirmar que el estado indique por qué no hay ETA cuando falta ubicación, está vieja, no hay servicio o el camión ya pasó.
- [ ] Verificar el mensaje de datos simulados y el retraso de seguridad cuando correspondan.
- [ ] Abrir avisos de la ruta, cambiar tema y cerrar sesión.

## Chofer

- [ ] Iniciar sesión con cada chofer de ejemplo y verificar ruta, unidad y horario asignados.
- [ ] Sin GPS o sin permiso, intentar iniciar recorrido y comprobar que la app explique cómo habilitarlo.
- [ ] Con permiso, iniciar el recorrido y comprobar el estado y el mensaje de envío GPS.
- [ ] Dejar la app abierta y verificar que la posición se actualice; enviarla a segundo plano y confirmar el aviso de pausa.
- [ ] Finalizar el recorrido y comprobar que deja de compartir GPS.

## Operador y administrador

- [ ] Como operador, consultar unidades y gestionar avisos publicados/borradores.
- [ ] Como administrador, crear y retirar/reactivar rutas; comprobar que no se acepte un nombre repetido.
- [ ] Asignar unidad, chofer y hora a una ruta; comprobar que no aparezcan recursos ocupados y que se respete el intervalo mínimo entre salidas.
- [ ] Retirar una ruta y comprobar que sus unidades y choferes queden libres.
- [ ] Crear/editar identificación de una unidad y comprobar placa y número de serie.
- [ ] Verificar que el estado de la unidad lo actualice el recorrido del chofer, no un selector manual del panel.
- [ ] Crear, publicar, despublicar y eliminar un aviso.

## Antes de entregar

- [ ] No dejar credenciales reales ni claves de correo en el repositorio; revisar `.env` y `.gitignore`.
- [ ] Explicar que ETA/posiciones simuladas son demostrativas y que el GPS del chofer se pausa en segundo plano.
- [ ] Revisar que los datos de prueba no incluyan información personal real.
- [ ] Anotar cualquier limitación que siga abierta y la versión del APK/backend que se mostró.
