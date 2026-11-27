; ==============================================================================
; RUTA: ./lib/graph/draw/line/lib_draw_linecval.asm
; DESCRIPCIÓN: Capa 1 (Escudo). Recorta la línea contra los límites de pantalla
;              usando el algoritmo de Cohen-Sutherland y delega en la capa rápida.
; CONTRATO:
;   Entrada: RDI = Puntero a ScreenInfo
;            ESI = X1  EDX = Y1  ECX = X2  R8D = Y2  R9D = Color
;   Salida:  CF = 0 si se dibujó algo (línea dentro o recortada parcialmente).
;            CF = 1 si la línea está totalmente fuera de pantalla.
; RANGO: acepta cualquier coordenada int32. El recorte se calcula en 64 bits
;        con producto intermedio de 128 bits, así que no desborda.
; CORRECCIÓN: el recorte hacía la interpolación en 32 bits (imul/idiv de
;             32 bits). Con coordenadas por encima de ~46.000 el producto
;             desbordaba y una línea que cruzaba la pantalla se rechazaba con
;             CF=1 (p. ej. de (-100000,-100000) a (100000,100000)).
; CORRECCIÓN: Epílogo unificado sin mezclar leave con pops manuales.
;             Las variables locales se acceden via RBP con offsets negativos
;             desde el frame establecido al inicio.
; ==============================================================================

%include "lib/graph/core/lib_fb_core.inc"

default rel

extern lib_draw_linefast

section .text
    global lib_draw_linecval

; ------------------------------------------------------------------------------
; Códigos de región Cohen-Sutherland
; ------------------------------------------------------------------------------
%define CS_INSIDE 0
%define CS_LEFT   1
%define CS_RIGHT  2
%define CS_BOTTOM 4
%define CS_TOP    8

; ------------------------------------------------------------------------------
; MACRO: compute_code
; Entrada:  R10D = px, R11D = py
; Salida:   R13D = código de región
; Requiere: R14D = width-1, R15D = height-1
; ------------------------------------------------------------------------------
%macro compute_code 0
    xor r13d, r13d
    cmp r10d, 0
    jge %%no_left
    or r13d, CS_LEFT
%%no_left:
    cmp r10d, r14d
    jle %%no_right
    or r13d, CS_RIGHT
%%no_right:
    cmp r11d, 0
    jge %%no_top
    or r13d, CS_TOP
%%no_top:
    cmp r11d, r15d
    jle %%no_bottom
    or r13d, CS_BOTTOM
%%no_bottom:
%endmacro

; ------------------------------------------------------------------------------
; Layout del frame (offsets desde RBP):
;   [rbp -  8] = RBX guardado
;   [rbp - 16] = R12 guardado
;   [rbp - 24] = R13 guardado
;   [rbp - 32] = R14 guardado
;   [rbp - 40] = R15 guardado
;   sub rsp, 32 → espacio para variables locales:
;   [rbp - 48] = x1
;   [rbp - 52] = y1
;   [rbp - 56] = x2
;   [rbp - 60] = y2
;   [rbp - 64] = code1
;   [rbp - 68] = code2
; ------------------------------------------------------------------------------
lib_draw_linecval:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 32

    ; --- Guardar parámetros ---
    mov r12, rdi                        ; R12  = ScreenInfo
    mov ebx, r9d                        ; EBX  = color

    ; Límites de pantalla
    mov r14d, dword [rdi + ScreenInfo.width]
    dec r14d                            ; R14D = width - 1
    mov r15d, dword [rdi + ScreenInfo.height]
    dec r15d                            ; R15D = height - 1

    ; Variables locales
    mov dword [rbp - 48], esi           ; x1
    mov dword [rbp - 52], edx           ; y1
    mov dword [rbp - 56], ecx           ; x2
    mov dword [rbp - 60], r8d           ; y2

    ; Calcular code1
    mov r10d, esi
    mov r11d, edx
    compute_code
    mov dword [rbp - 64], r13d

    ; Calcular code2
    mov r10d, ecx
    mov r11d, r8d
    compute_code
    mov dword [rbp - 68], r13d

.bucle_clip:
    mov eax, dword [rbp - 64]           ; code1
    mov r9d, dword [rbp - 68]           ; code2

    ; Caso 1: ambos dentro → aceptar
    mov r13d, eax
    or  r13d, r9d
    jz  .aceptar

    ; Caso 2: ambos fuera del mismo lado → rechazar
    mov r13d, eax
    and r13d, r9d
    jnz .rechazar

    ; Caso 3: clipping — procesar el punto exterior
    test eax, eax
    jnz .clip_con_code
    mov eax, r9d                        ; usar code2

.clip_con_code:
    ; Coordenadas extendidas a 64 bits: las diferencias (dx, dy, distancia al
    ; borde) pueden necesitar 33 bits y no caben en int32.
    movsxd r10, dword [rbp - 48]        ; x1
    movsxd r11, dword [rbp - 52]        ; y1
    movsxd r8,  dword [rbp - 56]        ; x2
    movsxd r9,  dword [rbp - 60]        ; y2

    test eax, CS_TOP
    jnz .clip_top
    test eax, CS_BOTTOM
    jnz .clip_bottom
    test eax, CS_LEFT
    jnz .clip_left

    ; En los cuatro casos: nuevo = base + delta * distancia / divisor.
    ; `imul r64` deja el producto exacto en RDX:RAX (128 bits) e `idiv r64`
    ; lo divide; el cociente cabe siempre porque |distancia| <= |divisor|.
    ; El divisor no puede ser 0: si ambos extremos compartieran la coordenada
    ; del eje recortado, tendrían el mismo código y se habría rechazado antes.

.clip_right:
    ; y = y1 + (y2-y1) * (xmax-x1) / (x2-x1),  x = xmax
    mov esi, r14d
    mov rax, r9
    sub rax, r11                        ; dy
    movsxd r13, r14d
    sub r13, r10                        ; xmax - x1
    imul r13
    mov r13, r8
    sub r13, r10                        ; dx
    idiv r13
    add rax, r11                        ; EAX = y nuevo (cabe en int32)
    jmp .guardar

.clip_left:
    ; y = y1 + (y2-y1) * (0-x1) / (x2-x1),  x = 0
    xor esi, esi
    mov rax, r9
    sub rax, r11                        ; dy
    mov r13, r10
    neg r13                             ; 0 - x1
    imul r13
    mov r13, r8
    sub r13, r10                        ; dx
    idiv r13
    add rax, r11
    jmp .guardar

.clip_bottom:
    ; x = x1 + (x2-x1) * (ymax-y1) / (y2-y1),  y = ymax
    mov rax, r8
    sub rax, r10                        ; dx
    movsxd r13, r15d
    sub r13, r11                        ; ymax - y1
    imul r13
    mov r13, r9
    sub r13, r11                        ; dy
    idiv r13
    add rax, r10
    mov esi, eax                        ; ESI = x nuevo
    mov eax, r15d
    jmp .guardar

.clip_top:
    ; x = x1 + (x2-x1) * (0-y1) / (y2-y1),  y = 0
    mov rax, r8
    sub rax, r10                        ; dx
    mov r13, r11
    neg r13                             ; 0 - y1
    imul r13
    mov r13, r9
    sub r13, r11                        ; dy
    idiv r13
    add rax, r10
    mov esi, eax                        ; ESI = x nuevo
    xor eax, eax

.guardar:
    ; ESI = x_new, EAX = y_new
    mov r13d, dword [rbp - 64]          ; code1
    test r13d, r13d
    jz .actualizar_p2

.actualizar_p1:
    mov dword [rbp - 48], esi
    mov dword [rbp - 52], eax
    mov r10d, esi
    mov r11d, eax
    compute_code
    mov dword [rbp - 64], r13d
    jmp .bucle_clip

.actualizar_p2:
    mov dword [rbp - 56], esi
    mov dword [rbp - 60], eax
    mov r10d, esi
    mov r11d, eax
    compute_code
    mov dword [rbp - 68], r13d
    jmp .bucle_clip

.aceptar:
    mov esi, dword [rbp - 48]           ; x1
    mov edx, dword [rbp - 52]           ; y1
    mov ecx, dword [rbp - 56]           ; x2
    mov r8d, dword [rbp - 60]           ; y2
    mov r9d, ebx                        ; color
    mov rdi, r12                        ; ScreenInfo
    add rsp, 32
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ; DELEGACIÓN (OPCIÓN B): lib_draw_linefast usa cmp/add (Bresenham), que
    ; alteran CF. Un clc previo al tail-call se perdería (NORMAS sección 7).
    call lib_draw_linefast
    clc
    ret

.rechazar:
    add rsp, 32
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    stc
    ret