struc BPB_FAT32
    .JumpBoot:          resb 3      ; 0xEB 0xXX 0x90
    .OEMName:           resb 8      ; "MSWIN4.1" и т.п.
    .BytesPerSec:       resw 1      ; 11 – байт на сектор (обычно 512)
    .SecPerClus:        resb 1      ; 13 – секторов на кластер (обычно 8)
    .ReservedSecCnt:    resw 1      ; 14 – зарезервировано (обычно 32)
    .NumFATs:           resb 1      ; 16 – число копий FAT (обычно 2)
    .RootEntCnt:        resw 1      ; 17 – для FAT32 = 0
    .TotSec16:          resw 1      ; 19 – 0, если размер > 65535
    .Media:             resb 1      ; 21 – тип носителя (0xF8 для HDD)
    .FATSz16:           resw 1      ; 22 – для FAT32 = 0
    .SecPerTrk:         resw 1      ; 24 – секторов на дорожку
    .NumHeads:          resw 1      ; 26 – число головок
    .HiddSec:           resd 1      ; 28 – скрытые сектора
    .TotSec32:          resd 1      ; 32 – общее число секторов
    .FATSz32:           resd 1      ; 36 – размер FAT в секторах
    .ExtFlags:          resw 1      ; 40 – флаги (бит 7 – зеркалирование)
    .FSVer:             resw 1      ; 42 – версия (0)
    .RootClus:          resd 1      ; 44 – номер корневого кластера (важно!)
    .FSInfo:            resw 1      ; 48 – сектор FSInfo (обычно 1)
    .BkBootSec:         resw 1      ; 50 – резервный загрузочный сектор
    .Reserved:          resb 12     ; 52 – зарезервировано
    .DriveNum:          resb 1      ; 64 – номер диска (0x80)
    .Reserved1:         resb 1      ; 65 – зарезервировано
    .BootSig:           resb 1      ; 66 – сигнатура расширенной загрузки (0x29)
    .VolID:             resd 1      ; 67 – серийный номер
    .VolLab:            resb 11     ; 71 – метка тома
    .FilSysType:        resb 8      ; 82 – "FAT32   "
    .BootCode:          resb 420    ; 90 – код загрузчика
    .BootSignature:     resw 1      ; 510 – 0xAA55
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

global read_file
global create_file
global create_dir
global size
global change_perm
global copy
global delete
global change_file
global dir_to_adress
global buffer_name_dir
global give_cluster

global fat_init
global fat_flush
global fat_put

global read_cluster
global fat_get
global cluster_buffer
extern boot_part_start

global read_dir
global find_free
global rename
global write_cluster

extern ctrl_flag
extern scancode_to_ascii

extern name
extern ext
extern rig
extern cluster_high
extern cluster_low
extern oper_directory_1 ; директория операции 1
extern oper_directory_2 ; директория операции 2
extern output
extern var_type_out
extern print_char
extern fs_superblock

extern write_sector_lba48
extern read_sector_lba48

extern now_directory

SECTOR_SIZE equ 512
SECTORS_PER_CLUSTER equ 8
root_cluster equ 2
FAT_WINDOW_ENTRIES equ 128

FAT_MAX_CLUSTER  equ 0x10000     ; верхняя граница для find_free
FAT_WIN_ENTRIES  equ 128         ; 512/4 записей в секторе
VIDEO_MEM equ 0xB8000

section .data
	size dd 0
	first_new_cluster dd 0
	fat_found_cluster dd 0
	dir_c db 3

	buffer_folder_out db "[FOLD] ", 0
	buffer_file_out db "[FILE] ", 0
	
    fat_win_lba     dd 0xFFFFFFFF
    fat_dirty       db 0
    fat_lba         dd 0
    
    data_lba dd 0                ; ReservedSecCnt + NumFATs*FATSz32
    
    fat_sec_per_clus dd 8
	fat_total_clusters dd 0

section .bss
	buffer_name_dir resb 256
	buffer_name_out resb 12
	cluster_buffer resb 4096 ; зависит от констант
	name1 resb 11
    
    record_b resb 32
    root_entry resb 32      ; синтетическая запись корня
    
    alignb 16
    start_fat resb 512
    
    dta_dir resd 1        ; кластер каталога
    dta_entry resd 1        ; найденная запись
    dta_name resb 11       ; имя компонента в формате 8.3
	
section .text

fat_init:
	push eax
	push ebx
	push ecx
	push edx
	
    mov ebx, [boot_part_start] ; база = LBA

    movzx eax, byte [fs_superblock + BPB_FAT32.SecPerClus]
    test eax, eax
    jnz .spc_ok
    mov eax, SECTORS_PER_CLUSTER
    
.spc_ok:
    mov [fat_sec_per_clus], eax

    movzx eax, word [fs_superblock + BPB_FAT32.ReservedSecCnt]
    add eax, ebx
    mov [fat_lba], eax

    movzx ecx, byte [fs_superblock + BPB_FAT32.NumFATs]
    test ecx, ecx
    jnz .nf_ok
    mov ecx, 2
    
.nf_ok:
    imul ecx, [fs_superblock + BPB_FAT32.FATSz32]
    add eax, ecx
    mov [data_lba], eax

    movzx edx, word [fs_superblock + BPB_FAT32.ReservedSecCnt]
    add edx, ecx ; Reserved + NumFATs*FATSz
    mov eax, [fs_superblock + BPB_FAT32.TotSec32]
    sub eax, edx
    jbe .geom_bad
    mov ecx, [fat_sec_per_clus]
    xor edx, edx
    div ecx
    mov [fat_total_clusters], eax
    jmp .geom_done
    
.geom_bad:
    mov dword [fat_total_clusters], 0
    
.geom_done:
    mov dword [fat_win_lba], -1
    mov byte [fat_dirty], 0
    
	pop edx
	pop ecx
	pop ebx
	pop eax
	ret

fat_load_window:
    push eax
    push edi
    mov eax, [fat_lba]
    add eax, [fat_win_lba]
    mov [cluster_low], eax
    mov dword [cluster_high], 0
    mov edi, start_fat
    call read_sector_lba48
    pop edi
    pop eax
    ret

fat_flush:
    push eax
    cmp byte [fat_dirty], 0
    je .ret
    mov eax, [fat_lba]
    add eax, [fat_win_lba]
    mov [cluster_low], eax
    mov dword [cluster_high], 0
    mov esi, start_fat
    call write_sector_lba48
    mov byte [fat_dirty], 0
    
.ret:
    pop eax
    ret

; ecx = кластер -> eax = &start_fat[cluster % 128]
fat_ptr:
    push ecx
    push edx
    mov edx, ecx
    shr edx, 7
    cmp edx, [fat_win_lba]
    je .hit
    call fat_flush
    mov [fat_win_lba], edx
    call fat_load_window
    
.hit:
    pop edx
    pop ecx
    mov eax, ecx
    and eax, FAT_WIN_ENTRIES - 1
    shl eax, 2
    add eax, start_fat
    ret

; ecx = кластер -> eax = значение
fat_get:
    push ecx
    call fat_ptr
    mov eax, [eax]
    and eax, 0x0FFFFFFF
    pop ecx
    ret

; ecx = кластер, eax = значение
fat_put:
    push ecx
    push edx
    mov edx, eax
    call fat_ptr
    mov [eax], edx
    mov byte [fat_dirty], 1
    pop edx
    pop ecx
    ret
    
inp1_to_ne:
    mov esi, oper_directory_1
    mov edi, name
    mov ecx, 8
    mov al, ' '
    rep stosb          ; заполнить пробелами
    mov edi, name
    xor ecx, ecx
    
.copy_name:
    lodsb
    test al, al
    jz .copy_ext
    cmp al, '.'
    je .copy_ext
    cmp ecx, 8
    jae .skip
    stosb
    inc ecx
    
.skip:
    jmp .copy_name
    
.copy_ext:
    mov edi, ext
    mov ecx, 3
    mov al, ' '
    rep stosb
    mov edi, ext
    xor ecx, ecx
    
.copy_ext_loop:
    lodsb
    test al, al
    jz .done
    cmp ecx, 3
    jae .skip_ext
    stosb
    inc ecx
    
.skip_ext:
    jmp .copy_ext_loop
    
.done:
    ret

inp2_to_ne:
    mov esi, oper_directory_2
    mov edi, name
    mov ecx, 8
    mov al, ' '
    rep stosb
    mov edi, name
    xor ecx, ecx
    
.copy_name:
    lodsb
    test al, al
    jz .copy_ext
    cmp al, '.'
    je .copy_ext
    cmp ecx, 8
    jae .skip
    stosb
    inc ecx
    
.skip:
    jmp .copy_name
    
.copy_ext:
    mov edi, ext
    mov ecx, 3
    mov al, ' '
    rep stosb
    mov edi, ext
    xor ecx, ecx
    
.copy_ext_loop:
    lodsb
    test al, al
    jz .done
    cmp ecx, 3
    jae .skip_ext
    stosb
    inc ecx
    
.skip_ext:
    jmp .copy_ext_loop
    
.done:
    ret
    
read_file: ; oper_directory_1 -> вывод в IO.asm
    ; вход: eax = DIR_ENTRY*
    test eax, eax
    jz .err_not_found

    movzx ecx, word [eax + DIR_ENTRY.cluster_high]
    shl ecx, 16
    movzx edx, word [eax + DIR_ENTRY.cluster_low]
    or ecx, edx                           ; ecx = кластер
    mov edx, [eax + DIR_ENTRY.file_size]  ; edx = осталось байт
    test edx, edx
    jz .done                              ; пустой файл

.next_cluster:
    push ecx
    call read_cluster             ; ecx=кластер -> cluster_buffer
    pop ecx

    mov ebx, cluster_buffer
    mov esi, SECTORS_PER_CLUSTER * 512

.print:
    test edx, edx
    jz .done                    ; файл кончился
    test esi, esi
    jz .next_from_fat           ; кластер кончился, файл — нет

    movzx eax, byte [ebx]
    call print_char
    inc ebx
    dec esi
    dec edx
    jmp .print

.next_from_fat:
    call fat_get
    cmp eax, 0x0FFFFFF8
    jae .done
    cmp eax, 2
    jb .err_not_found
    mov ecx, eax
    jmp .next_cluster

.err_not_found:
    mov dword [var_type_out], 4
    call output
    
.done:
    ret
	
create_file:
    call check_name_in_now_dir
    test eax, eax
    jnz .exists

    call find_free
    test eax, eax
    jz .no_space

    mov ecx, eax
    mov eax, 0x0FFFFFF8
    call fat_put
    call fat_flush

    mov [cluster_low], ecx
    mov dword [cluster_high], 0
    mov byte [rig], 0x20
    mov dword [size], 0
    call change_file
    call new_r_sector

    mov dword [var_type_out], 17
    call output
    ret
.exists:
    mov dword [var_type_out], 9
    call output
    ret
.no_space:
    mov dword [var_type_out], 36
    call output
    ret
    
check_name_in_now_dir:
    pushad
    call inp1_to_ne

    mov esi, name
    mov edi, name1
    mov ecx, 8
    rep movsb
    mov esi, ext
    mov ecx, 3
    rep movsb

    mov eax, now_directory
    call dir_to_adress
    test eax, eax
    jz .not_found

    movzx ecx, word [eax + DIR_ENTRY.cluster_high]
    shl ecx, 16
    movzx ebx, word [eax + DIR_ENTRY.cluster_low]
    or ecx, ebx
    mov edi, ecx

    mov edx, name1
    call find_in_dir
    jmp .done

.not_found:
    xor eax, eax
    
.done:
    mov [esp + 28], eax             ; вернуть eax через pushad-фрейм
    popad
    ret

change_file:
	call inp1_to_ne
	push ebp
	mov ebp, record_b
	
	push esi
	push edi
	push ecx

	mov esi, name
	mov edi, ebp
	mov ecx, 2
	rep movsd ; .name

	mov esi, ext
	mov ecx, 3
	rep movsb ; .ext
	
	mov al, [rig]
	mov [ebp + DIR_ENTRY.attr], al
	mov [ebp + DIR_ENTRY.nt_reserved], 0
    mov [ebp + DIR_ENTRY.create_tenths], 0
    mov word [ebp + DIR_ENTRY.create_time], 0
    mov word [ebp + DIR_ENTRY.create_date], 0
    mov word [ebp + DIR_ENTRY.access_date], 0
    mov word [ebp + DIR_ENTRY.mod_time], 0
    mov word [ebp + DIR_ENTRY.mod_date], 0
    mov ax, [cluster_high]
    mov word [ebp + DIR_ENTRY.cluster_high], ax
    mov ax, [cluster_low]
    mov word [ebp + DIR_ENTRY.cluster_low], ax
    mov eax, [size]
    mov dword [ebp + DIR_ENTRY.file_size], eax
	
    pop ecx
	pop edi
	pop esi
	pop ebp

	ret

create_dir:
    call check_name_in_now_dir
    test eax, eax
    jnz .exists

    call find_free
    test eax, eax
    jz .no_space

    mov byte [rig], 0x10
    call new_record_fat
    call change_dir
    call new_r_sector
    mov byte [rig], 0

    mov dword [var_type_out], 18
    call output
    ret
    
.exists:
    mov dword [var_type_out], 9
    call output
    ret
    
.no_space:
    mov dword [var_type_out], 36
    call output
    ret
	
change_dir:
	call inp1_to_ne
	push ebp
	mov ebp, record_b
	
	push esi
	push edi
	push ecx

	mov esi, name
	mov edi, ebp
	mov ecx, 2
	rep movsd ; .name

	mov esi, ext
	mov ecx, 3
	rep movsb ; .ext

	mov al, [rig]
	mov [ebp + DIR_ENTRY.attr], al
	mov [ebp + DIR_ENTRY.nt_reserved], 0
    mov [ebp + DIR_ENTRY.create_tenths], 0
    mov word [ebp + DIR_ENTRY.create_time], 0
    mov word [ebp + DIR_ENTRY.create_date], 0
    mov word [ebp + DIR_ENTRY.access_date], 0
    mov word [ebp + DIR_ENTRY.mod_time], 0
    mov word [ebp + DIR_ENTRY.mod_date], 0
	mov ax, [cluster_high]
    mov word [ebp + DIR_ENTRY.cluster_high], ax
    mov ax, [cluster_low]
    mov word [ebp + DIR_ENTRY.cluster_low], ax
    mov dword [ebp + DIR_ENTRY.file_size], 0
    
    pop ecx
    pop edi
    pop esi
    pop ebp
	
    ret

copy:
    pushad

    ; Получить адреса записей (oper_directory_1/2 уже являются указателями)
    mov eax, oper_directory_1
    call dir_to_adress
    mov esi, eax          ; esi -> исходная запись
    mov eax, oper_directory_2
    call dir_to_adress
    mov edi, eax          ; edi -> целевая запись

    ; Извлечь начальный кластер и размер исходного файла
    movzx eax, word [esi + DIR_ENTRY.cluster_high]
    shl eax, 16
    movzx ecx, word [esi + DIR_ENTRY.cluster_low]
    or eax, ecx
    mov ebx, eax          ; ebx = первый кластер источника (0, если пустой файл)

    mov eax, [esi + DIR_ENTRY.file_size]
    mov [size], eax       ; сохранить размер

    cmp ebx, 0
    je .only_entry

    ; первый новый кластер
    call find_free
    cmp eax, 0
    je .error_no_space
    mov edx, eax          ; edx = текущий новый кластер
    mov [first_new_cluster], edx

    mov ecx, ebx          ; ecx = текущий кластер источника
    
.copy_loop:
    ; Чтение исходного кластера в буфер
    push ecx
    push edx
    call read_cluster     ; читает кластер, номер в ecx, в cluster_buffer
    pop edx
    pop ecx

    ; Запись буфера в новый кластер
    push ecx
    push edx
    mov ecx, edx
    call write_cluster    ; пишет cluster_buffer в кластер, номер в edx
    pop edx
    pop ecx

    ; Получить следующий кластер из FAT источника
    call fat_get
    mov ebx, eax

    cmp ebx, 0x0FFFFFF8
    jae .end_of_chain

    ; Выделить следующий новый кластер
    call give_cluster
    cmp eax, 0
    je .error_no_space

    ; Обновить FAT текущего нового кластера (edx) – указать на новый (eax)
    push eax
    mov ecx, edx
    call fat_put
    pop eax
    
    ; Перейти к следующему новому кластеру
    mov edx, eax
    mov ecx, ebx
    jmp .copy_loop

.end_of_chain:
    ; Пометить последний новый кластер как конец цепочки
    mov eax, 0x0FFFFFF8
    mov ecx, edx
    call fat_put
    jmp .update_entry

.only_entry:
    ; Для пустого файла просто запись
    mov dword [first_new_cluster], 0
    jmp .update_entry

.error_no_space:
    ; Недостаточно места
    popad
    ret

.update_entry:
    ; Скопировать все поля из исходной записи в целевую
    push esi
    push edi
    call copy_entry       ; копирует 32 байта из esi в edi
    pop edi
    pop esi

    ; Перезаписать поля кластеров и размера новыми значениями
    mov eax, [first_new_cluster]
    mov word [edi + DIR_ENTRY.cluster_low], ax
    shr eax, 16
    mov word [edi + DIR_ENTRY.cluster_high], ax
    mov eax, [size]
    mov dword [edi + DIR_ENTRY.file_size], eax

    popad
    ret
	
copy_entry:
    cld
    mov ecx, 8
    rep movsd
	ret

delete:
    ; Сохранение стартового кластера (до зануления полей)
    movzx eax, word [ebx + DIR_ENTRY.cluster_high]
    shl eax, 16
    movzx ecx, word [ebx + DIR_ENTRY.cluster_low]
    or eax, ecx
    mov edi, eax

    ; зануление аргументов в области данных (один раз)
    mov byte [ebx + DIR_ENTRY.name], 0xE5
    mov byte [ebx + DIR_ENTRY.ext], 0
    mov byte [ebx + DIR_ENTRY.ext+1], 0
    mov byte [ebx + DIR_ENTRY.ext+2], 0
    mov byte [ebx + DIR_ENTRY.attr], 0
    mov word [ebx + DIR_ENTRY.cluster_high], 0
    mov word [ebx + DIR_ENTRY.cluster_low], 0
    mov dword [ebx + DIR_ENTRY.file_size], 0

	push edi
	mov ecx, [fat_found_cluster]
	call write_cluster
	pop edi

    cmp edi, 0
    je .done

.free_loop:
    mov ecx, edi
    call fat_get
    mov edx, eax
    mov ecx, edi
    xor eax, eax
    call fat_put
    cmp edx, 0x0FFFFFF8 ; конец
    jae .done
    mov edi, edx
    jmp .free_loop

.done:
	call fat_flush
    ret
    
info: ; структура каталога
	mov eax, [esp + DIR_ENTRY.cluster_high]
	shl eax, 16
	or eax, [esp + DIR_ENTRY.cluster_low]
	ret

; dir_to_adress – переход по пути и возврат указателя на запись
; вход: eax – строка пути, выход: eax – указатель на DIR_ENTRY или 0
dir_to_adress:
    pushad
    cld
    mov esi, eax
    mov dword [dta_dir], root_cluster
    mov dword [dta_entry], 0

.skip_slash:
    cmp byte [esi], '/'
    jne .start
    inc esi
    jmp .skip_slash

.start:
    cmp byte [esi], 0
    je .root

; очередной компонент пути -> 11 байт 8.3 в dta_name
.component:
    mov edi, dta_name
    mov ecx, 11
    mov al, ' '
    rep stosb
    mov edi, dta_name
    xor ecx, ecx

.name_loop:
    mov al, [esi]
    test al, al
    jz .name_done
    cmp al, '/'
    je .name_done
    cmp al, '.'
    je .ext_part
    cmp ecx, 8
    jae .name_skip
    stosb
    inc ecx
    
.name_skip:
    inc esi
    jmp .name_loop

.ext_part:
    inc esi
    mov edi, dta_name + 8
    xor ecx, ecx
    
.ext_loop:
    mov al, [esi]
    test al, al
    jz .name_done
    cmp al, '/'
    je .name_done
    cmp ecx, 3
    jae .ext_skip
    stosb
    inc ecx
    
.ext_skip:
    inc esi
    jmp .ext_loop

.name_done:
    mov edx, dta_name
    mov edi, [dta_dir]
    call find_in_dir
    test eax, eax
    jz .fail
    mov [dta_entry], eax

    ; компонент последний
    cmp byte [esi], '/'
    jne .done_ok
    inc esi
    cmp byte [esi], 0
    je .done_ok

    ; не последний — каталог
    mov ebx, eax
    test byte [ebx + DIR_ENTRY.attr], 0x10
    jz .fail
    movzx ecx, word [ebx + DIR_ENTRY.cluster_high]
    shl ecx, 16
    movzx edx, word [ebx + DIR_ENTRY.cluster_low]
    or ecx, edx
    cmp ecx, 2
    jb .fail
    
    mov [dta_dir], ecx
    jmp .component

; корень — синтетическая запись
.root:
    mov eax, root_entry
    mov byte [eax], '/'
    mov byte [eax + 11], 0x10
    mov word [eax + 20], 0
    mov word [eax + 26], root_cluster
    mov dword [eax + 28], 0
    jmp .done

.done_ok:
    mov eax, [dta_entry]
    
.done:
    mov [esp + 28], eax
    popad
    ret

.fail:
    xor eax, eax
    mov [esp + 28], eax
    popad
    ret

; find_in_dir – поиск записи с именем (edx) в каталоге (edi)
find_in_dir:
    push ebx
    push ecx
    push edx
    push esi
    push edi
    mov esi, edx

.next_cluster:
    mov ebp, edi
    mov ecx, ebp
    call read_cluster
    mov ebx, cluster_buffer
    mov ecx, 128

.scan:
    cmp byte [ebx], 0
    je .end_list
    cmp byte [ebx], 0xE5
    je .skip
    test byte [ebx + 11], 0x08
    jnz .skip
    push ecx
    push esi
    push edi
    mov edi, ebx
    mov ecx, 11
    repe cmpsb
    pop edi
    pop esi
    pop ecx
    je .found

.skip:
    add ebx, 32
    loop .scan

    mov ecx, ebp
    call fat_get
    cmp eax, 0x0FFFFFF8
    jae .end_list
    
    cmp eax, 2
    jb .end_list
    mov edi, eax
    jmp .next_cluster

.end_list:
    xor eax, eax
    jmp .done

.found:
	mov [fat_found_cluster], ebp    ; <-- добавить
	mov eax, ebx

.done:
    pop edi
    pop esi
    pop edx
    pop ecx
    pop ebx
    ret
	
give_cluster:
	mov eax, oper_directory_1
	call dir_to_adress
	ret

change_perm:
	mov eax, oper_directory_1
	call dir_to_adress
	cmp byte [oper_directory_2], "r"
	je .r
	cmp byte [oper_directory_2], "n"
	je .n
	cmp byte [oper_directory_2], "a"
	je .a
	cmp byte [oper_directory_2], "x"
	je .x
	
	mov dword [var_type_out], 38
    	call output
    	mov dword [var_type_out], 0
    	
	ret

.a:
	cmp byte [oper_directory_2 + 1], "l"
	je .al
	
	mov dword [var_type_out], 38
    	call output
    	mov dword [var_type_out], 0
    	
	ret

.al:
    cmp byte [oper_directory_2 + 2], 'l'
    jne .cp_bad
    jmp .all
	
.n:
	cmp [oper_directory_2 + 1], "a"
	je .na
	
	mov dword [var_type_out], 38
    	call output
    	mov dword [var_type_out], 0
    	
	ret
	
.r:
	cmp [oper_directory_2 + 1], "w"
	je .rw
	cmp [oper_directory_2 + 1], "o"
	je .ro
	cmp [oper_directory_2 + 1], "x"
	je .rx
	
	mov dword [var_type_out], 38
    	call output
    	mov dword [var_type_out], 0
    	
	ret
	
.ro:
    or byte [eax + DIR_ENTRY.attr], 0x01
    jmp .cp_save

.rw:
    and byte [eax + DIR_ENTRY.attr], 0xFE
    jmp .cp_save

.na:
    and byte [eax + DIR_ENTRY.attr], 0x10
    or byte [eax + DIR_ENTRY.attr], 0x01
    jmp .cp_save

.x:
    or byte [eax + DIR_ENTRY.attr], 0x40
    jmp .cp_save

.all:
    and byte [eax + DIR_ENTRY.attr], 0xFE
    or byte [eax + DIR_ENTRY.attr], 0x40
    jmp .cp_save

.rx:
    or byte [eax + DIR_ENTRY.attr], 0x01
    or byte [eax + DIR_ENTRY.attr], 0x40
    jmp .cp_save
    
.cp_save:
    mov  ecx, [dta_dir]           ; кластер каталога, где лежит запись
    call write_cluster            ; cluster_buffer -> диск
    
    mov  dword [var_type_out], 21
    call output
    ret

.cp_bad:
    mov  dword [var_type_out], 38
    call output
    ret

.cp_not_found:
    mov  dword [var_type_out], 4
    call output
    ret
	
; read_cluster – читает один кластер в cluster_buffer
; Вход: ecx – номер кластера
; Выход: cluster_buffer заполнен
read_cluster:
	push edi
    sub ecx, 2
    imul ecx, SECTORS_PER_CLUSTER
    add ecx, [data_lba]          ; ecx = LBA первого сектора кластера

    mov edi, cluster_buffer
    mov edx, SECTORS_PER_CLUSTER  ; счётчик секторов

.read_loop:
    push edx
    push edi
    push ecx

    mov [cluster_low], ecx
    mov dword [cluster_high], 0

    call read_sector_lba48       ; читает 512 байт в ES:DI

    pop ecx
    pop edi
    pop edx

    add edi, 512
    inc ecx
    dec edx
    jnz .read_loop
	
	pop edi
    ret

; Вход: ecx = номер кластера, cluster_buffer содержит данные для записи
; выход: кластер на диске заполнен
write_cluster:
    push ebx
    push edx
    push esi

    ; LBA = (cluster - 2) * SECTORS_PER_CLUSTER + BASE_LBA
    mov ebx, ecx
    sub ebx, 2
    imul ebx, SECTORS_PER_CLUSTER
    add ebx, [data_lba]

    mov esi, cluster_buffer
    mov edx, SECTORS_PER_CLUSTER

.loop:
    mov [cluster_low], ebx
    mov dword [cluster_high], 0

    call write_sector_lba48

    add esi, 512
    inc ebx
    dec edx
    jnz .loop

    pop esi
    pop edx
    pop ebx
    ret
    
read_dir: ; вывод структуры директории
    mov eax, oper_directory_1
    call dir_to_adress
    test eax, eax
    jz .not_found
    movzx ecx, word [eax + 20]
    shl ecx, 16
    movzx ebx, word [eax + 26]
    or ecx, ebx
    mov ebp, ecx
    jmp .print_loop

.print_loop:
    push ebx
    push ecx
    push edx
    push esi
    push edi

.next_cluster:
    mov ecx, ebp
    call read_cluster
    mov ebx, cluster_buffer
    mov ecx, 128

.scan:
    cmp byte [ebx], 0
    je .end_list
    cmp byte [ebx], 0xE5
    je .skip
    test byte [ebx + 11], 0x08
    jnz .skip
    call take_name
    test byte [ebx + 11], 0x10
    jnz .print_name_folder
    mov esi, buffer_file_out
    jmp .print_entry

.print_name_folder:
    mov esi, buffer_folder_out

.print_entry:
    push ecx
    push ebx
    
.print_prefix_loop:
    lodsb
    test al, al
    jz .print_prefix_done
    movzx eax, al
    call print_char
    jmp .print_prefix_loop
    
.print_prefix_done:
    mov esi, buffer_name_out
    mov ecx, 12
    
.print_name_loop:
    lodsb
    movzx eax, al
    call print_char
    loop .print_name_loop
    mov eax, 10
    call print_char
    pop ebx
    pop ecx

.skip:
    add ebx, 32
    dec ecx
    jnz .scan

    mov ecx, ebp
    call fat_get
    cmp eax, 0x0FFFFFF8
    jae .done
    mov ebp, eax
    jmp .next_cluster

.end_list:
.done:
    pop edi
    pop esi
    pop edx
    pop ecx
    pop ebx
    ret

.not_found:
    mov dword [var_type_out], 83
    call output
    mov dword [var_type_out], 0
    jmp .done
    
take_name: ; кластер ebx вывод в buffer_name_out 8.3
	push esi
	push edi
	push ecx
	push eax
	mov esi, ebx
	mov edi, buffer_name_out
	mov ecx, 2
	rep movsd
	mov [buffer_name_out + 8], "."
	mov esi, ebx
	add esi, 8
	lea edi, [buffer_name_out + 9]
	mov ecx, 3
	rep movsb
	pop eax
	pop ecx
	pop edi
	pop esi
	ret
	
	
start_fat_read_from_disk: ;TODO
	ret

; -> eax = номер свободного кластера, или 0
find_free:
	push ebx
	push ecx
	push edx
	push edi

    mov edx, [fat_total_clusters]
    test edx, edx
    jnz .have_geom
    mov edx, FAT_MAX_CLUSTER                ; запасной предел, если геометрия не посчитана
    
.have_geom:
    add edx, 2
    mov ebx, 2
    
.scan:
    cmp ebx, edx
    jae .none
    mov ecx, ebx
    call fat_get
    test eax, eax
    jz .found
    inc ebx
    jmp .scan
    
.found:
    mov eax, ebx
    pop edi
    pop edx
    pop ecx
    pop ebx
    ret
    
.none:
    xor eax, eax
    pop edi
    pop edx
    pop ecx
    pop ebx
    ret
    
; eax - номер свободного кластера
; -> кластер занят в FAT, номер лежит в [cluster_low], [cluster_high]
new_record_fat:
	push ebx
    mov ebx, eax ; номер кластера в ebx
    mov ecx, eax
    mov eax, 0x0FFFFFF8
    call fat_put
    call fat_flush

    mov [cluster_low], ebx ; для change_dir/change_file
    mov dword [cluster_high], 0

    mov ecx, ebx
    call read_cluster
    mov edi, cluster_buffer
    mov ecx, 1024
    xor eax, eax
    cld
    rep stosd
    mov ecx, ebx
    call write_cluster
	pop ebx
	ret
    
; record_b -> запись в диск
new_r_sector:
    pushad

    mov esi, record_b
    mov edi, name1
    mov ecx, 11
    cld
    rep movsb

    ; первый кластер каталога
    mov eax, now_directory
    call dir_to_adress
    test eax, eax
    jz .no_space
    movzx ecx, word [eax + DIR_ENTRY.cluster_high]
    shl ecx, 16
    movzx ebx, word [eax + DIR_ENTRY.cluster_low]
    or ecx, ebx                    ; ecx = cluster каталога

.cluster_loop:
    push ecx
    call read_cluster              ; ecx -> cluster_buffer
    pop ecx

    mov ebx, cluster_buffer
    mov edx, 128                   ; 4096/32
    
.entry_loop:
    cmp byte [ebx], 0x00
    je .free_slot
    cmp byte [ebx], 0xE5
    je .free_slot
    test byte [ebx + DIR_ENTRY.attr], 0x08
    jnz .next_entry                ; метка тома

    push ecx
    push edi
    mov esi, name1
    mov edi, ebx
    mov ecx, 11
    repe cmpsb
    pop edi
    pop ecx
    je .name_exists

.next_entry:
    add ebx, 32
    dec edx
    jnz .entry_loop

    ; следующий кластер каталога
    push ebx
    call fat_get                   ; ecx = cluster
    pop ebx
    cmp eax, 0x0FFFFFF8
    jae .no_space
    cmp eax, 2
    jb .no_space
    mov ecx, eax
    jmp .cluster_loop

.free_slot:
    ; 32 байта record_b -> [ebx]
    push ecx
    mov esi, record_b
    mov edi, ebx
    mov ecx, 8
    rep movsd
    pop ecx
    ; записать кластер каталога обратно
    call write_cluster
    popad
    ret

.name_exists:
    	call output
    	mov byte [var_type_out], 0
    popad
    ret

.no_space:
    popad
    ret
    
; eax = значение -> 8 hex
print_hex32:
    pushad
    mov ebx, eax
    mov ecx, 8
    
.digit:
    rol ebx, 4
    mov eax, ebx
    and eax, 0x0F
    cmp eax, 10
    jb .dec
    add eax, 'A' - 10
    jmp .out
    
.dec:
    add eax, '0'
    
.out:
    call print_char
    loop .digit
    popad
    ret
    
rename:
	pushad
    mov eax, oper_directory_1
    call dir_to_adress
    test eax, eax
    jz .done
    mov ebx, eax
    sub ebx, cluster_buffer       ; смещение записи внутри кластера
    cmp ebx, 4096
    jae .done

    call inp2_to_ne               ; новое имя -> name/ext
    mov esi, name
    mov edi, name1
    mov ecx, 8
    cld
    rep movsb
    mov esi, ext
    mov ecx, 3
    rep movsb

    mov eax, now_directory
    call dir_to_adress
    test eax, eax
    jz .done
    movzx ecx, word [eax + DIR_ENTRY.cluster_high]
    shl ecx, 16
    movzx edx, word [eax + DIR_ENTRY.cluster_low]
    or ecx, edx
    mov ebp, ecx                  ; кластер каталога
    call read_cluster

    mov edi, cluster_buffer
    add edi, ebx
    mov esi, name1
    mov ecx, 11
    rep movsb

    mov ecx, ebp
    call write_cluster
    mov dword [var_type_out], 20
    call output
    mov dword [var_type_out], 0
    
.done:
	popad
	ret
