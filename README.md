# Mi anillo

App Android (Flutter + Rust) que lee tu Oura Ring directamente por Bluetooth,
sin la app ni la nube de Oura. Tus datos se quedan en una base SQLite en el teléfono.

- **Flutter** se encarga de la interfaz y del Bluetooth (`flutter_blue_plus`).
- **Rust** hace todo el protocolo del anillo: autenticación, emparejamiento,
  descarga del historial, decodificación y cálculo de métricas. Reutiliza el
  trabajo de ingeniería inversa de [open_oura](https://github.com/Th0rgal/open_oura)
  y [open_health](https://github.com/Th0rgal/open_health) (ambos MIT), conectado
  con [flutter_rust_bridge](https://cjycode.com/flutter_rust_bridge/).

Probado por esos proyectos en Ring 3, Ring 4 y Ring 5.

## Pantallas

- **Hoy**: puntaje de sueño, pasos y días para tu próxima dosis; resumen de la noche, actividad, signos vitales y Wegovy.
- **Sueño**: puntaje, hipnograma con fases (profundo, ligero, REM, despierto), detalles de la noche, pulso nocturno y últimas 7 noches.
- **Actividad**: pasos, calorías (totales y activas), distancia, movimiento por hora, actividad detectada, entrenamientos manuales y últimos 7 días.
- **Salud**: registro de dosis de Wegovy (mg, sitio de inyección con rotación sugerida, síntomas), próxima dosis y bitácora de peso con gráfica e IMC.
- **Progreso**: fotos de frente, lado y espalda con medidas (cuello, pecho, cintura, cadera, brazo, muslo), comparación antes/después.
- **Ajustes**: perfil (sexo, edad, estatura), metas y opciones del anillo.

Todo se guarda solo en el teléfono: los datos del anillo en `oura.db`, tu bitácora en
`journal.json` y las fotos en la carpeta `fotos/` de la app.

## Qué obtienes y qué no

| Sí | No |
| --- | --- |
| Pulso, HRV (RMSSD), pulso en reposo | Puntuaciones 0–100 de Readiness, Sueño y Actividad (las calculan modelos privados de Oura) |
| Temperatura de la piel | Clasificación automática de entrenamientos (solo en la nube de Oura) |
| Fases de sueño (profundo, ligero, REM, despierto) | |
| Actividad (MET), batería, datos crudos | |

## Preparar tu Windows (una sola vez)

1. **Flutter**: instala Flutter estable y Android Studio. Revisa con `flutter doctor`.
2. **Android NDK**: en Android Studio → *SDK Manager* → *SDK Tools* → marca
   **NDK (Side by side)** y **CMake**.
3. **Rust**: instala con [rustup](https://rustup.rs) y agrega los objetivos Android:

   ```powershell
   rustup target add aarch64-linux-android armv7-linux-androideabi x86_64-linux-android
   ```

4. (Solo si cambias `rust/src/api/`) el generador de enlaces:

   ```powershell
   cargo install flutter_rust_bridge_codegen --version 2.13.0 --locked
   flutter_rust_bridge_codegen generate
   ```

## Compilar e instalar

Conecta el teléfono con la depuración USB activada y ejecuta:

```powershell
flutter pub get
flutter run --release
```

La primera compilación tarda varios minutos porque compila el núcleo Rust para Android.

## Primer uso: emparejar el anillo

El anillo solo habla con quien tiene su **clave de 16 bytes**. Como no usamos la app
de Oura, restablecemos el anillo y esta app le instala una clave nueva.

> ⚠️ El restablecimiento **borra los datos que el anillo aún no haya sincronizado**
> y desvincula el anillo de la app de Oura. Si quieres conservar lo que tiene,
> sincronízalo antes en la app de Oura.

1. **Cierra la app de Oura** en el teléfono (o desinstálala) y quita el anillo de
   la lista de dispositivos Bluetooth de Android si aparece.
2. **Restablece el anillo de fábrica.** Con el cargador de Gen3/Gen4 (sin botón):
   1. Quita el anillo del cargador.
   2. Ponlo en el cargador y espera **unos 2 segundos**.
   3. Voltea el cargador (con el anillo) **boca abajo** → espera la luz **azul**.
   4. Vuélvelo **boca arriba** → espera la luz **roja**.
   5. **Boca abajo** → espera **magenta/morado**.
   6. **Boca arriba** → espera **amarillo**. El restablecimiento empezó.
   7. Tras unos minutos la luz **parpadea en azul**: listo.

   (Si tu versión de la app de Oura ofrece restablecer el anillo de fábrica,
   también sirve; hazlo antes de cerrarla.)
3. Abre **Mi anillo** → **Emparejar**. La app crea la clave, la instala en el
   anillo, la guarda en el almacén cifrado de Android y activa las mediciones de
   pulso diurno y SpO2.
4. Ve a **Ajustes → Copiar clave del anillo** y guárdala en tu gestor de
   contraseñas. Es la única copia; sin ella tendrías que restablecer otra vez.
5. **No vuelvas a configurar el anillo en la app de Oura**: instalaría su propia
   clave y esta app perdería el acceso.

En el cargador, el anillo emparejado con esta app se queda con la luz azul
parpadeando. Eso es normal.

## Uso diario

Pulsa **Sincronizar** con el anillo cerca. Es incremental: solo descarga lo nuevo.
Las métricas de sueño de una noche aparecen después de sincronizar por la mañana.

## Estructura

```
lib/
  main.dart               Pantallas (inicio, ajustes)
  ring/ring_service.dart  Bluetooth: escanear, conectar, pasar bytes a Rust
  ring/key_store.dart     Clave del anillo en almacenamiento cifrado
  src/rust/               Enlaces generados (no editar a mano)
rust/
  src/api/ring.rs         API que ve Dart (RingLink, resúmenes)
  src/internal.rs         Transporte y runtime internos
```

## Avisos

- Proyecto no oficial, sin relación con Oura. Comunicarse con el anillo así está
  fuera de los términos de Oura; úsalo bajo tu propio riesgo.
- Una actualización de firmware del anillo podría romper la compatibilidad.
- `flutter_blue_plus` es gratis para uso personal; para uso comercial requiere licencia.
