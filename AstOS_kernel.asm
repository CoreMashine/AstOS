bits 32

section .multiboot
align 4
    dd 0x1BADB002
    dd 0x03
    dd -(0x1BADB002 + 0x03)
    

extern input
extern output
extern buffer_input
extern read_file
extern print_char
extern give_cluster
extern create_file
extern create_dir
extern size
extern change_perm
extern copy
extern delete
extern read_dir
extern rename
extern change_file
extern dir_to_adress
extern buffer_name_dir
extern deamon

global var_type_out
global keyboad_input
global read_point    ; указатель на читаемый
global rename_point  ; указатель на переименовываемый
global new_name      ; новое имя
global copy_point    ; на копируемый
global paste_point   ; на место вставки
global delete_point  ; на удаляемый
global now_point     ; указатель
global cluster_high
global cluster_low

global start_fat

global name
global ext
global rig
global oper_directory_1 ; директория операции 1
global oper_directory_2 ; директория операции 2

global read_sector_lba48

global get_mem_simple

VIDEO_MEM equ 0xB8000
MOUNT_MAX equ 8 ; максимум подключаемых дисков

mount_entry_size equ 520   ; 1+1+1+1+4+512

struc mount_entry
    .present    resb 1     ; 1 = запись валидна
    .drive      resb 1     ; BIOS DL (0x80, 0x81, ...)
    .fs_type    resb 1     ; FS_FAT32 / FS_TAFAS / ...
    ._pad       resb 1
    .part_lba   resd 1     ; LBA начала раздела (0 = весь диск)
    .super      resb 512   ; кэш суперблока/BPB
endstruc

section .data
	var_type_out dd 0
	keyboad_input db 0
	len_buffer db 0
	; Значение 0 означает непечатный символ (или отпускание)
	scancode_to_index:
		db 0,0,1,2,3,4,5,6,7,8,9,10,11,12,0,0 ; 0x00-0x0F
		db 13,14,15,16,17,18,19,20,21,22,23,24,0,0,25,26 ; 0x10-0x1F
		db 27,28,29,30,31,32,33,34,35,36,0,37,38,39,40,41 ; 0x20-0x2F
		db 42,43,44,45,46,47,0,0,0,48 ; 0x30-0x39
		
	scancode_to_ascii:
		db 0,0,'1','2','3','4','5','6','7','8','9','0','-','=',0,0
		db 'q','w','e','r','t','y','u','i','o','p','[',']',0,0,'a','s'
		db 'd','f','g','h','j','k','l',';',"'",0,0,'z','x','c','v','b'
		db 'n','m',',','.','/',0,0,0,0,' '
		
	open_str    db 'open ',0
	perm_str    db 'perm ',0
	path_str    db 'path ',0
	poweroff_str db 'poweroff ',0
	copy_str    db 'copy ',0
	clear_str   db 'clear ',0
	new_str     db 'new ',0
	newdir_str  db 'newdir ',0
	delete_str  db 'delete ',0
	go_str      db 'go ',0
	info_str    db 'info ',0
	help_str    db 'help ',0
	rename_str  db 'rename ',0
	move_str    db 'move ',0
	
    pm1a_port dw 0          ; порт PM1a_CNT
    pm1b_port dw 0          ; порт PM1b_CNT
    slp_typa  db 0          ; значение SLP_TYPa из FADT
    slp_typb  db 0          ; значение SLP_TYPb из FADT
    
    if_live_usb db 0
    drive_params db 0x1A times 25 db 0    ; размер буфера для INT 13h AH=48h
    
    buffer_size_disk times 30 db 0
    name dq 0
    ext times 3 db 0
    
    cluster_high dd 0
    cluster_low dd 0
    
    multiboot_info dd 1
    
    rig db 0
    
    now_directory resb 256
    oper_directory_1 resb 256
    oper_directory_2 resb 256
    
    fs_type db 1 ; 0 - fat32; 1 - tafas; 2 - неизвестная
    
	active_mount dd 0

section .bss
	search_guid resb 16
	fs_superblock resb 512
	mount_table times MOUNT_MAX * mount_entry_size db 0

section .text
	call check_usb
	global _start
	
_start:
	jmp kernel_init

kernel_init:
	mov multiboot_info, ebx
	
	mov edi, VIDEO_MEM
	mov dword [var_type_out], 44
	call output
	mov dword [var_type_out], 45
	call output
	mov dword [var_type_out], 34
	call output
	mov dword [var_type_out], 1
    call output
    mov dword [var_type_out], 0
    
    call check_usb
    call acpi_init
    
    call .check_file_system
    cmp byte [fs_type], 2
    jne kernel
    mov dword [var_type_out], 6
    call output
    
kernel:
	hlt
	
    cmp byte [keyboad_input], 0
    je kernel
    call .input
    
	jmp kernel

.check_file_system:
    pusha
    push ds
    push es
    push ds
    pop es

    mov dword [cluster_low], 0
    mov dword [cluster_high], 0
    mov edi, fs_superblock
    call read_sector_lba48

    ; tafas
    cmp dword [fs_superblock + 0], 'TAFA'
    jne .cfs_try_fat32
    cmp byte  [fs_superblock + 4], 'S'
    jne .cfs_try_fat32
    mov byte [fs_type], 1
    jmp .cfs_done

.cfs_try_fat32:
    cmp word [fs_superblock + 510], 0xAA55
    jne .cfs_unknown

    cmp dword [fs_superblock + 0x52], 'FAT3'
    jne .cfs_unknown
    cmp dword [fs_superblock + 0x56], '2   '
    jne .cfs_unknown

    mov byte [fs_type], 0
    jmp .cfs_done

.cfs_unknown:
    mov byte [fs_type], 2
    mov dword [var_type_out], 72
    call output

.cfs_done:
    pop es
    pop ds
    popa
    ret

; получить указатель на текущую запись
.get_active_mount:
	mov [active_mount], 
    mov eax, [active_mount]
    imul eax, mount_entry_size
    add eax, mount_table
    ret
    
.mount_disk:
    ; найти свободный слот TODO
    xor ecx, ecx
    
.find:
    cmp ecx, MOUNT_MAX
    jge .no_slot
    mov eax, ecx
    imul eax, mount_entry_size
    add eax, mount_table
    cmp byte [eax + mount_entry.present], 0
    je .found
    inc ecx
    jmp .find

.found:
    mov [active_mount], ecx        ; индекс слота
    call .check_file_system
    call .get_active_mount
    mov cl, [fs_type]
    mov [eax + mount_entry.fs_type], cl
    mov byte [eax + mount_entry.present], 1
    ret

.no_slot:
    mov dword [var_type_out], 6
    call output
    ret
	
.input:
    movzx eax, byte [keyboad_input]
    test al, 0x80
    jnz .clear_and_ret
    cmp al, 0x39
    ja .clear_and_ret

    movzx ebx, al
    movzx ecx, byte [scancode_to_index + ebx]
    test ecx, ecx
    jz .not_print_scancode

    ; ecx – индекс от 1 до 48 (как в scancode_to_ascii)
    movzx eax, byte [scancode_to_ascii + ecx]   ; ASCII-код
    ; вывод символа напрямую
    call print_char

    ; символ в буфер ввода
    movzx ebx, byte [len_buffer]
    mov [buffer_input + ebx], al
    inc byte [len_buffer]

    jmp .clear_and_ret
    
.clear_and_ret:
    mov byte [keyboad_input], 0
    ret

.not_print_scancode:
    cmp al, 0x1C ; Enter
    je .enter
    cmp al, 0x0E ; Backspace
    je .backspace
    jmp .clear_and_ret

.enter:
    mov dword [var_type_out], 107
    movzx eax, byte [len_buffer]
	mov [buffer_input + eax], 0
    inc len_buffer
    call .done
    call .command_proc
    jmp .clear_and_ret
    
.backspace:
    cmp byte [len_buffer], 0
    je .clear_and_ret
    dec byte [len_buffer]          ; уменьшение длины
    movzx eax, byte [len_buffer]   ; eax = новая длина
    mov byte [buffer_input + eax], 0     ; зануление бывшего последнего символа
    mov dword [var_type_out], 108
    call output
    jmp .clear_and_ret

.done:
	call output
	jmp .clear_and_ret
	
.command_proc:
	cmp byte [buffer_input], 112 ; p
	je .p_compose
	cmp byte [buffer_input], 99 ; c
	je .c_compose
	cmp byte [buffer_input], 110 ; n
	je .n_compose
	cmp byte [buffer_input], 111 ; o
	je .open_compose
	cmp byte [buffer_input], 100 ; d
	je .delete_compose
	cmp byte [buffer_input], 103 ; g
	je .go_compose
	cmp byte [buffer_input], 105 ; i
	je .info_compose
	cmp byte [buffer_input], 114 ; r
	je .rename_compose
	cmp byte [buffer_input], 109 ; m
	je .move_compose
	cmp byte [buffer_input], 104 ; h
	je .help_compose
	jmp .unknown_command

.p_compose:
    cmp byte [buffer_input + 1], 'e'
    je .perm_compose
    cmp byte [buffer_input + 1], 'a'
    je .path_compose
    cmp byte [buffer_input + 1], 'o'
    je .poweroff_compose
    jmp .unknown_command

.c_compose:
    cmp byte [buffer_input + 1], 'o'
    je .copy_compose
    cmp byte [buffer_input + 1], 'l'
    je .clear_compose
    jmp .unknown_command

.n_compose:
    cmp byte [buffer_input + 3], 'd'
    je .newdir_compose
    cmp byte [buffer_input + 3], ' '
    je .new_compose
    jmp .unknown_command
	
.open_compose:
    push esi
    push edi
    push ecx
    mov esi, buffer_input
    mov edi, open_str
    mov ecx, 5
    repe cmpsb
    pop ecx
    pop edi
    pop esi
    je .open
    jmp .unknown_command

.perm_compose:
    push esi
    push edi
    push ecx
    mov esi, buffer_input
    mov edi, perm_str
    mov ecx, 5
    repe cmpsb
    pop ecx
    pop edi
    pop esi
    je .perm
    jmp .unknown_command

.path_compose:
    push esi
    push edi
    push ecx
    mov esi, buffer_input
    mov edi, path_str
    mov ecx, 5
    repe cmpsb
    pop ecx
    pop edi
    pop esi
    je .path
    jmp .unknown_command

.poweroff_compose:
    push esi
    push edi
    push ecx
    mov esi, buffer_input
    mov edi, poweroff_str
    mov ecx, 9
    repe cmpsb
    pop ecx
    pop edi
    pop esi
    je .poweroff
    jmp .unknown_command

.copy_compose:
    push esi
    push edi
    push ecx
    mov esi, buffer_input
    mov edi, copy_str
    mov ecx, 5
    repe cmpsb
    pop ecx
    pop edi
    pop esi
    je .copy
    jmp .unknown_command

.clear_compose:
    push esi
    push edi
    push ecx
    mov esi, buffer_input
    mov edi, clear_str
    mov ecx, 6
    repe cmpsb
    pop ecx
    pop edi
    pop esi
    je .clear
    jmp .unknown_command

.newdir_compose:
    push esi
    push edi
    push ecx
    mov esi, buffer_input
    mov edi, newdir_str
    mov ecx, 7
    repe cmpsb
    pop ecx
    pop edi
    pop esi
    je .newdir
    jmp .unknown_command

.new_compose:
    push esi
    push edi
    push ecx
    mov esi, buffer_input
    mov edi, new_str
    mov ecx, 4
    repe cmpsb
    pop ecx
    pop edi
    pop esi
    je .new
    jmp .unknown_command

.delete_compose:
    push esi
    push edi
    push ecx
    mov esi, buffer_input
    mov edi, delete_str
    mov ecx, 7
    repe cmpsb
    pop ecx
    pop edi
    pop esi
    je .delete
    jmp .unknown_command

.listdisk_compose:
    push esi
    push edi
    push ecx
    mov esi, buffer_input
    mov edi, listdisk_str
    mov ecx, 9
    repe cmpsb
    pop ecx
    pop edi
    pop esi
    je .listdisk
    jmp .unknown_command

.go_compose:
    push esi
    push edi
    push ecx
    mov esi, buffer_input
    mov edi, go_str
    mov ecx, 3
    repe cmpsb
    pop ecx
    pop edi
    pop esi
    je .go
    jmp .unknown_command

.info_compose:
    push esi
    push edi
    push ecx
    mov esi, buffer_input
    mov edi, info_str
    mov ecx, 5
    repe cmpsb
    pop ecx
    pop edi
    pop esi
    je .info
    jmp .unknown_command

.help_compose:
    push esi
    push edi
    push ecx
    mov esi, buffer_input
    mov edi, help_str
    mov ecx, 5
    repe cmpsb
    pop ecx
    pop edi
    pop esi
    je .help
    jmp .unknown_command

.rename_compose:
    push esi
    push edi
    push ecx
    mov esi, buffer_input
    mov edi, rename_str
    mov ecx, 7
    repe cmpsb
    pop ecx
    pop edi
    pop esi
    je .rename
    jmp .unknown_command

.move_compose:
    push esi
    push edi
    push ecx
    mov esi, buffer_input
    mov edi, move_str
    mov ecx, 5
    repe cmpsb
    pop ecx
    pop edi
    pop esi
    je .move
    jmp .unknown_command

.poweroff:
	call deamon
    cli                     ; запретить прерывания

    ; --- PM1a_CNT ---
    mov dx, [pm1a_port]
    test dx, dx
    jz .try_pm1b

    in ax, dx               ; текущее значение
    ; биты SLP_TYP (10-12) и SLP_EN (13)
    and ax, ~((1 << 10) | (1 << 11) | (1 << 12) | (1 << 13))
    ; SLP_TYPa и SLP_EN
    movzx ecx, byte [slp_typa]
    shl ecx, 10
    or ax, cx
    or ax, 0x2000 ; SLP_EN
    out dx, ax

.try_pm1b:
    mov dx, [pm1b_port]
    test dx, dx
    jz .done_poweroff

    in ax, dx
    and ax, 0xFFFF
    and ax, ~((1 << 10) | (1 << 11) | (1 << 12) | (1 << 13))
    movzx ecx, byte [slp_typb]
    shl ecx, 10
    or ax, cx
    or ax, 0x2000
    out dx, ax

.done_poweroff:
    hlt
    jmp .done_poweroff
    
.open:
	mov edx, 2
	call .take_inp
	call .clear
	call give_cluster
	call read_file
    ret
    
.perm:
	mov edx, 2
	call .take_inp
	call give_cluster
	call change_perm
	ret
    
.path:
	mov [oper_directory_1], now_directory
    call give_cluster
    
.copy:
	mov edx, 2
	call .take_inp
	call give_cluster
	call copy
	ret
    
.clear:
	push ebx
	push edx
	push eax
	mov edx, 26 ;25+1
	mov eax, 32

.clear_b:
	dec edx
	jz .ret_clear
	mov ebx, 81 ;80+1
	ret

.clear_line:
    dec ebx
    jz .clear_b
    call print_char
    ret

.ret_clear:
	mov edi, VIDEO_MEM
	pop eax
	pop edx
	pop ebx
	ret
    
.new:
	mov edx, 1
	mov [size], 0
	call .take_inp
	call give_cluster
	call create_file
	ret
    
.newdir:
	mov edx, 1
	mov [size], 0
	call .take_inp
	call give_cluster
	call create_dir
	ret
    
.delete:
	mov edx, 1
	mov ebx, esp
	call .take_inp
	call give_cluster
	call delete
	ret
    
.go:
	mov edx, 1
	call .take_inp
	call go
	call delete
	ret
    
.info:
	mov edx, 1
	call .take_inp
    call read_dir
    ret
    
.help:
	mov dword [var_type_out], 6
    	call output
	jmp .clear_and_ret
	
.rename:
	mov edx, 2
	mov ebx, esp
	call .take_inp
	mov eax, buffer_name_dir
	call dir_to_adress
	
	push esp
	mov esp, eax
	call change_file
	pop esp
    ret
    
.move:
	call .copy
	call .delete
    ret
    
.listdisk:
	mov dword [var_type_out], 73
    	call output
	mov byte [keyboad_input], 0
	mov ebx, 0
	call .size_disk

.unknown_command:
	mov dword [var_type_out], 6
    	call output
	jmp .clear_and_ret
	
.take_inp:
	push esi
	push edi
	push ebx
	mov ebx, edx
	xor ecx, ecx
	mov esi, buffer_input
	
    call .skip_word
    call .skip_spaces

.read_next:
    cmp ecx, ebx
    jge .check_end

    cmp byte [esi], 0
    je .error_input
    cmp byte [esi], 10
    je .error_input

    cmp ecx, 0
    je .dest1
    mov edi, oper_directory_2
    jmp .copy_r
    
.dest1:
    mov edi, oper_directory_1

.copy_r:
    cld
    
.copy_loop:
    lodsb
    cmp al, 0
    je .term_end
    cmp al, 10
    je .term_end
    cmp al, 32
    je .word_done
    stosb
    jmp .copy_loop
    
.word_done:
    ; слово закончилось пробелом
    mov al, 0
    stosb
    inc ecx
    call .skip_spaces
    jmp .read_next

.term_end:
    ; конец строки — ноль в буфер
    mov al, 0
    stosb
    inc ecx
    ; все ли параметры прочитаны
    cmp ecx, ebx
    jne .error_input
	; проверка конца
    cmp byte [esi-1], 0
    je .ok
    cmp byte [esi-1], 10
    je .ok
    jmp .error_input

.check_end:
    call .skip_spaces
    cmp byte [esi], 0
    je .ok
    cmp byte [esi], 10
    je .ok
    ; если символы — ошибка
    jmp .error_input

.ok:
    pop ebx
    pop edi
    pop esi
    ret

.skip_spaces:
    cmp byte [esi], 32
    jne .skip_spaces_done
    inc esi
    jmp .skip_spaces
    
.skip_spaces_done:
    ret

.skip_word:
    cmp byte [esi], 0
    je .skip_word_done
    cmp byte [esi], 10
    je .skip_word_done
    cmp byte [esi], 32
    je .skip_word_done
    inc esi
    jmp .skip_word
    
.skip_word_done:
    ret

.error_input:
    pop ebx
    pop edi
    pop esi
	mov dword [var_type_out], 7
    	call output
	jmp .clear_and_ret
	
.size_disk:
	add ebx, 0x80
	mov dl, ebx
	sub ebx, 0x80
	
	mov ah, 48h
	mov si, buffer_size_disk
	mov word [si], 30
	int 13h
	jc .error_disk_info
	
    mov eax, [buffer_size_disk + 14]
    mov edx, [buffer_size_disk + 18]
	shld edx, eax, 9
	shl  eax, 9
	;TODO: вывод размера который в edx:eax ; переделать под протектед
    
	inc ebx
	jmp .size_disk

.error_disk_info:
	mov dword [var_type_out], 75
    	call output
	jmp .clear_and_ret
	
; FS
.read_file_k:
	call read_file
	ret

.create_file_k:
	mov size, 0
	call create_file
	ret

.create_dir_k:
	add rig, 0x10
	call create_dir
	mov rig, 0
	ret
	
read_sector_lba48:
	pusha
	mov dx, 0x1F7
	jmp .wait_ready

.wait_ready: ; ожидание готовности контроллера
	in al, dx
	test al, 0x80
	jnz .wait_ready
	test al, 0x08
	jnz .wait_ready
	
	mov dx, 0x1F6
	mov al, 0xE0 ; 1110 0000: LBA=1, мастер=0, бит 4=1
	out dx, al
	
	mov dx, 0x1F2
	xor al, al
	out dx, al
	mov al, 1 ;1 сектор
	out dx, al
	
    mov eax, [cluster_low]  ; младшие 32 бита
    mov ebx, [cluster_high]
    
    mov dx, 0x1F3
    out dx, al ;0
    mov dx, 0x1F4
    shr eax, 8
    out dx, al ;1
    mov dx, 0x1F5
    shr eax, 8
    out dx, al ;2
    
    mov eax, [cluster_low]
    shr eax, 24
    mov dx, 0x1F3
    out dx, al
    
    ; LBA4 (биты 32-39)
    mov eax, [cluster_high]
    mov dx, 0x1F4
    out dx, al

    ; LBA5 (биты 40-47)
    mov dx, 0x1F5
    shr eax, 8
    out dx, al

    ; READ SECTORS EXT (0x24)
    mov dx, 0x1F7
    mov al, 0x24
    out dx, al
    
.wait_drq:
    in al, dx
    test al, 0x80
    jnz .wait_drq
    test al, 0x08
    jz .wait_drq

    mov ecx, 256
    mov dx, 0x1F0
    rep insw

    popa
    ret
    
; cluster_low / cluster_high — LBA как в read_sector_lba48
; esi — адрес буфера для записи
write_sector_lba48:
    push ax
    push bx
    push cx
    push dx
    push si
    push di

    mov dx, 0x1F7

.wait_ready:
    in al, dx
    test al, 0x80
    jnz .wait_ready
    test al, 0x08        ; DRQ перед командой должен быть 0, не 1
    jnz .wait_ready

    mov dx, 0x1F6
    mov al, 0xE0
    out dx, al

    mov dx, 0x1F2
    xor al, al
    out dx, al
    mov al, 1
    out dx, al

    ; LBA48 пишется в 0x1F3..0x1F5 дважды: сначала HOB (старшие), потом current (младшие)

    ; HOB
    mov eax, [cluster_low]
    shr eax, 24
    mov dx, 0x1F3
    out dx, al           ; LBA3 (биты 24-31)

    mov eax, [cluster_high]
    mov dx, 0x1F4
    out dx, al           ; LBA4 (биты 32-39)

    shr eax, 8
    mov dx, 0x1F5
    out dx, al           ; LBA5 (биты 40-47)

    ; current
    mov eax, [cluster_low]
    mov dx, 0x1F3
    out dx, al           ; LBA0 (биты 0-7)
    shr eax, 8
    mov dx, 0x1F4
    out dx, al           ; LBA1 (биты 8-15)
    shr eax, 8
    mov dx, 0x1F5
    out dx, al           ; LBA2 (биты 16-23)

    mov dx, 0x1F7
    mov al, 0x34         ; WRITE SECTORS EXT
    out dx, al

.wait_drq:
    in al, dx
    test al, 0x80
    jnz .wait_drq
    test al, 0x01        ; ERR
    jnz .error
    test al, 0x20        ; DF
    jnz .error
    test al, 0x08
    jz .wait_drq

    mov ecx, 256
    mov dx, 0x1F0
    rep outsw

    mov dx, 0x1F7
    mov al, 0xEA         ; FLUSH CACHE EXT
    out dx, al

.wait_flush:
    in al, dx
    test al, 0x80
    jnz .wait_flush
    test al, 0x01
    jnz .error

    pop di
    pop si
    pop dx
    pop cx
    pop bx
    pop ax
    clc
    ret

.error:
    mov ah, al
    pop di
    pop si
    pop dx
    pop cx
    pop bx
    add sp, 2
    stc
    ret

	
acpi_init:
    pushad

    ; Поиск RSDP
    mov esi, 0x000E0000
    mov ecx, 0x20000 / 16
.search_rsdp:
    cmp dword [esi], 'RSD P'
    je .found_rsdp
    cmp dword [esi], 'Rsd P'
    je .found_rsdp
    add esi, 16
    loop .search_rsdp
    jmp .fail_acpi

.found_rsdp:
    ; версия ACPI (смещение 15)
    mov al, [esi + 15]
    cmp al, 0
    je .use_rsdt            ; ACPI 1.0 – только RSDT

    ; ACPI 2.0+ – использовать XSDT (64-битный указатель по смещению 24)
    mov eax, [esi + 24]     ; младшие 32 бита адреса XSDT
    test eax, eax
    jz .use_rsdt            ; XSDT недоступен
    ; Проверка, что старшие 32 бита XSDT равны 0
    mov edx, [esi + 28]
    test edx, edx
    jnz .use_rsdt           ; адрес выше 4 ГБ
    jmp .have_xsdt

.use_rsdt:
    mov eax, [esi + 16]     ; RSDT адрес (32 бита)
    test eax, eax
    jz .fail_acpi

    ; RSDT (32-битные записи)
    mov ebx, eax
    cmp dword [ebx], 'RSDT'
    jne .fail_acpi
    mov ecx, [ebx + 4]      ; длина
    sub ecx, 36
    shr ecx, 2              ; каждая запись 4 байта
    add ebx, 36

.search_fadt_rsdt:
    mov eax, [ebx]          ; адрес таблицы (32 бита)
    cmp dword [eax], 'FACP'
    je .found_fadt
    add ebx, 4
    loop .search_fadt_rsdt
    jmp .fail_acpi

.have_xsdt:
    ;Работа с XSDT (64-битные записи)
    mov ebx, eax            ; eax уже содержит младшие 32 бита адреса XSDT
    cmp dword [ebx], 'XSDT'
    jne .fail_acpi
    mov ecx, [ebx + 4]      ; длтина
    sub ecx, 36
    shr ecx, 3              ; каждая запись 8 байт
    add ebx, 36

.search_fadt_xsdt:
    mov eax, [ebx]          ; младшие 32 бита адреса таблицы
    ; старшие 32 бита
    mov edx, [ebx + 4]
    test edx, edx
    jnz .skip_entry_xsdt    ; записи с адресом выше 4 ГБ
    cmp dword [eax], 'FACP'
    je .found_fadt
.skip_entry_xsdt:
    add ebx, 8
    loop .search_fadt_xsdt
    jmp .fail_acpi

.found_fadt:
    ; сохранение портов и SLP_TYP
    mov dx, [eax + 64]      ; PM1a_CNT
    mov [pm1a_port], dx
    mov dx, [eax + 66]      ; PM1b_CNT
    mov [pm1b_port], dx

    ; SLP_TYPa (смещение 106) и SLP_TYPb (смещение 107)
    mov dl, [eax + 106]
    mov [slp_typa], dl
    mov dl, [eax + 107]
    mov [slp_typb], dl

.fail_acpi:
    popad
    ret
    
    
check_usb:
    pusha
    push ds
    push es

    ; ES = DS (сегмент данных)
    push ds
    pop es

    ; Заполнить размер буфера
    mov byte [drive_params], 0x1A

    ; Вызов BIOS
    mov ah, 48h
    mov si, drive_params
    int 13h
    jc .not_usb

    ; Флаг съёмности
    test byte [drive_params + 0x12], 1
    jz .not_usb

    ; исключение флоппи (DL < 0x80)
    cmp dl, 0x80
    jb .not_usb

    jmp .done

.not_usb:
    mov [if_live_usb], 0
    pop es
    pop ds
    popa
    ret

.done:
    mov [if_live_usb], 1
    pop es
    pop ds
    popa
    ret

get_mem_simple:
    test dword [multiboot_info], 1
    jz .no_info
    
    mov eax, [multiboot_info + 8]
    add eax, 1024
	ret
	
.no_info_mem:
	xor eax, eax
	ret
