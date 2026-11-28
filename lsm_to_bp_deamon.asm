extern new_record
extern buffer_name_deamon
extern take_adress_lsm
extern delete_lsm

global deamon
global init_deamon
global flags

section .data
    buffer_size equ 0x640000
    flags db 0x08  ; 0x01 - работает/не работает (сейчас)
                   ; 0x02 - надо начать/не надо
                   ; 0x04 - есть ли в lsm что надо перевести
                   ; 0x08 - включен/выключен вообще (пользователем)
                   ; 0x10 - последняя операция завершилась ошибкой
                   ; 0x20 - перевод поставлен на паузу
                   ; 0x40 - нужен полный пересбор B+ tree
                   ; 0x80 - запрошена остановка

section .bss
    buffer_copy_cluster resb 0x640000      ; 6.25 МБ
    
section .text
    
init_deamon:
    mov byte [flags], 0x08  ; Инициализация. включен пользователем, но не работает
    ret
    
deamon:
    ; проверки
    or byte [flags], 0x01

    test byte [flags], 0x08
    jz .done

    test byte [flags], 0x04
    jz .done

    test byte [flags], 0x20
    jnz .done

    test byte [flags], 0x80
    jnz .done

.loop:
    ; Повторная проверка паузы и остановки
    test byte [flags], 0x80
    jnz .done
    test byte [flags], 0x20
    jnz .done

    call take_adress_lsm
    
    ; записей больше нет
    test edi, edi
    jz .done_all_good
    
    ; адрес в eax
    mov eax, edi
    call lsm_to_bp_one
    
    ; к обработке следующей записи
    jmp .loop

.done:
    ; -флаг работает
    xor byte [flags], 0x01
    ret

.done_all_good:
    and byte [flags], 0xFB
    xor byte [flags], 0x01
    ret
    
lsm_to_bp_one: 
    ; eax - указатель на структуру lsm
    push ebx
    push esi
    push edi
    
    test eax, eax
    jz .ret
    
    cld
    cmp dword [eax + 4], 0x00
    je .ret
    
    ; имя (8 байт)
    mov esi, [eax + 4] 
    mov edi, buffer_name_deamon
    mov ecx, 2
    rep movsd

    ; расширение (3 байта)
    mov esi, [eax + 20] 
    lea edi, [buffer_name_deamon + 8]
    mov ecx, 3
    rep movsb

    mov ebx, [eax + 25]
    
    call delete_lsm
    call new_record

.ret:
    pop edi
    pop esi
    pop ebx
    ret
    
; ключ б+ дерева - имя из lsm
