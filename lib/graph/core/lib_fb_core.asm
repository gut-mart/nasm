; ==============================================================================
; RUTA: ./lib/graph/core/lib_fb_core.asm
; CORRECCIONES:
;   - fb_map: el error de mmap se detecta con 'cmp rax, -4095 / jae'. La syscall
;             directa NO devuelve MAP_FAILED (-1): eso es convención de libc.
;             Devuelve -errno (-EINVAL = -22, -ENOMEM = -12, -ENODEV = -19...),
;             es decir, un valor sin signo en [-4095, -1]. La comparación
;             anterior contra -1 solo detectaba EPERM; cualquier otro fallo
;             se daba por bueno y ptr_mem quedaba con un puntero basura.
;   - fb_core: rechaza las profundidades de color que las librerías de dibujo
;             no saben manejar. Antes aceptaba cualquier bpp: en un modo de
;             8 bpp (paleta) o 15 bpp los motores calculaban bytes por píxel
;             con bpp/8 y escribían colores sin sentido o fuera de su píxel.
;
; CONTRATO fb_core:
;   Entrada: RDI = puntero a ScreenInfo (se rellena)
;   Salida:  RAX = FB_OK (0)       ScreenInfo rellenada y utilizable
;                  FB_ERR (-1)     no se pudo abrir o consultar /dev/fb0
;                  FB_ERR_BPP (-2) ScreenInfo rellenada (sirve para informar),
;                                  pero el bpp no es 16, 24 ni 32: NO dibujar
;   Los dos errores son negativos: 'test rax, rax / js' los detecta ambos.
;
; CONTRATO fb_check_bpp:
;   Entrada: RDI = puntero a ScreenInfo ya rellenada
;   Salida:  RAX = FB_OK si bpp es 16, 24 o 32; FB_ERR_BPP en otro caso
;   No modifica ningún otro registro. No hace syscalls (se puede testear
;   con una ScreenInfo falsa).
; ==============================================================================

%include "lib/constants.inc"
%include "lib/sys_macros.inc"
%include "lib/graph/core/lib_fb_core.inc"

default rel

; Constantes IOCTL para el Framebuffer
%define FBIOGET_VSCREENINFO 0x4600
%define FBIOGET_FSCREENINFO 0x4602

; Una syscall de Linux señala error devolviendo -errno: un valor sin signo en
; el rango [-4095, -1]. Cualquier resultado >= MAX_ERRNO_NEG (sin signo) es error.
%define MAX_ERRNO_NEG -4095

section .bss
    terminal_winsize resw 4
    fb_var_info      resb 160   
    fb_fix_info      resb 100   

section .data
    fb_path db "/dev/fb0", 0    

section .text
    global get_screen_size
    global get_screen_rows
    global get_screen_cols
    global fb_core
    global fb_map
    global fb_check_bpp

; --- FUNCIONES DE TERMINAL ---
get_screen_size:
    mov rax, SYS_IOCTL
    mov rdi, STDOUT             
    mov rsi, TIOCGWINSZ         
    mov rdx, terminal_winsize   
    syscall
    ret

get_screen_rows:
    xor rax, rax
    mov ax, word [terminal_winsize]     
    ret

get_screen_cols:
    xor rax, rax
    mov ax, word [terminal_winsize + 2] 
    ret

; --- FUNCIONES DE FRAMEBUFFER ---
fb_core:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    mov r12, rdi

    sys_open fb_path, O_RDONLY, 0
    cmp rax, 0
    jl .error
    mov rbx, rax

    ; 1. Info Variable
    mov rdi, rbx
    mov rsi, FBIOGET_VSCREENINFO
    mov rdx, fb_var_info
    mov rax, SYS_IOCTL
    syscall
    cmp rax, 0
    jl .error_ioctl

    ; 2. Info Fija
    mov rdi, rbx
    mov rsi, FBIOGET_FSCREENINFO
    mov rdx, fb_fix_info
    mov rax, SYS_IOCTL
    syscall
    cmp rax, 0
    jl .error_ioctl

    ; 3. Mapeo a estructura ScreenInfo
    mov eax, dword [fb_var_info + 0]
    mov dword [r12 + ScreenInfo.width], eax        
    mov eax, dword [fb_var_info + 4]
    mov dword [r12 + ScreenInfo.height], eax        
    mov eax, dword [fb_var_info + 24]
    mov dword [r12 + ScreenInfo.bpp], eax        
    mov eax, dword [fb_fix_info + 48]
    mov dword [r12 + ScreenInfo.pitch], eax
    mov eax, dword [fb_fix_info + 24]
    mov dword [r12 + ScreenInfo.size_mem], eax
    mov eax, dword [fb_var_info + 92]
    mov dword [r12 + ScreenInfo.phy_width], eax       
    mov eax, dword [fb_var_info + 88]
    mov dword [r12 + ScreenInfo.phy_height], eax       
    mov eax, dword [fb_var_info + 32]
    mov dword [r12 + ScreenInfo.red_off], eax
    mov eax, dword [fb_var_info + 44]
    mov dword [r12 + ScreenInfo.green_off], eax
    mov eax, dword [fb_var_info + 56]
    mov dword [r12 + ScreenInfo.blue_off], eax
    mov eax, dword [fb_var_info + 68]
    mov dword [r12 + ScreenInfo.transp_off], eax

    ; Longitudes de canal (fb_bitfield.length, a +4 de cada offset).
    ; Necesarias para empaquetar color en modos con canales < 8 bits (RGB565).
    mov eax, dword [fb_var_info + 36]
    mov dword [r12 + ScreenInfo.red_len], eax
    mov eax, dword [fb_var_info + 48]
    mov dword [r12 + ScreenInfo.green_len], eax
    mov eax, dword [fb_var_info + 60]
    mov dword [r12 + ScreenInfo.blue_len], eax
    mov eax, dword [fb_var_info + 72]
    mov dword [r12 + ScreenInfo.transp_len], eax

    sys_close rbx

    ; 4. ¿Sabemos dibujar en esta profundidad? (FB_OK o FB_ERR_BPP)
    mov rdi, r12
    call fb_check_bpp
    jmp .fin

.error_ioctl:
    sys_close rbx
.error:
    mov rax, -1
.fin:
    pop r12
    pop rbx
    leave
    ret

; ------------------------------------------------------------------------------
; fb_check_bpp — valida que la profundidad de color sea una de las soportadas
; ------------------------------------------------------------------------------
fb_check_bpp:
    mov eax, dword [rdi + ScreenInfo.bpp]
    cmp eax, 16
    je .bpp_ok
    cmp eax, 24
    je .bpp_ok
    cmp eax, 32
    je .bpp_ok
    mov rax, FB_ERR_BPP
    ret
.bpp_ok:
    xor eax, eax                ; FB_OK
    ret

fb_map:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    mov r12, rdi

    sys_open fb_path, O_RDWR, 0
    cmp rax, 0
    jl .error_map
    mov rbx, rax

    mov rdi, 0
    mov esi, dword [r12 + ScreenInfo.size_mem]
    mov rdx, PROT_READ | PROT_WRITE
    mov r10, MAP_SHARED
    mov r8, rbx
    mov r9, 0
    mov rax, SYS_MMAP
    syscall

    ; mmap devuelve la dirección mapeada o -errno. Comparación SIN signo:
    ; las direcciones válidas quedan siempre por debajo de -4095.
    cmp rax, MAX_ERRNO_NEG
    jae .cerrar_map

    mov [r12 + ScreenInfo.ptr_mem], rax
    sys_close rbx
    mov rax, 0
    jmp .fin_map

.cerrar_map:
    sys_close rbx
.error_map:
    mov rax, -1
.fin_map:
    pop r12
    pop rbx
    leave
    ret
