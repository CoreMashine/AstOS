struc DIR_ENTRY
    .name:          resb 8
    .ext:           resb 3
    .attr:          resb 1
    .nt_reserved:   resb 1
    .create_tenths: resb 1
    .create_time:   resw 1
    .create_date:   resw 1
    .access_date:   resw 1
    .cluster_high:  resw 1
    .mod_time:      resw 1
    .mod_date:      resw 1
    .cluster_low:   resw 1
    .file_size:     resd 1
endstruc

extern output
extern print_char
extern var_type_out
extern clear

extern keyboard_input
extern scancode_to_ascii
extern scancode_to_ascii_shift

extern ctrl_flag
extern shift_flag
extern color
extern give_cluster
extern read_cluster
extern write_cluster

extern find_free
extern fat_put
extern fat_flush
extern dir_to_adress
extern cluster_buffer

extern now_directory
extern cluster_high
extern cluster_low
extern editor_mode
extern extended_input
extern cursor_init

extern fs_type
extern tafas_read
extern tafas_sync

extern alloc_disk_cluster
extern write_sector_lba48
extern read_sector_lba48

global edit_file

VIDEO_MEM equ 0xB8000
ROW_SIZE  equ 160

section .data
    edit_saved db "Saved.", 0
    edit_asked db "Unsaved changes! Ctrl+C again - exit, Ctrl+O - save.", 0

section .bss
    edit_buf  resb 4096           ; текст файла
    edit_off  resd 1              ; смещение записи файла внутри кластера каталога
    edit_clus resd 1              ; первый кластер файла
    edit_len  resd 1              ; длина текста в буфере
    edit_cur  resd 1              ; позиция курсора в буфере
    edit_flag resb 1              ; 1 = текст изменён после последнего сохранения
    edit_ask  resb 1              ; 1 = предупреждение о выходе уже выведено
    edit_seen resb 1              ; 1 = курсор отрисован на текущем проходе
    edit_clr  resb 1              ; исходный атрибут цвета на время инверсии
    edit_col  resd 1              ; колонка курсора для Up/Down
    
    edit_node_ptr   resd 1        ; указатель на memtable_node для TAFAS
	tafas_next_save resd 1        ; временное хранение next-указателя

section .text

; текстовый редактор
; eax = DIR_ENTRY*
edit_file:
    pushad
    cld
    test eax, eax
    jz .done
		
	cmp byte [fs_type], 1
	je .init_tafas_te
	jmp .init_fat32_te

.init_fat32_te:
    sub eax, cluster_buffer
    mov [edit_off], eax
    mov eax, cluster_buffer
    add eax, [edit_off]

    ; номер первого кластера файла
    movzx ecx, word [eax + DIR_ENTRY.cluster_high]
    shl ecx, 16
    movzx edx, word [eax + DIR_ENTRY.cluster_low]
    or ecx, edx
    mov [edit_clus], ecx

    ; файл больше кластера не откроется
    mov eax, [eax + DIR_ENTRY.file_size]
    cmp eax, 4096
    ja .too_big
    mov [edit_len], eax

    ; обнулить буфер
    mov edi, edit_buf
    mov ecx, 1024
    xor eax, eax
    cld
    rep stosd

    ; чтение кластера файла в буфер
    mov ecx, [edit_clus]
    test ecx, ecx
    jz .empty
    call read_cluster
    mov esi, cluster_buffer
    mov edi, edit_buf
    mov ecx, [edit_len]
    rep movsb
    jmp .loaded

.init_tafas_te:
	mov [edit_node_ptr], eax
	mov dword [edit_clus], 0
	mov eax, [eax + 16] ; размер
	cmp eax, 4092
	ja .too_big
	
	mov [edit_len], eax
	mov edi, edit_buf
	mov ecx, 1024
	xor eax, eax
	cld
	rep stosd
	
	mov eax, [edit_node_ptr]
	mov ecx, edit_buf
	mov edx, [edit_len]
	xor esi, esi
	call tafas_read
	jmp .loaded

.empty:
    mov dword [edit_len], 0

.loaded:
    mov dword [edit_cur], 0
    mov byte [edit_flag], 0
    mov byte [edit_ask], 0
    mov byte [editor_mode], 1     ; E0-клавиши идут в extended_input
    mov byte [cursor_init], 0
    mov byte [keyboard_input], 0
    mov byte [extended_input], 0

.redraw:
    mov byte [edit_ask], 0
    call edit_draw

; опрос буферов до hlt
.wait:
    movzx eax, byte [extended_input]
    test al, al
    jnz .ext_key
    movzx eax, byte [keyboard_input]
    test al, al
    jnz .got_key
    hlt
    
    jmp .wait

.got_key:
    mov byte [keyboard_input], 0
    test al, 0x80                 ; отпускание
    jnz .wait
    cmp byte [ctrl_flag], 0
    je .plain
    
    cmp al, 0x18                  ; Ctrl+O
    je .save
    cmp al, 0x1F                  ; Ctrl+S
    je .save
    cmp al, 0x2E                  ; Ctrl+C
    je .exit
    cmp al, 0x2D                  ; Ctrl+X
    je .exit
    
    jmp .wait

.ext_key:
    mov byte [extended_input], 0
    cmp al, 0x4B                  ; Left
    je .left
    cmp al, 0x4D                  ; Right
    je .right
    cmp al, 0x48                  ; Up
    je .up
    cmp al, 0x50                  ; Down
    je .down
    cmp al, 0x47                  ; Home
    je .home
    cmp al, 0x4F                  ; End
    je .endk
    cmp al, 0x53                  ; Delete
    je .del
    
    jmp .wait

.plain:
    cmp al, 0x1C
    je .newline
    cmp al, 0x0E
    je .bs
    
    cmp al, 0x39
    ja .wait

    ; выбор таблицы по состоянию Shift
    movzx ebx, al
    cmp byte [shift_flag], 0
    je .lower
    
    movzx eax, byte [scancode_to_ascii_shift + ebx]
    jmp .trans
    
.lower:
    movzx eax, byte [scancode_to_ascii + ebx]
    
.trans:
    test al, al
    jz .wait

; вставка символа AL в позицию курсора
.insert:
    mov ebx, [edit_len]
    cmp ebx, 4092
    jae .wait
    
    mov ecx, [edit_len]
    sub ecx, [edit_cur] ; размер сдвигаемого хвоста
    mov esi, edit_buf
    add esi, ebx
    
    dec esi ; сдвиг вправо копируем с конца
    mov edi, esi
    inc edi
    std
    rep movsb
    
    cld
    mov edi, edit_buf
    add edi, [edit_cur]
    mov [edi], al
    
    inc dword [edit_len]
    inc dword [edit_cur]
    mov byte [edit_flag], 1
    jmp .redraw

.newline:
    mov al, 10
    jmp .insert

; Backspace: удалить символ перед курсором
.bs:
    cmp dword [edit_cur], 0
    je .wait
    
    mov ecx, [edit_len]
    sub ecx, [edit_cur]
    mov esi, edit_buf
    add esi, [edit_cur]
    mov edi, esi
    dec edi
    cld
    rep movsb
    
    dec dword [edit_len]
    dec dword [edit_cur]
    mov byte [edit_flag], 1
    jmp .redraw

; Delete: удалить символ под курсором
.del:
    mov eax, [edit_cur]
    cmp eax, [edit_len]
    jae .wait
    
    mov ecx, [edit_len]
    sub ecx, [edit_cur]
    dec ecx
    
    mov esi, edit_buf
    add esi, [edit_cur]
    mov edi, esi
    inc esi
    cld
    rep movsb
    
    dec dword [edit_len]
    mov byte [edit_flag], 1
    jmp .redraw

.left:
    cmp dword [edit_cur], 0
    je .wait
    
    dec dword [edit_cur]
    jmp .redraw

.right:
    mov eax, [edit_cur]
    cmp eax, [edit_len]
    jae .wait
    
    inc dword [edit_cur]
    jmp .redraw

; Home: начало текущей строки
.home:
    mov ebx, [edit_cur]
    
.home_loop:
    test ebx, ebx
    jz .home_done
    cmp byte [edit_buf + ebx - 1], 10
    je .home_done
    dec ebx
    jmp .home_loop
    
.home_done:
    mov [edit_cur], ebx
    jmp .redraw

; End: позиция перед переводом строки
.endk:
    mov ebx, [edit_cur]
    
.end_loop:
    cmp ebx, [edit_len]
    jae .end_done
    cmp byte [edit_buf + ebx], 10
    je .end_done
    
    inc ebx
    jmp .end_loop
    
.end_done:
    mov [edit_cur], ebx
    jmp .redraw

; Up
.up:
    mov ebx, [edit_cur]
    
.up_start:
    test ebx, ebx
    jz .up_top
    cmp byte [edit_buf + ebx - 1], 10
    je .up_prev
    dec ebx
    jmp .up_start
    
.up_prev:
    mov edx, [edit_cur]
    sub edx, ebx
    dec ebx
    mov esi, ebx
    
.up_scan:
    test ebx, ebx
    jz .up_set
    cmp byte [edit_buf + ebx - 1], 10
    
    je .up_set
    dec ebx
    jmp .up_scan
    
.up_set:
    mov ecx, esi
    sub ecx, ebx ; длина предыдущей строки
    cmp edx, ecx
    jbe .up_put
    mov edx, ecx
    
.up_put:
    add ebx, edx
    mov [edit_cur], ebx
    jmp .redraw
    
.up_top:
    mov dword [edit_cur], 0
    jmp .redraw

; Down
.down:
    mov ebx, [edit_cur]
    mov edx, ebx
    
.down_start:
    test edx, edx
    jz .down_col
    cmp byte [edit_buf + edx - 1], 10
    je .down_col
    dec edx
    jmp .down_start
    
.down_col:
    sub ebx, edx
    mov [edit_col], ebx
    mov esi, [edit_cur]
    
.down_end:
    cmp esi, [edit_len]
    jae .wait ; следующей строки нет
    cmp byte [edit_buf + esi], 10
    je .down_next
    
    inc esi
    jmp .down_end
    
.down_next:
    inc esi ; начало следующей строки
    mov edi, esi
    
.down_len:
    cmp edi, [edit_len]
    jae .down_set
    cmp byte [edit_buf + edi], 10
    je .down_set
    
    inc edi
    jmp .down_len
    
.down_set:
    sub edi, esi ; длина следующей строки
    mov ebx, [edit_col]
    cmp ebx, edi
    jbe .down_put
    mov ebx, edi
    
.down_put:
    add esi, ebx
    mov [edit_cur], esi
    jmp .redraw

.save:
    call edit_save
    mov byte [edit_ask], 0
    call edit_draw
    cmp byte [edit_flag], 0
    jne .wait
    
    mov esi, edit_saved
    call edit_status
    jmp .wait

; выход
.exit:
    cmp byte [edit_flag], 0
    je .done
    cmp byte [edit_ask], 0
    jne .done
    
    mov byte [edit_ask], 1
    mov esi, edit_asked
    call edit_status
    
    jmp .wait

.too_big:
    mov dword [var_type_out], 36
    call output
    mov dword [var_type_out], 0

.done:
    mov byte [editor_mode], 0
    mov byte [cursor_init], 0
    mov byte [keyboard_input], 0
    mov byte [extended_input], 0
    popad
    ret

; отрисовка буфера
edit_draw:
    pushad
    mov edi, VIDEO_MEM
    mov ecx, (25*80)/2
    mov eax, 0x0720
    cld
    rep stosd

    mov edi, VIDEO_MEM
    mov esi, edit_buf
    xor ebx, ebx                  ; смещение в буфере
    mov byte [edit_seen], 0
    mov ebp, [edit_cur]           ; позиция курсора

.loop:
    cmp ebx, [edit_len]
    jae .tail
    cmp ebx, ebp
    jne .char
    
    mov byte [edit_seen], 1
    mov al, [esi]
    cmp al, 10
    je .char_nl
    call edit_inv
    inc esi
    inc ebx
    jmp .next

; курсор на переводе строки: инверсный пробел в конце строки
.char_nl:
    mov al, ' '
    call edit_inv
    lodsb
    movzx eax, al
    
    call print_char
    inc ebx
    jmp .next

.char:
    lodsb
    movzx eax, al
    call print_char
    inc ebx

; после курсора до 23-й строки прокрутки дальше не будет
.next:
    cmp byte [edit_seen], 0
    je .loop
    cmp edi, VIDEO_MEM + ROW_SIZE * 23
    jb .loop
    jmp .done

; курсор в конце текста
.tail:
    cmp ebx, ebp
    jne .done
    mov byte [edit_seen], 1
    mov al, ' '
    call edit_inv

.done:
    popad
    ret

; печать символа AL с инвертированным атрибутом цвета
edit_inv:
    push ebx
    movzx eax, al
    mov bl, [color]
    mov [edit_clr], bl
    mov bh, bl
    
    shl bl, 4
    shr bh, 4
    or bl, bh
    mov [color], bl
    call print_char
    
    mov bl, [edit_clr]
    mov [color], bl
    pop ebx
    ret

; строка состояния в 24-й строке экрана, esi = текст
edit_status:
    pushad
    
    cld
    mov edi, VIDEO_MEM + ROW_SIZE * 24
    mov eax, 0x7020
    mov ecx, ROW_SIZE / 4
    rep stosd
    mov edi, VIDEO_MEM + ROW_SIZE * 24
    
.loop:
    lodsb
    test al, al
    jz .done
    stosb
    mov al, 0x70
    stosb
    jmp .loop
    
.done:
    popad
    ret

edit_save:
    pushad
    cld
    cmp byte [fs_type], 1
    je .tafas_save

    ; у нового файла кластера ещё нет
    mov ecx, [edit_clus]
    test ecx, ecx
    jnz .have_clus
    call find_free
    test eax, eax
    jz .fail
    
    mov ecx, eax
    mov [edit_clus], ecx
    mov eax, 0x0FFFFFF8
    call fat_put
    call fat_flush

.have_clus:
    mov esi, edit_buf
    mov edi, cluster_buffer
    mov ecx, 1024
    cld
    rep movsd
    
    mov ecx, [edit_clus]
    call write_cluster

    ; запись каталога: номер кластера и размер файла
    mov eax, now_directory
    call dir_to_adress
    test eax, eax
    jz .done
    
    movzx ecx, word [eax + DIR_ENTRY.cluster_high]
    shl ecx, 16
    movzx edx, word [eax + DIR_ENTRY.cluster_low]
    or ecx, edx
    mov ebp, ecx
    call read_cluster ; вернуть каталог в cluster_buffer
    
    mov ebx, cluster_buffer
    add ebx, [edit_off]
    mov ecx, [edit_clus]
    mov word [ebx + DIR_ENTRY.cluster_low], cx
    shr ecx, 16
    
    mov word [ebx + DIR_ENTRY.cluster_high], cx
    mov eax, [edit_len]
    mov dword [ebx + DIR_ENTRY.file_size], eax

    ; архивный бит
    or byte [ebx + DIR_ENTRY.attr], 0x20
    mov ecx, ebp
    call write_cluster
    mov byte [edit_flag], 0

.done:
    popad
    ret

.fail:
    mov dword [var_type_out], 36
    call output
    mov dword [var_type_out], 0
    jmp .done
    
.tafas_save:
	mov eax, [edit_node_ptr]
	test eax, eax
	jz .fail
	mov ebx, eax
	mov eax, [ebx + 25] ; LBA
	test eax, eax
	jnz .have_tafas_clus
	call alloc_disk_cluster
	test eax, eax
	jz .fail
	mov [ebx + 25], eax
	
.have_tafas_clus:
	mov [cluster_low], eax
	mov dword [cluster_high], 0
	mov edi, cluster_buffer
	mov ecx, 8
	
.read_tafas_cluster:
	push ecx
	
	call read_sector_lba48
	add dword [cluster_low], 1
	add edi, 512
	
	pop ecx
	
	dec ecx
	jnz .read_tafas_cluster
	mov eax, [cluster_buffer + 4092]
	mov [tafas_next_save], eax
	
	mov esi, edit_buf
	mov edi, cluster_buffer
	mov ecx, 1023
	cld
	rep movsd
	
	mov eax, [tafas_next_save]
	mov [cluster_buffer + 4092], eax
	mov eax, [ebx + 25]
	mov [cluster_low], eax
	mov dword [cluster_high], 0
	mov esi, cluster_buffer
	mov ecx, 8
	
.write_tafas_cluster:
	push ecx
	
	call write_sector_lba48
	add dword [cluster_low], 1
	add esi, 512
	
	pop ecx
	
	dec ecx
	jnz .write_tafas_cluster
	mov eax, [edit_len]
	mov [ebx + 16], eax
	
	call tafas_sync
	mov byte [edit_flag], 0
	
	jmp .done
