bits 32

global setup_idt
global syscall_entry
global run_program
global video_cursor

section .data
align 16
idt:
    times 256 * 8 db 0

idt_descriptor:
    dw (256 * 8) - 1
    dd idt

video_cursor      dd 0xB8000
saved_shell_esp   dd 0
saved_shell_ebp   dd 0
saved_shell_ebx   dd 0
saved_shell_esi   dd 0
saved_shell_edi   dd 0

section .text

; Установка IDT
setup_idt:
    pushad
    push es

    mov edi, idt
    mov ecx, 256
    mov eax, default_isr

.fill:
    mov word  [edi + 0], ax
    mov word  [edi + 2], 0x08        ; kernel CS
    mov byte  [edi + 4], 0
    mov byte  [edi + 5], 0x8E
    shr eax, 16
    mov word  [edi + 6], ax
    shl eax, 16                      ; восстановить
    add edi, 8
    loop .fill

    ; вектор 0x80 → syscall_entry
    mov eax, syscall_entry
    mov word  [idt + 0x80*8 + 0], ax
    mov word  [idt + 0x80*8 + 2], 0x08
    mov byte  [idt + 0x80*8 + 4], 0
    mov byte  [idt + 0x80*8 + 5], 0x8E
    shr eax, 16
    mov word  [idt + 0x80*8 + 6], ax

    lidt [idt_descriptor]

    ; Замаскировать все IRQ на PIC
    mov al, 0xFF
    out 0x21, al
    out 0xA1, al

    pop es
    popad
    ret

default_isr:
    cli
    hlt
    jmp default_isr

; syscall
; ABI: номер в EAX, аргументы в EBX/ECX/EDX/ESI/EDI/EBP, результат в EAX.
syscall_entry:
    pushad

    cmp eax, 1
    je .sys_exit
    cmp eax, 3
    je .sys_read
    cmp eax, 4
    je .sys_write
    cmp eax, 20
    je .sys_getpid

    mov eax, -38                     ; -ENOSYS
    jmp .return

; sys_getpid (20)
.sys_getpid:
    mov eax, 1
    jmp .return

; sys_read (3)
.sys_read:
    mov eax, -9
    jmp .return

; sys_write (4)
; fd=1 или 2 в видеопамять
.sys_write:
    cmp ebx, 1
    je .write_go
    cmp ebx, 2
    je .write_go
    mov eax, -9
    jmp .return

.write_go:
    push ebx
    push edx
    mov esi, ecx                     ; buf
    mov edi, [video_cursor]
    mov ecx, edx                     ; count

.write_loop:
    test ecx, ecx
    jz .write_done
    lodsb
    cmp al, 10
    je .write_nl
    stosb
    mov al, 0x07
    stosb
    dec ecx
    jmp .write_loop

.write_nl:
    push eax
    push edx
    push ecx
    mov eax, edi
    sub eax, 0xB8000
    xor edx, edx
    mov ecx, 160
    div ecx
    sub edi, edx
    add edi, 160
    pop ecx
    pop edx
    pop eax
    dec ecx
    jmp .write_loop

.write_done:
    mov [video_cursor], edi
    pop edx
    pop ebx
    mov eax, edx                     ; вернуть count
    jmp .return

; sys_exit (1)
; отбросить весь стек (pushad + call program_entry), вернуться в run_program.
.sys_exit:
    mov esp, [saved_shell_esp]
    sub esp, 4                       ; [esp] = адрес возврата
    ret

.return:
    mov [esp + 28], eax              ; pushad сохранил EAX по [esp+28]
    popad
    iret

; Обёртка запуска программы
; Shell делает call run_program.
; Программа — функция по адресу eax
; int 0x80 (exit) — sys_exit туда же. (вместо syscall должно быть int 0x80)
run_program:
    mov [saved_shell_esp], esp
    mov [saved_shell_ebp], ebp
    mov [saved_shell_ebx], ebx
    mov [saved_shell_esi], esi
    mov [saved_shell_edi], edi
    mov [video_cursor], edi          ; синхронизация курсора IN

    call eax
    
    mov edi, [video_cursor]          ; синхронизация курсора OUT
    mov ebx, [saved_shell_ebx]
    mov esi, [saved_shell_esi]
    mov ebp, [saved_shell_ebp]
    ret
