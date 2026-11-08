extern new_record
extern buffer_name_deamon

global deamon
global init_deamon

section .data
    buffer_size equ 0x640000
    flags db 1  ; 0x01 - работает/не работает (сейчас)
				; 0x02 - надо начать/не надо
				; 0x04 - есть ли в lsm что надо перевести
				; 0x08 - включен/выключен вообще (пользователем)
				; 0x10 - последняя операция завершилась ошибкой
				; 0x20 - перевод поставлен на паузу
				; 0x40 - нужен полный пересбор B+ tree
				; 0x80 - запрошена остановка

sectiion .bss
	buffer_copy_cluster resb 0x640000      ; 10 МБ
	
section .text
	
init_deamon:
	mov flags, 0b00010000
	ret
	
deamon:
	; проверки
	or flags, 0x01
	push al
	mov al, [flags]
	and al, 0x08
	cmp al, 0
	je .done

	mov al, [flags]
	and al, 0x04
	cmp al, 0
	je .done
	
	mov al, [flags]
	and al, 0x20
	cmp al, 0
	je .done
	
	pop al
	
	; демон
	call take_adress_lsm
	mov eax, edi
	cmp eax, 0
	je .done_all_good
	
	call lsm_to_bp_one
	
	xor flags, 0x01
	ret

.done:
	xor flags, 0x01
	pop al
	ret

.done_all_good:
	xor flags, 0x04
	xor flags, 0x01
	ret
	
lsm_to_bp_one: ; перевод одной записи из лсм в б+. eax указатель на структуру lsm
	push ebx
	
	cld
	cmp [eax + 4], 0x00
	je .ret
	mov esi, [eax + 4] ; имя
	mov edi, buffer_name_deamon
	mov ecx, 2
	rep movsd

	cld
	mov esi, [eax + 20] ; расширение
	lea edi, [buffer_name_deamon + 8]
	mov ecx, 3
	rep movsb

	mov ebx, [eax + 25]
	
	call delete_lsm
	call new_record
	pop ebx

.ret:
	ret

; ключ б+ дерева - имя из lsm

