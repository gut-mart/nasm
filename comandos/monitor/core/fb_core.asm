; ==============================================================================
; RUTA: ./comandos/monitor/core/fb_core.asm
; CORRECCIÓN: Lectura de argc/argv unificada a través de RBP.
;             La alineación de pila ahora ocurre ANTES de leer cualquier argumento,
;             garantizando consistencia y eliminando referencias mezcladas a RSP/RBP.
; ==============================================================================

%include "lib/constants.inc"
%include "lib/sys_macros.inc"
%include "lib/graph/core/lib_fb_core.inc"

default rel

extern print_error
extern print_string, print_int, print_nl
extern fb_core, fb_map
extern print_hex

section .data
    ; --- TEXTOS DE AYUDA (-h) ---
    msg_ayuda_1 db "Uso: fb_core [OPCION]", 10, 0
    msg_ayuda_2 db "Descripcion: Motor de hardware grafico. Lee datos y mapea RAM de video.", 10, 10, 0
    msg_ayuda_3 db "Argumentos:", 10, 0
    msg_ayuda_4 db "  (vacio)    Muestra el diagnostico grafico completo (Requiere sudo).", 10, 0
    msg_ayuda_5 db "  -h         Muestra este panel de ayuda.", 10, 0
    msg_ayuda_6 db "  -p         Muestra formato parseable CLAVE=VALOR.", 10, 10, 0
    msg_ayuda_7 db "Ejemplo desde Ensamblador:", 10, 0
    msg_ayuda_8 db "  mov rdi, datos_fb", 10, 0
    msg_ayuda_9 db "  call fb_core      ; Extraer datos", 10, 0
    msg_ayuda_A db "  call fb_map       ; Mapear memoria de video", 10, 0

    ; --- TEXTOS MODO PARSEABLE (-p) ---
    p_xres      db "WIDTH=", 0
    p_yres      db "HEIGHT=", 0
    p_bpp       db "BPP=", 0          
    p_pitch     db "PITCH=", 0
    p_mem       db "MEM_SIZE=", 0
    p_rojo      db "OFFSET_R=", 0
    p_verde     db "OFFSET_G=", 0
    p_azul      db "OFFSET_B=", 0
    p_rojo_len  db "LEN_R=", 0
    p_verde_len db "LEN_G=", 0
    p_azul_len  db "LEN_B=", 0

    ; --- TEXTOS MODO HUMANO ---
    msg_titulo  db "=== DIAGNOSTICO MOTOR GRAFICO (COMPLETO) ===", 0
    msg_res     db "Resolucion:      ", 0
    msg_x       db "x", 0
    msg_bpp     db "Profundidad:     ", 0
    msg_bits    db " bits", 0
    msg_pitch   db "Pitch:           ", 0
    msg_smem    db "RAM Video:       ", 0
    msg_bytes   db " bytes", 0
    msg_ptr     db "Puntero Memoria: ", 0
    
    msg_color   db "--- Canales de Color (offset, longitud) ---", 0
    msg_r       db "  Rojo:  ", 0
    msg_g       db "  Verde: ", 0
    msg_b       db "  Azul:  ", 0
    msg_par     db " (", 0
    msg_par_fin db " bits)", 0
    
    msg_error   db "Error: Permiso denegado al leer /dev/fb0. Ejecuta con 'sudo'.", 10, 0
    msg_aviso_bpp db "Aviso: profundidad de color no soportada por los comandos de dibujo (solo 16, 24 o 32 bpp).", 10, 0

section .bss
    datos_fb resb ScreenInfo_size

section .text
    global _start

_start:
    ; --- CORRECCIÓN: Establecemos el frame ANTES de leer argumentos ---
    ; Así tanto argc como argv[N] se leen siempre a través de RBP,
    ; que es estable e independiente de la alineación de RSP.
    mov rbp, rsp        ; RBP = RSP original (pila sin alinear, con argc y argv)
    and rsp, -16        ; Alineamos RSP al ABI antes de cualquier CALL

    ; 1. Leer argumentos a través de RBP
    mov rbx, [rbp]          ; argc
    
    cmp rbx, 2          
    jl modo_humano      

    mov rdi, [rbp + 16]     ; argv[1] 
    mov al, byte [rdi]
    cmp al, '-'         
    jne modo_humano     
    
    mov ax, word [rdi + 1]     ; 'h' seguido del NUL: exactamente "-h"
    cmp ax, 'h'
    je modo_ayuda      
    cmp ax, 'p'             ; exactamente "-p"
    je modo_parseable  
    
    jmp modo_humano    

modo_ayuda:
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
    call print_nl
    jmp fin_programa

modo_parseable:
    mov rdi, datos_fb
    call fb_core
    call avisar_bpp             ; FB_ERR_BPP → aviso por stderr y seguir
    cmp rax, 0
    jl error_grafico

    mov rdi, p_xres
    call print_string
    mov edi, dword [datos_fb + ScreenInfo.width]
    call print_int
    call print_nl

    mov rdi, p_yres
    call print_string
    mov edi, dword [datos_fb + ScreenInfo.height]
    call print_int
    call print_nl

    mov rdi, p_bpp
    call print_string
    mov edi, dword [datos_fb + ScreenInfo.bpp]
    call print_int
    call print_nl

    mov rdi, p_pitch
    call print_string
    mov edi, dword [datos_fb + ScreenInfo.pitch]
    call print_int
    call print_nl

    mov rdi, p_mem
    call print_string
    mov edi, dword [datos_fb + ScreenInfo.size_mem]
    call print_int
    call print_nl

    mov rdi, p_rojo
    call print_string
    mov edi, dword [datos_fb + ScreenInfo.red_off]
    call print_int
    call print_nl

    mov rdi, p_verde
    call print_string
    mov edi, dword [datos_fb + ScreenInfo.green_off]
    call print_int
    call print_nl

    mov rdi, p_azul
    call print_string
    mov edi, dword [datos_fb + ScreenInfo.blue_off]
    call print_int
    call print_nl

    mov rdi, p_rojo_len
    call print_string
    mov edi, dword [datos_fb + ScreenInfo.red_len]
    call print_int
    call print_nl

    mov rdi, p_verde_len
    call print_string
    mov edi, dword [datos_fb + ScreenInfo.green_len]
    call print_int
    call print_nl

    mov rdi, p_azul_len
    call print_string
    mov edi, dword [datos_fb + ScreenInfo.blue_len]
    call print_int
    call print_nl

    jmp fin_programa

modo_humano:
    mov rdi, datos_fb
    call fb_core
    call avisar_bpp             ; FB_ERR_BPP → aviso por stderr y seguir
    cmp rax, 0
    jl error_grafico

    mov rdi, datos_fb
    call fb_map
    cmp rax, 0
    jl error_grafico

    mov rdi, msg_titulo
    call print_string
    call print_nl

    mov rdi, msg_res
    call print_string
    mov edi, dword [datos_fb + ScreenInfo.width]
    call print_int
    mov rdi, msg_x
    call print_string
    mov edi, dword [datos_fb + ScreenInfo.height]
    call print_int
    call print_nl

    mov rdi, msg_bpp
    call print_string
    mov edi, dword [datos_fb + ScreenInfo.bpp]
    call print_int
    mov rdi, msg_bits
    call print_string
    call print_nl

    mov rdi, msg_pitch
    call print_string
    mov edi, dword [datos_fb + ScreenInfo.pitch]
    call print_int
    mov rdi, msg_bytes
    call print_string
    call print_nl

    mov rdi, msg_smem
    call print_string
    mov edi, dword [datos_fb + ScreenInfo.size_mem]
    call print_int
    mov rdi, msg_bytes
    call print_string
    call print_nl

    mov rdi, msg_ptr
    call print_string
    mov rdi, [datos_fb + ScreenInfo.ptr_mem]
    call print_hex  
    call print_nl
    call print_nl

    mov rdi, msg_color
    call print_string
    call print_nl

    mov rdi, msg_r
    call print_string
    mov edi, dword [datos_fb + ScreenInfo.red_off]
    call print_int
    mov rdi, msg_par
    call print_string
    mov edi, dword [datos_fb + ScreenInfo.red_len]
    call print_int
    mov rdi, msg_par_fin
    call print_string
    call print_nl

    mov rdi, msg_g
    call print_string
    mov edi, dword [datos_fb + ScreenInfo.green_off]
    call print_int
    mov rdi, msg_par
    call print_string
    mov edi, dword [datos_fb + ScreenInfo.green_len]
    call print_int
    mov rdi, msg_par_fin
    call print_string
    call print_nl

    mov rdi, msg_b
    call print_string
    mov edi, dword [datos_fb + ScreenInfo.blue_off]
    call print_int
    mov rdi, msg_par
    call print_string
    mov edi, dword [datos_fb + ScreenInfo.blue_len]
    call print_int
    mov rdi, msg_par_fin
    call print_string
    call print_nl
    call print_nl

    jmp fin_programa

error_grafico:
    mov rdi, msg_error
    call print_error
    sys_exit 1

; ------------------------------------------------------------------------------
; avisar_bpp — fb_core es un comando informativo: un framebuffer con una
; profundidad que no sabemos dibujar se puede describir igualmente.
; Entrada: RAX = resultado de fb_core (librería)
; Salida:  RAX = 0 si era FB_ERR_BPP (tras avisar por stderr); intacto si no.
; ------------------------------------------------------------------------------
avisar_bpp:
    cmp rax, FB_ERR_BPP
    jne .fin
    sub rsp, 8                  ; alineación ABI
    mov rdi, msg_aviso_bpp
    call print_error
    add rsp, 8
    xor eax, eax
.fin:
    ret

fin_programa:
    sys_exit 0
