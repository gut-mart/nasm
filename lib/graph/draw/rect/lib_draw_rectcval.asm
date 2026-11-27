; ==============================================================================
; LIBRERÍA: lib_draw_rectcval.asm
; DESCRIPCIÓN: Capa 1 (Escudo). Realiza Clipping inteligente del rectángulo.
;              Recorta W y H si la figura se sale parcialmente de los límites.
; CONTRATO:
;   Entrada: RDI (ScreenInfo), ESI (X), EDX (Y), ECX (W), R8D (H), R9D (Color)
;   Salida:  CF = 0 si se ha dibujado algo (totalmente dentro o clipping parcial).
;            CF = 1 si no se ha dibujado nada: rectángulo totalmente fuera,
;                   o tamaño no válido (W <= 0 o H <= 0).
; NOTA: Clipping parcial NO es un error — es el uso normal del clipping.
;       Solo se reporta error cuando no queda nada que dibujar.
; CORRECCIÓN: W y H se validan (> 0) antes de recortar. Antes, un W o H
;             negativo con el origen dentro de pantalla llegaba intacto a
;             lib_draw_rectfast, que lo recorría como ~2^32 píxeles (SIGSEGV).
;             El recorte derecho/inferior compara W contra (ancho - X) en vez
;             de calcular X + W, que desbordaba int32 con valores grandes y
;             dejaba pasar el rectángulo sin recortar.
; ==============================================================================

%include "lib/graph/core/lib_fb_core.inc"

default rel

extern lib_draw_rectfast

section .text
    global lib_draw_rectcval

; ------------------------------------------------------------------------------
lib_draw_rectcval:
    ; --- 0. TAMAÑO VÁLIDO ---
    test ecx, ecx
    jle .abortar                ; W <= 0: nada que dibujar
    test r8d, r8d
    jle .abortar                ; H <= 0: nada que dibujar

    ; --- 1. CLIPPING EJE X ---
    cmp esi, 0
    jge .verificar_xmax
    add ecx, esi                ; W = W - abs(X) (W > 0 y X < 0: no desborda)
    jle .abortar                ; Si W <= 0, el rectángulo está totalmente fuera
    xor esi, esi                ; Forzar X = 0

.verificar_xmax:
    mov eax, dword [rdi + ScreenInfo.width]
    sub eax, esi                ; EAX = hueco hasta el borde derecho (X >= 0)
    jle .abortar                ; X >= ancho: totalmente fuera por la derecha
    cmp ecx, eax
    jle .clipping_y
    mov ecx, eax                ; W = ScreenWidth - X (Recortar por la derecha)

    ; --- 2. CLIPPING EJE Y ---
.clipping_y:
    cmp edx, 0
    jge .verificar_ymax
    add r8d, edx                ; H = H - abs(Y) (H > 0 e Y < 0: no desborda)
    jle .abortar                ; Si H <= 0, está totalmente fuera
    xor edx, edx                ; Forzar Y = 0

.verificar_ymax:
    mov eax, dword [rdi + ScreenInfo.height]
    sub eax, edx                ; EAX = hueco hasta el borde inferior (Y >= 0)
    jle .abortar                ; Y >= alto: totalmente fuera por abajo
    cmp r8d, eax
    jle .dibujar
    mov r8d, eax                ; H = ScreenHeight - Y (Recortar por abajo)

    ; --- 3. DELEGACIÓN (OPCIÓN B) ---
.dibujar:
    ; lib_draw_rectfast usa cmp/add/sub, que alteran CF. Un clc previo al
    ; tail-call se perdería: call + clc + ret (NORMAS sección 7).
    call lib_draw_rectfast
    clc
    ret

.abortar:
    stc                         ; CF=1: nada dibujado (fuera o tamaño no válido)
    ret
