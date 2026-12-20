; ==============================================================================
; RUTA: ./comandos/chrono/bench_rect/bench_rect.asm
; DESCRIPCIÓN: Mide en ticks de CPU cuánto tarda lib_draw_rectfast en pintar
;              un rectángulo de pantalla completa (el caso más costoso).
;              Requiere acceso a /dev/fb0 (ejecutar con sudo o grupo video).
; USO:
;   sudo ./bin/bench_rect
;   ./bin/bench_rect -h
; SALIDA:
;   Método:     RDTSCP  (o RDTSC si el procesador no soporta RDTSCP)
;   Resolución: 1920x1080
;   Pasadas:    16 (mas 1 de calentamiento, no medida)
;   Ticks:      XXXXXXXXX   (mínimo de las pasadas: el dato fiable)
;   Media:      XXXXXXXXX
; CORRECCIÓN: antes se medía una única pasada en frío. Esa cifra incluía los
;   fallos de página del primer acceso a la memoria recién mapeada y cualquier
;   interrupción que cayera dentro: variaba mucho entre ejecuciones y
;   sobrestimaba el coste. Ahora se descarta una pasada de calentamiento y se
;   miden BENCH_PASADAS, informando el mínimo y la media.
; ==============================================================================

%include "lib/constants.inc"
%include "lib/sys_macros.inc"
%include "lib/graph/core/lib_fb_core.inc"

default rel

%define BENCH_PASADAS 16      ; pasadas medidas (además de la de calentamiento)

extern fb_core, fb_map
extern lib_draw_rectfast
extern lib_rdtsc_init, lib_rdtsc_start, lib_rdtsc_stop, lib_rdtsc_method
extern print_error
extern print_string, print_int, print_nl
extern lib_uint32_string

section .data
    msg_ayuda_1  db "Uso: bench_rect [-h]", 10, 0
    msg_ayuda_2  db "Descripcion: Mide en ticks de CPU el coste de pintar", 10, 0
    msg_ayuda_3  db "             un rectangulo de pantalla completa.", 10, 10, 0
    msg_ayuda_4  db "Requisitos:", 10, 0
    msg_ayuda_5  db "  Acceso a /dev/fb0 (sudo o grupo video).", 10, 10, 0
    msg_ayuda_6  db "Salida:", 10, 0
    msg_ayuda_7  db "  Metodo     RDTSCP o RDTSC segun el procesador.", 10, 0
    msg_ayuda_8  db "  Resolucion Ancho x Alto del framebuffer.", 10, 0
    msg_ayuda_9  db "  Pasadas    Numero de pasadas medidas.", 10, 0
    msg_ayuda_A  db "  Ticks      Ciclos de CPU de la pasada mas rapida (el dato fiable).", 10, 0
    msg_ayuda_B  db "  Media      Ciclos medios por pasada; si se aleja mucho de Ticks,", 10, 0
    msg_ayuda_C  db "             la medicion sufrio interferencias del sistema.", 10, 0

    msg_metodo   db "Metodo:     ", 0
    msg_resol    db "Resolucion: ", 0
    msg_x        db "x", 0
    msg_pasadas  db "Pasadas:    ", 0
    msg_calent   db " (mas 1 de calentamiento, no medida)", 10, 0
    msg_ticks    db "Ticks:      ", 0
    msg_media    db "Media:      ", 0

    msg_error_args db "Error: bench_rect no admite argumentos (solo '-h').", 10, 0
    msg_error_fb db "Error: no se pudo acceder a /dev/fb0. Ejecuta con sudo.", 10, 0
    msg_error_bpp db "Error: profundidad de color no soportada (solo 16, 24 o 32 bpp).", 10, 0

    ; Color de relleno para el benchmark (negro — minimiza contención de bus)
    color_bench  dd 0x00000000

section .bss
    datos_fb  resb ScreenInfo_size
    buf_num   resb 32           ; buffer para lib_uint32_string (ticks en decimal)

section .text
    global _start

_start:
    mov rbp, rsp
    and rsp, -16

    mov rbx, [rbp]          ; argc
    mov r12, [rbp + 16]     ; argv[1]

    ; --- Comprobar -h ---
    ; Sin argumentos: medir. Con "-h": ayuda. Cualquier otra cosa es un error:
    ; antes se ignoraba y `bench_rect --help` pintaba la pantalla de negro.
    cmp rbx, 1
    je .iniciar
    cmp rbx, 2
    jne .error_args
    mov al, byte [r12]
    cmp al, '-'
    jne .error_args
    mov ax, word [r12 + 1]     ; 'h' seguido del NUL: exactamente "-h"
    cmp ax, 'h'
    je .modo_ayuda
    jmp .error_args

.iniciar:
    ; --- 1. Detectar capacidades del procesador ---
    call lib_rdtsc_init

    ; --- 2. Inicializar framebuffer ---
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

    ; --- 3. CALENTAMIENTO (no se mide) ---
    ; La primera pasada paga costes que no son del algoritmo: los fallos de
    ; página al tocar por primera vez la memoria recién mapeada y la carga
    ; inicial de cachés y TLB. Se descarta.
    call .pintar

    ; --- 4. MEDICIÓN: BENCH_PASADAS pasadas, se guarda mínimo y suma ---
    ; El mínimo es la mejor estimación del coste real: las interrupciones y
    ; los cambios de contexto solo pueden sumar ticks, nunca restarlos.
    mov r13, -1                 ; mínimo (sin signo: empieza en el máximo)
    xor r14d, r14d              ; suma, para la media
    mov r15d, BENCH_PASADAS
.pasada:
    call lib_rdtsc_start
    call .pintar
    call lib_rdtsc_stop         ; RAX = ticks de esta pasada
    add r14, rax
    cmp rax, r13
    jae .no_es_minimo
    mov r13, rax
.no_es_minimo:
    dec r15d
    jnz .pasada

    ; --- 5. IMPRIMIR RESULTADOS ---

    ; Método
    mov rdi, msg_metodo
    call print_string
    call lib_rdtsc_method   ; RAX = puntero al string "RDTSCP" o "RDTSC"
    mov rdi, rax
    call print_string
    call print_nl

    ; Resolución
    mov rdi, msg_resol
    call print_string
    mov edi, dword [datos_fb + ScreenInfo.width]
    call print_int
    mov rdi, msg_x
    call print_string
    mov edi, dword [datos_fb + ScreenInfo.height]
    call print_int
    call print_nl

    ; Pasadas medidas
    mov rdi, msg_pasadas
    call print_string
    mov edi, BENCH_PASADAS
    call print_int
    mov rdi, msg_calent
    call print_string

    ; Ticks: el mínimo de las pasadas (print_int acepta 64 bits con signo;
    ; los ticks son siempre positivos y caben de sobra en 63 bits).
    mov rdi, msg_ticks
    call print_string
    mov rdi, r13
    call print_int
    call print_nl

    ; Media: suma / pasadas. Si se aleja mucho del mínimo, hubo interferencias.
    mov rdi, msg_media
    call print_string
    mov rax, r14
    xor edx, edx
    mov ecx, BENCH_PASADAS
    div rcx
    mov rdi, rax
    call print_int
    call print_nl

    sys_exit 0

.modo_ayuda:
    mov rdi, msg_ayuda_1
    call print_string
    mov rdi, msg_ayuda_2
    call print_string
    mov rdi, msg_ayuda_3
    call print_string
    mov rdi, msg_ayuda_4
    call print_string
    mov rdi, msg_ayuda_5
    call print_string
    mov rdi, msg_ayuda_6
    call print_string
    mov rdi, msg_ayuda_7
    call print_string
    mov rdi, msg_ayuda_8
    call print_string
    mov rdi, msg_ayuda_9
    call print_string
    mov rdi, msg_ayuda_A
    call print_string
    mov rdi, msg_ayuda_B
    call print_string
    mov rdi, msg_ayuda_C
    call print_string
    sys_exit 0

; ------------------------------------------------------------------------------
; .pintar — una pasada: rectángulo de pantalla completa con lib_draw_rectfast.
; Recarga todos los argumentos (las funciones de lib_rdtsc destruyen RDX y RCX).
; ------------------------------------------------------------------------------
.pintar:
    sub rsp, 8                              ; alineación ABI
    mov rdi, datos_fb
    xor esi, esi                            ; X = 0
    xor edx, edx                            ; Y = 0
    mov ecx, dword [datos_fb + ScreenInfo.width]
    mov r8d, dword [datos_fb + ScreenInfo.height]
    mov r9d, dword [color_bench]
    call lib_draw_rectfast
    add rsp, 8
    ret

.error_args:
    mov rdi, msg_error_args
    call print_error
    sys_exit EXIT_ERROR

.error_bpp:
    mov rdi, msg_error_bpp
    call print_error
    sys_exit EXIT_ERROR

.error_fb:
    mov rdi, msg_error_fb
    call print_error
    sys_exit 1
