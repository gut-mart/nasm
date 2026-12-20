; ==============================================================================
; RUTA: ./lib/math/int32/lib_math_mod_int32fast.asm
; DESCRIPCIÓN: Capa 2 (Motor). Resto (módulo) de división entera con signo.
;              Asume divisor != 0 y que NO se da el caso INT32_MIN / -1
;              (entrada ya validada por la capa cval). La llaman otras librerías.
;
; CONTRATO:
;   Entrada: EDI = dividendo (int32)
;            ESI = divisor   (int32, se asume != 0)
;   Salida:  EAX = resto (signo del dividendo, igual que C)
;            CF  = alterado por `idiv` (lo deja indefinido): no es un indicador de error.
;                  La capa cval delega con call + clc + ret (NORMAS sec. 7).
;
; NOTA: Función leaf en cuanto a llamadas. idiv deja el resto en EDX; lo
;       movemos a EAX para seguir la convención de retorno del proyecto.
;       Signo del resto = signo del dividendo: -7 % 2 = -1, 7 % -2 = 1.
; ==============================================================================

default rel

section .text
    global lib_math_mod_int32fast

lib_math_mod_int32fast:
    mov   eax, edi      ; EAX = dividendo
    cdq                 ; extiende signo de EAX a EDX:EAX (necesario para idiv)
    idiv  esi           ; EDX:EAX / ESI → cociente en EAX, resto en EDX
    mov   eax, edx      ; EAX = resto (convención de retorno en EAX)
    ret
