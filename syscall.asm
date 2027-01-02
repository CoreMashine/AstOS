bits 32

global setup_idt
global syscall_entry
global run_program

extern buffer_input
extern oper_directory_1
extern oper_directory_2
extern now_directory
extern give_cluster
extern delete
extern dir_to_adress
extern print_char
extern input
extern read_file_fd
extern open_file_fd
extern close_file_fd

extern irq0_handler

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
fd dd 0

; scancode -> ASCII (без Shift), для read(0)
scancode_ascii:
    db 0,0,'1','2','3','4','5','6','7','8','9','0','-','=',0,0
    db 'q','w','e','r','t','y','u','i','o','p','[',']',0,0,'a','s'
    db 'd','f','g','h','j','k','l',';',"'",0,0,'z','x','c','v','b'
    db 'n','m',',','.','/',0,0,0,0,' '

section .text

setup_idt:
    pushad
    push es

    ; (master -> 0x20..0x27, slave -> 0x28..0x2F) 
    mov al, 0x11
    out 0x20, al            ; ICW1 master
    out 0xA0, al            ; ICW1 slave

    mov al, 0x20
    out 0x21, al            ; ICW2 master = 0x20
    mov al, 0x28
    out 0xA1, al            ; ICW2 slave  = 0x28

    mov al, 0x04
    out 0x21, al            ; ICW3 master: slave на IRQ2
    mov al, 0x02
    out 0xA1, al            ; ICW3 slave

    mov al, 0x01
    out 0x21, al            ; ICW4: 8086 mode
    out 0xA1, al

    ; заполнение IDT обработчиком по умолчанию
    mov edi, idt
    mov ecx, 256
    mov edx, default_isr
    
.fill:
    mov eax, edx
    mov word [edi + 0], ax
    mov word [edi + 2], 0x08
    mov byte [edi + 4], 0
    mov byte [edi + 5], 0x8E
    shr eax, 16
    mov word  [edi + 6], ax
    add edi, 8
    loop .fill

    ; int 0x80 = syscall
    mov eax, syscall_entry
    mov word [idt + 0x80*8 + 0], ax
    mov word [idt + 0x80*8 + 2], 0x08
    mov byte [idt + 0x80*8 + 4], 0
    mov byte [idt + 0x80*8 + 5], 0x8E
    shr eax, 16
    mov word  [idt + 0x80*8 + 6], ax

    ; клавиатура
    mov eax, input
    mov word [idt + 0x21*8 + 0], ax
    mov word [idt + 0x21*8 + 2], 0x08
    mov byte [idt + 0x21*8 + 4], 0
    mov byte [idt + 0x21*8 + 5], 0x8E
    shr eax, 16
    mov word [idt + 0x21*8 + 6], ax
    
    mov eax, irq0_handler
    mov word [idt + 0x20*8 + 0], ax
    mov word [idt + 0x20*8 + 2], 0x08
    mov byte [idt + 0x20*8 + 4], 0
    mov byte [idt + 0x20*8 + 5], 0x8E
    shr eax, 16
    mov word [idt + 0x20*8 + 6], ax
    
    lidt [idt_descriptor]

    ;  только IRQ1
    mov al, 0xFF
    out 0x21, al
    out 0xA1, al
    mov al, 0xFC            ; 1111 1100 - IRQ1 и IRQ0 размаскирован
    out 0x21, al

    pop es
    popad
    ret

default_isr:
    cli
    hlt
    jmp default_isr

syscall_entry:
    pushad

    cmp eax, 1
    je .sys_exit
    cmp eax, 3
    je .sys_read
    cmp eax, 4
    je .sys_write
    cmp eax, 5
    je .sys_open
    cmp eax, 6
    je .sys_close
    cmp eax, 10
    je .sys_unlink
    cmp eax, 12
    je .sys_chdir
    cmp eax, 19
    je .sys_lseek
    cmp eax, 20
    je .sys_getpid
    cmp eax, 24
    je .sys_getuid
    cmp eax, 37
    je .sys_kill
    cmp eax, 45
    je .sys_brk
    cmp eax, 54
    je .sys_ioctl
    cmp eax, 55
    je .sys_fcntl
    cmp eax, 64
    je .sys_getppid
    cmp eax, 122
    je .sys_uname
    cmp eax, 162
    je .sys_nanosleep
    cmp eax, 183
    je .sys_getcwd
    cmp eax, 252
    je .sys_exit

    mov eax, -38               ; -ENOSYS
    jmp .return

;  getpid / getppid / getuid 
.sys_getpid:
    mov eax, 1
    jmp .return

.sys_getppid:
    xor eax, eax
    jmp .return

.sys_getuid:
    xor eax, eax
    jmp .return

;  open / close / lseek / brk / ioctl / fcntl / kill / nanosleep 
.sys_open:
    mov eax, ebx
    call open_file_fd
    jmp .return

.sys_close:
    mov eax, ebx
    call close_file_fd
    jmp .return

.sys_read:
    test ebx, ebx
    jz .read_stdin
    mov eax, ebx
    call read_file_fd
    jmp .return

.sys_lseek:
    xor eax, eax
    jmp .return

.sys_brk:
    xor eax, eax
    jmp .return

.sys_ioctl:
    mov eax, -25               ; -ENOTTY
    jmp .return

.sys_fcntl:
    xor eax, eax
    jmp .return

.sys_kill:
    mov eax, -3                ; -ESRCH
    jmp .return

.sys_nanosleep:
    xor eax, eax
    jmp .return

;  read (3): ebx=fd, ecx=buf, edx=count 
.read_stdin:
    cmp ebx, 0
    jne .read_ebadf
    mov edi, ecx               ; buf
    mov esi, edx               ; max count
    xor ecx, ecx               ; bytes read
    
.read_loop:
    cmp ecx, esi
    jae .read_done
    
.read_wait:
    in al, 0x64
    test al, 1
    jz .read_wait
    in al, 0x60
    test al, 0x80              ; отпускание — пропустить
    jnz .read_wait
    cmp al, 0x1C               ; Enter
    je .read_enter
    cmp al, 0x0E               ; Backspace
    je .read_backspace
    cmp al, 0x39
    ja .read_loop
    movzx edx, al
    movzx eax, byte [scancode_ascii + edx]
    test al, al
    jz .read_loop
    mov [edi + ecx], al
    inc ecx
    jmp .read_loop
    
.read_enter:
    mov byte [edi + ecx], 10
    inc ecx
    jmp .read_done
    
.read_backspace:
    test ecx, ecx
    jz .read_loop
    dec ecx
    jmp .read_loop
    
.read_done:
    mov eax, ecx
    jmp .return
    
.read_ebadf:
    mov eax, -9                ; -EBADF
    jmp .return

;  write (4): ebx=fd, ecx=buf, edx=count 
.sys_write:
    cmp ebx, 1
    je .write_go
    cmp ebx, 2
    je .write_go
    mov eax, -9
    jmp .return

.write_go:
    push esi
    push edi
    push ebx
    push edx

    mov esi, ecx              ; buf
    mov edi, [video_cursor]   ; курсор
    mov ebx, edx              ; счётчик = count

.write_loop:
    test ebx, ebx
    jz .write_done
    lodsb
    movzx eax, al
    call print_char           ; edi двигается внутри
    dec ebx
    jmp .write_loop

.write_done:
    mov [video_cursor], edi
    pop edx
    pop ebx
    pop edi
    pop esi
    mov eax, edx              ; вернуть count
    jmp .return

;  unlink (10): ebx=path 
.sys_unlink:
    cmp byte [ebx], 0
    je .unlink_fail
    push esi
    push edi
    push ecx
    mov esi, ebx
    mov edi, oper_directory_1
    mov ecx, 256
    
.unlink_copy:
    lodsb
    stosb
    test al, al
    jz .unlink_copied
    dec ecx
    jnz .unlink_copy
    
.unlink_copied:
    pop ecx
    pop edi
    pop esi
    call give_cluster
    test eax, eax
    jz .unlink_fail
    mov ebx, eax
    call delete
    xor eax, eax
    jmp .return
    
.unlink_fail:
    mov eax, -2                ; -ENOENT
    jmp .return

;  chdir (12): ebx=path 
.sys_chdir:
    cmp byte [ebx], 0
    je .chdir_fail
    mov eax, ebx
    call dir_to_adress
    test eax, eax
    jz .chdir_fail
    test byte [eax + 11], 0x10 ; DIR_ENTRY.attr & 0x10
    jz .chdir_fail
    push esi
    push edi
    push ecx
    mov esi, ebx
    mov edi, now_directory
    mov ecx, 256
    
.chdir_copy:
    lodsb
    stosb
    test al, al
    jz .chdir_copied
    dec ecx
    jnz .chdir_copy
    
.chdir_copied:
    pop ecx
    pop edi
    pop esi
    xor eax, eax
    jmp .return
    
.chdir_fail:
    mov eax, -2
    jmp .return

;  uname (122): ebx=buf 
.sys_uname:
    mov edi, ebx
    push edi
    push ecx
    xor eax, eax
    mov ecx, 390 / 4
    rep stosd
    pop ecx
    pop edi

    mov dword [edi + 0],   'AstO'
    mov byte  [edi + 4],   'S'
    mov dword [edi + 65],  'asto'
    mov byte  [edi + 69],  's'
    mov word  [edi + 130], '1.'
    mov byte  [edi + 132], '0'
    mov dword [edi + 195], 'AstO'
    mov dword [edi + 199], 'S v1'
    mov dword [edi + 203], '.0'
    mov dword [edi + 260], 'i686'
    xor eax, eax
    jmp .return

;  getcwd (183): ebx=buf, ecx=size 
.sys_getcwd:
    mov edi, ebx
    mov esi, now_directory
    mov edx, ecx
    xor ecx, ecx
    
.getcwd_copy:
    cmp ecx, edx
    jae .getcwd_erange
    mov al, [esi + ecx]
    mov [edi + ecx], al
    test al, al
    jz .getcwd_done
    inc ecx
    jmp .getcwd_copy
    
.getcwd_done:
    mov eax, ecx
    jmp .return
    
.getcwd_erange:
    test edx, edx
    jz .getcwd_skip_null
    mov byte [edi + edx - 1], 0
    
.getcwd_skip_null:
    mov eax, -34               ; -ERANGE
    jmp .return

; exit (1) / exit_group (252)
.sys_exit:
    push dword [esp + 40]      ; EFLAGS из кадра int 0x80
    popfd
    mov esp, [saved_shell_esp]
    ret

.return:
    mov [esp + 28], eax
    popad
    iret

run_program:
    mov [saved_shell_esp], esp
    mov [saved_shell_ebp], ebp
    mov [saved_shell_ebx], ebx
    mov [saved_shell_esi], esi
    mov [saved_shell_edi], edi
    mov [video_cursor], edi
    call eax
    mov edi, [video_cursor]
    mov ebx, [saved_shell_ebx]
    mov esi, [saved_shell_esi]
    mov ebp, [saved_shell_ebp]
    ret
    
; есть
; eax - 1
; eax - 252
; eax - 4   ebx - 1
; eax - 4   ebx - 2
; eax - 3   ebx - 0
; eax - 122 ebx - буфер (>= 390 байт)
; eax - 183 ebx - буфер ecx - размер
; eax - 10  ebx - "/путь/файл"
; eax - 12  ebx - "/путь/папка"
