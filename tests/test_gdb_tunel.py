#!/usr/bin/env python3
# ==============================================================================
# RUTA: ./tests/test_gdb_tunel.py
# DESCRIPCIÓN: Comprueba scripts/gdb_tunel/gdb_tunel.py sin red ni SSH.
#
# Usa `cat` como orden (devuelve lo que recibe) y verifica que:
#   1. El puente pasa a segundo plano con el puerto ya reservado.
#   2. Los bytes van y vuelven intactos.
#   3. El puerto NO es accesible desde la dirección de red de la máquina,
#      solo desde 127.0.0.1 (se omite si la máquina no tiene red).
#   4. Al cerrar la sesión el puente termina y borra su archivo de PID.
#
# USO: python3 tests/test_gdb_tunel.py scripts/gdb_tunel/gdb_tunel.py
# ==============================================================================
import os
import socket
import subprocess
import sys
import tempfile
import time


def fallo(motivo):
    print("test_gdb_tunel: " + motivo, file=sys.stderr)
    sys.exit(1)


def puerto_libre():
    s = socket.socket()
    s.bind(("127.0.0.1", 0))
    puerto = s.getsockname()[1]
    s.close()
    return puerto


def ip_de_red():
    """Dirección no local de esta máquina, o None si no tiene red."""
    try:
        s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
        s.connect(("192.0.2.1", 9))      # no envía nada: solo elige interfaz
        ip = s.getsockname()[0]
        s.close()
        return None if ip.startswith("127.") else ip
    except OSError:
        return None


def main():
    if len(sys.argv) != 2:
        fallo("uso: test_gdb_tunel.py RUTA_SCRIPT")
    script = sys.argv[1]
    puerto = puerto_libre()
    carpeta = tempfile.mkdtemp(prefix="nasm_test_tunel_")
    pidfile = os.path.join(carpeta, "pid")
    log = os.path.join(carpeta, "log")

    r = subprocess.run([sys.executable, script, "--puerto", str(puerto),
                        "--pidfile", pidfile, "--log", log, "--", "cat"],
                       timeout=10)
    if r.returncode != 0:
        fallo("el puente no arrancó (exit %d)" % r.returncode)

    # Puerto ocupado: un segundo puente debe fallar en el acto.
    r2 = subprocess.run([sys.executable, script, "--puerto", str(puerto),
                         "--pidfile", pidfile + "2", "--log", log + "2",
                         "--", "cat"], timeout=10, stderr=subprocess.DEVNULL)
    if r2.returncode == 0:
        fallo("un segundo puente en el mismo puerto no dio error")

    ip = ip_de_red()
    if ip is not None:
        s = socket.socket()
        s.settimeout(2)
        try:
            s.connect((ip, puerto))
            fallo("el puerto es accesible desde la red (%s)" % ip)
        except OSError:
            pass
        finally:
            s.close()

    s = socket.create_connection(("127.0.0.1", puerto), timeout=5)
    mensaje = b"$qSupported#37" + bytes(range(256))
    s.sendall(mensaje)
    recibido = b""
    s.settimeout(5)
    while len(recibido) < len(mensaje):
        trozo = s.recv(4096)
        if not trozo:
            break
        recibido += trozo
    if recibido != mensaje:
        fallo("los datos no volvieron intactos")
    s.close()

    limite = time.time() + 8
    while os.path.exists(pidfile) and time.time() < limite:
        time.sleep(0.05)
    if os.path.exists(pidfile):
        fallo("el puente no terminó al cerrar la sesión")

    for nombre in os.listdir(carpeta):
        os.unlink(os.path.join(carpeta, nombre))
    os.rmdir(carpeta)
    sys.exit(0)


if __name__ == "__main__":
    main()
