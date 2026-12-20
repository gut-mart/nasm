# TODO — Tareas pendientes

Este archivo recoge mejoras y limitaciones conocidas del proyecto que se han
decidido **posponer conscientemente**, no olvidar. Cada entrada explica qué
falta, por qué se aplazó y qué haría falta para abordarla.

---

## Pendientes técnicos

- **Señales externas en `lib_wait_key`.** Ctrl-C ya se trata como tecla, pero
  un `kill` (SIGTERM) mientras se espera sigue matando el proceso con el
  terminal en modo raw y el cursor oculto. Haría falta instalar manejadores
  con `rt_sigaction` (y su `sa_restorer`) que restauren el terminal. Se
  pospone porque solo `test_console` usa hoy `lib_wait_key`.
- **Desviación de 1–2 px en líneas recortadas.** `lib_draw_linecval` trunca a
  píxeles enteros el punto de recorte y arranca Bresenham desde ahí, así que
  una línea que viene de muy lejos puede separarse 1 o 2 píxeles de la recta
  ideal. Corregirlo exige arrancar Bresenham con el error acumulado en el
  punto de recorte. No afecta a líneas con los extremos cerca de la pantalla.
- **`FB_ERR_BPP` sin verificar en hardware.** El rechazo de profundidades
  distintas de 16/24/32 bpp solo está probado con una `ScreenInfo` falsa; no
  hay ningún equipo con framebuffer de 8 o 15 bpp. Verificar cuando lo haya.

---

## Funcionalidad futura

- `draw_text` — requiere librería de fuentes bitmap, más trabajo que el resto.
- `lib/math/int64` o `lib/math/uint32` — cuando se necesiten coordenadas
  grandes, contadores de ticks de 64 bits, o operaciones de máscara sin signo.
- `lib/chrono` — ampliar con más benchmarks: `bench_pixel`, `bench_line`,
  `bench_circle`. Permitirá comparar el coste relativo de cada primitiva.
  Deben seguir el esquema de `bench_rect`: calentamiento, varias pasadas y
  mínimo + media.
- Operaciones de color: brillo, fade, mezcla — primer usuario real de
  `lib_math_clamp_int32fast` para limitar canales RGB a [0, 255].

**Nota (2026-11-28):** en `~/bin` del Tecra M10 hay binarios fechados el
2026-07-05 de `draw_text`, `bench_pixel`, `bench_line`, `bench_circle`,
`blend`, `bright` y `fade`, pero sus fuentes no están en este repositorio ni
en el remoto. Los tres primeros puntos de arriba hay que rehacerlos desde
cero; esos binarios sirven solo como referencia de comportamiento y no deben
borrarse.

Ya completados y retirados de esta lista (ver «Resuelto»): la potencia entera
`pow` de `lib/math/int32` y la inclusión de los comandos `tools/math` en
`run_tests.sh`.

---

## Convenciones de este archivo

- Cuando un item se complete, **no borrarlo**: marcarlo como hecho y mover a
  una sección "Resuelto" al final, con la fecha.
- Cada item nuevo debe explicar: qué es, por qué se pospone, y qué haría falta
  para abordarlo.

---

## Resuelto

### `fb_core` no comprueba el código de retorno de los `ioctl`

**Resuelto:** 2026-05-12

Tras cada `syscall` de `ioctl` se comprueba `cmp rax, 0 / jl .error_ioctl`.
El handler cierra el file descriptor antes de retornar `rax = -1`.

**Ubicación:** `lib/graph/core/lib_fb_core.asm`

---

### Validación de overflow en `lib_string_int32cval`

**Resuelto:** 2026-05-12

Añadido conteo de dígitos tras la validación de caracteres. Límites: decimal=10,
hexadecimal=8, octal=11, binario=32. CF=1 si se supera el límite.

**Ubicación:** `lib/cnv/string_int32/lib_string_int32cval.asm`

---

### Doble salto de línea al final de mensajes de éxito

**Resuelto:** 2026-05-12

Eliminada la llamada a `print_nl` redundante en `draw_pixel` y `draw_rect`.

**Ubicación:**
- `comandos/monitor/draw_pixel/draw_pixel.asm`
- `comandos/monitor/draw_rect/draw_rect.asm`

---

### Comando `draw_line` con Bresenham y clipping Cohen-Sutherland

**Resuelto:** 2026-05-12

`lib_draw_linecval` implementa Cohen-Sutherland (CF=1 si totalmente fuera).
`lib_draw_linefast` implementa Bresenham para los 8 octantes.

**Ubicación:**
- `lib/graph/draw/line/lib_draw_linecval.asm`
- `lib/graph/draw/line/lib_draw_linefast.asm`
- `comandos/monitor/draw_line/draw_line.asm`

---

### Comando `screenshot` y librería `lib_bmp_write`

**Resuelto:** 2026-05-12

`lib_bmp_write` construye cabecera BMP de 54 bytes y convierte BGRA→BGR.

**Ubicación:**
- `lib/graph/bmp/lib_bmp_write.asm`
- `comandos/monitor/screenshot/screenshot.asm`

---

### Control de cursor y espera de tecla (`lib_console` + `fb_run.sh`)

**Resuelto:** 2026-05-12

`lib_console.asm` aporta `lib_cursor_hide`, `lib_cursor_show` y `lib_wait_key`.
`fb_run.sh` gestiona el cursor del TTY físico de forma transparente.

**Ubicación:**
- `lib/io/lib_console.asm`
- `scripts/fb_run/fb_run.sh`

---

### Segfault en `lib_bmp_write` por lectura qword de slot dword

**Resuelto:** 2026-05-22

`bytes_por_fila` guardado como dword pero leído como qword producía un valor
basura (~4M) que hacía escribir fuera del buffer. Corregido con `movzx rax, eax`
y slot ampliado a qword.

**Ubicación:** `lib/graph/bmp/lib_bmp_write.asm`

---

### `lib/math/int32` — abs, min, max, clamp (versión monolítica inicial)

**Resuelto:** 2026-05-24

Primera versión en archivo único `lib_math_int32.asm`. Eliminado en refactor
posterior (ver siguiente entrada).

---

### `lib/chrono` — medición de ciclos con RDTSC/RDTSCP y `bench_rect`

**Resuelto:** 2026-05-24

`lib_rdtsc.asm` detecta RDTSCP vs RDTSC via CPUID. `bench_rect` mide el coste
de un rectángulo de pantalla completa. Medición en Tecra M10 (1280×800, RDTSC):
**3.494.920 ticks** (~2.2ms a 1.6GHz).

**Ubicación:**
- `lib/chrono/lib_rdtsc.asm`
- `comandos/chrono/bench_rect/bench_rect.asm`

---

### Refactor `lib/math/int32` — separar en fast+cval por operación

**Resuelto:** 2026-05-26

Eliminado el monolítico. Cada operación (abs, min, max, clamp) tiene ahora dos
archivos independientes siguiendo el patrón del proyecto: `fast` (motor) y
`cval` (escudo con CF). Comandos CLI en `comandos/tools/math/`.

---

### Normas del proyecto documentadas

**Resuelto:** 2026-05-26

Añadidos `NORMAS_LIBRERIAS.md` (nomenclatura, capas, ABI, contrato CF) y
`NORMAS_PRUEBAS.md` (flujo de trabajo, checklist) como referencia canónica.

---

### `lib/math/int32` — div y mod con detección de overflow

**Resuelto:** 2026-06-03

**Descripción:**
División entera (`div`) y resto (`mod`) con signo de 32 bits, usando `idiv`.

**Solución aplicada:**
`fast` ejecuta `cdq` + `idiv`; `div` devuelve el cociente (EAX), `mod` devuelve
el resto (EDX movido a EAX). `cval` valida dos casos que provocarían excepción
#DE: división por cero y el overflow `INT32_MIN / -1`. Ambos se reportan con
CF=1. Test ampliado a 41 casos. Comandos CLI `div` y `mod` en
`comandos/tools/math/`. Probado en Tecra M10.

**Ubicación:**
- `lib/math/int32/lib_math_div_int32fast.asm`
- `lib/math/int32/lib_math_div_int32cval.asm`
- `lib/math/int32/lib_math_mod_int32fast.asm`
- `lib/math/int32/lib_math_mod_int32cval.asm`
- `comandos/tools/math/div/div.asm`
- `comandos/tools/math/mod/mod.asm`

---

### Bug de Carry Flag perdido en delegación cval → fast

**Resuelto:** 2026-06-03

**Descripción:**
Tras añadir div/mod, el test reveló que los `cval` de abs, min, max y clamp
devolvían el resultado correcto pero con CF=1 en casos válidos (debía ser CF=0).
Por ejemplo `min(3,7)` daba EAX=3 correcto pero CF=1, y el comando lo
interpretaba como error.

**Causa raíz:**
Los `cval` delegaban con `clc` + `jmp fast` (tail-call). Pero los `fast` de math
usan `cmp` (y div/mod usan `idiv`), que modifican CF. El `clc` se perdía: el CF
que veía el llamante era el de la última comparación de `fast`, no el `clc`
previo. `lib_draw_pixelcval` no tenía este bug porque su `fast` solo usa
mov/imul/add/shr, que no tocan CF.

**Solución aplicada:**
Cambiados los seis `cval` de math de `clc + jmp fast` a `call fast + clc + ret`,
de modo que el `cval` controla el CF final tras volver del motor. Documentada
la regla en `NORMAS_LIBRERIAS.md` sección 7: usar tail-call solo si `fast` no
altera CF; en caso de duda, `call + clc + ret`.

**Bug secundario corregido a la vez:**
`div -7 2` imprimía `4294967293` en vez de `-3`. Causa: los comandos pasaban el
resultado int32 a `print_int` con `mov edi, eax`, sin extender el signo a 64
bits. Corregido con `movsxd rdi, eax` en los seis comandos. Documentado en
`NORMAS_LIBRERIAS.md` sección 5.

**Ubicación:**
- `lib/math/int32/lib_math_abs_int32cval.asm`
- `lib/math/int32/lib_math_min_int32cval.asm`
- `lib/math/int32/lib_math_max_int32cval.asm`
- `lib/math/int32/lib_math_clamp_int32cval.asm`
- `lib/math/int32/lib_math_div_int32cval.asm`
- `lib/math/int32/lib_math_mod_int32cval.asm`
- `comandos/tools/math/{abs,min,max,clamp,div,mod}/*.asm`

---

### `lib/math/int32` — pow con square-and-multiply

**Resuelto:** 2026-06-07

**Descripción:**
Potencia entera con signo: base^exp.

**Solución aplicada:**
`fast` usa exponenciación binaria (square-and-multiply), O(log exp). `cval`
valida en 64 bits tras cada multiplicación que el valor sigue cabiendo en int32,
y devuelve CF=1 si desborda. El exponente negativo se trata como error (CF=1):
x^(-n) sería una fracción no representable como entero, decisión coherente con
abs(INT32_MIN) y div(x,0) — cuando el resultado correcto no cabe en int32, se
señaliza, no se inventa un valor. Casos válidos: pow(x,0)=1, pow(0,n>0)=0.
Test ampliado a 54 casos. Comando `pow` en `comandos/tools/math/`. Probado en
Tecra M10.

**Ubicación:**
- `lib/math/int32/lib_math_pow_int32fast.asm`
- `lib/math/int32/lib_math_pow_int32cval.asm`
- `comandos/tools/math/pow/pow.asm`

---

### Manuales centralizados de usuario y programador

**Resuelto:** 2026-06-07

**Descripción:**
Faltaba documentación de uso orientada a las dos audiencias del proyecto: quien
ejecuta los comandos desde la terminal, y quien usa las librerías desde NASM.

**Solución aplicada:**
Dos manuales centralizados (uno por audiencia, no un archivo por comando, para
evitar la desincronización de decenas de ficheros):

- `MANUAL_USUARIO.md` — todos los comandos, con ejemplos, dominio y rango. Incluye
  una sección sobre la amplitud de los enteros de 32 bits y por qué ciertos
  casos límite dan error.
- `MANUAL_PROGRAMADOR.md` — la API de cada librería: ABI, contrato CF, qué capa
  fast/cval llamar, y ejemplos de integración.

El flujo de trabajo y el checklist de `NORMAS_PRUEBAS.md` se actualizaron para
exigir mantener ambos manuales al crear comandos o librerías nuevas.

**Ubicación:**
- `MANUAL_USUARIO.md`
- `MANUAL_PROGRAMADOR.md`
- `NORMAS_PRUEBAS.md` (flujo y checklist actualizados)




---

### Eliminar `--tics` de comandos gráficos e igualar comportamiento de coordenadas

**Resuelto:** 2026-06-07

**Descripción:**
Los cuatro comandos gráficos (`draw_pixel`, `draw_rect`, `draw_line`,
`draw_circle`) tenían el flag `--tics` para medir ciclos de CPU, mezclando
la responsabilidad de dibujar con la de medir. Además, `draw_pixel` era el
único que devolvía error (exit 1) cuando las coordenadas quedaban fuera de
pantalla, siendo inconsistente con los otros tres que hacen clipping.

**Solución aplicada:**
Eliminado `--tics` de los cuatro comandos. Para medir ciclos usar `bench_rect`
o futuros comandos de `comandos/chrono/`. Unificado el comportamiento de
coordenadas fuera de pantalla: todos devuelven exit 0 (ignorado silenciosamente)
cuando la figura queda fuera, igual que hace el clipping parcial. El error exit 1
solo se da para argumentos malformados o fallo de framebuffer.

Configurado `/etc/sudoers.d/nasm_path` en el Tecra para que `sudo` encuentre
los binarios en `~/bin` sin necesidad de especificar la ruta completa.

**Ubicación:**
- `comandos/monitor/draw_pixel/draw_pixel.asm`
- `comandos/monitor/draw_rect/draw_rect.asm`
- `comandos/monitor/draw_line/draw_line.asm`
- `comandos/monitor/draw_circle/draw_circle.asm`

---

### `lib_bmp_write` con bpp variable y pitch real (screenshot a 16/24 bpp)

**Resuelto:** 2026-07-04 — verificado con una captura real a 16 bpp en el Tecra.

**Descripción:**
El bucle de lectura de `lib_bmp_write` asumía 4 bytes por píxel (`add rbx, 4`)
y copiaba B,G,R directos: a 16/24 bpp `screenshot` producía basura. Además
asumía filas contiguas (ignoraba el pitch): en un framebuffer con padding de
fila la imagen habría salido escalonada (en el Tecra cuadraba de casualidad).

**Solución aplicada:**
Cada fila se lee desde `ptr_mem + fila*pitch` y el bucle de píxeles se
despacha por `ScreenInfo.bpp`: a 32 bpp copia B,G,R y salta el relleno, a
24 bpp copia 3 bytes, y a 16 bpp desempaqueta cada canal con los
offsets/longitudes de `ScreenInfo` (subrutina `.extraer_canal`, el inverso de
`lib_color_pack`) expandiendo a 8 bits por replicación de bits — el máximo del
canal (0b11111) satura a 0xFF exacto, así el blanco RGB565 vuelve como blanco
puro. Verificado capturando la carta de ajuste a 16 bpp en el Tecra: colores,
degradados, clipping y formas exactos (`docs/capturas/carta_ajuste_16bpp.png`,
enlazada en el README).

**Ubicación:**
- `lib/graph/bmp/lib_bmp_write.asm`
- `docs/capturas/carta_ajuste_16bpp.png`

---

### Soporte de profundidad de color variable (bpp ≠ 32)

**Resuelto:** 2026-07-04 — verificado en hardware real a 16 bpp.

**Descripción:**
Las funciones de dibujado del motor asumían bpp=32 en la escritura final
(`mov dword`): a 16/24 bpp los píxeles solapaban a sus vecinos. Ahora
`lib_draw_pixelfast` y `lib_draw_rectfast` leen `ScreenInfo.bpp` y escriben
2, 3 o 4 bytes por píxel según el modo; `line` y `circle` heredan el soporte
porque delegan en `pixel`, y `lib_color_pack` produce el patrón correcto en
cualquier modo (ver entrada siguiente).

**Cambio lateral (norma 7):** al introducir `cmp` en `pixelfast`, este pasó a
alterar CF, y los cuatro `cval` gráficos migraron de la opción A
(`clc + jmp fast`) a la opción B (`call fast + clc + ret`). En line y circle
la opción A ya era incorrecta según la norma y funcionaba de casualidad.

**Verificación (tres niveles):**

1. Test unitario `draw_bpp` (29 casos, framebuffer falso en memoria).
2. Byte a byte sobre el framebuffer REAL del Tecra M10 vía SSH, leyendo
   `/dev/fb0` con `dd` tras dibujar:
   - a 32 bpp (i915, 1280×800): `0xAABBCC` → `cc bb aa 00` en los offsets
     exactos, salto de fila correcto, vecinos intactos.
   - a 16 bpp (VESA `nomodeset vga=791`, 1024×768 RGB565): rojo `0xFF0000`
     → `00 f8` (0xF800), verde → `e0 07`, azul → `1f 00`, blanco → `ff ff`,
     píxeles consecutivos sin solaparse, pitch 2048 respetado.
3. Visual en la pantalla del Tecra a 16 bpp: rectángulos rojo/verde/azul/
   blanco/gris/naranja, diagonal y círculo — colores y formas correctos.

Notas de la verificación: el cambio de profundidad en caliente
(`FBIOPUT_VSCREENINFO`) es ignorado por `i915drmfb` (acepta el ioctl pero
mantiene 32 bpp) — para probar otros modos hay que arrancar con
`nomodeset vga=791` (16 bpp) o `vga=792` (24 bpp, no probado en hardware;
cubierto por el test unitario). Scripts `activar_16bpp.sh` /
`restaurar_32bpp.sh` en el home del Tecra para repetir la prueba.

**Ubicación:**

- `lib/graph/draw/pixel/lib_draw_pixelfast.asm` (+ cval)
- `lib/graph/draw/rect/lib_draw_rectfast.asm` (+ cval)
- `lib/graph/draw/line/lib_draw_linecval.asm` (+ fast, cabecera)
- `lib/graph/draw/circle/lib_draw_circlecval.asm` (+ fast, cabecera)
- `comandos/tests/draw_bpp/draw_bpp.asm`

---

### `lib_color_pack` universal por bpp: longitudes de canal en `ScreenInfo`

**Resuelto:** 2026-07-04

**Descripción:**
`lib_color_pack` colocaba cada canal de 8 bits en su offset sin truncarlo a la
longitud real del canal, así que a 16 bpp (RGB565, canales de 5/6/5 bits) el
resultado era basura y había que pasar el patrón empaquetado a mano.

**Solución aplicada:**
`ScreenInfo` amplía con `red_len`/`green_len`/`blue_len`/`transp_len` (el
kernel las devuelve en el mismo `ioctl` `FBIOGET_VSCREENINFO`, campo `length`
de cada `fb_bitfield`; tamaño de la estructura: 56 → 72 bytes). `fb_core` las
rellena y `lib_color_pack` trunca cada canal (`shr` de `8 - len`) antes del
desplazamiento al offset. Con canales de 8 bits el truncado es nulo (idéntico
comportamiento a 24/32 bpp); a 16 bpp produce RGB565 correcto. Como los cuatro
comandos de dibujo pasan por `lib_color_pack`, el flujo `0xRRGGBB` → pantalla
funciona sin cambios en cualquier modo. El comando `fb_core` muestra ahora
offsets y longitudes de canal en ambos formatos de salida.

Test `draw_bpp` ampliado a 29 casos (identidad a 24/32 bpp, RGB565 y la
integración pack→pixel). Pendiente solo la verificación visual en hardware
real, junto con la del resto del soporte de bpp variable (ver Pendientes).

**Ubicación:**
- `lib/graph/core/lib_fb_core.inc` (+ `lib_fb_core.asm`)
- `lib/graph/color/lib_color_pack.asm`
- `comandos/monitor/core/fb_core.asm`
- `comandos/tests/draw_bpp/draw_bpp.asm`

---

### Hueco en la detección de overflow de `lib_string_int32cval`

**Resuelto:** 2026-07-04

**Descripción:**
La validación de overflow del parser contaba dígitos (decimal ≤ 10,
octal ≤ 11...) en lugar de comprobar el valor. El conteo rechazaba cadenas
demasiado largas, pero aceptaba valores que cabían en el conteo y no en
32 bits: `abs 5000000000` devolvía 705032704 (truncado), `abs 4294967295`
devolvía 1 (envolvía a -1) y `abs 0o77777777777` devolvía 1, todos con
exit 0. Violaba la regla del proyecto de nunca inventar un valor.

**Solución aplicada:**
Validación por valor: el `cval` acumula el número en 64 bits dentro de los
mismos bucles que validan caracteres, y tras cada dígito comprueba que no se
supera el tope (mismo enfoque que la validación de `lib_math_pow_int32cval`).
Regla de tres topes: decimal sin signo ≤ INT32_MAX (una cantidad con signo);
hex/bin/oct sin signo ≤ 0xFFFFFFFF (patrones de bits para colores y máscaras,
`0xFFFFFFFF` = -1); con signo `-` magnitud ≤ |INT32_MIN| en cualquier base.
Mejoras laterales: los ceros a la izquierda ya no cuentan para el rango
(`0x00000000FF` = 255 antes se rechazaba), y `0d` sin dígitos ahora es error
(antes se aceptaba como 0, inconsistente con `0x`).

Test unitario nuevo `string_int32` (26 casos: fast + cval) y 5 casos de error
lógico de rango añadidos a `run_tests.sh`. Suite total: 78 tests.

**Ubicación:**
- `lib/cnv/string_int32/lib_string_int32cval.asm`
- `comandos/tests/string_int32/string_int32.asm`
- `tests/run_tests.sh`
- `MANUAL_USUARIO.md`, `MANUAL_PROGRAMADOR.md` (rangos documentados)

---

### Tres fallos de memoria en la capa gráfica (revisión de código)

**Resuelto:** 2026-11-27

**Descripción:**
Una revisión completa del código encontró tres fallos que la suite no cubría:

1. `lib_draw_rectcval` no validaba `W`/`H` negativos ni el desbordamiento de
   `X + W` (o `Y + H`) en int32. El valor llegaba sin recortar a
   `lib_draw_rectfast`, que lo recorría como ~2^32 píxeles: SIGSEGV.
   `draw_rect 10 10 -5 5 0xFF0000` lo disparaba desde la línea de comandos.
2. `lib_bmp_write` usaba un buffer de fila fijo de 5763 bytes (1920 px) sin
   comprobar el ancho: corrupción silenciosa a 2560 px y SIGSEGV a 3840 px.
3. `fb_map` comparaba el resultado de `mmap` con -1 (convención de libc). La
   syscall directa devuelve `-errno`, así que solo detectaba EPERM; cualquier
   otro fallo se daba por bueno con un puntero basura en `ptr_mem`.

**Solución aplicada:**
1. `rectcval` rechaza `W <= 0` y `H <= 0` (CF=1) y recorta comparando `W`
   contra `ancho - X` en lugar de calcular `X + W`. `rectfast` toma el
   contador de columnas de `ECX`, no de `RCX`. Cambio de contrato: `W = 0` o
   `H = 0` devuelve ahora CF=1 (antes CF=0 sin dibujar nada).
2. `bmp_write` reserva el buffer de fila en la pila con el tamaño real y
   valida el ancho (1..16384); fuera de rango devuelve -1 sin crear el archivo.
3. `fb_map` usa `cmp rax, -4095 / jae` (comparación sin signo).

Tests: 7 casos nuevos en `draw_bpp` (36 en total) y test unitario nuevo
`fb_bmp` (11 casos). Los dos acaban en SIGSEGV contra el código anterior.
`screenshot` entra en la suite (compilación y `-h`). Suite total: 84 tests.
El caso de `fb_map` solo llega a `mmap` donde `/dev/fb0` es accesible:
verificado en el Tecra (el `fb_map` anterior devolvía éxito con `size_mem=0`;
el corregido devuelve -1).

**Ubicación:**
- `lib/graph/draw/rect/lib_draw_rectcval.asm`, `lib_draw_rectfast.asm`
- `lib/graph/bmp/lib_bmp_write.asm`
- `lib/graph/core/lib_fb_core.asm`
- `comandos/tests/draw_bpp/draw_bpp.asm`, `comandos/tests/fb_bmp/fb_bmp.asm`
- `tests/run_tests.sh`

---

### Recorte de líneas con coordenadas grandes y radio de círculo sin tope

**Resuelto:** 2026-11-27

**Descripción:**
Dos fallos más de la misma revisión de código:

1. `lib_draw_linecval` interpolaba el recorte Cohen-Sutherland en 32 bits.
   Con coordenadas por encima de ~46.000 el producto desbordaba: la línea de
   (-100000,-100000) a (100000,100000) se rechazaba con CF=1 aunque cruza la
   pantalla, y con los extremos de int32 el `idiv` lanzaba #DE (SIGFPE).
2. `lib_draw_circlecval` no acotaba el radio. El motor recorre un octante
   completo (~0,7·R pasos, 8 píxeles cada uno) sea visible o no: con un radio
   de 2.000 millones `draw_circle` tardaba minutos y parecía colgado.

**Solución aplicada:**
1. El recorte trabaja en 64 bits con producto intermedio de 128 bits
   (`imul r64` / `idiv r64`): exacto para cualquier coordenada int32.
2. `circlecval` rechaza con CF=1 los radios por encima de
   `CIRCLE_RADIO_MAX` = 2^20 (1.048.576 px).

Tests: 7 casos nuevos en `draw_bpp` (43 en total). Además, comparación
puntual de 250 líneas aleatorias con coordenadas pequeñas entre el recorte
anterior y el nuevo: resultado idéntico byte a byte.

**Limitación conocida (no es regresión):** los extremos recortados se truncan
a píxeles enteros, así que una línea que viene de muy lejos puede desviarse
1 o 2 píxeles de la recta ideal. Corregirlo exigiría arrancar Bresenham con
el error acumulado del punto de recorte en vez de reiniciarlo.

**Ubicación:**
- `lib/graph/draw/line/lib_draw_linecval.asm`
- `lib/graph/draw/circle/lib_draw_circlecval.asm`
- `comandos/tests/draw_bpp/draw_bpp.asm`

### Ctrl-C en `lib_wait_key` y código de salida cuando no se dibuja nada

**Resuelto:** 2026-11-28

**Descripción:**
Dos asperezas de la revisión de código:

1. `lib_wait_key` solo desactivaba `ICANON` y `ECHO`. Con Ctrl-C el núcleo
   enviaba SIGINT, el proceso moría dentro del `read` y nunca se ejecutaba la
   restauración: el terminal quedaba sin eco y con el cursor oculto.
2. Los comandos de dibujo ignoraban el CF de la capa `cval`: aunque no se
   pintara nada imprimían «dibujado correctamente» y salían con 0, así que ni
   el usuario ni un script podían distinguirlo de un dibujo real.

**Solución aplicada:**
1. `lib_wait_key` desactiva también `ISIG`: Ctrl-C llega como tecla (`AL` = 3),
   se restaura el terminal y el llamante decide. `test_console` restaura el
   cursor y sale con 130. El terminal solo se restaura si se llegó a cambiar.
2. `draw_pixel`, `draw_rect`, `draw_line` y `draw_circle` avisan por stderr y
   salen con `EXIT_NO_DIBUJO` = 2 cuando el `cval` devuelve CF=1. Cambia el
   comportamiento documentado antes (exit 0 silencioso).

Tests: `tests/test_ctrl_c.py` (pseudoterminal) y 6 casos de código de salida
que requieren `/dev/fb0` (`SKIP` sin framebuffer). Suite: 86 tests en la
máquina de desarrollo, 92 en el Tecra M10 (verificado el 2026-11-28).

**Limitación conocida:** una señal externa (`kill`) sigue dejando el terminal
sin restaurar; haría falta un manejador de señales.

**Ubicación:**
- `lib/io/lib_console.asm`, `lib/constants.inc`
- `comandos/monitor/draw_*/`, `comandos/monitor/test_console/`
- `tests/run_tests.sh`, `tests/test_ctrl_c.py`

### Errores por stderr y rechazo de profundidades de color no soportadas

**Resuelto:** 2026-11-28

**Descripción:**
1. Todos los comandos imprimían sus mensajes de error con `print_string`, es
   decir, por stdout: `x=$(div 5 0)` capturaba el texto del error como si
   fuera el resultado, y `comando 2>/dev/null` no lo silenciaba.
2. `fb_core` aceptaba cualquier profundidad. Las librerías de dibujo solo
   saben 16, 24 y 32 bpp; en un framebuffer de 8 bpp (paleta) o 15 bpp
   habrían escrito colores sin sentido sin avisar.

**Solución aplicada:**
1. Los 36 mensajes de error de los 14 comandos usan `print_error`. El comando
   `fb_core` añadía además un salto de línea por stdout; ahora va en el mensaje.
2. Nueva `fb_check_bpp` en `lib_fb_core`, que `fb_core` aplica al final:
   devuelve `FB_ERR_BPP` (-2) con la `ScreenInfo` rellenada. Los comandos de
   dibujo, `screenshot` y `bench_rect` salen con un mensaje propio y exit 1;
   el comando informativo `fb_core` muestra los datos igualmente y avisa por
   stderr. La ayuda (`-h`) sigue mostrando la resolución.

Tests: 17 casos `test_error_to_stderr` en la suite y 8 casos de
`fb_check_bpp` en `fb_bmp` (19 en total). Suite: 103 tests en la máquina de
desarrollo, 109 en el Tecra M10.

**Sin verificar en hardware:** no hay ningún equipo con framebuffer de 8 o
15 bpp, así que el camino `FB_ERR_BPP` de los comandos solo está probado a
través de `fb_check_bpp` con una `ScreenInfo` falsa.

**Ubicación:**
- `lib/graph/core/lib_fb_core.asm`, `lib/graph/core/lib_fb_core.inc`
- `comandos/` (todos los comandos)
- `comandos/tests/fb_bmp/fb_bmp.asm`, `tests/run_tests.sh`

### `bench_rect` medía una sola pasada en frío

**Resuelto:** 2026-11-28

**Descripción:**
`bench_rect` cronometraba una única pasada de `lib_draw_rectfast` justo
después del `mmap`. Esa cifra incluía los fallos de página del primer acceso
a la memoria recién mapeada y cualquier interrupción que cayera dentro:
variaba mucho entre ejecuciones y sobrestimaba el coste.

**Solución aplicada:**
Una pasada de calentamiento que no se mide y 16 pasadas medidas. Se informa
el mínimo (`Ticks`, el dato fiable: las interferencias solo suman) y la media.

Medición en el Tecra M10 (1280×800, 32 bpp), tres ejecuciones seguidas:

| | Ejecución 1 | Ejecución 2 | Ejecución 3 |
|---|---|---|---|
| Antes (una pasada en frío) | 4.025.780 | 3.571.310 | 3.597.880 |
| Ahora, `Ticks` (mínimo) | 2.400.720 | 2.401.860 | 2.402.030 |
| Ahora, `Media` | 2.458.822 | 2.450.481 | 2.453.513 |

La dispersión entre ejecuciones baja de un 13 % a menos de un 0,1 %. La cifra
de 3.494.920 ticks anotada el 2026-05-24 era, por tanto, una medida en frío.

Sin test automático nuevo: el comando pinta la pantalla entera, así que la
suite solo comprueba su compilación y `-h`.

En la misma revisión se puso al día la documentación desfasada: el README de
`lib/graph/draw/rect` (delegación `call` + `clc` + `ret`, soporte de
16/24/32 bpp) y las secciones «Pendientes técnicos» y «Funcionalidad futura»
de este archivo.

**Ubicación:**
- `comandos/chrono/bench_rect/bench_rect.asm`
- `lib/graph/draw/rect/README.MD`

### `make deploy` exponía `gdbserver` a toda la red

**Resuelto:** 2026-11-28

**Descripción:**
`make deploy` arrancaba `gdbserver 0.0.0.0:1234` en el equipo remoto.
`gdbserver` no tiene autenticación: cualquier equipo de la red podía
conectarse y controlar el proceso depurado (leer y escribir su memoria,
ejecutar código con los permisos del usuario remoto).

**Solución aplicada:**
Ya no se abre ningún puerto en el equipo remoto. `gdbserver` se ejecuta en
modo `stdio` (`gdbserver - programa`) dentro de la conexión SSH, y
`scripts/gdb_tunel/gdb_tunel.py` ofrece esa sesión en `127.0.0.1:1234` de la
máquina de desarrollo. `.vscode/launch.json` apunta a `localhost` y ya no se
usa `NASM_REMOTE_HOST`. Nuevo `make deploy-stop` para cancelar una sesión sin
usar. `make deploy` necesita ahora `python3` en la máquina de desarrollo.

**Intento descartado:** `gdbserver 127.0.0.1:1234` más un túnel `ssh -L`. No
sirve: `gdbserver` (GDB 18.1) ignora la dirección indicada y escucha en
`0.0.0.0` igualmente; se vio con `ss -ltn` en el Tecra.

Verificado contra el Tecra M10: durante la sesión no hay ningún puerto a la
escucha en el Tecra, `gdb` conecta por `localhost:1234`, para en `_start` y
ejecuta el programa hasta el final; el puente termina solo. Tests:
`tests/test_gdb_tunel.py` (puente con `cat`, sin red) y comprobación estática
de que el Makefile no arranca `gdbserver` con un puerto TCP.

Verificado también desde VS Code (2026-11-28): con la configuración «Depurar
Remoto (SSH + gdbserver)», F5 conecta y se detiene en `_start`.

**Ubicación:**
- `Makefile`, `config.example.mk`, `.vscode/launch.json`
- `scripts/gdb_tunel/gdb_tunel.py`
- `tests/run_tests.sh`, `tests/test_gdb_tunel.py`

### Ocho fallos de comportamiento de la revisión del 2026-12-20

**Resuelto:** 2026-12-20

**Descripción:**
Una revisión completa del proyecto no encontró fallos de memoria nuevos, pero
sí ocho casos en los que el resultado no era el anunciado:

1. `fb_run.sh` salía siempre con 0: el script terminaba en un `if` y perdía
   el código de salida del comando (incluido el 2 de «no se dibujó nada»).
2. `make install`, `install-all` e `install-setup` no validaban el destino:
   sin `REMOTE_DIR` ni `INSTALL_DIR`, este último valía `/bin`.
3. `lib_draw_circlecval` devolvía CF=0 siempre que la caja delimitadora
   tocaba la pantalla, aunque la circunferencia no pintase nada
   (`draw_circle 640 400 5000` decía «dibujado correctamente»).
4. `abs -2147483648` escribía su aviso por stdout.
5. `lib_bmp_write` daba por buena una fila escrita a medias (disco lleno).
6. `lib_color_pack` dejaba a 0 los canales de más de 8 bits (todo negro en
   un framebuffer de 10 bits por canal).
7. `lib_bmp_write` copiaba a 24/32 bpp los bytes 0,1,2 como B,G,R sin mirar
   los offsets de canal.
8. `bench_rect` ignoraba los argumentos desconocidos y pintaba la pantalla
   (`bench_rect --help`); y en todos los comandos bastaba con que el
   argumento empezase por `-h` (`clamp -hola` mostraba la ayuda).

**Solución aplicada:**
1. `fb_run.sh` guarda `$?` y termina con `exit "$RC"`.
2. `INSTALL_DIR` solo toma su valor por defecto si hay `REMOTE_DIR`, y los
   tres objetivos se niegan a continuar si queda vacío.
3. `lib_draw_circlefast` devuelve en EAX si pintó algún píxel y el `cval`
   lo traduce a CF (cambio de contrato del `fast`: antes no devolvía nada).
4. El aviso usa `print_error`. El código de salida sigue siendo 0, como
   documenta el manual.
5. Tras cada fila se exige que `write` devuelva todos los bytes pedidos.
6. Los canales de 9 a 16 bits se amplían replicando los bits altos.
7. El byte de cada canal se calcula como `offset / 8`.
8. `bench_rect` sale con error ante cualquier argumento que no sea `-h`;
   los 14 comandos comparan `-h` (y `fb_core` también `-p`) incluido el NUL.

Tests: nueva función `test_command_output` (salida exacta de los comandos de
`tools/math`, que la suite no comprobaba), casos de `-h` estricto, de
`bench_rect`, de `fb_run.sh` y de `make install`; 4 casos nuevos en
`draw_bpp` (47) y 1 en `fb_bmp` (20). Suite: 124 tests en la máquina de
desarrollo. Los casos nuevos fallan contra el código anterior, salvo los dos
de `bench_rect`, que sin `/dev/fb0` ya salían con error por otro motivo.

Verificado en el Tecra M10 (2026-12-20, 1280×800 a 32 bpp): el círculo
envolvente y el de la esquina de la caja salen con 2 y uno normal con 0;
`bench_rect --help` y `clamp -hola` salen con 1 sin pintar; `fb_run.sh`
devuelve 2 y 0 según el comando; `abs -2147483648` deja solo el número en
stdout; y una captura tras pintar `0xFF8040` contiene los bytes `40 80 ff`
(el orden de canales habitual no ha cambiado).

**Sin verificar en hardware:** los puntos 6 y 7 solo están probados con una
`ScreenInfo` falsa (no hay equipo con canales de 10 bits ni con el rojo en el
byte 0), y el 5 no tiene test (haría falta provocar una escritura corta).

**Ubicación:**
- `scripts/fb_run/fb_run.sh`, `Makefile`
- `lib/graph/draw/circle/`, `lib/graph/color/lib_color_pack.asm`,
  `lib/graph/bmp/lib_bmp_write.asm`
- `comandos/` (todos los comandos), `comandos/tests/draw_bpp/`,
  `comandos/tests/fb_bmp/`, `tests/run_tests.sh`

### Limpieza tras la revisión del 2026-12-20

**Resuelto:** 2026-12-20

**Descripción:**
La revisión dejó anotado código sin ningún uso y comentarios que ya no
describían el proyecto.

**Solución aplicada:**
- Eliminado el código sin uso: `lib/io/lib_file.asm` (envoltorios de syscall
  que nadie llamaba), `get_screen_size/rows/cols` de `lib_fb_core`, las macros
  `sys_write` y `sys_lseek`, la constante `TIOCGWINSZ` y el `extern
  lib_uint32_string` (con su buffer) de `bench_rect`. Se recuperan del
  historial de git si vuelven a hacer falta.
- Las cabeceras de los `fast` de abs, min, max, clamp, div y mod decían
  «CF = no modificado»; usan `neg`, `cmp` o `idiv`, que sí lo alteran (la
  trampa del fallo del 2026-06-03). Corregidas, igual que la nota de
  `lib_math_abs_int32cval`.
- `lib_rdtsc_init` comparaba la hoja máxima de CPUID con `jl` (con signo);
  ahora usa `jb`. Sin efecto en ningún x86-64.
- `nasm.code-workspace` llevaba una ruta personal absoluta; usa
  `${workspaceFolder}`.
- `empaquetar.sh` incluye también los `.py`.
- `setup.sh` instala `binutils` (ld, ar) y `python3` en lugar de `gcc`, que
  el proyecto no usa.
- Comentarios al día en `.gitignore` (ya no existe `NASM_REMOTE_HOST`) y en
  la cabecera de `tests/run_tests.sh`.

Sin cambios de comportamiento: la suite sigue en 124 tests.

Verificado después en Manjaro: `./setup.sh --vscode` se ejecuta completo
(ver la entrada siguiente).

**Ubicación:**
- `lib/io/`, `lib/graph/core/lib_fb_core.asm`, `lib/sys_macros.inc`,
  `lib/constants.inc`, `lib/math/int32/`, `lib/chrono/lib_rdtsc.asm`
- `comandos/chrono/bench_rect/bench_rect.asm`
- `nasm.code-workspace`, `empaquetar.sh`, `setup.sh`, `.gitignore`,
  `tests/run_tests.sh`
- `MANUAL_PROGRAMADOR.md`, `NORMAS_LIBRERIAS.md`

### `abs -2147483648` pasa a ser un error

**Resuelto:** 2026-12-20

**Descripción:**
`abs` era el único comando que, cuando el resultado no cabía en int32,
imprimía un valor (el propio INT32_MIN), añadía un aviso y salía con 0.
`div` y `pow` tratan su overflow como error. Contradecía la regla del
proyecto de señalar lo que no es representable en vez de inventar un valor.

**Solución aplicada:**
Con CF=1 de `lib_math_abs_int32cval`, el comando escribe el error por stderr,
no imprime ningún número y sale con 1. Cambia el comportamiento documentado
antes (exit 0 con aviso). La librería no cambia: el `cval` ya devolvía CF=1.

Tests: el caso entra en `test_command_rejects_error` y
`test_error_to_stderr`, y se añade `abs -2147483647` → `2147483647` como
último valor válido. Suite: 126 tests en la máquina de desarrollo.

En la misma sesión se cerraron dos comprobaciones de la limpieza anterior:
los cinco paquetes que instala `setup.sh` existen con ese nombre en Manjaro
(`pacman -Si`), y la orden del atajo de `nasm.code-workspace` compila con
`SRC` en ruta absoluta. Después se verificaron los dos a mano en Manjaro:
`./setup.sh --vscode` completo (paquetes, extensiones y Makefiles
delegadores) y el atajo `multiCommand.ejecutarMonitor` dentro de VS Code,
que compila y ejecuta desde la ruta del workspace. Los nombres de paquete
para Debian y Fedora siguen sin probar. `lib_uint32_string` se conserva
aunque hoy no la use ningún comando: es una librería general documentada.

**Ubicación:**
- `comandos/tools/math/abs/abs.asm`
- `tests/run_tests.sh`, `MANUAL_USUARIO.md`
