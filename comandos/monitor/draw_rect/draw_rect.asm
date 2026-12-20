; ==============================================================================
; RUTA: ./comandos/monitor/draw_rect/draw_rect.asm
; DESCRIPCIÓN: Dibuja un rectángulo sólido con clipping automático.
;              Coordenadas fuera de pantalla se recortan (clipping parcial) o
;              se avisa y se sale con exit 2 si el rectángulo está totalmente fuera.
;              Eliminado flag --tics: usar bench_rect para mediciones de CPU.
; ==============================================================================

%include "lib/constants.inc"
%include "lib/sys_macros.inc"
%include "lib/graph/core/lib_fb_core.inc"

default rel

extern fb_core, fb_map
extern lib_draw_rectcval
extern lib_string_int32cval
extern lib_color_pack
extern print_error
extern print_string, print_nl, print_int

section .bss
    datos_fb resb ScreenInfo_size
    coord_x  resd 1
    coord_y  resd 1
    width    resd 1
    height   resd 1
    color    resd 1

section .data
    msg_ayuda_1  db "Uso: draw_rect [X] [Y] [W] [H] [COLOR]", 10, 0
    msg_ayuda_2  db "Descripcion: Dibuja un rectangulo solido con clipping inteligente.", 10, 10, 0
    msg_ayuda_3  db "Argumentos:", 10, 0
    msg_ayuda_x  db "  X       Coordenada horizontal origen (acepta negativos).", 10, 0
    msg_ayuda_y  db "  Y       Coordenada vertical origen   (acepta negativos).", 10, 0
    msg_ayuda_w  db "  W       Ancho del rectangulo (Max visible: ", 0
    msg_ayuda_h  db "  H       Alto del rectangulo  (Max visible: ", 0
    msg_cierre   db ").", 10, 0
    msg_req_sudo db "Limite real requiere sudo).", 10, 0
    msg_ayuda_c  db "  COLOR   Valor del color (soporta multiples bases numericas).", 10, 0
    msg_ayuda_hf db "  -h      Muestra este panel de ayuda dinamico.", 10, 10, 0
    msg_ayuda_n  db "Nota: el rectangulo se recorta automaticamente si sale de pantalla.", 10, 0
    msg_ayuda_ej db "Ejemplos:", 10, 0
    msg_ayuda_e1 db "  draw_rect 0 0 1280 800 0xFF0000         ; Pantalla completa en rojo", 10, 0
    msg_ayuda_e2 db "  draw_rect -50 -50 200 200 0x00FF00      ; Recortado en la esquina", 10, 0

    msg_error_args   db "Error: Numero de argumentos incorrecto. Usa '-h' para ayuda.", 10, 0
    msg_error_numero db "Error: Argumento no es un numero valido.", 10, 0
    msg_error_fb     db "Error: No se pudo inicializar /dev/fb0.", 10, 0
    msg_error_bpp db "Error: profundidad de color no soportada (solo 16, 24 o 32 bpp).", 10, 0
    msg_exito        db "Rectangulo procesado correctamente.", 10, 0
    msg_nada         db "Aviso: rectangulo fuera de pantalla o con ancho/alto no positivo, no se ha dibujado nada.", 10, 0

section .text
    global _start

_start:
    mov rbp, rsp
    and rsp, -16

    mov rbx, [rbp]          ; argc
    mov r12, [rbp + 16]     ; argv[1]

    ; --- Comprobar -h ---
    cmp rbx, 2
    jne .verificar_argumentos
    mov al, byte [r12]
    cmp al, '-'
    jne .error_args
    mov ax, word [r12 + 1]     ; 'h' seguido del NUL: exactamente "-h"
    cmp ax, 'h'
    je .modo_ayuda
    jmp .error_args

.verificar_argumentos:
    cmp rbx, 6
    jne .error_args

    ; --- Convertir argumentos ---
    mov rdi, r12
    call lib_string_int32cval
    jc .error_numero
    mov dword [coord_x], eax

    mov rdi, [rbp + 24]
    call lib_string_int32cval
    jc .error_numero
    mov dword [coord_y], eax

    mov rdi, [rbp + 32]
    call lib_string_int32cval
    jc .error_numero
    mov dword [width], eax

    mov rdi, [rbp + 40]
    call lib_string_int32cval
    jc .error_numero
    mov dword [height], eax

    mov rdi, [rbp + 48]
    call lib_string_int32cval
    jc .error_numero
    mov dword [color], eax

    ; --- Inicializar framebuffer ---
    mov rdi, datos_fb
    call fb_core
    cmp rax, FB_ERR_BPP         ; /dev/fb0 accesible, pero bpp no soportado
    je .error_bpp
    test rax, rax
    js .error_fb

    mov rdi, datos_fb
    call fb_map
    test rax, rax
    js .error_fb

    ; --- Traducir color al formato nativo ---
    mov rdi, datos_fb
    mov esi, dword [color]
    call lib_color_pack
    mov dword [color], eax

    ; --- Dibujar (clipping: CF=1 si totalmente fuera → exit 2) ---
    mov rdi, datos_fb
    mov esi, dword [coord_x]
    mov edx, dword [coord_y]
    mov ecx, dword [width]
    mov r8d, dword [height]
    mov r9d, dword [color]
    call lib_draw_rectcval
    jc .nada_dibujado       ; CF=1: la librería no ha tocado el framebuffer

    mov rdi, msg_exito
    call print_string
    sys_exit 0

.modo_ayuda:
    mov rdi, datos_fb
    call fb_core
    mov r15, rax
    cmp rax, FB_ERR_BPP         ; la resolución es válida aunque no se pueda
    jne .ayuda_fb_visto         ; dibujar: la ayuda la muestra igualmente
    xor r15d, r15d
.ayuda_fb_visto:
    mov rdi, msg_ayuda_1
    call print_string
    mov rdi, msg_ayuda_2
    call print_string
    mov rdi, msg_ayuda_3
    call print_string
    mov rdi, msg_ayuda_x
    call print_string
    mov rdi, msg_ayuda_y
    call print_string
    mov rdi, msg_ayuda_w
    call print_string
    test r15, r15
    js .sin_sudo_w
    mov edi, dword [datos_fb + ScreenInfo.width]
    call print_int
    mov rdi, msg_cierre
    call print_string
    jmp .ayuda_eje_h
.sin_sudo_w:
    mov rdi, msg_req_sudo
    call print_string
.ayuda_eje_h:
    mov rdi, msg_ayuda_h
    call print_string
    test r15, r15
    js .sin_sudo_h
    mov edi, dword [datos_fb + ScreenInfo.height]
    call print_int
    mov rdi, msg_cierre
    call print_string
    jmp .resto_ayuda
.sin_sudo_h:
    mov rdi, msg_req_sudo
    call print_string
.resto_ayuda:
    mov rdi, msg_ayuda_c
    call print_string
    mov rdi, msg_ayuda_hf
    call print_string
    mov rdi, msg_ayuda_n
    call print_string
    mov rdi, msg_ayuda_ej
    call print_string
    mov rdi, msg_ayuda_e1
    call print_string
    mov rdi, msg_ayuda_e2
    call print_string
    sys_exit 0

.nada_dibujado:
    mov rdi, msg_nada
    call print_error
    sys_exit EXIT_NO_DIBUJO

.error_args:
    mov rdi, msg_error_args
    call print_error
    sys_exit 1

.error_numero:
    mov rdi, msg_error_numero
    call print_error
    sys_exit 1

.error_bpp:
    mov rdi, msg_error_bpp
    call print_error
    sys_exit EXIT_ERROR

.error_fb:
    mov rdi, msg_error_fb
    call print_error
    sys_exit 1
