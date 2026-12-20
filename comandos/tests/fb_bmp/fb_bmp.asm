; ==============================================================================
; RUTA: ./comandos/tests/fb_bmp/fb_bmp.asm
; DESCRIPCIÓN: Test unitario de lib_bmp_write y del control de errores de
;              fb_map.
;              - lib_bmp_write: captura un framebuffer FALSO en memoria de
;                4000x2 a 32 bpp (más ancho que los 1920 px del antiguo buffer
;                fijo, que desbordaba), relee el archivo generado y verifica
;                tamaño, cabecera y píxeles. Comprueba también que un ancho no
;                admitido (0 o > 16384) devuelve -1 sin crear el archivo.
;              - fb_map: con size_mem = 0 la syscall mmap falla con -EINVAL;
;                fb_map debe devolver -1 (antes solo detectaba -1 = EPERM y
;                daba el fallo por bueno).
;              No requiere framebuffer ni sudo. Escribe un archivo temporal en
;              /tmp y lo borra al terminar.
; NOTA: en un equipo sin acceso a /dev/fb0, fb_map devuelve -1 ya en el open y
;       el caso pasa sin llegar a mmap. La ruta de mmap solo se ejercita donde
;       /dev/fb0 es accesible (el Tecra). El test no dibuja nada.
;              - fb_check_bpp: acepta 16, 24 y 32 bpp y rechaza el resto con
;                FB_ERR_BPP (es la validación que fb_core aplica al final).
; USO:
;   make SRC=comandos/tests/fb_bmp/fb_bmp.asm
;   ./bin/fb_bmp
; ==============================================================================

%include "lib/constants.inc"
%include "lib/sys_macros.inc"
%include "lib/graph/core/lib_fb_core.inc"

default rel

extern lib_bmp_write
extern fb_map
extern fb_check_bpp
extern print_string, print_nl

%define SYS_UNLINK  87

; sys_unlink <ruta> — borra un archivo (se ignora el resultado)
%macro sys_unlink 1
    lea rdi, [%1]
    mov rax, SYS_UNLINK
    syscall
%endmacro

; --- Pantalla falsa: 4000x2 a 32 bpp, pitch = fila + 8 bytes de padding ---
%define ANCHO       4000
%define ALTO        2
%define PITCH       (ANCHO*4 + 8)
%define FILA_BMP    (ANCHO*3)                   ; 12000, ya múltiplo de 4
%define TAM_BMP     (54 + FILA_BMP*ALTO)        ; 24054
%define TAM_LECTURA (TAM_BMP + 16)              ; margen: detecta bytes de más

section .data
    msg_ok      db "  OK    ", 0
    msg_fail    db "  FAIL  ", 0

    msg_sep_bmp db "--- lib_bmp_write (fila mas ancha que 1920 px) ---", 10, 0
    msg_sep_map db "--- fb_map (errores de mmap) ---", 10, 0

    ruta_ok     db "/tmp/nasm_test_fb_bmp.bmp", 0
    ruta_no     db "/tmp/nasm_test_fb_bmp_rechazado.bmp", 0

    t_b1 db 'bmp 4000x2: devuelve 0', 0
    t_b2 db 'bmp 4000x2: tamano de archivo 54 + 2*12000', 0
    t_b3 db 'bmp 4000x2: firma BM y tamano en cabecera', 0
    t_b4 db 'bmp 4000x2: ancho 4000, alto -2 (top-down), 24 bpp', 0
    t_b5 db 'bmp 4000x2: primer pixel B,G,R correcto', 0
    t_b6 db 'bmp 4000x2: ultimo pixel de la fila 1 (columna 3999)', 0
    t_b7 db 'bmp 4000x2: fila 2 leida con el pitch real', 0
    t_b8 db 'bmp ancho 20000: devuelve -1', 0
    t_b9 db 'bmp ancho 20000: no crea el archivo', 0
    t_b10 db 'bmp ancho 0: devuelve -1', 0
    t_b11 db 'bmp con rojo en el byte 0 (RGBX): sale B,G,R igualmente', 0

    t_m1 db 'fb_map con size_mem=0: devuelve -1', 0

    msg_sep_bpp db "--- fb_check_bpp (profundidades soportadas) ---", 10, 0
    t_p1 db 'bpp 16: aceptado (FB_OK)', 0
    t_p2 db 'bpp 24: aceptado (FB_OK)', 0
    t_p3 db 'bpp 32: aceptado (FB_OK)', 0
    t_p4 db 'bpp 8 (paleta): FB_ERR_BPP', 0
    t_p5 db 'bpp 15: FB_ERR_BPP', 0
    t_p6 db 'bpp 0: FB_ERR_BPP', 0
    t_p7 db 'bpp 64: FB_ERR_BPP', 0
    t_p8 db 'FB_ERR_BPP es negativo (lo detecta test/js)', 0

    ; Tabla: bpp, resultado esperado, nombre del caso
    align 8
    tabla_bpp:
        dq 16, FB_OK,      t_p1
        dq 24, FB_OK,      t_p2
        dq 32, FB_OK,      t_p3
        dq 8,  FB_ERR_BPP, t_p4
        dq 15, FB_ERR_BPP, t_p5
        dq 0,  FB_ERR_BPP, t_p6
        dq 64, FB_ERR_BPP, t_p7
    tabla_bpp_fin:

section .bss
    fallos  resd 1
    sinfo   resb ScreenInfo_size
    fbuf    resb PITCH*ALTO
    leido   resb TAM_LECTURA
    n_leido resq 1

section .text
    global _start

_start:
    mov rbp, rsp
    and rsp, -16
    mov dword [fallos], 0

    ; =========================================================================
    ; lib_bmp_write — fila más ancha que el antiguo buffer fijo
    ; =========================================================================
    mov rdi, msg_sep_bmp
    call print_string

    call .preparar

    ; Píxeles de referencia (XRGB8888: en memoria B,G,R,X)
    mov dword [fbuf + 0], 0x00112233                    ; (0,0)
    mov dword [fbuf + (ANCHO-1)*4], 0x00445566          ; (3999,0)
    mov dword [fbuf + PITCH + 0], 0x00778899            ; (0,1)
    mov dword [fbuf + PITCH + (ANCHO-1)*4], 0x00AABBCC  ; (3999,1)
    ; El padding de la fila 0 lleva un valor reconocible: si se ignorase el
    ; pitch, aparecería como primer píxel de la fila 1.
    mov dword [fbuf + ANCHO*4], 0x00EEEEEE

    lea rdi, [sinfo]
    lea rsi, [ruta_ok]
    call lib_bmp_write
    test rax, rax                      ; ZF=1 si devolvió 0
    call .registrar
    mov rdi, t_b1
    call .imprimir

    ; --- Releer el archivo generado ---
    mov qword [n_leido], -1
    sys_open ruta_ok, O_RDONLY, 0
    cmp rax, 0
    jl .sin_archivo
    mov rbx, rax
    sys_read rbx, leido, TAM_LECTURA
    mov qword [n_leido], rax
    sys_close rbx
.sin_archivo:

    cmp qword [n_leido], TAM_BMP
    call .registrar
    mov rdi, t_b2
    call .imprimir

    ; Firma 'BM' y tamaño total en la cabecera
    movzx eax, word [leido + 0]
    xor eax, 0x4D42                    ; 'B','M' en little-endian
    mov edx, dword [leido + 2]
    xor edx, TAM_BMP
    or eax, edx
    call .registrar
    mov rdi, t_b3
    call .imprimir

    ; Ancho, alto (negativo: top-down) y bits por píxel
    mov eax, dword [leido + 18]
    xor eax, ANCHO
    mov edx, dword [leido + 22]
    xor edx, -ALTO
    or eax, edx
    movzx edx, word [leido + 28]
    xor edx, 24
    or eax, edx
    call .registrar
    mov rdi, t_b4
    call .imprimir

    ; Primer píxel: B=0x33 G=0x22 R=0x11
    mov eax, dword [leido + 54]
    and eax, 0x00FFFFFF
    cmp eax, 0x00112233
    call .registrar
    mov rdi, t_b5
    call .imprimir

    ; Último píxel de la fila 1: más allá de los 5763 bytes del buffer antiguo
    mov eax, dword [leido + 54 + (ANCHO-1)*3 - 1]
    shr eax, 8                         ; descartar el byte anterior al píxel
    cmp eax, 0x00445566
    call .registrar
    mov rdi, t_b6
    call .imprimir

    ; Fila 2: primer y último píxel (verifica el salto con el pitch real)
    mov eax, dword [leido + 54 + FILA_BMP]
    and eax, 0x00FFFFFF
    xor eax, 0x00778899
    mov edx, dword [leido + 54 + FILA_BMP + (ANCHO-1)*3 - 1]
    shr edx, 8
    xor edx, 0x00AABBCC
    or eax, edx
    call .registrar
    mov rdi, t_b7
    call .imprimir

    sys_unlink ruta_ok

    ; --- Ancho por encima del máximo: -1 y sin archivo ---
    sys_unlink ruta_no                 ; por si quedó de una ejecución anterior
    call .preparar
    mov dword [sinfo + ScreenInfo.width], 20000
    lea rdi, [sinfo]
    lea rsi, [ruta_no]
    call lib_bmp_write
    cmp rax, -1
    call .registrar
    mov rdi, t_b8
    call .imprimir

    sys_open ruta_no, O_RDONLY, 0
    mov rbx, rax
    cmp rbx, 0
    jl .no_existe
    sys_close rbx                      ; existe: el caso falla
    sys_unlink ruta_no
    call .forzar_fallo
    jmp .b9_impr
.no_existe:
    xor eax, eax                       ; ZF=1: correcto, no se creó
    call .registrar
.b9_impr:
    mov rdi, t_b9
    call .imprimir

    ; --- Ancho cero: -1 ---
    call .preparar
    mov dword [sinfo + ScreenInfo.width], 0
    lea rdi, [sinfo]
    lea rsi, [ruta_no]
    call lib_bmp_write
    cmp rax, -1
    call .registrar
    mov rdi, t_b10
    call .imprimir
    sys_unlink ruta_no

    ; --- Canales en otro orden: rojo en el byte 0, azul en el byte 2 ---
    ; El píxel 0x00332211 en memoria es 11,22,33,00 = R,G,B,X. El BMP debe
    ; llevar B,G,R = 33,22,11. Antes se copiaban los bytes 0,1,2 tal cual y
    ; la captura salía con rojo y azul cambiados.
    call .preparar
    mov dword [sinfo + ScreenInfo.red_off], 0
    mov dword [sinfo + ScreenInfo.blue_off], 16
    mov dword [fbuf + 0], 0x00332211
    lea rdi, [sinfo]
    lea rsi, [ruta_ok]
    call lib_bmp_write
    mov r12, rax                       ; 0 si escribió bien
    mov dword [leido + 54], 0
    sys_open ruta_ok, O_RDONLY, 0
    cmp rax, 0
    jl .b11_sin_archivo
    mov rbx, rax
    sys_read rbx, leido, TAM_LECTURA
    sys_close rbx
.b11_sin_archivo:
    mov eax, dword [leido + 54]
    and eax, 0x00FFFFFF
    xor eax, 0x00112233                ; en archivo: 33,22,11
    or rax, r12
    call .registrar
    mov rdi, t_b11
    call .imprimir
    sys_unlink ruta_ok

    ; =========================================================================
    ; fb_map — un mmap fallido debe devolver -1
    ; =========================================================================
    mov rdi, msg_sep_map
    call print_string

    call .preparar
    mov dword [sinfo + ScreenInfo.size_mem], 0     ; mmap(len=0) → -EINVAL
    lea rdi, [sinfo]
    call fb_map
    cmp rax, -1
    call .registrar
    mov rdi, t_m1
    call .imprimir

    ; =========================================================================
    ; fb_check_bpp — solo 16, 24 y 32 bpp
    ; =========================================================================
    mov rdi, msg_sep_bpp
    call print_string

    lea r12, [tabla_bpp]
.bucle_bpp:
    call .preparar
    mov rax, [r12]
    mov dword [sinfo + ScreenInfo.bpp], eax
    lea rdi, [sinfo]
    call fb_check_bpp
    cmp rax, [r12 + 8]
    call .registrar
    mov rdi, [r12 + 16]
    call .imprimir
    add r12, 24
    lea rax, [tabla_bpp_fin]
    cmp r12, rax
    jb .bucle_bpp

    ; Los llamantes detectan el error con 'test rax, rax / js'
    call .preparar
    mov dword [sinfo + ScreenInfo.bpp], 8
    lea rdi, [sinfo]
    call fb_check_bpp
    test rax, rax
    sets al
    cmp al, 1
    call .registrar
    mov rdi, t_p8
    call .imprimir

    ; =========================================================================
    ; RESULTADO FINAL
    ; =========================================================================
    call print_nl
    cmp dword [fallos], 0
    je .todo_ok
    sys_exit 1

.todo_ok:
    sys_exit 0

; --------------------------------------------------------------------------
; SUBRUTINAS INTERNAS
; --------------------------------------------------------------------------

; .preparar — configura sinfo como XRGB8888 de ANCHO x ALTO sobre fbuf.
.preparar:
    mov dword [sinfo + ScreenInfo.width], ANCHO
    mov dword [sinfo + ScreenInfo.height], ALTO
    mov dword [sinfo + ScreenInfo.bpp], 32
    mov dword [sinfo + ScreenInfo.pitch], PITCH
    mov dword [sinfo + ScreenInfo.size_mem], PITCH*ALTO
    mov dword [sinfo + ScreenInfo.red_off], 16
    mov dword [sinfo + ScreenInfo.green_off], 8
    mov dword [sinfo + ScreenInfo.blue_off], 0
    mov dword [sinfo + ScreenInfo.transp_off], 0
    mov dword [sinfo + ScreenInfo.red_len], 8
    mov dword [sinfo + ScreenInfo.green_len], 8
    mov dword [sinfo + ScreenInfo.blue_len], 8
    mov dword [sinfo + ScreenInfo.transp_len], 0
    lea rax, [fbuf]
    mov qword [sinfo + ScreenInfo.ptr_mem], rax
    ret

; .registrar — ZF=1 → pasa, ZF=0 → falla. Guarda el estado en R15B.
.registrar:
    setnz r15b
    test  r15b, r15b
    jz    .reg_ret
    inc   dword [fallos]
.reg_ret:
    ret

.forzar_fallo:
    mov  r15b, 1
    inc  dword [fallos]
    ret

.imprimir:
    push rdi
    test r15b, r15b
    jnz  .imp_fail
    mov  rdi, msg_ok
    jmp  .imp_print
.imp_fail:
    mov  rdi, msg_fail
.imp_print:
    call print_string
    pop  rdi
    call print_string
    call print_nl
    ret
