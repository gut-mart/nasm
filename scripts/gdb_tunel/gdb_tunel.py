#!/usr/bin/env python3
# ==============================================================================
# RUTA: ./scripts/gdb_tunel/gdb_tunel.py
# DESCRIPCIÓN: Puente local para depurar en remoto sin abrir puertos de red.
#
# gdbserver no tiene autenticación y, además, IGNORA la dirección que se le
# indica: `gdbserver 127.0.0.1:1234` escucha igualmente en todas las
# interfaces (comprobado con GDB 18.1). La única forma de no exponerlo es no
# usar TCP en el equipo remoto: `gdbserver - programa` habla el protocolo por
# su entrada/salida estándar, que viaja dentro de la conexión SSH.
#
# Este script escucha en 127.0.0.1:PUERTO de ESTA máquina. Cuando el depurador
# (gdb o VS Code) se conecta, lanza la orden indicada (normalmente
# `ssh -T equipo gdbserver - programa`) y copia los bytes en ambos sentidos.
# Atiende una única sesión y termina con ella.
#
# USO:
#   gdb_tunel.py --puerto 1234 --pidfile F --log L -- ORDEN [ARGS...]
#
#   Reserva el puerto, pasa a segundo plano y devuelve el control (exit 0).
#   Si el puerto está ocupado, falla en el acto con exit 1.
#   La salida de errores de ORDEN (incluye lo que imprime el programa
#   depurado) se guarda en el archivo --log.
# ==============================================================================
import argparse
import os
import select
import socket
import subprocess
import sys


def puente(conexion, orden):
    """Lanza la orden y copia bytes entre el socket y su stdin/stdout."""
    proceso = subprocess.Popen(orden, stdin=subprocess.PIPE,
                               stdout=subprocess.PIPE, bufsize=0)
    salida = proceso.stdout.fileno()
    try:
        while True:
            listos, _, _ = select.select([conexion, salida], [], [])
            if conexion in listos:
                datos = conexion.recv(65536)
                if not datos:
                    break
                proceso.stdin.write(datos)
            if salida in listos:
                datos = os.read(salida, 65536)
                if not datos:
                    break
                conexion.sendall(datos)
    except (OSError, BrokenPipeError):
        pass
    finally:
        conexion.close()
        try:
            proceso.stdin.close()
        except OSError:
            pass
        try:
            proceso.wait(timeout=5)
        except subprocess.TimeoutExpired:
            proceso.kill()


def main():
    analizador = argparse.ArgumentParser(add_help=True)
    analizador.add_argument("--puerto", type=int, required=True)
    analizador.add_argument("--pidfile", required=True)
    analizador.add_argument("--log", required=True)
    analizador.add_argument("orden", nargs="+")
    args = analizador.parse_args()

    escucha = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
    escucha.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
    try:
        escucha.bind(("127.0.0.1", args.puerto))   # solo esta máquina
    except OSError as error:
        print("gdb_tunel: no se puede usar el puerto %d: %s"
              % (args.puerto, error), file=sys.stderr)
        sys.exit(1)
    escucha.listen(1)

    # Pasar a segundo plano: el padre vuelve con el puerto ya reservado.
    if os.fork() != 0:
        sys.exit(0)
    os.setsid()
    with open(args.pidfile, "w") as archivo:
        archivo.write("%d\n" % os.getpid())
    registro = os.open(args.log, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
    nulo = os.open(os.devnull, os.O_RDONLY)
    os.dup2(nulo, 0)
    os.dup2(registro, 1)
    os.dup2(registro, 2)

    try:
        conexion, _ = escucha.accept()
        escucha.close()
        puente(conexion, args.orden)
    finally:
        try:
            os.unlink(args.pidfile)
        except OSError:
            pass


if __name__ == "__main__":
    main()
