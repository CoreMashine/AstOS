;0 - конец строки; 1 - убрать один символ; 10 - перевод строки
global output
global input
global buffer_input
global read_sector_lba48
global write_sector_lba48
global cluster_low
global cluster_high
global print_char

extern keyboad_input ;нажатая клавиша
extern var_type_out

VIDEO_MEM equ 0xB8000        ; Начало видеопамяти
ROW_SIZE equ 160             ; Байт в одной строке (80 символов * 2 байта)
WHITE_BLACK equ 0x07         ; Цвет: белый текст на чёрном фоне

section .data

cluster_high dd 0
cluster_low dd 0
    
; СИСТЕМНЫЕ СООБЩЕНИЯ
msg_hello db "AstOS. Добро пожаловать. help для помощи.",0 ;1
msg_help db "open {имя файла} - открыть файл",10,"delete {имя} - удалить",10,"perm {имя файла} {право} - изменить права (na/ro/rw/x/all/rx)",10,"go {путь} - перейти в папку",10,"info - структура активной директории",10,"new {имя файла} - создать файл",10,"rename {имя} {новое имя}",10,"newdir {имя папки} - создать папку",10,"help - справка",10,"path - текущий абсолютный путь",10,"copy {абсолютный путь к файлу} {абсолютный путь перемещения} - копирование",10,"move {абсолютный путь к файлу} {абсолютный путь перемещения} - перенос",10,"clear - отчистка экрана",10,"poweroff - выключение",10,"mount {устройство} {точка монтирования} - подключение диска/другого раздела",10,"df - свободное место на дисках",10,"umount {точка монтирования} - отключение диска",10,"find {имя} - поиск файлов по имени",10,"execute {имя} - выполнение исполняемого файла",10,"deamon_tafas_on - включить демон перевода в TAFAS",10,"deamon_tafas_off - включить демон перевода в TAFAS",0 ;2
msg_goodbye db "До свидания.",0 ;3

; Ошибки
msg_error_file_not_found db "Файл не найден.",0 ;4
msg_error_permission_denied db "Отказано в доступе.",0 ;5
msg_error_invalid_command db "Неизвестная команда. Введите help для списка.",0 ;6
msg_error_invalid_args db "Неверное количество или формат аргументов.",0 ;7
msg_error_not_dir db "Указанный путь не является папкой.",0 ;8
msg_error_already_exists db "Объект с таким именем уже существует.",0 ;9
msg_error_is_dir db "Это папка, а не файл.",0 ;10
msg_error_not_empty db "Папка не пуста, удаление невозможно.",0 ;11

; Запросы и приглашения
msg_prompt db "AstOS> ",0 ;12
msg_confirm_delete db "Удалить '",0 ;13
msg_confirm_yesno db "'? (y/n): ",0 ;14
msg_enter_new_name db "Введите новое имя: ",0 ;15
msg_enter_perms db "Введите права (na/ro/rw/x/all/rx): ",0 ;16

; Успешные операции
msg_file_created db "Файл успешно создан.",0 ;17
msg_dir_created db "Папка успешно создана.",0 ;18
msg_file_deleted db "Объект удалён.",0 ;19
msg_renamed db "Переименование выполнено.",0 ;20
msg_perms_changed db "Права доступа изменены.",0 ;21
msg_dir_changed db "Текущая папка изменена.",0 ;22

; Информационные
msg_current_dir db "Текущая папка: ",0 ;23
msg_dir_info_header db "Содержимое активной директории:",10,"  Имя          Тип    Права",10,"  ---------------------------",0 ;24
msg_file_entry db "  ",0 ;25
msg_dir_entry db "  ",0 ;26
msg_unknown db "???",0 ;27

; Форматы прав
msg_perm_na db "na",0 ;28
msg_perm_ro db "ro",0 ;29
msg_perm_rw db "rw",0 ;30
msg_perm_x  db "x",0 ;31
msg_perm_all db "all",0 ;32
msg_perm_rx db "rx",0 ;33

; Дополнительные системные сообщения
msg_version db "AstOS v1.0",0 ;34
msg_confirm_exit db "Выйти из оболочки? (y/n): ",0 ;35
msg_error_memory db "Недостаточно памяти для выполнения операции.",0 ;36
msg_error_disk db "Ошибка ввода-вывода при обращении к диску.",0 ;37
msg_error_invalid_perm db "Недопустимый формат прав. Используйте: na, ro, rw, x, all, rx",0 ;38
msg_error_name_too_long db "Имя файла или папки слишком длинное (макс. 255 символов).",0 ;39
msg_error_general db "Невозможно выполнить операцию. Проверьте параметры.",0 ;40
msg_error_locked db "Файл заблокирован другим процессом.",0 ;41
msg_error_buffer_overflow db "Переполнение буфера ввода.",0 ;42
msg_error_file_open db "Не удалось открыть файл (возможно, он повреждён).",0 ;43

; Дополнительные информационные
msg_loading db "Загрузка AstOS...",0 ;44
msg_ready db "Система готова к работе.",0 ;45
msg_operation_cancelled db "Операция отменена.",0 ;46
msg_enter_filename db "Введите имя файла: ",0 ;47
msg_enter_path db "Введите путь: ",0 ;48

; Разное
msg_no_files db "Папка пуста.",0 ;49

; СООБЩЕНИЯ ДЛЯ ДОПОЛНИТЕЛЬНЫХ КОМАНД

; PATH
msg_path_info db "Текущий абсолютный путь: ",0 ;50
msg_path_error db "Ошибка получения пути.",0 ;51

; COPY
msg_copy_success db "Файл скопирован.",0 ;52
msg_copy_dir_success db "Папка скопирована рекурсивно.",0 ;53
msg_copy_error_source db "Источник не найден или недоступен.",0 ;54
msg_copy_error_dest db "Невозможно создать файл в указанном месте.",0 ;55
msg_copy_overwrite db "Файл назначения уже существует. Перезаписать? (y/n): ",0 ;56
msg_copy_same db "Источник и назначение совпадают.",0 ;57
msg_copy_self db "Нельзя скопировать папку саму в себя.",0 ;58

; MOVE
msg_move_success db "Файл перемещён.",0 ;59
msg_move_dir_success db "Папка перемещена.",0 ;60
msg_move_error_source db "Исходный объект не найден.",0 ;61
msg_move_error_dest db "Невозможно переместить в указанное место.",0 ;62
msg_move_same db "Источник и назначение совпадают.",0 ;63

; POWEROFF
msg_poweroff_confirm db "Вы действительно хотите выключить систему? (y/n): ",0 ;64
msg_poweroff_abort db "Выключение отменено.",0 ;65
msg_poweroff_start db "Система выключается...",0 ;66
msg_poweroff_error db "Не удалось выключить систему.",0 ;67

; MOUNT
msg_mount_success db "Устройство смонтировано в ",0 ;68
msg_mount_device_not_found db "Устройство не найдено.",0 ;69
msg_mount_point_invalid db "Точка монтирования не существует или не является папкой.",0 ;70
msg_mount_point_busy db "Точка монтирования уже используется.",0 ;71
msg_mount_error db "Ошибка монтирования: неподдерживаемая файловая система или отсутствие прав.",0 ;72

; DF
msg_df_header db "Диск        Всего    Свободно    Занято   Использовано",10,
               db "---------- -------- ---------- -------- -----------",0 ;73
msg_df_line db "  ",0 ;74
msg_df_error db "Не удалось получить информацию о дисках.",0 ;75

; UMOUNT
msg_umount_success db "Точка монтирования отключена.",0 ;76
msg_umount_not_mounted db "Указанная точка не смонтирована.",0 ;77
msg_umount_busy db "Устройство занято (открытые файлы или процессы).",0 ;78
msg_umount_error db "Ошибка отключения: недостаточно прав.",0 ;79

; FIND
msg_find_header db "Результаты поиска по имени '",0 ;80
msg_find_none db "Ничего не найдено.",0 ;81
msg_find_line db "  ",0 ;82
msg_find_error_invalid_path db "Указанная директория не существует.",0 ;83
msg_find_error_permission db "Нет прав для поиска в этой папке.",0 ;84

; ДОПОЛНИТЕЛЬНЫЕ ОБЩИЕ
msg_operation_canceled db "Операция отменена пользователем.",0 ;85
msg_out_of_memory db "Недостаточно памяти для выполнения операции.",0 ;86
msg_invalid_absolute_path db "Требуется абсолютный путь.",0 ;87
msg_not_implemented db "Функция ещё не реализована.",0 ;88

; КРИТИЧЕСКИЕ ОШИБКИ
msg_boot_sector_error     db "Загрузочный сектор повреждён или отсутствует.",0 ;89
msg_kernel_not_found      db "Kernel panic: ядро не загружено.",0 ;90
msg_init_not_found        db "Системный процесс init не запущен.",0 ;91
msg_config_corrupted      db "Конфигурационные файлы /etc повреждены.",0 ;92
msg_fstab_error           db "Ошибка в таблице файловых систем (fstab).",0 ;93
msg_root_fs_missing       db "Корневой раздел не обнаружен.",0 ;94
msg_root_fs_corrupted     db "Файловая система корневого раздела повреждена.",0 ;95
msg_disk_full_error       db "Системный диск полностью заполнен.",0 ;96
msg_boot_after_delete     db "Критические системные каталоги удалены.",0 ;97
msg_boot_after_perm_change db "Нарушены права доступа к системным объектам.",0 ;98
msg_bootloader_error      db "Ошибка выполнения загрузчика (второй этап).",0 ;99
msg_hardware_error        db "Сбой оборудования (RAM, CPU или материнская плата).",0 ;100
msg_dma_error             db "Ошибка прямого доступа к памяти (DMA).",0 ;101
msg_safe_mode_prompt      db "Загрузка в безопасном режиме, функционал ограничен.",0 ;102
msg_recovery_available_now db "Доступны процедуры восстановления системы.",0 ;103
msg_fatal_error           db "Неустранимая ошибка, дальнейшая работа невозможна.",0 ;104
msg_panic                 db "Kernel panic – критический сбой ядра.",0 ;105
msg_gpf_error             db "Общая защитная ошибка (General Protection Fault).",0 ;106

msg_enter db 10,0
msg_backspace db 1,0

; ====== ТАБЛИЦА УКАЗАТЕЛЕЙ ======
msg_table dd 0              ; 0 - заглушка
          dd msg_hello      ; 1
          dd msg_help       ; 2
          dd msg_goodbye    ; 3
          dd msg_error_file_not_found ; 4
          dd msg_error_permission_denied ; 5
          dd msg_error_invalid_command ; 6
          dd msg_error_invalid_args ; 7
          dd msg_error_not_dir ; 8
          dd msg_error_already_exists ; 9
          dd msg_error_is_dir ; 10
          dd msg_error_not_empty ; 11
          dd msg_prompt ; 12
          dd msg_confirm_delete ; 13
          dd msg_confirm_yesno ; 14
          dd msg_enter_new_name ; 15
          dd msg_enter_perms ; 16
          dd msg_file_created ; 17
          dd msg_dir_created ; 18
          dd msg_file_deleted ; 19
          dd msg_renamed ; 20
          dd msg_perms_changed ; 21
          dd msg_dir_changed ; 22
          dd msg_current_dir ; 23
          dd msg_dir_info_header ; 24
          dd msg_file_entry ; 25
          dd msg_dir_entry ; 26
          dd msg_unknown ; 27
          dd msg_perm_na ; 28
          dd msg_perm_ro ; 29
          dd msg_perm_rw ; 30
          dd msg_perm_x ; 31
          dd msg_perm_all ; 32
          dd msg_perm_rx ; 33
          dd msg_version ; 34
          dd msg_confirm_exit ; 35
          dd msg_error_memory ; 36
          dd msg_error_disk ; 37
          dd msg_error_invalid_perm ; 38
          dd msg_error_name_too_long ; 39
          dd msg_error_general ; 40
          dd msg_error_locked ; 41
          dd msg_error_buffer_overflow ; 42
          dd msg_error_file_open ; 43
          dd msg_loading ; 44
          dd msg_ready ; 45
          dd msg_operation_cancelled ; 46
          dd msg_enter_filename ; 47
          dd msg_enter_path ; 48
          dd msg_no_files ; 49
          dd msg_path_info ; 50
          dd msg_path_error ; 51
          dd msg_copy_success ; 52
          dd msg_copy_dir_success ; 53
          dd msg_copy_error_source ; 54
          dd msg_copy_error_dest ; 55
          dd msg_copy_overwrite ; 56
          dd msg_copy_same ; 57
          dd msg_copy_self ; 58
          dd msg_move_success ; 59
          dd msg_move_dir_success ; 60
          dd msg_move_error_source ; 61
          dd msg_move_error_dest ; 62
          dd msg_move_same ; 63
          dd msg_poweroff_confirm ; 64
          dd msg_poweroff_abort ; 65
          dd msg_poweroff_start ; 66
          dd msg_poweroff_error ; 67
          dd msg_mount_success ; 68
          dd msg_mount_device_not_found ; 69
          dd msg_mount_point_invalid ; 70
          dd msg_mount_point_busy ; 71
          dd msg_mount_error ; 72
          dd msg_df_header ; 73
          dd msg_df_line ; 74
          dd msg_df_error ; 75
          dd msg_umount_success ; 76
          dd msg_umount_not_mounted ; 77
          dd msg_umount_busy ; 78
          dd msg_umount_error ; 79
          dd msg_find_header ; 80
          dd msg_find_none ; 81
          dd msg_find_line ; 82
          dd msg_find_error_invalid_path ; 83
          dd msg_find_error_permission ; 84
          dd msg_operation_canceled ; 85
          dd msg_out_of_memory ; 86
          dd msg_invalid_absolute_path ; 87
          dd msg_not_implemented ; 88
          dd msg_boot_sector_error ; 89
          dd msg_kernel_not_found ; 90
          dd msg_init_not_found ; 91
          dd msg_config_corrupted ; 92
          dd msg_fstab_error ; 93
          dd msg_root_fs_missing ; 94
          dd msg_root_fs_corrupted ; 95
          dd msg_disk_full_error ; 96
          dd msg_boot_after_delete ; 97
          dd msg_boot_after_perm_change ; 98
          dd msg_bootloader_error ; 99
          dd msg_hardware_error ; 100
          dd msg_dma_error ; 101
          dd msg_safe_mode_prompt ; 102
          dd msg_recovery_available_now ; 103
          dd msg_fatal_error ; 104
          dd msg_panic ; 105
          dd msg_gpf_error ; 106
          dd msg_enter ; 10 (107)
          dd msg_backspace ; 1 (108)
 
section .bss
	buffer_input resb 256
	
section .text
output:
	call get_message

.loop:
    lodsb                   ; Загрузка байт из [ESI] в AL, ESI++
    test al, al             ; Это ноль (конец строки)?
	jz .done_out            ; Если да — выход
        
    cmp al, 10              ; Это перевод строки?
    je .new_line            ; Если да — на логику перехода вниз

    cmp al, 1               ; Это стирание?
    je .backspace           ; Если да — на логику стирания
        
    ; печать обычного символа
    stosb                   ; Запись символ в [EDI], EDI++
    mov al, WHITE_BLACK     ; Загрузка цвета
    stosb                   ; Запись цвет в [EDI], EDI++
    cmp edi, VIDEO_MEM + ROW_SIZE * 25
    jae .scroll_out
    jmp .loop               ; Следующий символ

.scroll_out:
    call scroll_up
    jmp .loop

.new_line:
	; смещение от начала видеопамяти
	mov eax, edi
	sub eax, VIDEO_MEM      ; eax = смещение в байтах
	xor edx, edx
	mov ecx, ROW_SIZE
	div ecx                 ; eax = номер строки, edx = смещение внутри строки (edx:eax / ecx)
	sub edi, edx            ; возврат в начало текущей строки
	add edi, ROW_SIZE       ; переход на следующую строку
    cmp edi, VIDEO_MEM + ROW_SIZE * 25
    jb .loop
    call scroll_up
	jmp .loop
	
.backspace:
	cmp edi, VIDEO_MEM
	jbe .loop
	sub edi, 2
	mov byte [edi], 0x20 ; пробел
	mov byte [edi+1], WHITE_BLACK
	jmp .loop

.done_out:
    ret

scroll_up:
    push eax
    push ecx
    push esi
    pushf
    cld
    mov esi, VIDEO_MEM + ROW_SIZE
    mov edi, VIDEO_MEM
    mov ecx, (ROW_SIZE * 24) / 4
    rep movsd
    mov edi, VIDEO_MEM + ROW_SIZE * 24
    mov ecx, ROW_SIZE / 4
    mov eax, 0x0720
    rep stosd
    popf
    pop esi
    pop ecx
    pop eax
    mov edi, VIDEO_MEM + ROW_SIZE * 24
    ret
    
input:
.keyboard_handler:
	pushad
	push ds
	push es
	in al, 0x60 ;в al скан код
		
	mov [keyboad_input], al
	; EOI
	mov al, 0x20
	out 0x20, al
		
	pop es
	pop ds
	popad
	iretd
	
.done:
	ret
	
; ВЫВОД ПО НОМЕРУ
; Вход: var_type_out - номер сообщения
; Выход: ESI = указатель на сообщение
get_message:
    mov eax, [var_type_out]
    cmp eax, 108
    ja .error
    mov esi, [msg_table + eax*4]
    test esi, esi
    jz .error
    ret
    
.error:
    mov esi, msg_error_general
    ret
    
print_char:
    cmp eax, 10
    je .newline
    cmp eax, 1
    je .backspace
    ; Обычный символ
    stosb
    mov eax, 0x07
    stosb
    
    cmp edi, VIDEO_MEM + ROW_SIZE * 25
    jae .scroll
    
    ret

.newline:
    ; переход на следующую строку (как в output)
    push eax
    mov eax, edi
    sub eax, VIDEO_MEM
    xor edx, edx
    mov ecx, ROW_SIZE
    div ecx             ; eax = номер строки, edx = смещение внутри строки
    sub edi, edx        ; вернуться в начало текущей строки
    add edi, ROW_SIZE   ; перейти на следующую
    
    mov eax, ROW_SIZE
    imul eax, 25
    add eax, VIDEO_MEM
    cmp edi, eax
    jge .scroll
    
    pop eax
    ret

.scroll:
	push esi
	push ecx
	push eax
	
	cld
	mov esi, VIDEO_MEM
	mov edi, esi
	add esi, ROW_SIZE
	mov ecx, ROW_SIZE
	imul ecx, 24
	shr ecx, 2
	rep movsd
	
	mov edi, ROW_SIZE
	imul edi, 24
	add edi, VIDEO_MEM
    mov ecx, 160
    shr ecx, 2
    mov eax, 0x0720            ; ' ' + WHITE_BLACK (0x07)
    rep stosd                 ; залить всё
	
	pop eax
	pop ecx
	pop esi
	
	mov edi, VIDEO_MEM + ROW_SIZE * 24
	
	ret
	
.backspace:
    cmp edi, VIDEO_MEM
    jbe .ret
    sub edi, 2
    mov byte [edi], 0x20   ; пробел
    mov byte [edi+1], 0x07

.ret:
    ret
    
read_sector_lba48:
	pusha
	push es
	mov ax, 0x10
    mov es, ax
	mov dx, 0x1F7
	mov ecx, 1000000

.wait_ready: ; ожидание готовности контроллера
	dec ecx
	jz .error_no_disk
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
    
    mov ecx, 1000000
    
.wait_drq:
	dec ecx
	jz .error_no_disk
	
    in al, dx
    test al, 0x80
    jnz .wait_drq
    test al, 0x01
    je .read_done
    test al, 0x08
    jz .wait_drq

    mov ecx, 256
    mov dx, 0x1F0
    rep insw

.read_done:
	pop es
    popa
    ret

.error_no_disk:
    mov dword [var_type_out], 101
    call output
	pop es
    popa
    ret

    
; cluster_low / cluster_high — LBA как в read_sector_lba48
; esi — адрес буфера для записи
write_sector_lba48:
    push ax
    push bx
    push cx
    push dx
    push esi
    push edi
    
    	push es
	mov ax, 0x10
    mov es, ax

    mov dx, 0x1F7
	mov ax, 0x10
    mov es, ax
    
    mov ecx, 1000000

.wait_ready:
	dec ecx
	jz .error_no_disk
	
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
    
    mov ecx, 1000000
    
.wait_drq:
	dec ecx
	jz .error_no_disk
	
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

	pop es
    pop edi
    pop esi
    pop dx
    pop cx
    pop bx
    pop ax
    clc
    ret

.error_no_disk:
    mov dword [var_type_out], 101
    call output

.error:    
    mov ah, al
    
    pop es
    pop edi
    pop esi
    pop dx
    pop cx
    pop bx
    add sp, 2
    stc
    ret
    
