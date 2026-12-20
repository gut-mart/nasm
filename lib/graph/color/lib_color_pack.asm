; ==============================================================================
; LIBRERÍA: lib_color_pack.asm
; DESCRIPCIÓN: Traduce un color RGB estándar (0xRRGGBB) al formato nativo del
;              framebuffer actual, usando los offsets Y las longitudes de canal
;              de ScreenInfo. Cada canal de 8 bits se trunca a la longitud real
;              del modo (descartando los bits bajos) antes de colocarlo en su
;              offset. Con canales de 8 bits (24/32 bpp) el truncado es nulo y
;              el resultado es el clásico; con RGB565 (16 bpp) produce el
;              patrón 5-6-5 correcto.
; CONTRATO:
;   Entrada: RDI = Puntero a ScreenInfo (datos_fb)
;            ESI = Color estándar RGB de 32 bits (ej: 0xFF0000 para rojo puro)
;   Salida:  EAX = Color empaquetado listo para inyectar en memoria
; NOTA: Admite longitudes de canal de 0 a 16 bits. Un canal de menos de
;       8 bits se trunca; uno de más de 8 (p. ej. 10 bits a 32 bpp) se amplía
;       replicando sus bits altos en los bajos, para que 0xFF sature el canal.
;       Un canal con longitud 0 desaparece del resultado (el modo no lo tiene).
;       Destruye ECX, EDX, R8D, R9D y R10D.
; CORRECCIÓN: con un canal de más de 8 bits, `8 - len` salía negativo y el
;       desplazamiento (módulo 32) dejaba el canal a 0: todo se pintaba negro.
; ==============================================================================

%include "lib/graph/core/lib_fb_core.inc"

default rel

section .text
    global lib_color_pack

; ------------------------------------------------------------------------------
; FUNCIÓN: lib_color_pack
; ------------------------------------------------------------------------------
lib_color_pack:
    xor eax, eax        ; Limpiamos el acumulador del color final

    ; --- 1. AZUL: bits 0-7 del color estándar ---
    mov edx, esi
    and edx, 0xFF
    mov r8d, dword [rdi + ScreenInfo.blue_len]
    mov r9d, dword [rdi + ScreenInfo.blue_off]
    call .colocar_canal

    ; --- 2. VERDE: bits 8-15 ---
    mov edx, esi
    shr edx, 8
    and edx, 0xFF
    mov r8d, dword [rdi + ScreenInfo.green_len]
    mov r9d, dword [rdi + ScreenInfo.green_off]
    call .colocar_canal

    ; --- 3. ROJO: bits 16-23 ---
    mov edx, esi
    shr edx, 16
    and edx, 0xFF
    mov r8d, dword [rdi + ScreenInfo.red_len]
    mov r9d, dword [rdi + ScreenInfo.red_off]
    call .colocar_canal

    ret

; ------------------------------------------------------------------------------
; .colocar_canal — ajusta un canal de 8 bits a la longitud del modo y lo
;                  coloca en su offset dentro de EAX.
; ENTRADA: EDX = canal (0..255), R8D = longitud en bits, R9D = offset
; SALIDA:  EAX |= canal ajustado y desplazado. Destruye ECX, EDX, R10D.
; ------------------------------------------------------------------------------
.colocar_canal:
    mov ecx, 8
    sub ecx, r8d
    jl .ampliar
    shr edx, cl         ; len <= 8: truncar (descarta los bits bajos)
    jmp .situar
.ampliar:
    ; len > 8: v << (len-8) | v >> (16-len). Replica los bits altos en los
    ; bajos, así 0xFF llena el canal entero y 0x00 sigue siendo 0.
    mov r10d, edx
    neg ecx             ; ECX = len - 8
    shl edx, cl
    neg ecx
    add ecx, 8          ; ECX = 16 - len
    shr r10d, cl
    or edx, r10d
.situar:
    mov ecx, r9d
    shl edx, cl         ; Desplazamos a su posición en hardware
    or eax, edx
    ret
