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
extern read_sector_lba48
extern write_sector_lba48
extern load_node
extern color
extern print_dec32
extern edit_file
extern ctrl_flag

extern cluster_buffer

extern fat_init
extern fat_flush
extern tafas_init

extern cluster_high
extern cluster_low

extern run_program
extern setup_idt

extern tafas_lookup
extern tafas_read
extern fat_get
extern read_cluster
extern size

extern find_free
extern edit_file
extern flags

extern cursor_pos
extern cursor_init

extern shift_flag

global scancode_to_ascii_shift

global var_type_out
global keyboard_input
global read_point    ; указатель на читаемый
global rename_point  ; указатель на переименовываемый
global new_name      ; новое имя
global copy_point    ; на копируемый
global paste_point   ; на место вставки
global delete_point  ; на удаляемый
global now_point     ; указатель

global name
global ext
global rig
global oper_directory_1 ; директория операции 1
global oper_directory_2 ; директория операции 2

global get_mem_simple

global boot_part_start
global tafas_part_start

global open_file_fd
global read_file_fd
global close_file_fd

global now_directory
global fs_superblock

global scancode_to_ascii

VIDEO_MEM equ 0xB8000
MOUNT_MAX equ 8 ; максимум подключаемых дисков

RM_CODE_SEL equ 0x18

struc mount_entry
    .present    resb 1     ; 1 = запись валидна
    .drive      resb 1     ; BIOS DL (0x80, 0x81, ...)
    .fs_type    resb 1     ; FS_FAT32 / FS_TAFAS / ...
    ._pad       resb 1     ; выравнивание
    .part_lba   resd 1     ; LBA начала раздела (0 = весь диск)
    .mp_len     resb 1     ; длина точки монтирования
    .mp         resb 63    ; "/", "/mnt/usb0", ...
    .super      resb 512   ; кэш суперблока/BPB
endstruc

struc DIR_ENTRY
    .name:          resb 8      ; имя
    .ext:           resb 3      ; расширение
    .attr:          resb 1      ; атрибуты: бит 0 – только чтение (0x01) бит 1 – скрытый (0x02) бит 2 – системный (0x04) бит 3 – метка тома (0x08)
                                ; бит 4 – подкаталог (0x10) бит 5 – архивный (0x20) бит 6– исполняемый (0x40), бит 7 – зарезервирован
    .nt_reserved:   resb 1      ; зарезервировано (обычно 0)
    .create_tenths: resb 1      ; сотни мс при создании
    .create_time:   resw 1      ; время создания (упакованное)
    .create_date:   resw 1      ; дата создания (упакованная)
    .access_date:   resw 1      ; дата последнего доступа
    .cluster_high:  resw 1      ; старшие 16 бит номера кластера
    .mod_time:      resw 1      ; время модификации
    .mod_date:      resw 1      ; дата модификации
    .cluster_low:   resw 1      ; младшие 16 бит номера кластера
    .file_size:     resd 1      ; размер файла в байтах
endstruc

mount_entry_size equ 584

;   для pm_to_rm и rm_to_pm
;   0x1000..0x10FF  16-битный код (копируется при вызове)
;   0x1100..0x111F  результат INT 13h (drive_parameters)
;   0x1120          BIOS drive number
;   0x1121          CF от INT 13h
;   0x1122          AH от INT 13h
;   0x1130          far-return pointer {offset32,selector16}
;   0x1136          сохранённый DS
;   0x2000          вершина real-mode стека (растёт вниз)

RM_DRIVE_ADDR equ 0x1120
RM_CF_ADDR equ 0x1121
RM_AH_ADDR equ 0x1122
RM_RETURN_PTR equ 0x1130
RM_SAVE_DS equ 0x1136
RM_STACK_TOP equ 0x2000

RM_CODE_PHYS equ 0x1000
RM_GDTR_PHYS equ 0x1100
RM_CALLBACK equ 0x1140

; Селекторы в GDT
RM16_CODE_SEL equ 0x18
RM16_DATA_SEL equ 0x20

RM_DRIVE equ 0x1200    ; 1 байт: номер BIOS-диска
RM_PARAMS equ 0x1204    ; 26 байт: буфер INT 13h AH=48h
RM_CF equ 0x1220    ; 1 байт: CF
RM_AH equ 0x1221    ; 1 байт: AH
RM_CALLBACK2 equ 0x1300    ; куда сам callback

pm_saved_eflags dd 0      ; Сохранение флагов EFLAGS
PM_CODE_SEL equ 0x08      ; Селектор кода Protected Mode (соответствует GDT entry 1)
PM_DATA_SEL equ 0x10

FD_MAX equ 32

RM16_CODE_SEL equ 0x18

section .data
	var_type_out dd 0
	keyboard_input db 0
	len_buffer db 0
		
	scancode_to_ascii:
		db 0,0,'1','2','3','4','5','6','7','8','9','0','-','=',0,0
		db 'q','w','e','r','t','y','u','i','o','p','[',']',0,0,'a','s'
		db 'd','f','g','h','j','k','l',';',"'",0,0,0,'z','x','c','v'
		db 'b','n','m',',','.','/',0,0,0,' '
	
	scancode_to_ascii_shift:
		db 0,0,'!','@','#','$','%','^','&','*','(',')','_','+',0,0
		db 'Q','W','E','R','T','Y','U','I','O','P','{','}',0,0,'A','S'
		db 'D','F','G','H','J','K','L',':','"','~',0,'|','Z','X','C','V'
		db 'B','N','M','<','>','?',0,0,0,' '
		
	open_str    db 'open ',0
	perm_str    db 'perm ',0
	path_str    db 'path',0
	poweroff_str db 'poweroff',0
	copy_str    db 'copy ',0
	clear_str   db 'clear',0
	new_str     db 'new ',0
	newdir_str  db 'newdir ',0
	delete_str  db 'delete ',0
	go_str      db 'go ',0
	info_str    db 'info',0
	help_str    db 'help',0
	rename_str  db 'rename ',0
	move_str    db 'move ',0
	listdisk_str db 'listdisk',0
	execute_str db 'execute ',0
	color_str db 'color ',0
	deamon_on_tafas_str db 'deamon-tafas-on',0
	deamon_off_tafas_str db 'deamon-tafas-off',0
	
    pm1a_port dw 0          ; порт PM1a_CNT
    pm1b_port dw 0          ; порт PM1b_CNT
    slp_typa  db 0          ; значение SLP_TYPa из FADT
    slp_typb  db 0          ; значение SLP_TYPb из FADT
    
    if_live_usb db 0
    drive_params:
    db 0x1A
    times 25 db 0    ; размер буфера для INT 13h AH=48h
    
    buffer_size_disk times 30 db 0
    name times 2 dd 0
    ext times 3 db 0
    
    multiboot_info dd 1
    
    rig db 0
    
    fs_type db 2 ; 0 - fat32; 1 - tafas; 2 - неизвестная
    
	active_mount dd 0
	
	cusb_saved_cr0   dd 0
    cusb_saved_gdtr  times 6 db 0
    cusb_saved_idtr  times 6 db 0
    cusb_saved_esp   dd 0
    idtr_real        times 6 db 0
    
	pm_ivt_desc times 6 db 0
	
    boot_part_start  dd 0
    tafas_part_start dd 0


	read_remain  dd 0
	read_buf     dd 0
	read_start   dd 0
	read_fd_off  dd 0
	
	pm_saved_esp dd 0
	pm_saved_gdtr times 6 db 0
	pm_saved_idtr times 6 db 0

	; GDT для RM↔PM перехода
	rm_gdt:
		dq 0                                    ; null
		dq 0x00CF9A000000FFFF                   ; 0x08: 32-bit code
		dq 0x00CF92000000FFFF                   ; 0x10: 32-bit data
		dq 0x00009A000000FFFF                   ; 0x18: 16-bit code (D=0)
		dq 0x000092000000FFFF                   ; 0x20: 16-bit data
	rm_gdt_end:

section .bss
	search_guid resb 16
	fs_superblock resb 512
	mount_table resb MOUNT_MAX * mount_entry_size
	
	now_directory resb 256
    oper_directory_1 resb 256
    oper_directory_2 resb 256
    
	temp_stack resb 4096
    temp_stack_top resd 1
    big_stack_top resd 1
    
    fd_table resb FD_MAX * 8

section .text
	global _start
	
_start:
	jmp kernel_init

kernel_init:
	; настройка стека
    mov esp, temp_stack + 4096
    mov [multiboot_info], ebx

    call setup_big_stack
    mov esp, [big_stack_top]
	
	call find_partitions
	call check_usb
    call acpi_init
    call setup_idt
    sti

	mov edi, VIDEO_MEM    
	mov byte [color], 0x07
	mov dword [var_type_out], 12
    call output
    call clear
    mov dword [cursor_pos], VIDEO_MEM
    mov byte [cursor_init], 0
    	mov dword [var_type_out], 44
	call output
	mov dword [var_type_out], 45
	call output
	mov dword [var_type_out], 34
	call output
	mov dword [var_type_out], 1
    call output
	mov dword [var_type_out], 12
    call output
    mov dword [var_type_out], 0
    
    call check_file_system

    mov [now_directory], '/'
    mov byte [now_directory+1], 0
    
    cmp byte [fs_type], 0
    je .fs_fat32
    cmp byte [fs_type], 1
    je .fs_tafas
    ; неизвестно
    mov dword [var_type_out], 6
    call output
    
    jmp kernel

.fs_fat32:
    jmp kernel

.fs_tafas:
    call tafas_init
    jmp kernel
    
check_file_system:
    pusha
    push ds
    push es

    ; FAT32
    mov eax, [boot_part_start]
    test eax, eax
    jz .cfs_try_tafas

    mov [cluster_low], eax
    mov dword [cluster_high], 0
    mov edi, fs_superblock
    call read_sector_lba48

    cmp word [fs_superblock + 510], 0xAA55
    jne .cfs_try_tafas
    cmp dword [fs_superblock + 0x52], 'FAT3'
    jne .cfs_try_tafas
    cmp dword [fs_superblock + 0x56], '2   '
    jne .cfs_try_tafas

    call fat_init

.cfs_try_tafas:
    mov eax, [tafas_part_start]
    test eax, eax
    jz .cfs_only_fat32

    mov [cluster_low], eax
    mov dword [cluster_high], 0
    mov edi, fs_superblock
    call read_sector_lba48

    cmp dword [fs_superblock + 0], 'TAFA'
    jne .cfs_only_fat32
    cmp byte  [fs_superblock + 4], 'S'
    jne .cfs_only_fat32

    mov byte [fs_type], 1             ; TAFAS — основная
    jmp .cfs_done

.cfs_only_fat32:
    ; TAFAS нет — на FAT32
    cmp byte [fs_type], 2             ; 2 = не найден (по умолчанию)
    jne .cfs_done                     ; fat_init уже сработал. fs_type=0 не факт
    
    ; проверить FAT32
    mov eax, [boot_part_start]
    test eax, eax
    jz .cfs_unknown
    mov byte [fs_type], 0             ; FAT32 основная
    jmp .cfs_done

.cfs_unknown:
    mov byte [fs_type], 2
    mov dword [var_type_out], 72
    call output
    pop es
    pop ds
    popa
    
    mov ecx, 1000000
    
.loop_err_poff:
    dec ecx
    jnz .loop_err_poff
    call poweroff
    ret
    
.cfs_done:
    pop es
    pop ds
    popa
    ret
    
kernel:
    cmp byte [keyboard_input], 0
    
    jne .kb_ready
    hlt
    jmp kernel
    
.kb_ready:
    call .input
    jmp kernel

; получить указатель на текущую запись
.get_active_mount:
	; mov [active_mount], 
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
    call check_file_system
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
    movzx eax, byte [keyboard_input]
    test al, 0x80                 ; отпускание
    jnz .clear_and_ret
    cmp al, 0x39
    ja  .clear_and_ret            ; выше Space

    mov ebx, eax                  ; EBX = scancode

    ; непечатные
    cmp bl, 0x1C                  ; Enter
    je  .enter
    cmp bl, 0x0E                  ; Backspace
    je  .backspace

    ; обычные
    movzx eax, byte [scancode_to_ascii + ebx]
    test al, al
    jz  .clear_and_ret            ; непечатный

    movzx ebx, byte [len_buffer]
    mov [buffer_input + ebx], al
    inc byte [len_buffer]
    ; fallthrough в .clear_and_ret

    call print_char               ; EDI = курсор, AL = символ
    
.clear_and_ret:
    mov byte [keyboard_input], 0
    ret

.enter:
    mov dword [var_type_out], 107 
    call output
    
    movzx eax, byte [len_buffer]
    mov byte [buffer_input + eax], 0
    
    cmp eax, 0
    je .print_prompt_only

    call .command_proc
    
.print_prompt_only:
    mov byte [len_buffer], 0
    mov byte [buffer_input], 0

    mov dword [var_type_out], 12  ; msg_prompt
    call output
    
    jmp .clear_and_ret

.backspace:
    cmp byte [len_buffer], 0
    je  .clear_and_ret
    dec byte [len_buffer]
    movzx eax, byte [len_buffer]
    mov byte [buffer_input + eax], 0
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
	je .d_compose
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
	cmp byte [buffer_input], 101 ; e
	je .execute_compose
	cmp byte [buffer_input], 108 ; l
	je .listdisk_compose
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
    je .co_compose
    cmp byte [buffer_input + 1], 'l'
    je .clear_compose
    jmp .unknown_command

.co_compose:
    cmp byte [buffer_input + 2], 'p'
    je .copy_compose
    cmp byte [buffer_input + 2], 'l'
    je .color_compose
    jmp .unknown_command

.n_compose:
    cmp byte [buffer_input + 3], 'd'
    je .newdir_compose
    cmp byte [buffer_input + 3], ' '
    je .new_compose
    jmp .unknown_command
	
.d_compose:
    cmp byte [buffer_input + 2], 'l'
    je .delete_compose
    cmp byte [buffer_input + 2], 'a'
    je .deamon_compose
    jmp .unknown_command
    
.deamon_compose:
    mov esi, buffer_input
    mov edi, deamon_on_tafas_str
    mov ecx, 15
    repe cmpsb
    je .deamon_tafas_on

    mov esi, buffer_input
    mov edi, deamon_off_tafas_str
    mov ecx, 16
    repe cmpsb
    je .deamon_tafas_off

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

.color_compose:
    push esi
    push edi
    push ecx
    mov esi, buffer_input
    mov edi, color_str
    mov ecx, 6
    repe cmpsb
    pop ecx
    pop edi
    pop esi
    je .color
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
    je poweroff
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
    je clear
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
    
.execute_compose:
    push esi
    push edi
    push ecx
    mov esi, buffer_input
    mov edi, execute_str
    mov ecx, 8
    repe cmpsb
    pop ecx
    pop edi
    pop esi
    je .execute
    jmp .unknown_command
    
.open:
    mov edx, 1
    call .take_inp
    call give_cluster
    test eax, eax
    jnz .open_edit
    mov dword [var_type_out], 4   ; файл не найден
    call output
    ret

.open_edit:
    call edit_file
    call clear
    ret
    
.perm:
	mov edx, 2
	call .take_inp
	call give_cluster
	call change_perm
	ret
    
.color:
	mov edx, 1
	call .take_inp
	mov dl, [oper_directory_1]
	sub dl, 87
	test dl, dl
	js .n
	mov byte [color], dl
	ret

.n:
	add dl, 38
	mov byte [color], dl
	ret
	
.path:
	mov esi, now_directory
	mov edi, oper_directory_1
	mov ecx, 64
	rep movsd
    ret
    
.copy:
	mov edx, 2
	call .take_inp
	call give_cluster
	call copy
	ret
    
.execute:
	mov edx, 1
	call .take_inp
	call give_cluster
	call x_file_run
	ret
	
.new:
    mov edx, 1
    mov dword [size], 0
    call .take_inp
    
    cmp byte [oper_directory_1], 0
    je .clear_and_ret
    
    call create_file
    ret

.newdir:
    mov edx, 1
    mov dword [size], 0
    call .take_inp
    cmp byte [oper_directory_1], 0
    je .clear_and_ret

    call create_dir
    ret

.already_exists:
    mov dword [var_type_out], 9
    call output
    mov dword [var_type_out], 0
    ret
    
.delete:
	mov edx, 1
	mov ebx, esp
	call .take_inp
	call give_cluster
	mov ebx, eax
	call delete
	ret
    
.go:
    mov esi, oper_directory_1        ; путь из аргумента
    call find_mount_for_path

    cmp eax, 0xFFFFFFFF
    je .go_no_mount                  ; путь не принадлежит ни одному диску

    cmp eax, [active_mount]
    je .go_same_disk                 ; уже на нём

    mov ecx, eax
    ; call set_active_mount            ; переключиться TODO
    test eax, eax
    jz .go_no_mount

.go_same_disk:
    add esi, edx                     ; отрезать префикс mp
    mov eax, esi
    call dir_to_adress               ; резолвить остаток от корня активного диска

   test eax, eax
    jz .go_no_mount

    test byte [eax + DIR_ENTRY.attr], 0x10
    jz .go_not_dir

    ; сохранить полный путь (с префиксом) в now_directory
    mov esi, oper_directory_1
    mov edi, now_directory
    mov ecx, 64
    rep movsd

    ret
    
.go_not_dir:
    mov dword [var_type_out], 8     ; "не папка"
    call output
    jmp .clear_and_ret

.go_no_mount:
    mov dword [var_type_out], 83
    call output
    jmp .clear_and_ret
    
.info:
	mov esi, now_directory
	mov edi, oper_directory_1
	mov ecx, 256
	shr ecx, 2
	rep movsd
    call read_dir
    ret
    
.help:
	mov dword [var_type_out], 2
    	call output
	jmp .clear_and_ret
	
.deamon_tafas_on:
	or byte [flags], 0x08
	ret
	
.deamon_tafas_off:
	and byte [flags], ~0x08
	ret
	
; oper_directory_1 = старое имя, oper_directory_2 = новое
.rename:
	mov edx, 2
	call .take_inp
	call rename
	ret
    
.move:
    call .copy
    test eax, eax
    jnz .move_fail
    call .delete
    ret
    
.move_fail:
    mov dword [var_type_out], 62   ; msg_move_error_dest
    call output
    ret
    
.listdisk:
	mov dword [var_type_out], 73
    	call output
	mov byte [keyboard_input], 0
	mov ebx, 0
	call .size_disk
	ret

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
    jmp .read_next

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
    add esp, 4
	mov dword [var_type_out], 7
    	call output
	jmp .clear_and_ret

.size_disk:
	cmp ebx, 8
	jae .done_disk
	mov eax, ebx
	add eax, 0x80
	mov [RM_DRIVE], al
	push edi
	cld
	
	mov esi, size_disk_callback
	mov edi, RM_CALLBACK2
	mov ecx, size_disk_callback_end - size_disk_callback
	rep movsb
	
	pop edi
	
	mov esi, RM_CALLBACK2
	
	push edi
	call pm_to_rm
	pop edi
	
	cmp byte [RM_CF], 0
	jne .done_disk
	mov eax, '0'
	add eax, ebx
	call print_char
	
	mov eax, ' '
	call print_char
	mov eax, [RM_PARAMS + 14]     ; LBA lo
	shr eax, 11                   ; LBA*512/1048576 = МБ
	call print_dec32
	
	mov eax, 'M'
	call print_char
	mov eax, 'B'
	call print_char
	mov eax, 10
	call print_char
	inc ebx
	jmp .size_disk

.done_disk:
	ret

.error_disk_info:
    mov dword [var_type_out], 75
    call output
    jmp .clear_and_ret

; callback для получения размера диска (INT 13h AH=48h)
bits 16
size_disk_callback:
    push ds
    push es
    pusha
    
    xor ax, ax
    mov ds, ax
    mov ax, RM_PARAMS / 16
    mov es, ax
    mov di, RM_PARAMS & 0xF       ; = 4
    mov word [es:di], 26          ; размер буфера
    
    mov dl, [RM_DRIVE]            ; номер диска
    mov ah, 0x48
    mov si, di
    int 0x13
    
    mov byte [RM_CF], 0
    jnc .no_cf_size
    mov byte [RM_CF], 1
    
.no_cf_size:
    mov [RM_AH], ah
    
    popa
    pop es
    pop ds
    ret
    
size_disk_callback_end:
bits 32
	
; FS
.read_file_k:
	call read_file
	ret

.create_file_k:
	mov dword [size], 0
	call create_file
	ret

.create_dir_k:
	add byte [rig], 0x10
	call create_dir
	mov byte [rig], 0
	ret
	
.deamon_work:
	call deamon
	ret
	
clear:
    push eax
    push edx
    push ecx
    
    mov edi, VIDEO_MEM
    mov ecx, 25 * 80
    
	movzx eax, byte [color]
	shl eax, 8
	or eax, 0x20          ; одна ячейка: attr:char
	mov edx, eax
	shl eax, 16
	or eax, edx           ; две одинаковые ячейки для rep stosd
	shr ecx, 1
	rep stosd

    mov edi, VIDEO_MEM        ; курсор обратно в начало
    
    pop ecx
    pop edx
    pop eax
    ret
    
acpi_init:
    pushad

    ; Поиск RSDP
    mov esi, 0x000E0000
    mov ecx, 0x20000 / 16
    
.search_rsdp:
    ; первые 4 байта
    cmp dword [esi], 'RSD '
    jne .check_lower
    ; следующие 4 байта
    cmp dword [esi + 4], 'PTR '
    je .found_rsdp

.check_lower:
    cmp dword [esi], 'Rsd '
    jne .not_found
    cmp dword [esi + 4], 'ptr '
    je .found_rsdp

.not_found:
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
    pushad
    mov byte [if_live_usb], 0

    ; есть ли boot_device в MBI
	mov ebx, [multiboot_info]
	test dword [ebx], 1 << 1
    jz .done
    mov al, [ebx + 12]
    test al, 0x80                 ; должен быть 0x80+
    jz .done
    mov [RM_DRIVE], al

    ; callback в нижнюю память
    cld
    mov esi, int13_callback
    mov edi, RM_CALLBACK2
    mov ecx, int13_callback_end - int13_callback
    rep movsb

    ; в rm и ждать, пока callback не вернётся через rm_to_pm
    mov esi, RM_CALLBACK2
    call pm_to_rm
    cli

    ; возврат в pm
    cmp byte [RM_CF], 0
    jne .done                     ; INT 13h вернул ошибку

    test byte [RM_PARAMS + 2], 0x04
    jz .done

    mov byte [if_live_usb], 1

.done:
    popad
    ret

; 16-битный callback: INT 13h AH=48h
bits 16
int13_callback:
    push ds
    push es
    pusha

    xor ax, ax
    mov ds, ax

    mov ax, RM_PARAMS / 16
    mov es, ax
    mov di, RM_PARAMS & 0xF       ; = 4
    mov word [es:di], 26

    mov dl, [RM_DRIVE]
    mov ah, 0x48
    mov si, di
    int 0x13

    mov byte [RM_CF], 0
    jnc .no_cf
    mov byte [RM_CF], 1
    
.no_cf:
    mov [RM_AH], ah

    popa
    pop es
    pop ds
    ret
    
int13_callback_end:
bits 32

get_mem_simple:
	mov ebx, [multiboot_info]
    test dword [ebx], 1
    jz .no_info_mem
    
    mov eax, [ebx + 8]
    add eax, 1024
	ret
	
.no_info_mem:
	xor eax, eax
	ret
	
; вход:  esi = путь ("/..." , 0-терминатор)
; выход: eax = индекс слота (0..MOUNT_MAX-1) или 0xFFFFFFFF
;        edx = длина совпавшего mp (сколько байт пропустить в esi)
find_mount_for_path:
    push ebx
    push ecx
    push edi
    push ebp

    mov ebp, 0xFFFFFFFF
    xor edx, edx

    xor ecx, ecx
    
.loop:
    cmp ecx, MOUNT_MAX
    jge .done

    mov ebx, ecx
    imul ebx, mount_entry_size
    add ebx, mount_table

    cmp byte [ebx + mount_entry.present], 0
    je .next

    movzx edi, byte [ebx + mount_entry.mp_len]
    test edi, edi
    jz .next
    cmp edi, edx
    jbe .next

    push ecx
    push esi
    lea edi, [ebx + mount_entry.mp]
    movzx ecx, byte [ebx + mount_entry.mp_len]
    
.cmp_loop:
    mov al, [esi]
    cmp al, [edi]
    jne .cmp_fail
    inc esi
    inc edi
    dec ecx
    jnz .cmp_loop

    mov al, [esi]
    test al, al
    jz .prefix_ok
    cmp al, '/'
    jne .cmp_fail

.prefix_ok:
    pop esi
    pop ecx
    mov ebp, ecx
    movzx edx, byte [ebx + mount_entry.mp_len]
    jmp .next

.cmp_fail:
    pop esi
    pop ecx

.next:
    inc ecx
    jmp .loop

.done:
    mov eax, ebp
    pop ebp
    pop edi
    pop ecx
    pop ebx
    ret
    
; eax - указатель на начало файла
x_file_run:
	cmp [fs_type], 1
	je .tafas_x_cmp
	cmp [fs_type], 0
	je .fat32_x_cmp
	
	mov dword [var_type_out], 40
    call output
    mov byte [keyboard_input], 0
    ret
	
.tafas_x_cmp:
	; установить zf в позицию  флага "исполняемый" на данном файле
	; jz .ret_c
	call load_node
	mov eax, edi
	jmp .run
	
.fat32_x_cmp:
	mov ebx, [eax + 11]
	and ebx, 0x40
	jz .ret_c
	add eax, 32
	jmp .run

.ret_c:
	ret

; eax - адрес выполняемой программы
.run:
    call run_program
    ret

pm_to_rm:
    mov [pm_saved_esp], esp
    pushfd
    cli
    pop dword [pm_saved_eflags]
    sgdt [pm_saved_gdtr]
    sidt [pm_saved_idtr]
    
    mov [RM_CALLBACK], si ; адрес callback
    
    cld
    ; RM-GDT в нижнюю память
    mov esi, rm_gdt
    mov edi, RM_GDTR_PHYS + 6
    mov ecx, rm_gdt_end - rm_gdt
    rep movsb
    
    ; GDTR для Real Mode
    mov word  [RM_GDTR_PHYS], rm_gdt_end - rm_gdt - 1
    mov dword [RM_GDTR_PHYS + 2], RM_GDTR_PHYS + 6
    
    lgdt [RM_GDTR_PHYS]
    
    ; код реального режима в нижнюю память
    mov esi, rm_blob
    mov edi, RM_CODE_PHYS
    mov ecx, rm_blob_end - rm_blob
    rep movsb
    
    ; IDT для Real Mode
    mov word  [pm_ivt_desc], 0x03FF
    mov dword [pm_ivt_desc + 2], 0
    lidt [pm_ivt_desc]
    
    ; Дальний прыжок в 16-битный код
    jmp RM16_CODE_SEL:RM_CODE_PHYS

bits 16
rm_blob:
pm16_entry:
    mov ax, RM16_DATA_SEL
    mov ds, ax
    mov es, ax
    mov fs, ax
    mov gs, ax
    mov ss, ax
    
    ;отключение защищенного режима
    mov eax, cr0
    and eax, ~1
    mov cr0, eax
    
    ; Прыжок на очистку сегментов и callback
    jmp 0x0000:(RM_CODE_PHYS + (rm_stub - rm_blob))

rm_stub:
    xor ax, ax
    mov ds, ax
    mov es, ax
    mov fs, ax
    mov gs, ax
    mov ss, ax
    mov sp, RM_STACK_TOP
    sti
    
    call word [RM_CALLBACK]
    
    cli
    ; Возврат в Protected Mode
    jmp rm_to_pm

rm_to_pm:
    lgdt [RM_GDTR_PHYS]       ; настоящий GDT
    
    mov eax, cr0
    or eax, 1
    mov cr0, eax              ; Вкл PM
    
    jmp PM_CODE_SEL:(RM_CODE_PHYS + (pm_resume - rm_blob))

bits 32
pm_resume:
    mov ax, PM_DATA_SEL
    mov ds, ax
    mov es, ax
    mov fs, ax
    mov gs, ax
    mov ss, ax
    
    lidt [pm_saved_idtr]
    mov esp, [pm_saved_esp]
    push dword [pm_saved_eflags]
    popfd
    ret

rm_blob_end:
bits 32

; -> [big_stack_top] = 0.75 * top_of_available_RAM (выровнено вниз на 16)
setup_big_stack:
    pushad

    mov ebx, [multiboot_info]

    ; mmap (бит 6)
    test dword [ebx], (1 << 6)
    jz .fallback_mem_upper

    mov esi, [ebx + 48]              ; mmap_addr
    mov ecx, [ebx + 44]              ; mmap_length
    xor edx, edx                     ; edx = максимальный конец available-региона

.parse:
    test ecx, ecx
    jz .have_top

    mov eax, [esi]                   ; size записи
    cmp dword [esi + 20], 1          ; type == available?
    jne .next

    ; end = base + length (64-бит, но хватит младших 32 при отсутствии >4G)
    mov edi, [esi + 12]              ; length.lo
    add edi, [esi + 4]               ; + base.lo
    mov ebp, [esi + 16]              ; length.hi
    adc ebp, [esi + 8]               ; + base.hi
    test ebp, ebp
    jnz .next                        ; регион выше 4 ГБ

    cmp edi, edx
    jbe .next
    mov edx, edi                     ; edx = max(end)

.next:
    add esi, eax
    add esi, 4
    sub ecx, eax
    sub ecx, 4
    jmp .parse

.have_top:
    test edx, edx
    jz .fallback_mem_upper
    mov eax, edx
    jmp .compute_3_4

.fallback_mem_upper:
    ; mem_upper — КБ от 1 МБ
    test dword [ebx], 1
    jz .no_ram
    mov eax, [ebx + 8]               ; KB
    shl eax, 10                      ; -> байты
    add eax, 0x100000                ; + 1 МБ

.compute_3_4:
    ; eax = top RAM; big_top = eax - eax/4 = 3/4*eax (без переполнения)
    mov ecx, eax
    shr ecx, 2
    sub eax, ecx

    ; выровнять вниз на 16 (для SSE/AAPCS)
    and eax, ~0xF

    ; не дать стеку упасть ниже 4 мб
    cmp eax, 0x400000
    jae .store
    mov eax, 0x400000
    
.store:
    mov [big_stack_top], eax
    popad
    ret

.no_ram:
    mov dword [big_stack_top], 0x400000   ; минимум 4 МБ
    popad
    ret
    
find_partitions:
    pushad
    push es

    ; MBR
    mov dword [cluster_low], 0
    mov dword [cluster_high], 0
    mov edi, fs_superblock
    call read_sector_lba48

    cmp word [fs_superblock + 510], 0xAA55
    jne .done

    ; 4 записи partition table по 16 байт с offset 446
    mov esi, fs_superblock + 446
    mov ecx, 4
    
.scan:
    mov al, [esi + 4]                 ; тип
    cmp al, 0x0B                      ; FAT32 CHS
    je .fat32
    cmp al, 0x0C                      ; FAT32 LBA
    je .fat32
    cmp al, 0xAA                      ; TAFAS
    je .tafas
    jmp .next
    
.fat32:
    mov eax, [esi + 8]                ; LBA_start
    mov [boot_part_start], eax
    jmp .next
    
.tafas:
    mov eax, [esi + 8]
    mov [tafas_part_start], eax
    
.next:
    add esi, 16
    loop .scan

.done:
    pop es
    popad
    ret
    
open_file_fd:
    push ebx
    push ecx
    push edx

    cmp byte [fs_type], 1
    je .tafas
    cmp byte [fs_type], 0
    je .fat32
    mov eax, -38                ; ENOSYS
    jmp .done

.tafas:
    mov esi, eax
    call tafas_lookup
    test eax, eax
    jz .fail
    mov edx, eax
    jmp .alloc_slot

.fat32:
    call dir_to_adress
    test eax, eax
    jz .fail
    mov edx, eax

.alloc_slot:
    mov ecx, 3
    
.find:
    cmp ecx, FD_MAX
    jge .too_many
    mov ebx, ecx
    shl ebx, 3
    cmp dword [fd_table + ebx], 0
    je .found
    inc ecx
    jmp .find
    
.found:
    mov [fd_table + ebx], edx
    mov dword [fd_table + ebx + 4], 0
    mov eax, ecx
    jmp .done
    
.too_many:
    mov eax, -24
    jmp .done
    
.fail:
    mov eax, -2
    
.done:
    pop edx
    pop ecx
    pop ebx
    ret

; eax = fd
close_file_fd:
    cmp eax, 3
    jl .bad
    cmp eax, FD_MAX
    jge .bad
    mov ebx, eax
    shl ebx, 3
    mov dword [fd_table + ebx], 0
    mov dword [fd_table + ebx + 4], 0
    xor eax, eax
    ret
    
.bad:
    mov eax, -9
    ret

; eax = fd, ecx = buf, edx = count -> eax = прочитано (или -errno)
read_file_fd:
    push ebx
    push esi
    push edi
    push ebp
    
    cmp byte [fs_type], 1
    je .tafas_path
    cmp byte [fs_type], 0
    je .fat32_path
    mov eax, -38
    jmp .pop_ret

.tafas_path:
    cmp eax, 3
    jl .ebadf
    cmp eax, FD_MAX
    jge .ebadf
    mov ebx, eax
    shl ebx, 3
    mov eax, [fd_table + ebx]
    test eax, eax
    jz .ebadf
    push ebx
    mov esi, [fd_table + ebx + 4]
    push ecx
    push edx
    call tafas_read
    pop edx
    pop ecx
    pop ebx
    test eax, eax
    jle .pop_ret
    add [fd_table + ebx + 4], eax
    jmp .pop_ret

.fat32_path:
    cmp eax, 3
    jl .ebadf
    cmp eax, FD_MAX
    jge .ebadf

    mov ebx, eax
    shl ebx, 3
    mov esi, [fd_table + ebx]
    test esi, esi
    jz .ebadf

    mov ebp, [fd_table + ebx + 4]      ; offset
    mov [read_fd_off], ebx
    mov [read_buf], ecx
    mov [read_start], ecx

    ; remain = min(file_size - offset, count)
    mov eax, [esi + 28]
    sub eax, ebp
    jbe .done0
    cmp eax, edx
    jbe .sz_ok
    mov eax, edx
    
.sz_ok:
    mov [read_remain], eax

    ; стартовый кластер (смещения: 20 = high, 26 = low)
    movzx eax, word [esi + 20]
    shl eax, 16
    movzx ecx, word [esi + 26]
    or eax, ecx
    test eax, eax
    jz .done0

    ; пропуск целых кластеров
    
.skip_loop:
    cmp ebp, 4096
    jb .at_offset
    push eax
    mov ecx, eax
    call fat_get
    mov ecx, eax
    pop eax
    cmp ecx, 0x0FFFFFF8
    jae .done0
    mov eax, ecx
    sub ebp, 4096
    jmp .skip_loop

.at_offset:
    ; eax = cluster, ebp = offset внутри кластера (0..4095)
    
.read_loop:
    push eax
    mov ecx, eax
    call read_cluster
    pop eax

    mov ecx, [read_remain]
    test ecx, ecx
    jz .done1

    mov edx, 4096
    sub edx, ebp
    cmp ecx, edx
    jbe .use_remain
    mov ecx, edx
    
.use_remain:
    mov esi, cluster_buffer
    add esi, ebp
    mov edi, [read_buf]
    
.copy:
    test ecx, ecx
    jz .next_chunk
    mov dl, [esi]
    mov [edi], dl
    inc esi
    inc edi
    inc dword [read_buf]
    dec ecx
    dec dword [read_remain]
    jmp .copy

.next_chunk:
    xor ebp, ebp
    cmp dword [read_remain], 0
    je .done1
    push eax
    mov ecx, eax
    call fat_get
    pop ecx
    cmp eax, 0x0FFFFFF8
    jae .done1
    jmp .read_loop

.done1:
    mov eax, [read_buf]
    sub eax, [read_start]
    mov ebx, [read_fd_off]
    add [fd_table + ebx + 4], eax      ; сдвиг offset
    pop ebp
    pop edi
    pop esi
    pop ebx
    ret
    
.done0:
    xor eax, eax
    pop ebp
    pop edi
    pop esi
    pop ebx
    ret
    
.pop_ret:
    pop ebp
    pop edi
    pop esi
    pop ebx
    ret
    
.ebadf:
    mov eax, -9
    pop ebp
    pop edi
    pop esi
    pop ebx
    ret

poweroff:
	call deamon
    cli                     ; запретить прерывания

    ; PM1a_CN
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

