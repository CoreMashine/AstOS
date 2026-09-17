extern get_mem_simple

section .data
    buffer_copy_cluster resb 0x640000      ; 10 МБ
    buffer_size equ 0x640000
    flags db 1  ; 0x01 - работает/не работает (сейчас)
				; 0x02 - надо начать/не надо
				; 0x04 - есть ли в lsm что надо перевести
				; 0x08 - включен/выключен вообще (пользователем)
				; 0x10 - 
				; 0x20 - 
				; 0x40 - 
				; 0x80 - 

section .text
	
deamon:
	ret
