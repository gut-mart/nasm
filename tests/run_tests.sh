#!/bin/bash
# ==============================================================================
# RUTA: ./tests/run_tests.sh
# DESCRIPCIÓN: Suite de tests del proyecto NASM.
#
# Verifica que la estructura básica del proyecto está intacta, que los
# comandos compilan, que responden bien a la línea de comandos (ayuda,
# errores, resultados exactos) y ejecuta los tests unitarios de las librerías.
#
# IMPORTANTE: la suite NO necesita framebuffer (/dev/fb0) ni sudo. Se puede
# ejecutar en cualquier máquina con nasm, make y binutils (ld, ar), incluso
# en integración continua sin entorno gráfico. Los casos que necesitan
# python3 o /dev/fb0 se anotan como SKIP donde no están disponibles; con
# /dev/fb0 accesible solo se ejecutan casos que no pintan nada.
#
# La comprobación visual del dibujado (píxeles, color, clipping) se hace a
# mano en hardware con /dev/fb0 accesible.
#
# USO:
#   ./tests/run_tests.sh           Ejecuta todos los tests
#   bash tests/run_tests.sh        Idem (alternativa)
#   make test                      Idem (vía Makefile)
# ==============================================================================

set -u

# --- Resolver el directorio raíz del proyecto ---
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"

# --- Colores ---
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

# --- Contadores globales ---
TOTAL=0
PASSED=0
FAILED=0
SKIPPED=0
FAILED_TESTS=()

# ==============================================================================
# FUNCIÓN: assert_pass / assert_fail
# Imprime resultado de un test con formato unificado y actualiza contadores.
# ==============================================================================
assert_pass() {
    local NAME="$1"
    TOTAL=$((TOTAL + 1))
    PASSED=$((PASSED + 1))
    echo -e "  ${GREEN}OK${NC}    $NAME"
}

assert_fail() {
    local NAME="$1"
    local REASON="${2:-}"
    TOTAL=$((TOTAL + 1))
    FAILED=$((FAILED + 1))
    FAILED_TESTS+=("$NAME")
    echo -e "  ${RED}FAIL${NC}  $NAME"
    if [ -n "$REASON" ]; then
        echo -e "        ${YELLOW}↳ $REASON${NC}"
    fi
}

# ==============================================================================
# FUNCIÓN: assert_skip
# Anota un test que no se puede ejecutar en esta máquina (falta una
# herramienta o el framebuffer). No cuenta ni como pasado ni como fallido.
# ==============================================================================
assert_skip() {
    local NAME="$1"
    local REASON="${2:-}"
    SKIPPED=$((SKIPPED + 1))
    echo -e "  ${YELLOW}SKIP${NC}  $NAME"
    if [ -n "$REASON" ]; then
        echo -e "        ${YELLOW}↳ $REASON${NC}"
    fi
}

# ==============================================================================
# FUNCIÓN: section
# Imprime un encabezado de sección.
# ==============================================================================
section() {
    echo ""
    echo -e "${BLUE}── $1 ──${NC}"
}

# ==============================================================================
# FUNCIÓN: test_file_exists
# ==============================================================================
test_file_exists() {
    local FILE="$1"
    local DESC="existe $FILE"
    if [ -f "$PROJECT_ROOT/$FILE" ]; then
        assert_pass "$DESC"
    else
        assert_fail "$DESC" "no se encuentra el archivo"
    fi
}

# ==============================================================================
# FUNCIÓN: test_dir_exists
# ==============================================================================
test_dir_exists() {
    local DIR="$1"
    local DESC="existe directorio $DIR/"
    if [ -d "$PROJECT_ROOT/$DIR" ]; then
        assert_pass "$DESC"
    else
        assert_fail "$DESC" "directorio ausente"
    fi
}

# ==============================================================================
# FUNCIÓN: test_command_compiles
# Compila un comando y verifica que el binario aparece en bin/.
# ==============================================================================
test_command_compiles() {
    local CMD_PATH="$1"
    local CMD_NAME
    CMD_NAME="$(basename "$CMD_PATH" .asm)"
    local DESC="compila $CMD_NAME"

    local LOG_FILE
    LOG_FILE="$(mktemp)"

    if (cd "$PROJECT_ROOT" && make SRC="$CMD_PATH" > "$LOG_FILE" 2>&1); then
        if [ -x "$PROJECT_ROOT/bin/$CMD_NAME" ]; then
            assert_pass "$DESC"
        else
            assert_fail "$DESC" "make terminó OK pero bin/$CMD_NAME no existe"
        fi
    else
        local LAST_LINE
        LAST_LINE="$(tail -1 "$LOG_FILE")"
        assert_fail "$DESC" "make falló: $LAST_LINE"
    fi

    rm -f "$LOG_FILE"
}

# ==============================================================================
# FUNCIÓN: test_command_help
# Verifica que el comando responde a -h con código 0 y produce salida.
# ==============================================================================
test_command_help() {
    local CMD_NAME="$1"
    local DESC="$CMD_NAME -h muestra ayuda"
    local BIN="$PROJECT_ROOT/bin/$CMD_NAME"

    if [ ! -x "$BIN" ]; then
        assert_fail "$DESC" "binario no existe (compilación previa falló?)"
        return
    fi

    local OUTPUT
    local EXIT_CODE
    OUTPUT="$("$BIN" -h 2>&1)"
    EXIT_CODE=$?

    if [ $EXIT_CODE -ne 0 ]; then
        assert_fail "$DESC" "código de salida $EXIT_CODE (esperado 0)"
    elif [ -z "$OUTPUT" ]; then
        assert_fail "$DESC" "salida vacía"
    else
        assert_pass "$DESC"
    fi
}

# ==============================================================================
# FUNCIÓN: test_command_rejects_no_args
# Verifica que el comando devuelve código != 0 cuando se llama sin argumentos.
# ==============================================================================
test_command_rejects_no_args() {
    local CMD_NAME="$1"
    local DESC="$CMD_NAME sin args devuelve error"
    local BIN="$PROJECT_ROOT/bin/$CMD_NAME"

    if [ ! -x "$BIN" ]; then
        assert_fail "$DESC" "binario no existe"
        return
    fi

    "$BIN" > /dev/null 2>&1
    local EXIT_CODE=$?

    if [ $EXIT_CODE -ne 0 ]; then
        assert_pass "$DESC"
    else
        assert_fail "$DESC" "devolvió 0 (debería rechazar)"
    fi
}

# ==============================================================================
# FUNCIÓN: test_command_rejects_garbage
# Verifica que el comando devuelve código != 0 con argumentos sin sentido.
# ==============================================================================
test_command_rejects_garbage() {
    local CMD_NAME="$1"
    shift
    local ARGS=("$@")
    local DESC="$CMD_NAME rechaza argumentos basura"
    local BIN="$PROJECT_ROOT/bin/$CMD_NAME"

    if [ ! -x "$BIN" ]; then
        assert_fail "$DESC" "binario no existe"
        return
    fi

    "$BIN" "${ARGS[@]}" > /dev/null 2>&1
    local EXIT_CODE=$?

    if [ $EXIT_CODE -ne 0 ]; then
        assert_pass "$DESC"
    else
        assert_fail "$DESC" "devolvió 0 con args ${ARGS[*]} (debería rechazar)"
    fi
}

# ==============================================================================
# FUNCIÓN: test_make_target
# Verifica que un target de make termina con código 0 y produce salida.
# ==============================================================================
test_make_target() {
    local TARGET="$1"
    local DESC="make $TARGET funciona"

    local OUTPUT
    local EXIT_CODE
    OUTPUT="$(cd "$PROJECT_ROOT" && make "$TARGET" 2>&1)"
    EXIT_CODE=$?

    if [ $EXIT_CODE -ne 0 ]; then
        assert_fail "$DESC" "código de salida $EXIT_CODE"
    elif [ -z "$OUTPUT" ]; then
        assert_fail "$DESC" "salida vacía"
    else
        assert_pass "$DESC"
    fi
}

# ==============================================================================
# FUNCIÓN: test_unit_binary
# Ejecuta un binario ya compilado y verifica su exit code.
# El binario es responsable de imprimir sus propios resultados.
# ==============================================================================
test_unit_binary() {
    local CMD_NAME="$1"
    local DESC="$CMD_NAME (tests unitarios)"
    local BIN="$PROJECT_ROOT/bin/$CMD_NAME"

    if [ ! -x "$BIN" ]; then
        assert_fail "$DESC" "binario no existe (compilación previa falló?)"
        return
    fi

    "$BIN"
    local EXIT_CODE=$?

    if [ $EXIT_CODE -eq 0 ]; then
        assert_pass "$DESC"
    else
        assert_fail "$DESC" "exit $EXIT_CODE — algún caso falló (ver salida arriba)"
    fi
}

# ==============================================================================
# ==============================================================================
# FUNCIÓN: test_command_rejects_error
# Verifica que un comando devuelve exit != 0 con argumentos que producen
# un error lógico (ej: division por cero, overflow, rango inválido).
# Diferente de test_command_rejects_garbage: los args son válidos numéricamente
# pero la operación no es representable.
# ==============================================================================
test_command_rejects_error() {
    local CMD_NAME="$1"
    shift
    local ARGS=("$@")
    local DESC="$CMD_NAME rechaza error lógico (${ARGS[*]})"
    local BIN="$PROJECT_ROOT/bin/$CMD_NAME"

    if [ ! -x "$BIN" ]; then
        assert_fail "$DESC" "binario no existe"
        return
    fi

    "$BIN" "${ARGS[@]}" > /dev/null 2>&1
    local EXIT_CODE=$?

    if [ $EXIT_CODE -ne 0 ]; then
        assert_pass "$DESC"
    else
        assert_fail "$DESC" "devolvió 0 con args ${ARGS[*]} (debería dar error lógico)"
    fi
}
# ==============================================================================
# FUNCIÓN: test_ctrl_c
# Verifica que lib_wait_key restaura el terminal y el cursor cuando se pulsa
# Ctrl-C. Usa tests/test_ctrl_c.py, que crea su propio pseudoterminal.
# Se omite si no hay python3.
# ==============================================================================
test_ctrl_c() {
    local CMD_NAME="$1"
    local DESC="$CMD_NAME restaura el terminal tras Ctrl-C (exit 130)"
    local BIN="$PROJECT_ROOT/bin/$CMD_NAME"

    if [ ! -x "$BIN" ]; then
        assert_fail "$DESC" "binario no existe"
        return
    fi
    if ! command -v python3 > /dev/null 2>&1; then
        assert_skip "$DESC" "requiere python3 (para crear el pseudoterminal)"
        return
    fi

    local REASON
    if REASON="$(python3 "$SCRIPT_DIR/test_ctrl_c.py" "$BIN" 2>&1)"; then
        assert_pass "$DESC"
    else
        assert_fail "$DESC" "$REASON"
    fi
}

# ==============================================================================
# FUNCIÓN: test_command_exit_code
# Verifica el código de salida exacto de un comando gráfico, que la salida
# estándar queda vacía y que el aviso va por la salida de errores.
#
# Necesita /dev/fb0 con permiso de lectura y escritura, así que se omite en
# las máquinas sin framebuffer. Solo se usa con figuras que NO dibujan nada
# (fuera de pantalla o dimensiones no válidas): no altera la pantalla.
# ==============================================================================
test_command_exit_code() {
    local EXPECTED="$1"
    local CMD_NAME="$2"
    shift 2
    local ARGS=("$@")
    local DESC="$CMD_NAME ${ARGS[*]} → exit $EXPECTED con aviso por stderr"
    local BIN="$PROJECT_ROOT/bin/$CMD_NAME"

    if [ ! -x "$BIN" ]; then
        assert_fail "$DESC" "binario no existe"
        return
    fi
    if [ ! -r /dev/fb0 ] || [ ! -w /dev/fb0 ]; then
        assert_skip "$DESC" "requiere acceso a /dev/fb0"
        return
    fi

    local ERR_FILE OUT EXIT_CODE
    ERR_FILE="$(mktemp)"
    OUT="$("$BIN" "${ARGS[@]}" 2> "$ERR_FILE")"
    EXIT_CODE=$?

    if [ $EXIT_CODE -ne "$EXPECTED" ]; then
        assert_fail "$DESC" "código de salida $EXIT_CODE"
    elif [ -n "$OUT" ]; then
        assert_fail "$DESC" "escribió en stdout: $OUT"
    elif [ ! -s "$ERR_FILE" ]; then
        assert_fail "$DESC" "no escribió el aviso en stderr"
    else
        assert_pass "$DESC"
    fi
    rm -f "$ERR_FILE"
}
# ==============================================================================
# FUNCIÓN: test_command_output
# Verifica la salida estándar EXACTA y el código de salida de un comando que
# debe funcionar. Sin esto la suite solo comprobaba la ayuda y los errores:
# un fallo como `div -7 2` → 4294967293 pasaba sin que nada lo detectase.
# USO: test_command_output <stdout esperado> <exit esperado> <comando> [args...]
# ==============================================================================
test_command_output() {
    local EXPECTED_OUT="$1"
    local EXPECTED_CODE="$2"
    local CMD_NAME="$3"
    shift 3
    local ARGS=("$@")
    local DESC="$CMD_NAME ${ARGS[*]} → '$EXPECTED_OUT' (exit $EXPECTED_CODE)"
    local BIN="$PROJECT_ROOT/bin/$CMD_NAME"

    if [ ! -x "$BIN" ]; then
        assert_fail "$DESC" "binario no existe"
        return
    fi

    local OUT EXIT_CODE
    OUT="$("$BIN" "${ARGS[@]}" 2> /dev/null)"
    EXIT_CODE=$?

    if [ $EXIT_CODE -ne "$EXPECTED_CODE" ]; then
        assert_fail "$DESC" "código de salida $EXIT_CODE"
    elif [ "$OUT" != "$EXPECTED_OUT" ]; then
        assert_fail "$DESC" "stdout: '$OUT'"
    else
        assert_pass "$DESC"
    fi
}

# ==============================================================================
# FUNCIÓN: test_error_to_stderr
# Verifica que, ante un error, el comando no escribe nada en la salida
# estándar y deja el mensaje en la salida de errores (además de exit != 0).
# Así 'comando > archivo' o 'x=$(comando)' nunca capturan un mensaje de error.
# ==============================================================================
test_error_to_stderr() {
    local CMD_NAME="$1"
    shift
    local ARGS=("$@")
    local DESC="$CMD_NAME ${ARGS[*]:-(sin args)} → error por stderr, stdout vacío"
    local BIN="$PROJECT_ROOT/bin/$CMD_NAME"

    if [ ! -x "$BIN" ]; then
        assert_fail "$DESC" "binario no existe"
        return
    fi

    local ERR_FILE OUT EXIT_CODE
    ERR_FILE="$(mktemp)"
    OUT="$("$BIN" "${ARGS[@]}" 2> "$ERR_FILE")"
    EXIT_CODE=$?

    if [ $EXIT_CODE -eq 0 ]; then
        assert_fail "$DESC" "devolvió 0"
    elif [ -n "$OUT" ]; then
        assert_fail "$DESC" "escribió en stdout: $OUT"
    elif [ ! -s "$ERR_FILE" ]; then
        assert_fail "$DESC" "stderr vacío"
    else
        assert_pass "$DESC"
    fi
    rm -f "$ERR_FILE"
}


# EJECUCIÓN DE TESTS
# ==============================================================================

echo ""
echo "🧪 Suite de tests smoke del proyecto NASM"
echo "   Raíz del proyecto: $PROJECT_ROOT"

# --- Sección 1: Estructura básica del proyecto ---
section "Estructura del proyecto"

test_file_exists "Makefile"
test_file_exists "README.md"
test_file_exists "LICENSE"
test_file_exists "CONTRIBUTING.md"
test_file_exists "setup.sh"
test_file_exists "config.example.mk"
test_file_exists "monitor_comandos.sh"
test_file_exists "NORMAS_LIBRERIAS.md"
test_file_exists "NORMAS_PRUEBAS.md"
test_file_exists "MANUAL_USUARIO.md"
test_file_exists "MANUAL_PROGRAMADOR.md"

test_dir_exists "lib"
test_dir_exists "lib/math/int32"
test_dir_exists "comandos/tools/math"
test_dir_exists "comandos"
test_dir_exists "tests"

# --- Sección 2: Compilación de los comandos ---
section "Compilación de los comandos"

# Limpiar antes para asegurar compilación desde cero
(cd "$PROJECT_ROOT" && make clean-all > /dev/null 2>&1 || true)

test_command_compiles "comandos/monitor/core/fb_core.asm"
test_command_compiles "comandos/monitor/draw_pixel/draw_pixel.asm"
test_command_compiles "comandos/monitor/draw_rect/draw_rect.asm"
test_command_compiles "comandos/monitor/draw_line/draw_line.asm"
test_command_compiles "comandos/monitor/draw_circle/draw_circle.asm"
test_command_compiles "comandos/monitor/screenshot/screenshot.asm"
test_command_compiles "comandos/monitor/test_console/test_console.asm"
test_command_compiles "comandos/chrono/bench_rect/bench_rect.asm"

# --- tools/math ---
test_command_compiles "comandos/tools/math/abs/abs.asm"
test_command_compiles "comandos/tools/math/min/min.asm"
test_command_compiles "comandos/tools/math/max/max.asm"
test_command_compiles "comandos/tools/math/clamp/clamp.asm"
test_command_compiles "comandos/tools/math/div/div.asm"
test_command_compiles "comandos/tools/math/mod/mod.asm"
test_command_compiles "comandos/tools/math/pow/pow.asm"

# --- Sección 3: Compilación de tests unitarios ---
section "Compilación de tests unitarios"

test_command_compiles "comandos/tests/math_int32/math_int32.asm"
test_command_compiles "comandos/tests/string_int32/string_int32.asm"
test_command_compiles "comandos/tests/draw_bpp/draw_bpp.asm"
test_command_compiles "comandos/tests/fb_bmp/fb_bmp.asm"

# --- Sección 4: Comportamiento ante -h (ayuda) ---
section "Respuesta a -h (ayuda)"

test_command_help "fb_core"
test_command_help "draw_pixel"
test_command_help "draw_rect"
test_command_help "draw_line"
test_command_help "draw_circle"
test_command_help "screenshot"
test_command_help "bench_rect"
test_command_help "abs"
test_command_help "min"
test_command_help "max"
test_command_help "clamp"
test_command_help "div"
test_command_help "mod"
test_command_help "pow"

# --- Sección 5: Comportamiento ante argumentos inválidos ---
section "Validación de argumentos"

# fb_core no acepta argumentos posicionales (solo -h), así que sin args
# DEBE funcionar (es su modo normal). No lo testeamos con "sin args".

test_command_rejects_no_args "draw_pixel"
test_command_rejects_no_args "draw_rect"
test_command_rejects_no_args "draw_line"
test_command_rejects_no_args "draw_circle"

test_command_rejects_garbage "draw_pixel" "basura1" "basura2" "basura3"
test_command_rejects_garbage "draw_rect"  "basura1" "basura2" "basura3" "basura4" "basura5"

# tools/math — sin args
test_command_rejects_no_args "abs"
test_command_rejects_no_args "min"
test_command_rejects_no_args "max"
test_command_rejects_no_args "clamp"
test_command_rejects_no_args "div"
test_command_rejects_no_args "mod"
test_command_rejects_no_args "pow"

# tools/math — args no numéricos
test_command_rejects_garbage "abs"   "basura"
test_command_rejects_garbage "min"   "basura1" "basura2"
test_command_rejects_garbage "max"   "basura1" "basura2"
test_command_rejects_garbage "clamp" "basura1" "basura2" "basura3"
test_command_rejects_garbage "div"   "basura1" "basura2"
test_command_rejects_garbage "mod"   "basura1" "basura2"
test_command_rejects_garbage "pow"   "basura1" "basura2"

# tools/math — errores lógicos
test_command_rejects_error "clamp" "5" "10" "0"       # LO > HI
test_command_rejects_error "div"   "5" "0"             # division por cero
test_command_rejects_error "mod"   "5" "0"             # division por cero
test_command_rejects_error "pow"   "7" "-2"            # exp negativo
test_command_rejects_error "pow"   "2" "31"            # overflow
test_command_rejects_error "abs"   "-2147483648"       # |INT32_MIN| no cabe

# parser — valores que no caben en el rango (validación por valor)
test_command_rejects_error "abs" "2147483648"          # decimal > INT32_MAX
test_command_rejects_error "abs" "4294967295"          # decimal > INT32_MAX
test_command_rejects_error "abs" "5000000000"          # no cabe en 32 bits
test_command_rejects_error "abs" "0o77777777777"       # octal > 32 bits
test_command_rejects_error "abs" "-2147483649"         # magnitud > |INT32_MIN|

# -h debe ser exactamente "-h": antes bastaba con que empezase así
test_command_rejects_garbage "clamp" "-hola"
test_command_rejects_garbage "draw_rect" "-h5"
# bench_rect no admite argumentos: antes los ignoraba y pintaba la pantalla
test_error_to_stderr "bench_rect" "--help"
test_error_to_stderr "bench_rect" "1" "2"

# --- Sección 5a: Resultados correctos (stdout exacto) ---
section "Resultados de los comandos"

test_command_output "5"            0 "abs"   "-5"
test_command_output "1"            0 "abs"   "0xFFFFFFFF"
test_command_output "3"            0 "min"   "3" "7"
test_command_output "-1"           0 "min"   "3" "0xFFFFFFFF"
test_command_output "7"            0 "max"   "3" "7"
test_command_output "10"           0 "clamp" "15" "0" "10"
test_command_output "200"          0 "clamp" "200" "0" "0xFF"
test_command_output "-3"           0 "div"   "-7" "2"
test_command_output "-1"           0 "mod"   "-7" "2"
test_command_output "1024"         0 "pow"   "2" "10"
test_command_output "-2147483648"  0 "pow"   "-2" "31"
test_command_output "2147483647"   0 "abs"   "-2147483647"

# --- Sección 5b: Terminal y códigos de salida ---
section "Terminal y códigos de salida"

test_ctrl_c "test_console"

# Los mensajes de error van por stderr; stdout queda limpio.
test_error_to_stderr "draw_pixel"
test_error_to_stderr "draw_pixel"  "basura1" "basura2" "basura3"
test_error_to_stderr "draw_rect"
test_error_to_stderr "draw_rect"   "1" "2" "basura" "4" "5"
test_error_to_stderr "draw_line"
test_error_to_stderr "draw_line"   "1" "2" "3" "4" "basura"
test_error_to_stderr "draw_circle"
test_error_to_stderr "draw_circle" "1" "2" "basura" "4"
test_error_to_stderr "screenshot"
test_error_to_stderr "abs"
test_error_to_stderr "abs"   "basura"
test_error_to_stderr "abs"   "-2147483648"
test_error_to_stderr "min"   "basura1" "basura2"
test_error_to_stderr "max"   "basura1" "basura2"
test_error_to_stderr "clamp" "5" "10" "0"
test_error_to_stderr "div"   "5" "0"
test_error_to_stderr "mod"   "5" "0"
test_error_to_stderr "pow"   "2" "31"

# Figuras que no dibujan nada: exit 2 (EXIT_NO_DIBUJO), no exit 0.
test_command_exit_code 2 "draw_pixel"  "-1" "-1" "0xFFFFFF"            # fuera
test_command_exit_code 2 "draw_rect"   "0" "0" "0" "10" "0xFFFFFF"     # ancho 0
test_command_exit_code 2 "draw_rect"   "-50" "-50" "10" "10" "0xFFFFFF" # fuera
test_command_exit_code 2 "draw_line"   "-10" "-10" "-5" "-5" "0xFFFFFF" # fuera
test_command_exit_code 2 "draw_circle" "0" "0" "0" "0xFFFFFF"          # radio 0
test_command_exit_code 2 "draw_circle" "-500" "-500" "10" "0xFFFFFF"   # fuera

# fb_run.sh devuelve el código de salida del comando que envuelve
# (antes salía siempre con 0). El cursor se oculta en /dev/tty; si no hay
# terminal, los mensajes de ese paso se descartan.
for CODIGO in 0 2; do
    bash "$PROJECT_ROOT/scripts/fb_run/fb_run.sh" sh -c "exit $CODIGO" \
        < /dev/null > /dev/null 2>&1
    OBTENIDO=$?
    if [ $OBTENIDO -eq $CODIGO ]; then
        assert_pass "fb_run.sh conserva el código de salida $CODIGO"
    else
        assert_fail "fb_run.sh conserva el código de salida $CODIGO" "devolvió $OBTENIDO"
    fi
done

# --- Sección 6: Tests unitarios de librerías ---
section "Tests unitarios de librerías"

test_unit_binary "math_int32"
test_unit_binary "string_int32"
test_unit_binary "draw_bpp"
test_unit_binary "fb_bmp"

# --- Sección 7: Targets del Makefile ---
section "Targets del Makefile"

# gdbserver no tiene autenticación e ignora la dirección de escucha: el
# Makefile solo debe arrancarlo en modo stdio (`gdbserver -`), nunca con puerto.
# (se ignoran las líneas de comentario, que explican el fallo antiguo)
if grep -v '^#' "$PROJECT_ROOT/Makefile" | grep -q 'gdbserver - ' \
   && ! grep -v '^#' "$PROJECT_ROOT/Makefile" | grep -Eq 'gdbserver +[^ -][^ ]*:'; then
    assert_pass "make deploy: gdbserver sin puerto de red (modo stdio)"
else
    assert_fail "make deploy: gdbserver sin puerto de red (modo stdio)" \
        "el Makefile arranca gdbserver escuchando en un puerto TCP"
fi

if command -v python3 > /dev/null 2>&1; then
    if REASON="$(python3 "$SCRIPT_DIR/test_gdb_tunel.py" \
                 "$PROJECT_ROOT/scripts/gdb_tunel/gdb_tunel.py" 2>&1)"; then
        assert_pass "gdb_tunel: puente de depuración solo en 127.0.0.1"
    else
        assert_fail "gdb_tunel: puente de depuración solo en 127.0.0.1" "$REASON"
    fi
else
    assert_skip "gdb_tunel: puente de depuración solo en 127.0.0.1" "requiere python3"
fi

# make install sin directorio de instalación debe negarse ANTES de copiar
# nada (antes INSTALL_DIR quedaba en /bin). El destino no existe: si la
# comprobación fallase, scp tampoco llegaría a ningún equipo.
SALIDA_INSTALL="$(cd "$PROJECT_ROOT" && make install \
    SRC=comandos/tools/math/abs/abs.asm \
    PC_DESTINO=equipo-de-prueba.invalid REMOTE_DIR= INSTALL_DIR= 2>&1)"
if [ $? -ne 0 ] && echo "$SALIDA_INSTALL" | grep -q "INSTALL_DIR no está definido"; then
    assert_pass "make install sin INSTALL_DIR: se niega a instalar"
else
    assert_fail "make install sin INSTALL_DIR: se niega a instalar" \
        "no se detuvo con el error esperado"
fi

test_make_target "help"
test_make_target "info"

# ==============================================================================
# RESUMEN FINAL
# ==============================================================================
echo ""
echo "================================================================"
if [ $FAILED -eq 0 ]; then
    echo -e "${GREEN}✅ Todos los tests pasaron: $PASSED/$TOTAL${NC}"
    if [ $SKIPPED -gt 0 ]; then
        echo -e "${YELLOW}   Omitidos en esta máquina: $SKIPPED${NC}"
    fi
    echo "================================================================"
    exit 0
else
    echo -e "${RED}❌ Tests fallidos: $FAILED/$TOTAL  ($PASSED OK)${NC}"
    echo ""
    echo "Tests que fallaron:"
    for T in "${FAILED_TESTS[@]}"; do
        echo "  - $T"
    done
    echo "================================================================"
    exit 1
fi



