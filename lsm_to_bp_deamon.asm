extern new_record
extern buffer_name_deamon
extern bpt_find
extern heap_start_lsm
extern heap_pos_lsm

extern tafas_sync

global deamon
global init_deamon
global flags

section .data
    flags db 0x08  ; 0x01 - работает/не работает (сейчас)
                   ; 0x02 - надо начать/не надо
                   ; 0x04 - есть ли в lsm что надо перевести
                   ; 0x08 - включен/выключен вообще (пользователем)
                   ; 0x10 - последняя операция завершилась ошибкой
                   ; 0x20 - перевод поставлен на паузу
                   ; 0x40 - нужен полный пересбор B+ tree
                   ; 0x80 - запрошена остановка

section .text

init_deamon:
    mov byte [flags], 0x08 ; Инициализация. включен пользователем, но не работает
    ret

deamon:
	; проверки
    test byte [flags], 0x08
    jz .ret
    
    test byte [flags], 0x04
    jz .ret
    
    test byte [flags], 0x20
    jnz .ret
    
    test byte [flags], 0x80
    jnz .ret
    
    or byte [flags], 0x01

    mov esi, heap_start_lsm
    
.loop:
	; повторная проверка паузы и остановки
    test byte [flags], 0x80
    jnz .done
    
    test byte [flags], 0x20
    jnz .done
    
    ; записей больше нет
    cmp esi, [heap_pos_lsm]
    jae .done_all_good
    
    mov eax, esi
    call lsm_to_bp_one
    
    ; к обработке следующей записи
    add esi, 32                  ; NODE_HDR
    jmp .loop

.done:                           ; пауза/остановка
	; -флаг работает
    and byte [flags], ~0x01
    
.ret:
    ret
    
.done_all_good:
    and byte [flags], ~(0x01 | 0x04)
    call tafas_sync
    ret

; eax = memtable_node*
lsm_to_bp_one:
    push ebx
    push esi
    push edi
    
    test eax, eax
    jz .ret
    
    cmp dword [eax + 0], 0       ; id=0 — удалён
    je .ret
    
    cmp byte [eax + 4], 0x20     ; мусорное имя
    jb .ret
    
    mov ebx, eax
    
    cld
    lea esi, [eax + 4]           ; имя 8 байт
    mov edi, buffer_name_deamon
    mov ecx, 2
    rep movsd
    
    lea esi, [ebx + 20]          ; расширение 3 байта
    lea edi, [buffer_name_deamon + 8]
    mov ecx, 3
    rep movsb
    
    mov eax, [ebx + 12]          ; parent_id
    call bpt_find                ; уже в B+
    test eax, eax
    jnz .ret
    
    call new_record              ; ebx != 0 - вставит существующий узел
    
.ret:
    pop edi
    pop esi
    pop ebx
    ret
