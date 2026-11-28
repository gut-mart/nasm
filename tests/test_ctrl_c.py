#!/usr/bin/env python3
# ==============================================================================
# RUTA: ./tests/test_ctrl_c.py
# DESCRIPCIÓN: Comprueba que lib_wait_key sobrevive a Ctrl-C.
#
# Lanza un binario que llama a lib_wait_key (test_console) dentro de un
# pseudoterminal, espera a que se quede leyendo, "pulsa" Ctrl-C (byte 0x03)
# y verifica que:
#   1. El proceso termina por sí mismo (no muerto por SIGINT) con exit 130.
#   2. El terminal recupera ICANON, ECHO e ISIG.
#   3. Se ha emitido la secuencia que vuelve a mostrar el cursor (ESC[?25h).
#
# No necesita framebuffer ni terminal real: el pty lo crea el propio test.
#
# USO: python3 tests/test_ctrl_c.py bin/test_console
# SALIDA: exit 0 si todo correcto; exit 1 y motivo por stderr si no.
# ==============================================================================
import os
import pty
import select
import sys
import termios
import time

PLAZO = 5.0  # segundos máximos para cada espera


def fallo(motivo):
    print("test_ctrl_c: " + motivo, file=sys.stderr)
    sys.exit(1)


def leer_hasta(fd, salida, condicion):
    """Acumula lo que escribe el hijo hasta que condicion(salida) o vence el plazo."""
    limite = time.time() + PLAZO
    while not condicion(salida) and time.time() < limite:
        listos, _, _ = select.select([fd], [], [], 0.1)
        if listos:
            try:
                trozo = os.read(fd, 4096)
            except OSError:
                break
            if not trozo:
                break
            salida += trozo
    return salida


def main():
    if len(sys.argv) != 2:
        fallo("uso: test_ctrl_c.py RUTA_BINARIO")
    binario = sys.argv[1]

    maestro, esclavo = pty.openpty()

    # Estado de partida conocido: modo canónico, con eco y con señales.
    attrs = termios.tcgetattr(esclavo)
    attrs[3] |= termios.ICANON | termios.ECHO | termios.ISIG
    termios.tcsetattr(esclavo, termios.TCSANOW, attrs)

    pid = os.fork()
    if pid == 0:
        os.setsid()
        # Al abrirlo de nuevo tras setsid, el pty pasa a ser el terminal de
        # control del hijo: así Ctrl-C generaría SIGINT de verdad si ISIG
        # siguiera activo (que es justo el fallo que se quiere detectar).
        tty = os.open(os.ttyname(esclavo), os.O_RDWR)
        for destino in (0, 1, 2):
            os.dup2(tty, destino)
        os.close(maestro)
        os.execv(binario, [binario])

    # El padre conserva 'esclavo' abierto para poder consultar termios al final.
    salida = leer_hasta(maestro, b"", lambda s: b"Pulsa" in s)
    if b"Pulsa" not in salida:
        os.kill(pid, 9)
        fallo("el binario no llegó a esperar una tecla")

    # Esperar a que el hijo haya puesto el terminal en modo raw.
    limite = time.time() + PLAZO
    while time.time() < limite:
        if not termios.tcgetattr(esclavo)[3] & termios.ICANON:
            break
        time.sleep(0.01)
    else:
        os.kill(pid, 9)
        fallo("el terminal nunca entró en modo raw")

    os.write(maestro, b"\x03")  # Ctrl-C

    limite = time.time() + PLAZO
    estado = None
    while time.time() < limite:
        salida = leer_hasta(maestro, salida, lambda s: True)
        hecho, estado = os.waitpid(pid, os.WNOHANG)
        if hecho:
            break
        time.sleep(0.01)
    else:
        os.kill(pid, 9)
        fallo("el proceso no terminó tras Ctrl-C")
    salida = leer_hasta(maestro, salida, lambda s: b"\x1b[?25h" in s)

    if os.WIFSIGNALED(estado):
        fallo("el proceso murió por la señal %d (terminal sin restaurar)"
              % os.WTERMSIG(estado))
    if os.WEXITSTATUS(estado) != 130:
        fallo("exit %d (esperado 130)" % os.WEXITSTATUS(estado))

    lflag = termios.tcgetattr(esclavo)[3]
    for nombre in ("ICANON", "ECHO", "ISIG"):
        if not lflag & getattr(termios, nombre):
            fallo("el terminal quedó sin %s" % nombre)

    if b"\x1b[?25h" not in salida:
        fallo("no se restauró el cursor (falta ESC[?25h)")

    sys.exit(0)


if __name__ == "__main__":
    main()
