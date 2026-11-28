%include "lib/constants.inc"
%include "lib/sys_macros.inc"

default rel

extern lib_cursor_hide, lib_cursor_show, lib_wait_key
extern print_string

section .data
    msg_antes  db "Cursor oculto. Pulsa cualquier tecla...", 10, 0
    msg_despues db "Tecla recibida. Cursor restaurado.", 10, 0
    msg_ctrl_c  db "Interrumpido con Ctrl-C. Cursor restaurado.", 10, 0

section .text
    global _start

_start:
    mov rbp, rsp
    and rsp, -16

    call lib_cursor_hide

    mov rdi, msg_antes
    call print_string

    call lib_wait_key       ; espera tecla (Ctrl-C llega como AL = 3)
    mov ebx, eax

    call lib_cursor_show    ; siempre: también si se pulsó Ctrl-C

    cmp bl, TECLA_CTRL_C
    je .interrumpido

    mov rdi, msg_despues
    call print_string

    sys_exit 0

.interrumpido:
    mov rdi, msg_ctrl_c
    call print_string
    sys_exit EXIT_SIGINT
