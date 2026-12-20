; ==============================================================================
; RUTA: ./lib/graph/draw/circle/lib_draw_circlecval.asm
; DESCRIPCIÓN: Capa 1 (Escudo). Comprueba si el círculo puede ser visible
;              antes de delegar en la capa rápida. Usa la caja delimitadora
;              del círculo para el test de visibilidad.
; CONTRATO:
;   Entrada: RDI = Puntero a ScreenInfo
;            ESI = CX (centro X)
;            EDX = CY (centro Y)
;            ECX = Radio (1 .. CIRCLE_RADIO_MAX)
;            R8D = Color
;   Salida:  CF = 0 si se dibujó algo (círculo total o parcialmente visible).
;            CF = 1 si no se dibujó nada: círculo completamente fuera de
;                   pantalla, radio no válido (<= 0 o > CIRCLE_RADIO_MAX), o
;                   circunferencia que no toca ningún píxel visible (p. ej.
;                   un círculo que rodea la pantalla entera).
; CLIPPING:
;   Comprueba la caja delimitadora [CX-R, CX+R] x [CY-R, CY+R] contra los
;   límites de la pantalla. Si la caja entera está fuera → CF=1.
;   El clipping píxel a píxel lo hace lib_draw_pixelcval dentro del motor.
;   Que la caja toque la pantalla no garantiza que la circunferencia lo haga
;   (la pantalla puede quedar dentro del círculo, o en una esquina de la
;   caja): el motor devuelve en EAX si pintó algún píxel y de ahí sale el CF.
; CORRECCIÓN: antes se devolvía CF=0 siempre que la caja tocaba la pantalla,
;   aunque no se hubiera pintado nada (draw_circle 640 400 5000 informaba
;   «dibujado correctamente»).
;
; LÍMITE DE RADIO:
;   El motor recorre un octante: ~0,7 * R pasos con 8 píxeles cada uno, sea
;   visible el círculo o no. Sin tope, un radio de 2.000 millones tardaba
;   minutos (el comando parecía colgado) y desbordaba el parámetro de decisión
;   de 32 bits. CIRCLE_RADIO_MAX = 2^20 queda muy por encima de la diagonal de
;   cualquier pantalla, se dibuja en milisegundos y mantiene toda la
;   aritmética del motor dentro de int32.
;   Con el radio acotado, un desbordamiento de CX±R o CY±R solo puede darse
;   con el centro a menos de 2^20 del límite de int32, es decir, con el
;   círculo fuera de pantalla: el valor envuelto cae en la rama de rechazo.
; ==============================================================================

%include "lib/graph/core/lib_fb_core.inc"

default rel

%define CIRCLE_RADIO_MAX 0x100000       ; 2^20 = 1.048.576 píxeles

extern lib_draw_circlefast

section .text
    global lib_draw_circlecval

lib_draw_circlecval:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15

    mov rbx, rdi            ; ScreenInfo
    mov r12d, esi           ; CX
    mov r13d, edx           ; CY
    mov r14d, ecx           ; Radio
    mov r15d, r8d           ; Color

    ; --- Radio negativo o cero: no dibujar ---
    test r14d, r14d
    jle .rechazar

    ; --- Radio por encima del máximo: no dibujar (ver LÍMITE DE RADIO) ---
    cmp r14d, CIRCLE_RADIO_MAX
    jg .rechazar

    ; --- Caja delimitadora ---
    ; x_min = CX - R,  x_max = CX + R
    ; y_min = CY - R,  y_max = CY + R

    ; Comprobar x_max < 0  (caja completamente a la izquierda)
    mov eax, r12d
    add eax, r14d           ; CX + R
    test eax, eax
    js .rechazar

    ; Comprobar x_min >= width  (caja completamente a la derecha)
    mov eax, r12d
    sub eax, r14d           ; CX - R
    cmp eax, dword [rbx + ScreenInfo.width]
    jge .rechazar

    ; Comprobar y_max < 0  (caja completamente arriba)
    mov eax, r13d
    add eax, r14d           ; CY + R
    test eax, eax
    js .rechazar

    ; Comprobar y_min >= height  (caja completamente abajo)
    mov eax, r13d
    sub eax, r14d           ; CY - R
    cmp eax, dword [rbx + ScreenInfo.height]
    jge .rechazar

    ; --- Delegar en el motor ---
    mov rdi, rbx
    mov esi, r12d
    mov edx, r13d
    mov ecx, r14d
    mov r8d, r15d
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ; DELEGACIÓN (OPCIÓN B): lib_draw_circlefast usa cmp (punto medio), que
    ; altera CF. Un clc previo al tail-call se perdería (NORMAS sección 7).
    call lib_draw_circlefast
    test eax, eax           ; EAX = 0: ningún píxel cayó dentro de la pantalla
    jz .nada_pintado
    clc
    ret

.nada_pintado:
    stc
    ret

.rechazar:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    stc
    ret
