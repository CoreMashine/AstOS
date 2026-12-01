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
extern ctrl_flag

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
extern write_cluster

global edit_file

VIDEO_MEM equ 0xB8000

section .bss
    edit_buf  resb 4096
    edit_off  resd 1
    edit_clus resd 1
    edit_len  resd 1
    
section .text
; текстовый редактор
; eax = DIR_ENTRY*
edit_file:
	pushad
    test eax, eax
    jz .done
    sub eax, cluster_buffer
    mov [edit_off], eax
    mov eax, cluster_buffer
    add eax, [edit_off]

    movzx ecx, word [eax + DIR_ENTRY.cluster_high]
    shl ecx, 16
    movzx edx, word [eax + DIR_ENTRY.cluster_low]
    or ecx, edx
    mov [edit_clus], ecx
    mov eax, [eax + DIR_ENTRY.file_size]
    cmp eax, 4096
    jbe .sz_ok
    mov eax, 4096
    
.sz_ok:
    mov [edit_len], eax

    mov edi, edit_buf
    mov ecx, 1024
    xor eax, eax
    cld
    rep stosd
    mov ecx, [edit_clus]
    test ecx, ecx
    jz .redraw
    call read_cluster
    mov esi, cluster_buffer
    mov edi, edit_buf
    mov ecx, [edit_len]
    rep movsb

.redraw:
    call edit_draw
    
.wait:
    hlt
    movzx eax, byte [keyboard_input]
    test al, al
    jz .wait
    mov byte [keyboard_input], 0
    test al, 0x80
    jnz .wait
    cmp byte [ctrl_flag], 0
    je .plain
    cmp al, 0x18                 ; Ctrl+O
    je .save
    cmp al, 0x2D                 ; Ctrl+X
    je .done
    jmp .wait
    
.plain:
    cmp al, 0x1C
    je .newline
    cmp al, 0x0E
    je .bs
    cmp al, 0x39
    ja .wait
    movzx ebx, al
    movzx eax, byte [scancode_to_ascii + ebx]
    test al, al
    jz .wait
    mov ebx, [edit_len]
    cmp ebx, 4096
    jae .wait
    mov [edit_buf + ebx], al
    inc dword [edit_len]
    jmp .redraw
    
.newline:
    mov ebx, [edit_len]
    cmp ebx, 4096
    jae .wait
    mov byte [edit_buf + ebx], 10
    inc dword [edit_len]
    jmp .redraw
    
.bs:
    cmp dword [edit_len], 0
    je .wait
    dec dword [edit_len]
    jmp .redraw
    
.save:
    call edit_save
    jmp .redraw
    
.done:
	popad
	ret

edit_draw:
	pushad
    mov edi, VIDEO_MEM
    mov ecx, (25*80)/2
    mov eax, 0x0720
    cld
    rep stosd
    mov edi, VIDEO_MEM
    mov esi, edit_buf
    mov ecx, [edit_len]
    
.loop:
    test ecx, ecx
    jz .done
    lodsb
    movzx eax, al
    call print_char
    dec ecx
    jmp .loop
    
.done:
	popad
	ret

edit_save:
	pushad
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

    mov eax, now_directory
    call dir_to_adress
    test eax, eax
    jz .done
    movzx ecx, word [eax + DIR_ENTRY.cluster_high]
    shl ecx, 16
    movzx edx, word [eax + DIR_ENTRY.cluster_low]
    or ecx, edx
    mov ebp, ecx
    call read_cluster

    mov ebx, cluster_buffer
    add ebx, [edit_off]
    mov ecx, [edit_clus]
    mov word [ebx + DIR_ENTRY.cluster_low], cx
    shr ecx, 16
    
    mov word [ebx + DIR_ENTRY.cluster_high], cx
    mov eax, [edit_len]
    mov dword [ebx + DIR_ENTRY.file_size], eax
    mov byte [ebx + DIR_ENTRY.attr], 0x20
    mov ecx, ebp
    call write_cluster
    
.done:
	popad
	ret
	
.fail:
    mov dword [var_type_out], 36
    call output
    mov dword [var_type_out], 0
    jmp .done
    
