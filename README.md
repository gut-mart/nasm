# Entorno NASM para Linux
Proyecto personal de aprendizaje y experimentación con ensamblador x86_64 en
Linux. La idea es crear pequeñas librerías reutilizables escritas íntegramente
en NASM, sin depender de libc ni de ninguna otra librería externa, y dibujar
directamente sobre el framebuffer del kernel (`/dev/fb0`).

El proyecto está pensado para ejecutarse en máquinas Linux **sin entorno
gráfico** (TTY pura o equipo headless). Soporta dos modos de desarrollo:
trabajar todo en el mismo equipo, o editar en un equipo principal y depurar
remotamente vía SSH/GDB en un equipo de pruebas dentro de la misma red.

## Requisitos

- Linux x86_64.
- NASM, `ld`, GDB, `make`.
- Acceso a `/dev/fb0` (necesita `sudo` o pertenecer al grupo `video`).
- **Importante:** el framebuffer no es accesible mientras hay un compositor
  gráfico activo (Wayland, Xorg). Para ver los píxeles dibujados, ejecuta
  desde una TTY (Ctrl+Alt+F2/F3) o desde un equipo sin entorno gráfico.

Limitación conocida: las funciones de dibujado actuales asumen un framebuffer
de 32 bits por píxel. En 16 o 24 bpp no funcionarán correctamente.
Ver [TODO.md](TODO.md).

## Estructura del proyecto

```
lib/             Librerías NASM reutilizables (se empaquetan en libcore.a)
  cnv/           Conversiones (string ↔ entero)
  graph/         Gráficos: framebuffer, color, dibujado
  io/            Entrada/salida básica
  math/          Matemáticas enteras
    int32/       abs, min, max, clamp, div, mod, pow — capas fast + cval
  chrono/        Medición de ciclos de CPU (RDTSC/RDTSCP)
comandos/        Programas ejecutables que usan las librerías
  monitor/       Comandos relacionados con el framebuffer
  chrono/        Comandos de medición y benchmarking
  tools/         Herramientas de desarrollo y utilidades
    math/        Calculadora de operaciones enteras desde CLI
  tests/         Tests unitarios ejecutables de las librerías
tests/           Suite de tests smoke
```

## Normas del proyecto

Dos documentos definen las reglas que se siguen siempre:

- [NORMAS_LIBRERIAS.md](NORMAS_LIBRERIAS.md) — nomenclatura, patrón de capas
  fast/cval, convención ABI, contrato de Carry Flag, y la regla crítica de
  preservación de CF al delegar de cval a fast.
- [NORMAS_PRUEBAS.md](NORMAS_PRUEBAS.md) — flujo de trabajo, criterios de test
  y checklist antes de cada commit.

Además, dos manuales centralizados documentan el uso:

- [MANUAL_USUARIO.md](MANUAL_USUARIO.md) — todos los comandos para el usuario
  final: qué hacen, ejemplos, dominio y rango de cada operación.
- [MANUAL_PROGRAMADOR.md](MANUAL_PROGRAMADOR.md) — la API de las librerías para
  usarlas desde NASM: ABI, contrato CF y qué capa (fast/cval) llamar.

## Patrón de capas de las librerías

Todas las librerías con validación siguen el mismo patrón de dos capas:

- **`fast`** — motor puro, asume entrada válida, la llaman otras librerías.
- **`cval`** — escudo con validación, usa CF=1 para señalizar errores,
  la llaman los comandos directamente.

```
comando → lib_XYZcval → (si válido) → lib_XYZfast
```

## Modos de uso

### Modo local: una sola máquina sin entorno gráfico

```bash
git clone https://github.com/gut-mart/nasm.git
cd nasm
./setup.sh
make SRC=comandos/monitor/draw_pixel/draw_pixel.asm
sudo ./bin/draw_pixel 100 100 0xFF0000
```

### Modo remoto: equipo gráfico + equipo headless por SSH

Configuración inicial (una sola vez):

```bash
git clone https://github.com/gut-mart/nasm.git
cd nasm
./setup.sh
cp config.example.mk config.local.mk
nano config.local.mk
```

Uso diario:

```bash
make deploy SRC=comandos/monitor/draw_pixel/draw_pixel.asm
make deploy-stop        # solo para cancelar una sesión que no llegaste a usar
```

`config.local.mk` está en `.gitignore`, no se sube al repositorio.

#### Ejemplo: ciclo de trabajo con dos equipos

El equipo de desarrollo edita, compila, pasa los tests y guarda en git; el
equipo remoto solo hace de pantalla real. Conviene tener dos terminales
abiertos: uno en la carpeta del proyecto (**A**) y otro con una sesión SSH al
equipo remoto (**B**). El ejemplo usa `draw_rect` y supone `config.local.mk`
ya relleno.

1. **Editar** el fuente en el equipo de desarrollo.
2. **Pasar los tests** (terminal A). Si algo falla, se arregla antes de seguir:

   ```bash
   make test
   ```

3. **Instalar el comando en el remoto** (terminal A). Compila aquí y copia el
   binario a `INSTALL_DIR`:

   ```bash
   make install SRC=comandos/monitor/draw_rect/draw_rect.asm
   ```

4. **Ejecutarlo en el remoto** (terminal B) y mirar pantalla y código de salida:

   ```bash
   draw_rect 100 100 300 200 0x00FF00; echo "salida: $?"   # dibuja → salida 0
   draw_rect 5000 5000 10 10 0xFF0000; echo "salida: $?"   # fuera  → salida 2
   ```

   Sin abrir sesión, desde el terminal A, hay que dar la ruta porque
   `INSTALL_DIR` solo está en el PATH de las sesiones interactivas:
   `ssh mi_equipo_remoto 'bin/draw_rect 100 100 300 200 0x00FF00'`.

5. **Si no se ve la pantalla del remoto**, leer el píxel del framebuffer
   (terminal B). El desplazamiento es `Y*pitch + X*bytes_por_píxel`; `fb_core`
   muestra ambos valores. Para el píxel (150,150) a 1280x800 y 32 bpp:

   ```bash
   dd if=/dev/fb0 bs=1 skip=$((150*5120 + 150*4)) count=4 2>/dev/null | xxd -p
   # → 00ff0000  (orden azul, verde, rojo)
   ```

6. **Si el resultado no es el esperado y no se entiende por qué**, depurar en
   el remoto (ver [Depuración](#depuración)). Cada `make deploy` sirve para una
   sola sesión; hay que repetirlo antes de cada F5:

   ```bash
   make deploy SRC=comandos/monitor/draw_rect/draw_rect.asm ARGS="100 100 300 200 0x00FF00"
   ```

7. **Commit** cuando esté bien. Antes de dar un cambio por terminado, subirlo,
   hacer `git pull` en el remoto y pasar allí `make test`: es donde corren los
   casos que necesitan `/dev/fb0` y que en el equipo de desarrollo salen como
   `SKIP`.

El depurador sirve para investigar un fallo concreto, no para probar: lo que
deba comprobarse más de una vez va como caso en `tests/run_tests.sh`.

## Comandos disponibles

### Framebuffer (`comandos/monitor/`)

Cada comando acepta `-h` para ver su ayuda. Todos soportan argumentos
numéricos en decimal, hexadecimal (`0x...`), binario (`0b...`) y octal (`0o...`).

| Comando | Descripción |
|---|---|
| `fb_core` | Diagnóstico del framebuffer (resolución, bpp, offsets de color). |
| `draw_pixel` | Dibuja un píxel en (X, Y). Fuera de pantalla no dibuja y sale con código 2. |
| `draw_rect` | Dibuja un rectángulo sólido. Clipping automático si sale de pantalla. |
| `draw_line` | Dibuja una línea entre dos puntos. Clipping Cohen-Sutherland. |
| `draw_circle` | Dibuja un círculo con algoritmo de punto medio. Clipping automático. |
| `screenshot` | Captura el framebuffer y lo guarda como archivo BMP. |

### Benchmarking (`comandos/chrono/`)

| Comando | Descripción |
|---|---|
| `bench_rect` | Mide en ticks de CPU el coste de pintar un rectángulo de pantalla completa (mínimo y media de 16 pasadas). |

### Herramientas matemáticas (`comandos/tools/math/`)

Calculadora de operaciones enteras desde CLI. Todos aceptan `-h` y soportan
múltiples bases numéricas. El detalle de dominio y rango está en
[MANUAL_USUARIO.md](MANUAL_USUARIO.md).

| Comando | Uso | Descripción |
|---|---|---|
| `abs` | `abs VALOR` | Valor absoluto de un int32. |
| `min` | `min A B` | Mínimo de dos int32. |
| `max` | `max A B` | Máximo de dos int32. |
| `clamp` | `clamp VAL LO HI` | Limita VAL al rango [LO, HI]. |
| `div` | `div DIVIDENDO DIVISOR` | División entera (trunca hacia cero). |
| `mod` | `mod DIVIDENDO DIVISOR` | Resto de división (signo del dividendo). |
| `pow` | `pow BASE EXP` | Potencia entera (exp ≥ 0, square-and-multiply). |

```bash
./bin/abs -42          # → 42
./bin/min 3 7          # → 3
./bin/max -5 2         # → 2
./bin/clamp 15 0 10    # → 10
./bin/div -7 2         # → -3
./bin/mod -7 2         # → -1
./bin/pow 2 10         # → 1024
./bin/pow 2 31         # → Error: overflow
```

## Targets del Makefile

```bash
make SRC=<ruta.asm>      # Compila un archivo específico
make clean               # Limpia el binario y objeto del comando actual
make clean-all           # Limpia todo (incluida libcore.a)
make test                # Ejecuta la suite de tests
make run                 # Ejecuta el binario compilado localmente
make install SRC=<...>   # Compila e instala el comando en el equipo remoto
make install-all         # Instala todos los comandos en el equipo remoto
make deploy SRC=<...>    # Compila y despliega en equipo remoto (modo SSH)
make deploy-stop         # Cancela una sesión de depuración sin usar
make info                # Muestra la configuración actual
make help                # Muestra esta ayuda
```

## Tests

La suite de tests (`make test`) no requiere framebuffer ni sudo. Compila todos
los comandos, verifica que responden a `-h` y rechazan argumentos inválidos,
comprueba la salida exacta de los comandos de `tools/math` y ejecuta los tests
unitarios de las librerías. También comprueba que los errores
salen por stderr, que Ctrl-C restaura el terminal (necesita `python3`) y, donde
hay `/dev/fb0`, el código de salida 2 de los comandos de dibujo (en el resto de
máquinas esos casos aparecen como `SKIP`).

```bash
make test              # Suite completa
./bin/math_int32       # Solo tests de lib/math/int32 (54 casos: fast + cval)
./bin/string_int32     # Solo tests de lib/cnv/string_int32 (26 casos: fast + cval)
./bin/draw_bpp         # Solo tests de dibujado y color_pack por bpp 16/24/32
                       # (47 casos, framebuffer falso en memoria), contrato CF,
                       # tamaños no válidos de rectcval, coordenadas enormes
                       # en linecval y límite de radio de circlecval
./bin/fb_bmp           # Solo tests de lib_bmp_write (fila de 4000 px) y del
                       # control de errores de fb_map y de las
                       # profundidades soportadas (20 casos)
```

### Verificación en hardware real

Carta de ajuste dibujada con los comandos del proyecto en un Toshiba Tecra M10
arrancado a **16 bpp** (VESA, RGB565) y capturada con `screenshot` (2026-07-04).
Barras de color, degradados de 16 pasos por canal, abanico de líneas (Bresenham),
círculos concéntricos y clipping en los bordes — todos con colores `0xRRGGBB`
estándar empaquetados en tiempo de ejecución por `lib_color_pack`:

![Carta de ajuste a 16 bpp en el Tecra M10](docs/capturas/carta_ajuste_16bpp.png)

## Depuración

El proyecto compila siempre con símbolos DWARF (`-g -F dwarf` en NASM).

- **Local:** `gdb ./bin/draw_pixel` o configuración "Depurar Local (GDB)" en VS Code.
- **Remoto:** `make deploy` copia el binario y deja una sesión preparada en
  `localhost:1234` de tu equipo. Selecciona "Depurar Remoto (SSH + gdbserver)"
  en VS Code y pulsa F5, o usa `gdb bin/<comando>` y `target remote
  localhost:1234`. La sesión termina sola al cerrar el depurador; `make
  deploy-stop` cancela una que no se llegó a usar.

  `gdbserver` no tiene autenticación, así que no se abre ningún puerto en el
  equipo remoto: se ejecuta como `gdbserver -` y habla por la propia conexión
  SSH. `scripts/gdb_tunel/gdb_tunel.py` (necesita `python3`) la ofrece solo en
  `127.0.0.1`. Lo que imprime el programa depurado queda en
  `/tmp/nasm_gdb_tunel_<uid>_<puerto>.log`. Ya no hace falta la variable
  `NASM_REMOTE_HOST`.

## Filosofía del proyecto

- **Sin librerías externas.** Solo syscalls Linux directas. Nada de libc.
- **x86_64 Linux exclusivamente.** Sin objetivo de portabilidad.
- **Una librería, una responsabilidad.** Capas `fast` y `cval` separadas.
- **Pruebas reales en hardware sin entorno gráfico.** El framebuffer es
  hardware real, no se simula.

## Licencia

[MIT](LICENSE) © 2026 gut-mart

