; Tree-based Astankov File Allocation System

struc memtable_node
    .id:         resd 1      ; 0  — id
    .name:       resd 1      ; 4  — имя
    .parent_id:  resd 1      ; 8  — id родителя
    .size:       resd 1      ; 12 — размер
    .ext:        resd 1      ; 16 — расширение (используются младшие 24 бита)
    .flags:      resb 1      ; 20 — флаги
    .ptr:        resb 4      ; 21 — указатель
    .pad:        resb 7      ; 29 - выравнивание
endstruc

NODE_HDR equ 32
BPT_LEAF_SIZE equ 64
BPT_INTERNAL_SIZE equ 64
CLUSTER_SIZE equ 4096
FIRST_CLUSTER_OFFSET equ 0x1000

; максимальное число ключей в одном узле
BPT_M equ 7
BPT_CHILDREN equ 8
; минимум
BPT_MIN equ 3

; лист B+ дерева
struc bpt_leaf_node
    .is_leaf:   resb 1              ; 0  флаг: 1 = лист
    .n_keys:    resb 1              ; 1  текущее число ключей
    .pad:       resb 2              ; 2  выравнивание, чтобы keys были по смещению 4
    .keys:      resd BPT_M          ; 4  ключи [0 .. n_keys-1]
    .values:    resd BPT_M          ; 4 + 4*BPT_M  указатели
    .next:      resd 1              ; 4 + 8*BPT_M  следующий лист
endstruc

; внутренний узел B+ дерева
struc bpt_internal_node
    .is_leaf:   resb 1              ; 0  флаг: 0 = внутренний
    .n_keys:    resb 1              ; 1  текущее число ключей
    .pad:       resb 2              ; 2  выравнивание
    .keys:      resd BPT_M          ; 4  ключи [0 .. n_keys-1]
    .children:  resd BPT_CHILDREN   ; 4 + 4*BPT_M  дети [0 .. n_keys]
endstruc

extern name
extern ext
extern output
extern var_type_out

section .data
    current_id dd 1 ;текущий id lsm
    id_parent dd 1 ;id родителя лсм                 ; -1 - нет (корневой)
    
    id_find dd 1 ;id который надо найти б+
    id_find_2 dd 1 ;2 id конца 
    
    heap_pos dd 0
    
    cluster_buffer resb 4096

section .bss
    heap_start resb 65536           ; пул памяти

section .text

; аллокатор для take_adress_lsm
; Возвращает указатель в eax или 0 если место кончилось
pool_alloc:
    push ebx
    mov eax, [heap_pos]
    test eax, eax
    jnz .have_pos
    mov eax, heap_start
    
.have_pos:
    lea ebx, [eax + NODE_HDR]
    cmp ebx, heap_start + 65536
    ja .oom
    mov [heap_pos], ebx
    pop ebx
    ret
    
.oom:
    xor eax, eax
    pop ebx
    ret

take_adress_lsm: ; -> edi - указатель на структуру
    call pool_alloc
    mov edi, eax
    ret

; вход id, name, ext (24 бита)
; выход eax = указатель или 0
memtable_new:
    pusha                           ; сохраняет EAX по смещению [esp+28]

    call take_adress_lsm
    test edi, edi
    jz .fail

    mov ebx, edi

    mov eax, [current_id]
    mov [ebx + memtable_node.id], eax ; 0 - раздел корневой

    mov eax, [name]
    mov [ebx + memtable_node.name], eax

    mov eax, [ext]
    and eax, 0x00FFFFFF
    mov [ebx + memtable_node.ext], eax

    mov eax, [id_parent]
    mov [ebx + memtable_node.parent_id], eax

    mov dword [ebx + memtable_node.size], 0
    mov byte [ebx + memtable_node.flags], 0
    
    mov eax, [current_id]
    call .take_adress_cluster
    mov [ebx + memtable_node.ptr], eax

    inc dword [current_id]

    mov [esp+28], ebx               ; указатель туда, где лежит сохранённый EAX
    jmp .done

.fail:
    xor eax, eax
    mov [esp+28], eax               ; 0 через popa

    mov dword [var_type_out], 46
    call output
    mov dword [var_type_out], 0

.done:
    popa                            ; восстанавливает
    ret

.read_lsm:
	mov eax, [current_id]
	call .take_adress_cluster
	ret

.take_adress_cluster: ; eax(id) - -> eax(adress)
	push edi
	mov edi, [current_id] ; addr = FIRST_CLUSTER_OFFSET + (id - 1) * CLUSTER_SIZE
	dec edi
	imul edi, CLUSTER_SIZE
	add edi, FIRST_CLUSTER_OFFSET
	
    mov eax, [edi + memtable_node.ptr + 4]
    push edi
    ret








; B+
bpt_alloc_leaf:
    push ebx
    mov eax, [heap_pos]
    test eax, eax
    jnz .have_pos
    mov eax, heap_start
    
.have_pos:
    lea ebx, [eax + BPT_LEAF_SIZE]
    cmp ebx, heap_start + 65536
    ja .oom
    mov [heap_pos], ebx
    pop ebx
    ret
    
.oom:
    xor eax, eax
    pop ebx
    ret

bpt_alloc_internal:
    push ebx
    mov eax, [heap_pos]
    test eax, eax
    jnz .have_pos
    mov eax, heap_start
    
.have_pos:
    lea ebx, [eax + BPT_INTERNAL_SIZE]
    cmp ebx, heap_start + 65536
    ja .oom
    mov [heap_pos], ebx
    pop ebx
    ret
    
.oom:
    xor eax, eax
    pop ebx
    ret

range:
    ; ebx = указатель на лист начала
    
    movzx ecx, byte [ebx + bpt_leaf_node.n_keys]
    lea esi, [ebx + bpt_leaf_node.keys]
    lea edi, [ebx + bpt_leaf_node.values]
    xor edx, edx
    
.check:
    cmp edx, ecx
    jae .next_leaf
    mov eax, [esi + edx*4]         ; ключ
    cmp eax, [id_find]
    jb .skip
    cmp eax, [id_find_2]
    ja .done
    
    push esi
    push edi
    push ecx
    push edx
    mov esi, [edi + edx*4]         ; указатель на кластер
    mov edi, cluster_buffer
    push edi
    mov ecx, 4096
    cld
    rep movsb
    pop edi
    ; тут cluster_buffer содержит данные
    pop edx
    pop ecx
    pop edi
    pop esi
    
.skip:
    inc edx
    jmp .check
    
.next_leaf:
    mov ebx, [ebx + bpt_leaf_node.next]
    test ebx, ebx
    jnz .range
    
.done:
    ret
	
open_bp: ; TODO
    ret

go_bp:
    ret

copy_bp:
    ret

insert_bp:
	ret

delete_bp:
	ret

split_bp:
	ret

merge_bp: ; ebx - левый, eax - правый
	push edi
	push edx
	push esi
	xor edx, edx ; колво операций пройденных
	movzx esi, byte [ebx + bpt_leaf_node.n_keys]  ; колво оставшихся
	
.merge_bp_f:
	mov dword edi, [ebx + bpt_leaf_node.keys + edx*4]
	
	push esi
	xor esi, BPT_M ; esi = BPT_M - esi
	mov dword [eax + bpt_leaf_node.keys + esi*4], edi
	pop esi
	
	inc edx
	dec esi
	cmp esi, 0
	jne .merge_bp_f
	
	pop esi
	pop edx
	pop edi
	ret

update_bp:
	ret
