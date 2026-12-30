; Tree-based Astankov File Allocation System

struc memtable_node
    .id:         resd 1      ; 0  — id
    .name:       resd 2      ; 4  — имя
    .parent_id:  resd 1      ; 12  — id родителя
    .size:       resd 1      ; 16 — размер
    .ext:        resd 1      ; 20 — расширение (используются младшие 24 бита)
    .flags:      resb 1      ; 24 — флаги
    .ptr:        resb 4      ; 25 — указатель
    .pad:        resb 3      ; 29 - выравнивание
endstruc

NODE_HDR             equ 32
BPT_LEAF_SIZE        equ 4096
BPT_INTERNAL_SIZE    equ 3072
CLUSTER_SIZE         equ 4096

; sector0 = инфо-суперблок, слот A = 1..129, слот B = 130..258
LSM_MAX_NODES equ 2048                                  ; 64 КБ / 32
LSM_DATA_SECT equ (LSM_MAX_NODES * NODE_HDR + 511) / 512 ; 128 секторов данных
LSM_SLOT_SECT equ LSM_DATA_SECT + 1                     ; 129: заголовок + данные
LSM_SLOT_A    equ 1
LSM_SLOT_B    equ 1 + LSM_SLOT_SECT                     ; 130
LSM_MAGIC     equ 'TAFS'

; данные кластеров
FIRST_CLUSTER_OFFSET equ (((1 + 2 * LSM_SLOT_SECT) + 7) & ~7) * 512   ; 264*512 = 0x21000

CLUSTER_DATA_SIZE equ 4092          ; 4096 - 4
CLUSTER_NEXT_OFF equ 4092          ; смещение next-указателя в кластере
CLUSTER_END equ 0xFFFFFFFF    ; признак конца цепочки

; максимальное число ключей в одном узле
BPT_M equ 254                       ; BPT_M = 2^n-1 либо менять xor esi, BPT_M
BPT_MAX_KEYS equ BPT_M + 1          ; 255 — размер массивов
BPT_CHILDREN equ BPT_M + 2          ; 256 — детей с учётом overflow
; минимум
BPT_MIN equ 155
BPT_N_LVL equ 4

; колво записей в lru
LRU_N equ 255

; лист B+ дерева
struc bpt_leaf_node
	.is_leaf:   resb 1              ; 0  флаг: 1 = лист
	.n_keys:    resb 1              ; 1  текущее число ключей
	.disk_lba:  resd 1              ; 2  LBA кластера узла на диске
	.pad:       resb 2              ; 6  выравнивание, чтобы keys были по смещению 8
	.keys:      resd BPT_MAX_KEYS * 2   ; 8  ключи [0 .. n_keys-1] (8 байт каждый)
	.values:    resd BPT_MAX_KEYS   ; 8 + 8*BPT_M  указатели
	.next:      resd 1              ; 8 + 8*BPT_M + 4*BPT_M  LBA следующего листа
endstruc

struc bpt_internal_node
	.is_leaf:   resb 1              ; 0  флаг: 0 = внутренний
	.n_keys:    resb 1              ; 1  текущее число ключей
	.disk_lba:  resd 1              ; 2  LBA кластера узла на диске
	.pad:       resb 2              ; 6  выравнивание, чтобы keys были по смещению 8
	.keys:      resd BPT_MAX_KEYS * 2   ; 8  ключи [0 .. n_keys-1] (8 байт каждый)
	.children:  resd BPT_CHILDREN   ; 8 + 8*BPT_M  дети [0 .. n_keys]
endstruc

extern name
extern ext
extern output
extern var_type_out
extern read_sector_lba48
extern write_sector_lba48
extern cluster_low
extern cluster_high

extern oper_directory_1
extern oper_directory_2

extern init_deamon

extern tafas_part_start

extern flags

global heap_start_lsm
global heap_pos_lsm
global bpt_find

global BPT_M
global buffer_name_deamon

global load_node
global tafas_init

global tafas_lookup
global tafas_read
global tafas_load
global tafas_rename

global tafas_sync

global take_adress_lsm
global delete_lsm
global new_record

global tafas_read_dir
global tafas_chdir
global tafas_new
global tafas_cur_dir

global alloc_disk_cluster

extern print_char

section .data
	tafas_cur_dir dd 1 ; id текущего каталога (1 = корень)
	tn_flags dd 0
	
    current_id dd 2 ;текущий id lsm
    id_parent dd 1  ;id родителя лсм                 ; -1 - нет (корневой)
    
    id_find dq 1   ; id который надо найти б+
    id_find_2 dq 1 ; 2 id конца 
    need_key dq 0  ; нужный ключ
    
    heap_pos_lsm dd 0
    heap_pos_bpt dd 0
    
    bpt_root dd 0        ; указатель на корень B+ дерева
    tmp_val dd 0        ; значение на время вставки
    tmp_key dd 0        ; ключ
    
    tmp_key_low dd 0
    tmp_key_high dd 0
    tmp_id dd 0
    tmp_ptr dd 0
    tmp_child dd 0
    
    tmp_split_node dd 0
	tmp_split_right dd 0
	tmp_split_idx dd 0
	tmp_split_n dd 0
	tmp_split_mid dd 0
    
    copy_src dd 0
	copy_dst_dir dd 0
	copy_new dd 0
	
	root_node:
    dd 1 ; id = 1
    db '/       ' ; name[8]
    dd 0 ; parent_id
    dd 0 ; size
    dd 0 ; ext
    db 0x10 ; flags = каталог
    dd 0 ; ptr
    db 0,0,0 ; pad
    
    tafas_pfx_file db "[FILE] ", 0
	tafas_pfx_dir  db "[FOLD] ", 0
	
	num_cashe_file db 0 ; max 255
	
	lsm_active_slot dd 0        ; 0 = нет валидного слота, иначе LSM_SLOT_A/B
	lsm_generation  dd 0

section .bss
    heap_start_lsm resb 0x640000   ; пул памяти
    heap_start_bpt resb 0x640000
    bpt_path resd 16      ; путь от корня к листу
    bpt_depth resd 1       ; текущая глубина
    buffer_name_deamon resb 11
	tafas_path_tmp resb 256
    
    node_buf resb 4096
    cluster_buffer resb 4096
    
    adc_cur resd 1
    
	; LRU Кэш для B+ дерева
	; Структура записи: 16 байт
	;   [0..3]   parent_id
	;   [4..7]   key_low  (младшие 32 бита ключа 8.3)
	;   [8..11]  key_high (старшие 32 бита ключа 8.3)
	;   [12..15] node*    (указатель на memtable_node в RAM)

	alignb 16
    lru_buffer resb 16 * LRU_N
    
    lsm_hdr_buf resb 512
	hdr_a_gen resd 1
	hdr_a_cnt resd 1
	hdr_b_gen resd 1
	hdr_b_cnt resd 1
	sync_cnt  resd 1
	sync_slot resd 1
	sync_gen  resd 1

section .text

tafas_init:
    call tafas_load
    call init_deamon
    
    mov eax, [heap_pos_lsm]
    cmp eax, heap_start_lsm
    jbe .no_pending
    
    or byte [flags], 0x04        ; LSM с диска есть, B+ пуст
    
.no_pending:
    ret

; аллокатор для take_adress_lsm
; Возвращает указатель в eax или 0 если место кончилось
pool_alloc:
    push ebx
    mov eax, [heap_pos_lsm]
    test eax, eax
    jnz .have_pos
    mov eax, heap_start_lsm
    
.have_pos:
    lea ebx, [eax + NODE_HDR]
    cmp ebx, heap_start_lsm + LSM_MAX_NODES * NODE_HDR
    ja .oom
    mov [heap_pos_lsm], ebx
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
    pushad                           ; сохраняет EAX по смещению [esp+28]

    call take_adress_lsm
    test edi, edi
    jz .fail

    mov ebx, edi

    mov eax, [current_id]
    mov [ebx + memtable_node.id], eax ; 0 - раздел корневой

    mov eax, [name]
    mov [ebx + memtable_node.name], eax
	mov eax, [name + 4]
	mov [ebx + memtable_node.name + 4], eax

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

    mov [esp+28], ebx               ; указатель туда, где лежит сохранённый eax
    jmp .done

.fail:
    xor eax, eax
    mov [esp+28], eax               ; 0 через popad

    mov dword [var_type_out], 46
    call output
    mov dword [var_type_out], 0

.done:
    popad
    ret

.read_lsm:
	mov eax, [current_id]
	call .take_adress_cluster
	ret

.take_adress_cluster:       ; eax(id) -> eax(LBA)
    dec eax
    imul eax, CLUSTER_SIZE
    add eax, FIRST_CLUSTER_OFFSET
    shr eax, 9
    add eax, [tafas_part_start]
    ret

; вход: eax = node* (0 = no-op)
delete_lsm:
    test eax, eax
    jz .done
    cmp eax, root_node
    je .done
    
    pushad
    
    mov ebx, eax
    mov ecx, [ebx + memtable_node.name]
    mov edx, [ebx + memtable_node.name + 4]
    mov eax, [ebx + memtable_node.ext]
    
    and eax, 0x00FFFFFF
    xor edx, eax
    mov eax, ebx
    call bpt_delete
    mov eax, ebx
    
    call lru_invalidate_node
    mov dword [ebx + memtable_node.id], 0
    
    popad
    
.done:
    ret







; B+


; аллокатор для B+
; Возвращает указатель в eax или 0 если место кончилось
pool_alloc_bp:
    push ebx
    mov eax, [heap_pos_bpt]
    test eax, eax
    jnz .have_pos
    mov eax, heap_start_bpt
    
.have_pos:
    lea ebx, [eax + BPT_INTERNAL_SIZE]
    cmp ebx, heap_start_bpt + 0x640000
    ja .oom
    mov [heap_pos_bpt], ebx
    pop ebx
    ret
    
.oom:
    xor eax, eax
    pop ebx
    ret
    
bpt_alloc_leaf:
    ; RAM
    call pool_alloc_bp
    test eax, eax
    jz .oom
    mov edi, eax

    ; диск-кластер
    push edi
    call alloc_disk_cluster     ; -> eax = LBA
    pop edi
    test eax, eax
    jz .oom
    mov [edi + bpt_leaf_node.disk_lba], eax

    ; обнулить узел и пометить как лист
    mov byte [edi + bpt_leaf_node.is_leaf], 1
    mov byte [edi + bpt_leaf_node.n_keys], 0
    mov dword [edi + bpt_leaf_node.next], 0
    mov eax, edi
    ret
    
.have_pos:
    lea ebx, [eax + BPT_LEAF_SIZE]
    cmp ebx, heap_start_bpt + 0x640000
    ja .oom
    mov [heap_pos_bpt], ebx
    ret
    
.oom:
    xor eax, eax
    ret

bpt_alloc_internal:
    push ebx
    mov eax, [heap_pos_bpt]
    test eax, eax
    jnz .have_pos
    mov eax, heap_start_bpt
    
.have_pos:
    lea ebx, [eax + BPT_INTERNAL_SIZE]
    cmp ebx, heap_start_bpt + 0x640000
    ja .oom
    mov [heap_pos_bpt], ebx
    pop ebx
    ret
    
.oom:
    xor eax, eax
    pop ebx
    ret

range:
    movzx ecx, byte [ebx + bpt_leaf_node.n_keys]
    lea esi, [ebx + bpt_leaf_node.keys]
    lea edi, [ebx + bpt_leaf_node.values]
    xor edx, edx

.check:
    cmp edx, ecx
    jae .next_leaf

    mov eax, [esi + edx*8 + 4]
    cmp eax, dword [id_find + 4]
    jb .skip
    ja .check_upper
    mov eax, [esi + edx*8]
    cmp eax, dword [id_find]
    jb .skip

.check_upper:
    mov eax, [esi + edx*8 + 4]
    cmp eax, dword [id_find_2 + 4]
    ja .done
    jb .in_range
    mov eax, [esi + edx*8]
    cmp eax, dword [id_find_2]
    ja .done

.in_range:
    push esi
    push edi
    push ecx
    push edx
    
    mov eax, [edi + edx*4]               ; memtable_node*
    test eax, eax
    jz .rng_pop
    
    mov eax, [eax + memtable_node.ptr]   ; LBA данных, а не сама структура
    test eax, eax
    jz .rng_pop
    
    mov [cluster_low], eax
    mov dword [cluster_high], 0
    mov edi, cluster_buffer
    mov ecx, 8
    
.rng_rd:
    push ecx
    push edi
    
    call read_sector_lba48
    
    pop edi
    pop ecx
    
    add dword [cluster_low], 1
    add edi, 512
    dec ecx
    jnz .rng_rd
    
.rng_pop:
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
    jnz range
    
.done:
    ret

merge_bp: ; ebx - левый, eax - правый, ecx - родитель
	push edi
	push edx
	push esi
	push ebp
	
	; найти правый child в родителе
	movzx edx, byte [ecx + bpt_internal_node.n_keys]
	xor edi, edi
	
.find_right:
	cmp edi, edx
	ja .bad
	cmp [ecx + bpt_internal_node.children + edi*4], eax
	je .found_right
	inc edi
	jmp .find_right
	
.found_right:
	test edi, edi
	jz .bad
	mov esi, edi
	dec esi ; индекс левого child
	cmp [ecx + bpt_internal_node.children + esi*4], ebx
	jne .bad
	
	; проверить вместимость: L + R <= BPT_M
	movzx edx, byte [ebx + bpt_leaf_node.n_keys] ; колво в левом
	movzx esi, byte [eax + bpt_leaf_node.n_keys] ; колво в правом
	mov ebp, edx
	add ebp, esi
	cmp ebp, BPT_M
	ja .bad
	
	; копирование right -> left
	xor edi, edi ; номер элемента
	
.copy_merge_bp:
	cmp edi, esi
	jae .copy_done
	; копирование 8-байтный ключ
	mov ebp, [eax + bpt_leaf_node.keys + edi*8]
	mov [ebx + bpt_leaf_node.keys + edx*8], ebp
	mov ebp, [eax + bpt_leaf_node.keys + edi*8 + 4]
	mov [ebx + bpt_leaf_node.keys + edx*8 + 4], ebp
	; копирование 4-байтное значение
	mov ebp, [eax + bpt_leaf_node.values + edi*4]
	mov [ebx + bpt_leaf_node.values + edx*4], ebp
	inc edi
	inc edx
	jmp .copy_merge_bp
	
.copy_done:
	mov [ebx + bpt_leaf_node.n_keys], dl ; обновить n_keys
	mov ebp, [eax + bpt_leaf_node.next] ; left.next = right.next
	mov [ebx + bpt_leaf_node.next], ebp
	
	; заново найти правый child в родителе
	movzx edx, byte [ecx + bpt_internal_node.n_keys]
	xor edi, edi
	
.find_right2:
	cmp edi, edx
	ja .bad
	cmp [ecx + bpt_internal_node.children + edi*4], eax
	je .found_right2
	inc edi
	jmp .find_right2
	
.found_right2:
	mov esi, edi
	dec esi ; индекс разделителя = индекс левого child
	
	; сдвиг ключей родителя влево
	mov edi, esi
	
.shift_keys_bp:
	mov ebp, edx
	dec ebp
	cmp edi, ebp
	jge .shift_children_bp
	; сдвиг 8-байтного ключа
	mov ebp, [ecx + bpt_internal_node.keys + edi*8 + 8]
	mov [ecx + bpt_internal_node.keys + edi*8], ebp
	mov ebp, [ecx + bpt_internal_node.keys + edi*8 + 12]
	mov [ecx + bpt_internal_node.keys + edi*8 + 4], ebp
	inc edi
	jmp .shift_keys_bp
	
.shift_children_bp:
	mov edi, esi
	inc edi ; с правого child
	
.shift_children_f:
	cmp edi, edx
	jge .dec_n_bp
	mov ebp, [ecx + bpt_internal_node.children + edi*4 + 4] ; сдвиг child
	mov [ecx + bpt_internal_node.children + edi*4], ebp
	inc edi
	jmp .shift_children_f
	
.dec_n_bp:
	dec byte [ecx + bpt_internal_node.n_keys] ; -1 ключ в родителе
	mov byte [eax + bpt_leaf_node.n_keys], 0 ; правый пуст
	
.bad:
	pop ebp
	pop esi
	pop edx
	pop edi
	ret

; вход: eax = parent_id, buffer_name_deamon = 11 байт 8.3
; выход: eax = node* или 0
bpt_find:
	push ebx
	push ecx
	push edx
	push esi
	push edi
	push ebp
	mov ebp, eax
	call make_83_key
	mov [need_key], ecx
	mov [need_key + 4], edx

	mov eax, ebp
	call check_lru_cashe_bpt
	test eax, eax
	jnz .done_ret

	mov esi, [bpt_root]
	test esi, esi
	jz .nf

.descend:
	cmp byte [esi + bpt_leaf_node.is_leaf], 1
	je .leaf
	movzx edi, byte [esi + bpt_internal_node.n_keys]
	xor ebx, ebx
	
.isep:
	cmp ebx, edi
	jae .iright
	mov eax, [esi + bpt_internal_node.keys + ebx*8 + 4]
	cmp eax, [need_key + 4]
	jb .inext
	ja .igo
	mov eax, [esi + bpt_internal_node.keys + ebx*8]
	cmp eax, [need_key]
	jbe .igo       ; <= - влево
	
.inext:
	inc ebx
	jmp .isep
	
.igo:
	mov esi, [esi + bpt_internal_node.children + ebx*4]
	test esi, esi
	jz .nf
	
	jmp .descend
	
.iright:
	mov esi, [esi + bpt_internal_node.children + edi*4]
	test esi, esi
	jz .nf
	
	jmp .descend
	
.leaf:
	movzx edi, byte [esi + bpt_leaf_node.n_keys]
	xor ebx, ebx
	
.lkey:
	cmp ebx, edi
	jae .lnext_leaf
	mov eax, [esi + bpt_leaf_node.keys + ebx*8 + 4]
	cmp eax, [need_key + 4]
	jne .lskip
	
	mov eax, [esi + bpt_leaf_node.keys + ebx*8]
	cmp eax, [need_key]
	jne .lskip
	
	mov eax, [esi + bpt_leaf_node.values + ebx*4]
	test eax, eax
	jz .lskip
	
	cmp dword [eax + memtable_node.id], 0
	je .lskip
	
	cmp [eax + memtable_node.parent_id], ebp
	jne .lskip
	
	mov edx, [eax + memtable_node.name]
	cmp edx, [buffer_name_deamon]
	jne .lskip
	
	mov edx, [eax + memtable_node.name + 4]
	cmp edx, [buffer_name_deamon + 4]
	jne .lskip
	
	mov edx, [eax + memtable_node.ext]
	and edx, 0x00FFFFFF
	mov ecx, [buffer_name_deamon + 8]
	and ecx, 0x00FFFFFF
	cmp edx, ecx
	je .done
	
.lskip:
	inc ebx
	jmp .lkey
	
.lnext_leaf:
    mov esi, [esi + bpt_leaf_node.next] ; RAM-указатель
    test esi, esi
    jz .nf
    
    cmp byte [esi + bpt_leaf_node.n_keys], 0
    je .lnext_leaf
    
    mov eax, [esi + bpt_leaf_node.keys + 4]
    cmp eax, [need_key + 4]
    ja .nf
    jb .leaf
    
    mov eax, [esi + bpt_leaf_node.keys]
    cmp eax, [need_key]
    ja .nf
    jmp .leaf

.nf:
	xor eax, eax
	jmp .done_ret

.done:
	push eax
	
	mov edx, ebp
	call add_lru_cashe_bpt
	
	pop eax

.done_ret:
	pop ebp
	pop edi
	pop esi
	pop edx
	pop ecx
	pop ebx
	ret
	
; вход: ebx = лист, need_key = ключ
; выход: eax = LBA кластера, cluster_buffer = первый сектор
open_bp:
    push ebx
    push ecx
    push edx
    push esi
    push edi
    
    test ebx, ebx
    jz .not_found
    movzx esi, byte [ebx + bpt_leaf_node.n_keys]   ; esi = n
    xor edx, edx                                   ; edx = индекс
    
.loop:
    test esi, esi
    jz .not_found
    ; сравнение 64-битного ключа
    mov eax, [ebx + bpt_leaf_node.keys + edx*8 + 4]
    cmp eax, dword [need_key + 4]
    jne .next
    
    mov eax, [ebx + bpt_leaf_node.keys + edx*8]
    cmp eax, dword [need_key]
    je .found
    
.next:
    inc edx
    dec esi
    jmp .loop
    
.found:
    ; value — RAM-указатель на memtable_node, LBA лежит в .ptr
    mov eax, [ebx + bpt_leaf_node.values + edx*4]
    test eax, eax
    jz .not_found
    
    mov eax, [eax + memtable_node.ptr]   ; LBA кластера файла
    test eax, eax
    jz .not_found
    
    mov [tmp_ptr], eax
    mov [cluster_low], eax
    mov dword [cluster_high], 0
    mov edi, cluster_buffer
    call read_sector_lba48
    mov eax, [tmp_ptr]
    jmp .done
    
.not_found:
    xor eax, eax
    
.done:
    pop edi
    pop esi
    pop edx
    pop ecx
    pop ebx
    ret

; buffer_name_deamon - имя ebx = указатель или 0 (надо аллоцировать) -> создаёт запись и вставляет в B+
new_record:
    pushad

    test ebx, ebx
    jnz .use_ebx

    call take_adress_lsm
    test edi, edi
    jz .fail
    mov ebx, edi

    mov eax, [current_id]
    mov [ebx + memtable_node.id], eax
    inc dword [current_id]

    ; имя
    mov eax, [buffer_name_deamon]
    mov [ebx + memtable_node.name], eax
    mov eax, [buffer_name_deamon + 4]
    mov [ebx + memtable_node.name + 4], eax

    ; расширение
    mov eax, [buffer_name_deamon + 8]
    and eax, 0x00FFFFFF
    mov [ebx + memtable_node.ext], eax

    ; родитель / размер / флаги
    mov eax, [id_parent]
    mov [ebx + memtable_node.parent_id], eax
    mov dword [ebx + memtable_node.size], 0
    mov byte  [ebx + memtable_node.flags], 0

    ; LBA кластера данных — по id
    mov eax, [ebx + memtable_node.id]
    dec eax
    imul eax, CLUSTER_SIZE
    add eax, FIRST_CLUSTER_OFFSET
    shr eax, 9
    add eax, [tafas_part_start]
    mov [ebx + memtable_node.ptr], eax

.use_ebx:
    call make_83_key
    mov eax, ebx
    call bpt_insert

    jmp .done

.fail:
    mov dword [var_type_out], 46
    call output
    mov dword [var_type_out], 0

.done:
	mov [esp + 28], ebx
    popad
    ret


bpt_insert:
    push edx
    push esi
    push edi
    push ebx

    mov [tmp_key_low], ecx
    mov [tmp_key_high], edx
    mov [tmp_val], eax

    cmp dword [bpt_root], 0
    jne .find_leaf

    call bpt_alloc_leaf
    test eax, eax
    jz .insert_oom
    mov [bpt_root], eax
    mov byte [eax + bpt_leaf_node.is_leaf], 1
    mov byte [eax + bpt_leaf_node.n_keys], 0
    mov dword [eax + bpt_leaf_node.next], 0

.find_leaf:
    mov esi, [bpt_root]
    mov dword [bpt_depth], 0
    mov edi, bpt_path

.traverse:
    mov [edi], esi
    add edi, 4
    inc dword [bpt_depth]

    cmp byte [esi + bpt_leaf_node.is_leaf], 1
    je .found_leaf

    movzx edx, byte [esi + bpt_internal_node.n_keys]
    xor ecx, ecx
    
.search_child:
    cmp ecx, edx
    jge .go_right
    ; сравнение 64-битного ключа
    mov eax, [tmp_key_high]
    cmp eax, [esi + bpt_internal_node.keys + ecx*8 + 4]  ; старшие 32 бита
    jb .go_child
    ja .next_child
    mov eax, [tmp_key_low]
    cmp eax, [esi + bpt_internal_node.keys + ecx*8]      ; младшие 32 бита
    jb .go_child
    
.next_child:
    inc ecx
    jmp .search_child

.go_child:
    mov esi, [esi + bpt_internal_node.children + ecx*4]
    jmp .traverse

.go_right:
    mov esi, [esi + bpt_internal_node.children + edx*4]
    jmp .traverse

.found_leaf:
    mov ebx, esi

    mov ecx, [tmp_key_low]
    mov edx, [tmp_key_high]
    mov eax, [tmp_val]
    call bpt_leaf_insert

    movzx edx, byte [ebx + bpt_leaf_node.n_keys]
    cmp edx, BPT_M
    jbe .insert_done

    call bpt_split_leaf

.insert_done:
    pop ebx
    pop edi
    pop esi
    pop edx
    ret

.insert_oom:
    pop ebx
    pop edi
    pop esi
    pop edx
    ret

; ebx = leaf, ecx = key_low, edx = key_high, eax = value ->
bpt_leaf_insert:
    push eax
    push ebx
    push ecx
    push edx
    push esi
    push edi
    push ebp

    mov [tmp_val], eax

    movzx ebp, byte [ebx + bpt_leaf_node.n_keys] ; ebp = n
    xor edi, edi ; edi = pos

.find_pos:
    cmp edi, ebp
    jge .found_pos
    mov eax, [ebx + bpt_leaf_node.keys + edi*8 + 4]
    cmp edx, eax
    jb .found_pos
    ja .next
    
    mov eax, [ebx + bpt_leaf_node.keys + edi*8]
    cmp ecx, eax
    jbe .found_pos
    
.next:
    inc edi
    jmp .find_pos

.found_pos:
    mov esi, ebp
    
.shift:
    cmp esi, edi
    jle .shift_done
    mov eax, [ebx + bpt_leaf_node.keys + esi*8 - 8]
    mov [ebx + bpt_leaf_node.keys + esi*8], eax
    mov eax, [ebx + bpt_leaf_node.keys + esi*8 - 8 + 4]
    mov [ebx + bpt_leaf_node.keys + esi*8 + 4], eax
    mov eax, [ebx + bpt_leaf_node.values + esi*4 - 4]
    mov [ebx + bpt_leaf_node.values + esi*4], eax
    dec esi
    jmp .shift
    
.shift_done:
    mov [ebx + bpt_leaf_node.keys + edi*8], ecx
    mov [ebx + bpt_leaf_node.keys + edi*8 + 4], edx
    mov eax, [tmp_val]
    
    mov [ebx + bpt_leaf_node.values + edi*4], eax
    inc byte [ebx + bpt_leaf_node.n_keys]

    pop ebp
    pop edi
    pop esi
    pop edx
    pop ecx
    pop ebx
    pop eax
    ret
    
; вход: ecx = key_low, edx = key_high, eax = value(node*)
; удаляет ВСЕ точные совпадения (key+value). Без ребалансировки —
; пустые/недополненные листья корректны для поиска и вставки.
bpt_delete:
    push ebx
    push ecx
    push edx
    push esi
    push edi
    push ebp
    
    mov [tmp_key_low], ecx
    mov [tmp_key_high], edx
    mov [tmp_val], eax
    mov esi, [bpt_root]
    test esi, esi
    jz .done
    
.descend:
    cmp byte [esi + bpt_leaf_node.is_leaf], 1
    je .leaf
    
    movzx edi, byte [esi + bpt_internal_node.n_keys]
    xor ebx, ebx
    
.isep:
    cmp ebx, edi
    jae .iright
    mov eax, [esi + bpt_internal_node.keys + ebx*8 + 4]
    cmp eax, [tmp_key_high]
    jb .inext
    ja .igo
    mov eax, [esi + bpt_internal_node.keys + ebx*8]
    cmp eax, [tmp_key_low]
    jbe .igo
    
.inext:
    inc ebx
    jmp .isep
    
.igo:
    mov esi, [esi + bpt_internal_node.children + ebx*4]
    test esi, esi
    jz .done
    jmp .descend
    
.iright:
    mov esi, [esi + bpt_internal_node.children + edi*4]
    test esi, esi
    jz .done
    jmp .descend
    
.leaf:
    movzx edi, byte [esi + bpt_leaf_node.n_keys]
    xor ebx, ebx
    
.lkey:
    cmp ebx, edi
    jae .lnext
    
    mov eax, [esi + bpt_leaf_node.keys + ebx*8 + 4]
    cmp eax, [tmp_key_high]
    jne .lskip
    
    mov eax, [esi + bpt_leaf_node.keys + ebx*8]
    cmp eax, [tmp_key_low]
    jne .lskip
    
    mov eax, [esi + bpt_leaf_node.values + ebx*4]
    cmp eax, [tmp_val]
    je .remove
    
.lskip:
    inc ebx
    jmp .lkey
    
.lnext:
    mov esi, [esi + bpt_leaf_node.next]
    test esi, esi
    jz .done
    
    cmp byte [esi + bpt_leaf_node.n_keys], 0
    je .lnext
    
    mov eax, [esi + bpt_leaf_node.keys + 4]
    cmp eax, [tmp_key_high]
    ja .done
    jb .leaf
    
    mov eax, [esi + bpt_leaf_node.keys]
    cmp eax, [tmp_key_low]
    ja .done
    jmp .leaf
    
.remove:
    mov edx, ebx
    dec edi ; edi = n-1
    
.shift:
    cmp edx, edi
    jge .shift_done
    
    mov eax, [esi + bpt_leaf_node.keys + edx*8 + 8]
    mov [esi + bpt_leaf_node.keys + edx*8], eax
    mov eax, [esi + bpt_leaf_node.keys + edx*8 + 12]
    mov [esi + bpt_leaf_node.keys + edx*8 + 4], eax
    mov eax, [esi + bpt_leaf_node.values + edx*4 + 4]
    mov [esi + bpt_leaf_node.values + edx*4], eax
    
    inc edx
    jmp .shift
    
.shift_done:
    dec byte [esi + bpt_leaf_node.n_keys]
    jmp .lkey
    
.done:
    pop ebp
    pop edi
    pop esi
    pop edx
    pop ecx
    pop ebx
    ret

bpt_split_leaf:
    push ebp
    push edx
    push esi
    push edi
    push ecx

    call bpt_alloc_leaf
    test eax, eax
    jz .split_oom
    mov edi, eax
    mov byte [edi + bpt_leaf_node.is_leaf], 1
    mov byte [edi + bpt_leaf_node.n_keys], 0

    ; mid = n/2, count = n - mid
    movzx ecx, byte [ebx + bpt_leaf_node.n_keys] ; ecx = n
    mov ebp, ecx
    shr ecx, 1 ; ecx = mid
    mov esi, ecx ; src = mid
    xor edx, edx ; dst = 0
    sub ebp, ecx ; ebp = n - mid

.move:
    test ebp, ebp
    jz .moved
    mov eax, [ebx + bpt_leaf_node.keys + esi*8]
    mov [edi + bpt_leaf_node.keys + edx*8], eax
    mov eax, [ebx + bpt_leaf_node.keys + esi*8 + 4]
    mov [edi + bpt_leaf_node.keys + edx*8 + 4], eax
    mov eax, [ebx + bpt_leaf_node.values + esi*4]
    mov [edi + bpt_leaf_node.values + edx*4], eax
    inc esi
    inc edx
    dec ebp
    jmp .move

.moved:
    ; left = mid, right = n - mid
    movzx eax, byte [ebx + bpt_leaf_node.n_keys]
    sub eax, ecx
    mov [ebx + bpt_leaf_node.n_keys], cl
    mov [edi + bpt_leaf_node.n_keys], al

    ; linked list: right.next = left.next; left.next = right
    mov eax, [ebx + bpt_leaf_node.next]
    mov [edi + bpt_leaf_node.next], eax
    mov [ebx + bpt_leaf_node.next], edi

    ; separator = первый ключ правого узла
    mov ecx, [edi + bpt_leaf_node.keys]
    mov edx, [edi + bpt_leaf_node.keys + 4]

    ; проверка родителя
    mov eax, [bpt_depth]
    sub eax, 2
    jb .make_new_root

    mov esi, [bpt_path + eax*4] ; parent
    mov [tmp_split_idx], eax
    call bpt_internal_insert ; разделитель (esi, ecx:edx, edi)

    movzx eax, byte [esi + bpt_internal_node.n_keys]
    cmp eax, BPT_M
    jbe .split_done

    mov ecx, [tmp_split_idx]
    call bpt_internal_split ; рекурсивный сплит родителя
    jmp .split_done

.make_new_root:
    call bpt_alloc_internal
    test eax, eax
    jz .split_oom
    mov [bpt_root], eax
    mov byte [eax + bpt_internal_node.is_leaf], 0
    mov byte [eax + bpt_internal_node.n_keys], 1
    mov [eax + bpt_internal_node.keys], ecx
    mov [eax + bpt_internal_node.keys + 4], edx
    mov [eax + bpt_internal_node.children], ebx
    mov [eax + bpt_internal_node.children + 4], edi
    jmp .split_done

.split_done:
    pop ecx
    pop edi
    pop esi
    pop edx
    pop ebp
    ret

.split_oom:
    pop ecx
    pop edi
    pop esi
    pop edx
    pop ebp
    ret
    
; Вход: esi = internal node с n_keys = BPT_M+1, ecx = индекс узла в bpt_path
; Выход: узел разбит, разделитель вставлен в родителя (при необходимости — рекурсия вверх)
bpt_internal_split:
    pushad

    mov [tmp_split_node], esi
    mov [tmp_split_idx], ecx

    movzx eax, byte [esi + bpt_internal_node.n_keys]
    mov [tmp_split_n], eax
    shr eax, 1
    mov [tmp_split_mid], eax ; mid = 127

    ; правый узел
    call bpt_alloc_internal
    test eax, eax
    jz .done
    mov edi, eax
    mov [tmp_split_right], edi
    mov byte [edi + bpt_internal_node.is_leaf], 0
    mov byte [edi + bpt_internal_node.n_keys],  0

    mov esi, [tmp_split_node]

    mov ebp, [tmp_split_n]
    sub ebp, [tmp_split_mid]
    dec ebp ; count = n - mid - 1
    mov edx, [tmp_split_mid]
    inc edx ; src = mid + 1
    xor ebx, ebx
    
.ck:
    test ebp, ebp
    jz .ck_done
    mov eax, [esi + bpt_internal_node.keys + edx*8]
    mov [edi + bpt_internal_node.keys + ebx*8], eax
    mov eax, [esi + bpt_internal_node.keys + edx*8 + 4]
    mov [edi + bpt_internal_node.keys + ebx*8 + 4], eax
    inc edx
    inc ebx
    dec ebp
    jmp .ck
    
.ck_done:
    mov ebp, [tmp_split_n]
    sub ebp, [tmp_split_mid] ; count = n - mid
    mov edx, [tmp_split_mid]
    inc edx
    xor ebx, ebx
    
.cc:
    test ebp, ebp
    jz .cc_done
    mov eax, [esi + bpt_internal_node.children + edx*4]
    mov [edi + bpt_internal_node.children + ebx*4], eax
    inc edx
    inc ebx
    dec ebp
    jmp .cc
    
.cc_done:
    mov eax, [tmp_split_mid]
    mov [esi + bpt_internal_node.n_keys], al
    mov eax, [tmp_split_n]
    sub eax, [tmp_split_mid]
    dec eax
    mov [edi + bpt_internal_node.n_keys], al

    mov eax, [tmp_split_mid]
    mov ecx, [esi + bpt_internal_node.keys + eax*8]
    mov edx, [esi + bpt_internal_node.keys + eax*8 + 4]
    ; edi = новый правый ребёнок

    mov eax, [tmp_split_idx]
    test eax, eax
    jz .new_root

    dec eax
    mov esi, [bpt_path + eax*4] ; parent
    call bpt_internal_insert ; ecx:edx = sep, edi = right

    movzx edx, byte [esi + bpt_internal_node.n_keys]
    cmp edx, BPT_M
    jbe .done

    mov ecx, eax ; eax = parent index
    call bpt_internal_split
    jmp .done

.new_root:
    call bpt_alloc_internal
    test eax, eax
    jz .done
    mov [bpt_root], eax
    mov byte [eax + bpt_internal_node.is_leaf], 0
    mov byte [eax + bpt_internal_node.n_keys], 1
    mov [eax + bpt_internal_node.keys], ecx
    mov [eax + bpt_internal_node.keys + 4], edx
    mov ebx, [tmp_split_node]
    mov [eax + bpt_internal_node.children], ebx
    mov ebx, [tmp_split_right]
    mov [eax + bpt_internal_node.children + 4], ebx

.done:
    popad
    ret

; esi = internal node, ecx:edx = key (low:high), edi = new right child ->
bpt_internal_insert:
    push eax
    push ebx
    push ecx
    push edx
    push edi
    push ebp

    mov [tmp_key_low],  ecx
    mov [tmp_key_high], edx
    mov [tmp_child],    edi

    movzx edx, byte [esi + bpt_internal_node.n_keys]     ; edx = n
    xor eax, eax

.find_pos:
    cmp eax, edx
    jge .found_pos
    mov ecx, [esi + bpt_internal_node.keys + eax*8 + 4]  ; keys[i]_high
    mov ebx, [tmp_key_high]
    cmp ebx, ecx
    jb  .found_pos
    ja  .next_pos
    mov ecx, [esi + bpt_internal_node.keys + eax*8]      ; keys[i]_low
    mov ebx, [tmp_key_low]
    cmp ebx, ecx
    jbe .found_pos
    
.next_pos:
    inc eax
    jmp .find_pos

.found_pos:
    mov ecx, edx
    
.shift_keys:
    cmp ecx, eax
    jle .shift_keys_done
    mov ebp, [esi + bpt_internal_node.keys + ecx*8 - 8]
    mov [esi + bpt_internal_node.keys + ecx*8],     ebp
    mov ebp, [esi + bpt_internal_node.keys + ecx*8 - 8 + 4]
    mov [esi + bpt_internal_node.keys + ecx*8 + 4], ebp
    dec ecx
    jmp .shift_keys
    
.shift_keys_done:
    mov ecx, edx
    
.shift_children:
    cmp ecx, eax
    jle .shift_children_done
    mov ebp, [esi + bpt_internal_node.children + ecx*4]
    mov [esi + bpt_internal_node.children + ecx*4 + 4], ebp
    dec ecx
    jmp .shift_children
    
.shift_children_done:
    mov ecx, [tmp_key_low]
    mov edx, [tmp_key_high]
    mov edi, [tmp_child]
    
    mov [esi + bpt_internal_node.keys + eax*8], ecx
    mov [esi + bpt_internal_node.keys + eax*8 + 4], edx
    mov [esi + bpt_internal_node.children + eax*4 + 4], edi
    inc byte [esi + bpt_internal_node.n_keys]

    pop ebp
    pop edi
    pop edx
    pop ecx
    pop ebx
    pop eax
    ret
    
delete_bp: ; eax - указатель на родителя
    push edx
    push ecx
    push esi
    push edi

    movzx edx, byte [eax + bpt_internal_node.n_keys]
    xor ecx, ecx

.find_del:
    cmp ecx, edx
    jge .not_found_del
    ; сравнение ключа 64 бит
    mov edi, [eax + bpt_internal_node.keys + ecx*8 + 4]
    cmp edi, [tmp_key_high]
    jne .next_del
    mov edi, [eax + bpt_internal_node.keys + ecx*8]
    cmp edi, [tmp_key_low]
    je .found_del

.next_del:
    inc ecx
    jmp .find_del

.found_del:
    mov edx, ecx
    movzx esi, byte [eax + bpt_internal_node.n_keys]

.shift_del:
    cmp edx, esi
    jge .done_del
    ; Сдвиг 8-байтного ключа
    mov ecx, [eax + bpt_internal_node.keys + edx*8 + 8 + 4]
    mov [eax + bpt_internal_node.keys + edx*8 + 4], ecx
    mov ecx, [eax + bpt_internal_node.keys + edx*8 + 8]
    mov [eax + bpt_internal_node.keys + edx*8], ecx
    ; Сдвиг child
    mov ecx, [eax + bpt_internal_node.children + edx*4 + 4]
    mov [eax + bpt_internal_node.children + edx*4], ecx
    inc edx
    jmp .shift_del

.done_del:
    dec byte [eax + bpt_internal_node.n_keys]

.not_found_del:
	pop edi
    pop esi
    pop ecx
    pop edx
    ret

go_bp:
    ; поиск id_find в B+ дереве, корень — bpt_root
    ; возврат: edx = индекс ключа, если найден   edx = BPT_N_LVL, если не найден
    mov eax, [bpt_root]
    test eax, eax
    jz .empty
    mov edx, BPT_N_LVL
    call go_cycle
    ret

.empty:
    mov edx, BPT_N_LVL
    ret


; eax = узел, edx = сколько уровней осталось -> edx = индекс ключа, если найден, edx = 0, если не найден
go_cycle:
    push ebx
    push esi
    push edi
    push ebp

    mov ebp, eax        ; ebp = текущий узел
    mov esi, edx        ; esi = остаток уровней

    movzx edi, byte [ebp + bpt_internal_node.n_keys]
    xor ebx, ebx        ; индекс ключа/ребёнка

    cmp byte [ebp + bpt_leaf_node.is_leaf], 1
    je .leaf

.find_child:
    cmp ebx, edi
    jge .go_last_child

    mov eax, [ebp + bpt_internal_node.keys + ebx*8 + 4]
    cmp eax, dword [id_find + 4]
    jb .next_child
    ja .go_child

    mov eax, [ebp + bpt_internal_node.keys + ebx*8]
    cmp eax, dword [id_find]
    jbe .next_child

.go_child:
    mov eax, [ebp + bpt_internal_node.children + ebx*4]
    mov edx, esi
    dec edx
    call go_cycle
    jmp .done

.next_child:
    inc ebx
    jmp .find_child

.go_last_child:
    ; все ключи <= id_find
    mov eax, [ebp + bpt_internal_node.children + edi*4]
    mov edx, esi
    dec edx
    call go_cycle
    jmp .done

.leaf:
    xor ebx, ebx
    
.check_loop:
    cmp ebx, edi
    jge .not_found

    mov eax, [ebp + bpt_internal_node.keys + ebx*8 + 4]
    cmp eax, dword [id_find + 4]
    jne .next_key

    mov eax, [ebp + bpt_internal_node.keys + ebx*8]
    cmp eax, dword [id_find]
    je .found

.next_key:
    inc ebx
    jmp .check_loop

.found:
    mov edx, [ebp + bpt_leaf_node.values + ebx*4]
    jmp .done

.not_found:
    mov edx, BPT_N_LVL

.done:
    pop ebp
    pop edi
    pop esi
    pop ebx
    ret
    
; edx - адрес, eax - адрес
new_record_on_bp:
    pushad

	mov esi, eax
	mov edi, buffer_name_deamon
	mov ecx, 11
	rep movsb
    ; Проверка ebx: если ноль, то место ищется, если не ноль - то по адресу ebx идет
    test ebx, ebx
    jnz .use_ebx

    test edx, edx
    jz .fail
    mov ebx, edx

.use_ebx:
    ; Ключ = 8 байт из buffer_name_deamon (имя)
    call make_83_key
    ; Значение = указатель ebx
    mov eax, ebx
    call bpt_insert

    jmp .done

.fail:
    mov dword [var_type_out], 46
    call output
    mov dword [var_type_out], 0

.done:
    popad
    ret
    
copy_bp:
    pushad
    test eax, eax
    jz .done

    mov [copy_src],     eax
    mov [copy_dst_dir], ebx

    call take_adress_lsm
    test edi, edi
    jz .done
    mov [copy_new], edi

    ; 32 байта структуры
    push esi
    push edi
    mov esi, [copy_src]
    mov edi, [copy_new]
    mov ecx, NODE_HDR
    cld
    rep movsb
    pop edi
    pop esi

    mov esi, [copy_new]

    ; новый id
    mov eax, [current_id]
    mov [esi + memtable_node.id], eax
    inc dword [current_id]

    ; новый parent_id, если задан
    mov eax, [copy_dst_dir]
    test eax, eax
    jz .keep_parent
    mov eax, [eax + memtable_node.id]
    mov [esi + memtable_node.parent_id], eax
    
.keep_parent:
    ; новое имя из buffer_name_deamon
    mov eax, [buffer_name_deamon]
    mov [esi + memtable_node.name], eax
    mov eax, [buffer_name_deamon + 4]
    mov [esi + memtable_node.name + 4], eax

    ; вставка в B+ (ключ = имя)
    mov ecx, [buffer_name_deamon]
    mov edx, [buffer_name_deamon + 4]
    mov eax, esi
    call bpt_insert

.done:
    popad
    ret
	
; eax = LBA узла, ES:EDI = node_buf
load_node:
    mov [cluster_low], eax
    mov dword [cluster_high], 0
    mov edi, node_buf
    call read_sector_lba48
    ret

; eax = LBA узла
store_node:
    mov [cluster_low], eax
    mov dword [cluster_high], 0
    mov esi, node_buf
    call write_sector_lba48
    ret

; -> eax = LBA (0 при ошибке)
alloc_disk_cluster:
    push ebx
    push ecx
    push edx
    push esi
    push edi
    
    cld
    mov dword [cluster_high], 0
    mov dword [adc_cur], FIRST_CLUSTER_OFFSET / 512
    
.scan:
    mov eax, [adc_cur]
    add eax, [tafas_part_start]
    add eax, 7                      ; последний сектор - next-указатель
    mov [cluster_low], eax
    mov edi, cluster_buffer
    call read_sector_lba48
    
    cmp dword [cluster_buffer + 508], 0   ; 4092 - 3584
    je .free
    
    add dword [adc_cur], 8
    cmp dword [adc_cur], 0xFFFF
    jbe .scan
    
    xor eax, eax
    jmp .done
    
.free:
    mov dword [cluster_buffer + 508], CLUSTER_END
    mov esi, cluster_buffer
    mov eax, [adc_cur]
    add eax, [tafas_part_start]
    add eax, 7
    mov [cluster_low], eax
    mov dword [cluster_high], 0
    call write_sector_lba48
    
    mov eax, [adc_cur]
    
.done:
    pop edi
    pop esi
    pop edx
    pop ecx
    pop ebx
    ret
	
; Вход:  buffer_name_deamon (11 байт: 8 имени + 3 расширения)
; Выход: ecx = key_low, edx = key_high
make_83_key:
    push eax
    mov ecx, [buffer_name_deamon]        ; имя[0..3]
    mov edx, [buffer_name_deamon + 4]    ; имя[4..7]
    mov eax, [buffer_name_deamon + 8]    ; расш[0..2] + мусор в 4-м байте
    and eax, 0x00FFFFFF                  ; оставить только 3 байта расширения
    xor edx, eax                         ; замешать расширение в старший dword
    pop eax
    ret

; esi = путь -> eax = memtable_node* или 0
tafas_lookup:
	push ebx
	push ecx
	push edx
	push edi
	
	mov ebx, [tafas_cur_dir]        ; относительный путь — от текущего каталога
	cmp byte [esi], '/'
	jne .component
	mov ebx, 1                      ; абсолютный — от корня

.sl:
	inc esi
	cmp byte [esi], '/'
	je .sl
	
.component:
	cmp byte [esi], 0
	je .by_id
	cmp byte [esi], '.'
	jne .parse
	cmp byte [esi+1], '.'
	je .dotdot
	
	inc esi                         ; "."
	jmp .after_comp

.dotdot:
	cmp byte [esi+2], 0
	je .dd
	
	cmp byte [esi+2], '/'
	jne .parse                      ; ".имя" — обычное имя

.dd:
	add esi, 2
	cmp ebx, 1
	je .after_comp
	mov eax, ebx
	call tafas_find_by_id
	
	test eax, eax
	jz .fail
	mov ebx, [eax + memtable_node.parent_id]

.after_comp:
	cmp byte [esi], 0
	je .by_id
	inc esi
	jmp .component

.by_id:
    cmp ebx, 1
    je .root_ret
    mov eax, ebx
    call tafas_find_by_id
    jmp .done
    
.root_ret:
    mov eax, root_node
    jmp .done

.parse:
	mov edi, buffer_name_deamon
	mov ecx, 11
	mov al, ' '
	cld
	rep stosb
	
	mov edi, buffer_name_deamon
	mov ecx, 8

.name:
	mov al, [esi]
	test al, al
	jz .find
	cmp al, '/'
	je .find
	cmp al, '.'
	je .ext
	
	test ecx, ecx
	jz .name_skip
	stosb
	dec ecx

.name_skip:
	inc esi
	jmp .name
	
.ext:
	inc esi
	mov edi, buffer_name_deamon + 8
	mov ecx, 3

.extl:
	mov al, [esi]
	test al, al
	jz .find
	cmp al, '/'
	je .find
	
	test ecx, ecx
	jz .ext_skip
	stosb
	
	dec ecx
	.ext_skip:
	inc esi
	jmp .extl

.find:
    mov eax, ebx
    call bpt_find ; B+
    test eax, eax
    jnz .found
    
    mov eax, ebx
    call tafas_find_in ; LSM
    
.found:
    test eax, eax
    jz .fail
	
	cmp byte [esi], 0
	je .done ; последний компонент найден
	
	test byte [eax + memtable_node.flags], 0x10
	jz .fail ; промежуточный обязан быть каталогом
	
	mov ebx, [eax + memtable_node.id]
	inc esi
	
	cmp byte [esi], 0
	je .fail
	jmp .component

.fail:
    xor eax, eax
    
.done:
	pop edi
	pop edx
	pop ecx
	pop ebx
	ret

; вход:  eax = memtable_node*, ecx = buf, edx = count, esi = offset
; выход: eax = прочитано байт
tafas_read:
    push ebx
    push ebp
    push edi
    push esi
    push eax                    ; [esp+12] = node*
    push edx                    ; [esp+8]  = count
    push ecx                    ; [esp+4]  = buf
    push dword 0                ; [esp+0]  = total read

    ; базовая проверка
    mov eax, [esp+12]
    test eax, eax
    jz .zero

    ; сколько реально можно прочитать: min(count, size - offset)
    mov ebx, [eax + memtable_node.size]
    sub ebx, [esp+16] ; size - offset
    jle .zero
    mov edx, [esp+8] ; count
    cmp ebx, edx
    jbe .cnt_ok
    mov ebx, edx
    
.cnt_ok:
    mov eax, [eax + memtable_node.ptr]
    test eax, eax
    jz .zero

    mov esi, [esp+16]
    
.seek:
    cmp esi, CLUSTER_DATA_SIZE
    jb .seek_done

    push eax
    push ebx
    push esi

    ; последний сектор текущего кластера (в нём next-pointer)
    mov [cluster_low], eax
    mov dword [cluster_high], 0
    add dword [cluster_low], 7  ; сектор 7 = байты 3584..4095
    mov edi, node_buf
    call read_sector_lba48

	pop esi
    pop ebx
    pop eax ; больше не нужен

    mov eax, [node_buf + 508] ; next-pointer (4092 - 3584 = 508)

    cmp eax, CLUSTER_END
    je .zero ; цепочка кончилась раньше offset
    test eax, eax
    jz .zero ; невалидный указатель

    sub esi, CLUSTER_DATA_SIZE
    jmp .seek

.seek_done:
    ; eax = LBA текущего кластера
    ; esi = offset внутри кластера (< 4092)
    ; ebx = сколько всего прочитать
    mov ebp, [esp+4]            ; ebp = куда писать

.read_loop:
    test ebx, ebx
    jle .read_done

    push eax
    push ebx
    push esi

    mov [cluster_low], eax
    mov dword [cluster_high], 0
    mov edi, node_buf
    mov ecx, 8
    
.sector_loop:
    push ecx
    call read_sector_lba48
    pop ecx
    add dword [cluster_low], 1
    add edi, 512
    dec ecx
    jnz .sector_loop

    pop esi
    pop ebx
    pop eax

    mov ecx, CLUSTER_DATA_SIZE
    sub ecx, esi
    cmp ebx, ecx
    jbe .take_small

    jmp .do_copy
    
.take_small:
    mov ecx, ebx ; оставшееся

.do_copy:
    push ecx ; take
    push ebx ; remaining

    mov edx, esi ; offset внутри кластера
    mov edi, ebp ; куда
    mov esi, node_buf
    add esi, edx

    cld
    rep movsb

    mov ebp, edi ; сдвиг выходного указателя

    pop ebx
    pop ecx

    sub ebx, ecx ; remaining -= take
    add [esp+0], ecx ; total += take

    test ebx, ebx
    jle .read_done

    ; переход 
    mov eax, [node_buf + CLUSTER_NEXT_OFF]

    cmp eax, CLUSTER_END
    je .read_done ; конец цепочки
    test eax, eax
    jz .read_done ; невалидный указатель

    xor esi, esi ; offset внутри нового кластера = 0
    jmp .read_loop

.read_done:
    mov eax, [esp+0]
    jmp .epilogue

.zero:
    xor eax, eax

.epilogue:
    add esp, 16
    pop esi
    pop edi
    pop ebp
    pop ebx
    ret

; lsm_check_header: проверяет валидность заголовка LSM-слота
; вход esi = указатель на буфер заголовка (512 байт)
; выход eax = generation (0 если невалидно), ecx = count
lsm_check_header:
	push ebx
	push edx
	
	mov eax, [esi]
	cmp eax, LSM_MAGIC
	jne .invalid
	
	mov eax, [esi + 4]
	mov ecx, [esi + 8]
	mov ebx, eax
	add ebx, LSM_MAGIC
	add ebx, ecx
	cmp ebx, [esi + 12]
	jne .invalid
	
	pop edx
	pop ebx
	
	ret

.invalid:
	xor eax, eax
	xor ecx, ecx
	
	pop edx
	pop ebx
	ret

; загрузка LSM с диска: tafas_part_start -> heap_start_lsm
tafas_load:
    pushad
    
    mov eax, [tafas_part_start]
    test eax, eax
    jz .done_empty

    ; суперблок A
    add eax, LSM_SLOT_A
    mov [cluster_low], eax
    mov dword [cluster_high], 0
    mov edi, node_buf
    call read_sector_lba48

    mov esi, node_buf
    call lsm_check_header
    mov [hdr_a_gen], eax
    mov [hdr_a_cnt], ecx

    ; суперблок B
    mov eax, [tafas_part_start]
    add eax, LSM_SLOT_B
    mov [cluster_low], eax
    mov dword [cluster_high], 0
    mov edi, lsm_hdr_buf
    call read_sector_lba48

    mov esi, lsm_hdr_buf
    call lsm_check_header
    mov [hdr_b_gen], eax
    mov [hdr_b_cnt], ecx

    ; выбрать валидный слот с наибольшим поколением
    mov ebx, [hdr_a_gen]
    mov edx, [hdr_b_gen]
    cmp ebx, edx
    jb .try_b
    
    test ebx, ebx
    jz .done_empty
    mov eax, LSM_SLOT_A
    mov ecx, [hdr_a_cnt]
    mov edx, ebx
    jmp .read_slot
    
.try_b:
    test edx, edx
    jz .done_empty
    mov eax, LSM_SLOT_B
    mov ecx, [hdr_b_cnt]
    
.read_slot:
    mov [lsm_active_slot], eax
    mov [lsm_generation], edx
    mov ebp, ecx

    ; LSM с part + slot + 1
    add eax, [tafas_part_start]
    inc eax
    mov ebx, eax                    ; текущий ЛБА
    mov edi, heap_start_lsm
    mov ecx, ebp
    
    shl ecx, 5
    add ecx, 511
    shr ecx, 9                      ; секторов
    test ecx, ecx
    jz .loaded
    
.ld_loop:
    push ecx
    push edi
    push ebx
    
    mov [cluster_low], ebx
    mov dword [cluster_high], 0
    call read_sector_lba48
    
    pop ebx
    pop edi
    pop ecx
    
    add edi, 512
    inc ebx
    dec ecx
    jnz .ld_loop
    
.loaded:
    mov eax, ebp
    shl eax, 5
    add eax, heap_start_lsm
    mov [heap_pos_lsm], eax

    ; восстановление current_id
    mov esi, heap_start_lsm
    mov edi, [heap_pos_lsm]
    xor edx, edx
    
.id_scan:
    cmp esi, edi
    jae .id_done
    mov eax, [esi + memtable_node.id]
    cmp eax, edx
    jbe .id_next
    mov edx, eax
    
.id_next:
    add esi, NODE_HDR
    jmp .id_scan
    
.id_done:
    inc edx
    cmp edx, 2 ; 1 зарезервирован под корень
    jae .id_ok
    mov edx, 2
    
.id_ok:
    mov [current_id], edx
    
    popad
    ret
    
.done_empty:
    mov dword [lsm_active_slot], 0
    mov dword [lsm_generation], 0
    mov dword [heap_pos_lsm], heap_start_lsm
    mov dword [current_id], 2
    
    popad
    ret
    
; eax = id каталога
tafas_read_dir:
	push ebx
	push ecx
	push edx
	push esi
	push ebp

	mov ebp, eax            ; ebp = id каталога
	mov ebx, heap_start_lsm ; ebx = текущий узел LSM
	xor esi, esi            ; esi = сколько записей

.scan:
	cmp ebx, [heap_pos_lsm]
	jae .check_empty

	cmp dword [ebx + memtable_node.id], 0
	je .next
	cmp dword [ebx + memtable_node.parent_id], ebp
	jne .next

	mov al, [ebx + memtable_node.name]
	cmp al, 0x20
	jb .next
	cmp al, 0x7E
	ja .next

    lea edx, [tafas_pfx_file]
    test byte [ebx + memtable_node.flags], 0x10
    jz .pfx
    lea edx, [tafas_pfx_dir]
    
.pfx:
    mov al, [edx]
    test al, al
    jz .pfx_done
    inc edx
    movzx eax, al
    call print_char
    jmp .pfx
    
.pfx_done:
    lea edx, [ebx + memtable_node.name]
    mov ecx, 8
    
.nm:
    mov al, [edx]
    inc edx
    cmp al, ' '
    je .nm_skip
    movzx eax, al
    call print_char
    
.nm_skip:
    dec ecx
    jnz .nm

    lea edx, [ebx + memtable_node.ext]
    cmp byte [edx], ' '
    jne .has_ext
    cmp byte [edx+1], ' '
    jne .has_ext
    cmp byte [edx+2], ' '
    jne .has_ext
    jmp .no_ext
    
.has_ext:
    mov eax, '.'
    call print_char
    mov ecx, 3
    
.ex:
    mov al, [edx]
    inc edx
    cmp al, ' '
    je .ex_skip
    movzx eax, al
    call print_char
    
.ex_skip:
    dec ecx
    jnz .ex
    
.no_ext:
    mov eax, 10
    call print_char
    inc esi
    
.next:
	add ebx, NODE_HDR
	jmp .scan

.check_empty:
	test esi, esi
	jnz .done
	mov dword [var_type_out], 49
	call output

.done:
	pop ebp
	pop esi
	pop edx
	pop ecx
	pop ebx
	ret
	
; esi = имя или путь, dl = флаги (0x10 = каталог) -> eax = узел или 0
tafas_new:
	push ebx
	push ecx
	push edx
	push edi

	mov [tn_flags], edx
	mov ebx, [tafas_cur_dir] ; ebx = id родителя, по умолчанию текущий каталог
	mov edi, esi
	xor ecx, ecx ; ecx = адрес последнего '/' (0 = нет)

.scan: ; последний '/', отделяение пути от имени
	mov al, [edi]
	test al, al
	jz .scanned

	cmp al, '/'
	jne .nx
	mov ecx, edi

.nx:
	inc edi
	jmp .scan

.scanned:
	test ecx, ecx
	jz .parse

	mov edi, tafas_path_tmp ; префикс в буфер
	mov edx, esi

.cp:
	cmp edx, ecx
	jae .cpd
	mov al, [edx]
	mov [edi], al
	inc edx
	inc edi
	jmp .cp

.cpd:
	cmp edi, tafas_path_tmp ; префикс пуст
	jne .term
	mov byte [edi], '/' ; lookup должен увидеть абсолютный путь
	inc edi

.term:
	mov byte [edi], 0
	mov esi, tafas_path_tmp
	call tafas_lookup ; eax = узел родителя

	test eax, eax
	jz .fail ; родитель не найден
	test byte [eax + memtable_node.flags], 0x10
	jz .fail ; родитель не каталог

	mov ebx, [eax + memtable_node.id]
	mov esi, ecx ; esi = имя после последнего '/'
	inc esi

.parse:
	cmp byte [esi], 0
	je .fail ; пустое имя

	mov edi, buffer_name_deamon ; 11 байт 8.3, забить пробелами
	mov ecx, 11
	mov al, ' '
	cld
	rep stosb

	mov edi, buffer_name_deamon
	mov ecx, 8

.nm:
	mov al, [esi]
	test al, al
	jz .chk
	cmp al, '.'
	je .ex ; расширение

	cmp al, '/'
	je .fail ; в имени '/' недопустим
	test ecx, ecx
	jz .nms ; длиннее 8
	stosb
	dec ecx

.nms:
	inc esi
	jmp .nm

.ex:
	inc esi
	mov edi, buffer_name_deamon + 8
	mov ecx, 3

.exl:
	mov al, [esi]
	test al, al
	jz .chk
	cmp al, '/'
	je .fail
	test ecx, ecx
	jz .exs
	stosb
	dec ecx

.exs:
	inc esi
	jmp .exl

.chk:
	mov eax, ebx ; то же имя в том же родителе
	call tafas_find_in
	test eax, eax
	jnz .exists

	mov [id_parent], ebx ; new_record берёт родителя отсюда
	xor ebx, ebx ; 0 = аллоцировать новый узел
	call new_record ; -> eax = узел

	test eax, eax
	jz .fail
	mov dl, [tn_flags]
	mov [eax + memtable_node.flags], dl
	
    jmp .done

.exists:
	pop edi                    ; вернуть курсор
	mov dword [var_type_out], 9
	call output
	xor eax, eax
	pop edx
	pop ecx
	pop ebx
	ret

.fail:
	xor eax, eax

.done:
	pop edi
	pop edx
	pop ecx
	pop ebx
	ret
	
; eax = id родителя -> eax = узел с именем из buffer_name_deamon
tafas_find_in:
	push ebx
	push ecx
	push edx
	push esi
	mov ebx, eax
	mov esi, heap_start_lsm

.scan:
	cmp esi, [heap_pos_lsm]
	jae .nf
	cmp dword [esi + memtable_node.id], 0
	je .next
	cmp dword [esi + memtable_node.parent_id], ebx
	jne .next
	
	mov eax, [esi + memtable_node.name]
	cmp eax, [buffer_name_deamon]
	jne .next
	mov eax, [esi + memtable_node.name + 4]
	cmp eax, [buffer_name_deamon + 4]
	jne .next
	mov eax, [esi + memtable_node.ext]
	and eax, 0x00FFFFFF
	mov edx, [buffer_name_deamon + 8]
	and edx, 0x00FFFFFF
	cmp eax, edx
	jne .next
	
	mov eax, esi
	jmp .done

.next:
	add esi, NODE_HDR
	jmp .scan

.nf:
	xor eax, eax

.done:
	pop esi
	pop edx
	pop ecx
	pop ebx
	ret

; eax = id -> eax = узел
tafas_find_by_id:
	push esi
	mov edx, eax
	mov esi, heap_start_lsm

.l:
	cmp esi, [heap_pos_lsm]
	jae .nf
	cmp dword [esi + memtable_node.id], 0
	je .n
	cmp dword [esi + memtable_node.id], edx
	je .f

.n:
	add esi, NODE_HDR
	jmp .l

.f:
	mov eax, esi
	pop esi
	ret

.nf:
	xor eax, eax
	pop esi
	ret

; eax = узел-каталог (0 = корень)
tafas_chdir:
	test eax, eax
	jz .root
	
	mov eax, [eax + memtable_node.id]
	jmp .set
	
.root:
	mov eax, 1
	
.set:
	mov [tafas_cur_dir], eax
	mov [id_parent], eax
	ret

tafas_sync:
    pushad
    mov eax, [tafas_part_start]
    test eax, eax
    jz .done

    ; сколько узлов в куче
    mov eax, [heap_pos_lsm]
    sub eax, heap_start_lsm
    shr eax, 5
    cmp eax, LSM_MAX_NODES
    jbe .cnt_ok
    mov eax, LSM_MAX_NODES
    
.cnt_ok:
    mov [sync_cnt], eax

    ; в неактивный слот
    mov eax, [lsm_active_slot]
    cmp eax, LSM_SLOT_A
    je .write_b
    mov ebx, LSM_SLOT_A             ; active = B или пусто -> A
    jmp .do_write
    
.write_b:
    mov ebx, LSM_SLOT_B
    
.do_write:
    mov [sync_slot], ebx

    ; данные в неактивный слот
    mov eax, [tafas_part_start]
    add eax, ebx
    inc eax
    
    mov ebx, eax
    mov esi, heap_start_lsm
    mov ecx, [sync_cnt]
    
    shl ecx, 5
    add ecx, 511
    shr ecx, 9 ; секторов
    test ecx, ecx
    jz .write_header
    
.wr:
    push ecx
    push esi
    push ebx
    
    mov [cluster_low], ebx
    mov dword [cluster_high], 0
    call write_sector_lba48
    
    pop ebx
    pop esi
    pop ecx
    
    jc .done ; ошибка
    add esi, 512
    inc ebx
    dec ecx
    jnz .wr
    
.write_header:
    ; заголовок слота = атомарный коммит
    mov edi, node_buf
    xor eax, eax
    mov ecx, 128
    cld
    rep stosd
    
    mov eax, [lsm_generation]
    inc eax
    mov [sync_gen], eax
    mov dword [node_buf], LSM_MAGIC
    mov [node_buf + 4], eax
    mov ecx, [sync_cnt]
    mov [node_buf + 8], ecx
    add eax, LSM_MAGIC
    add eax, ecx
    mov [node_buf + 12], eax

    mov eax, [tafas_part_start]
    add eax, [sync_slot]
    mov [cluster_low], eax
    mov dword [cluster_high], 0
    mov esi, node_buf
    call write_sector_lba48
    jc .done

    ; зафиксировать в RAM
    mov eax, [sync_slot]
    mov [lsm_active_slot], eax
    mov eax, [sync_gen]
    mov [lsm_generation], eax

    ; инфо-суперблок sector0
    mov edi, node_buf
    xor eax, eax
    mov ecx, 128
    cld
    rep stosd
    
    mov dword [node_buf], 'TAFA'
    mov byte [node_buf + 4], 'S'
    mov byte [node_buf + 5], 2      ; версия разметки
    mov eax, [sync_slot]
    mov [node_buf + 8], eax
    mov eax, [sync_cnt]
    mov [node_buf + 12], eax
    mov eax, [sync_gen]
    mov [node_buf + 16], eax

    mov eax, [tafas_part_start]
    mov [cluster_low], eax
    mov dword [cluster_high], 0
    mov esi, node_buf
    call write_sector_lba48
    
.done:
    popad
    ret

; esi = oper_directory_1 (старый путь), edi = oper_directory_2 (новое имя)
tafas_rename:
    pushad

    ; старый узел
    mov esi, oper_directory_1
    call tafas_lookup
    test eax, eax
    jz .ren_fail
    
    cmp eax, root_node
    je .ren_fail
    mov ebx, eax                 ; ebx = указатель на старый memtable_node

    ; новое имя в buffer_name_deamon
    mov edi, buffer_name_deamon
    mov ecx, 11
    mov al, ' '
    cld
    rep stosb

    mov esi, oper_directory_2
    mov edi, buffer_name_deamon
    mov ecx, 8
    
.rn_nm:
    mov al, [esi]
    test al, al
    jz .rn_chk
    cmp al, '/'
    je .ren_fail
    cmp al, '.'
    je .rn_ex
    test ecx, ecx
    jz .rn_nms
    stosb
    
    dec ecx
    
.rn_nms:
    inc esi
    jmp .rn_nm
    
.rn_ex:
    inc esi
    mov edi, buffer_name_deamon + 8
    mov ecx, 3
    
.rn_exl:
    mov al, [esi]
    test al, al
    jz .rn_chk
    cmp al, '/'
    je .ren_fail
    test ecx, ecx
    jz .rn_exs
    stosb
    
    dec ecx
    
.rn_exs:
    inc esi
    jmp .rn_exl
    
.rn_chk:
    ; пустое имя недопустимо
    cmp dword [buffer_name_deamon], '    '
    jne .rn_chk2
    
    cmp dword [buffer_name_deamon + 4], '    '
    je .ren_fail
    
.rn_chk2:
    ; не занято ли новое имя в этом же каталоге
    mov eax, [ebx + memtable_node.parent_id]
    call tafas_find_in
    test eax, eax
    jz .rn_do
    cmp eax, ebx
    je .rn_same                  ; то же имя — no-op, успех
    jmp .ren_exists
    
.rn_do:
    ; старый ключ — из полей узла (буфер уже занят новым именем)
    mov ecx, [ebx + memtable_node.name]
    mov edx, [ebx + memtable_node.name + 4]
    mov eax, [ebx + memtable_node.ext]
    and eax, 0x00FFFFFF
    xor edx, eax
    mov eax, ebx
    call bpt_delete              ; убрать старый ключ из B+

    mov eax, ebx
    call lru_invalidate_node     ; вычистить кэш

    ; обновление имени и расширение в самом узле
    mov eax, [buffer_name_deamon]
    mov [ebx + memtable_node.name], eax
    mov eax, [buffer_name_deamon + 4]
    mov [ebx + memtable_node.name + 4], eax
    mov eax, [buffer_name_deamon + 8]
    and eax, 0x00FFFFFF
    mov [ebx + memtable_node.ext], eax

    ; добавить новую запись в B+ дерево
    call make_83_key
    mov eax, ebx
    call bpt_insert

    popad
    mov eax, 1
    ret
    
.rn_same:
    popad
    mov eax, 1
    ret
    
.ren_exists:
    popad
    mov dword [var_type_out], 9 ; Файл уже существует
    call output
    xor eax, eax
    ret
    
.ren_fail:
    popad
    mov dword [var_type_out], 4 ; Не найдено
    call output
    xor eax, eax
    ret
	
; вход: eax = parent_id, need_key и buffer_name_deamon заполнены
; выход: eax = node* или 0
check_lru_cashe_bpt:
    push ebx
    push ecx
    push edx
    push esi
    push edi
    
    mov edx, eax                    ; edx = parent_id
    movzx ecx, byte [num_cashe_file]
    test ecx, ecx
    jz .not_found
    
    mov esi, lru_buffer
    
.search_loop:
    cmp edx, [esi]
    jne .next
    
    mov ebx, [need_key]
    cmp ebx, [esi + 4]
    jne .next
    
    mov ebx, [need_key + 4]
    cmp ebx, [esi + 8]
    jne .next
    
    ; ключ совпал — полная валидация узла (как в листе B+)
    mov eax, [esi + 12]
    test eax, eax
    jz .drop
    
    cmp dword [eax + memtable_node.id], 0
    je .drop
    
    cmp [eax + memtable_node.parent_id], edx
    jne .drop
    
    mov ebx, [eax + memtable_node.name]
    cmp ebx, [buffer_name_deamon]
    jne .drop
    
    mov ebx, [eax + memtable_node.name + 4]
    cmp ebx, [buffer_name_deamon + 4]
    jne .drop
    
    mov ebx, [eax + memtable_node.ext]
    and ebx, 0x00FFFFFF
    mov edi, [buffer_name_deamon + 8]
    and edi, 0x00FFFFFF
    cmp ebx, edi
    jne .drop
    
    ; валидное попадание → LRU: переместить запись в конец (MRU)
    cmp ecx, 1
    je .hit                         ; уже последняя
    
    push dword [esi + 12]
    push dword [esi + 8]
    push dword [esi + 4]
    push dword [esi]
    
    mov edi, esi
    add esi, 16
    dec ecx
    shl ecx, 2                      ; (ecx-1) записей * 4 dword
    cld
    rep movsd
    
    movzx ecx, byte [num_cashe_file]
    dec ecx
    imul ecx, 16
    
    lea edi, [lru_buffer + ecx]
    
    pop dword [edi]
    pop dword [edi + 4]
    pop dword [edi + 8]
    pop dword [edi + 12]
    
    mov eax, [edi + 12]
    jmp .found
    
.hit:
    mov eax, [esi + 12]
    
.found:
    pop edi
    pop esi
    pop edx
    pop ecx
    pop ebx
    ret
    
.drop:
    ; устаревшая/чужая запись — удалить и продолжить с той же позиции
    mov ebx, esi
    dec ecx                         ; записей после текущей
    mov edi, ebx
    lea esi, [ebx + 16]
    
    push ecx
    
    shl ecx, 2
    cld
    rep movsd
    
    pop ecx
    
    dec byte [num_cashe_file]
    mov esi, ebx
    test ecx, ecx
    jnz .search_loop
    
.not_found:
    xor eax, eax
    
    pop edi
    pop esi
    pop edx
    pop ecx
    pop ebx
    ret
    
.next:
    add esi, 16
    dec ecx
    jnz .search_loop
    jmp .not_found


add_lru_cashe_bpt:
    push ebx
    push ecx
    push esi
    push edi
    
    movzx ecx, byte [num_cashe_file]
    cmp ecx, LRU_N
    jb .no_shift
    
    mov esi, lru_buffer + 16
    mov edi, lru_buffer
    mov ecx, (LRU_N - 1) * 4
    cld
    rep movsd
    
    mov byte [num_cashe_file], LRU_N - 1
    
.no_shift:
    movzx ecx, byte [num_cashe_file]
    imul ecx, 16
    
    lea edi, [lru_buffer + ecx]
    mov [edi], edx
    mov ebx, [need_key]
    mov [edi + 4], ebx
    mov ebx, [need_key + 4]
    mov [edi + 8], ebx
    mov [edi + 12], eax
    inc byte [num_cashe_file]
    
    pop edi
    pop esi
    pop ecx
    pop ebx
    ret
    
; вход: eax = node* — выбросить все записи кэша с этим узлом
lru_invalidate_node:
    push ecx
    push esi
    push edi
    push edx
    
    movzx ecx, byte [num_cashe_file]
    test ecx, ecx
    jz .fin
    mov esi, lru_buffer
    mov edi, lru_buffer
    
.lp:
    cmp [esi + 12], eax
    je .skip
    
    mov edx, [esi]
    mov [edi], edx
    mov edx, [esi + 4]
    mov [edi + 4], edx
    mov edx, [esi + 8]
    mov [edi + 8], edx
    mov edx, [esi + 12]
    mov [edi + 12], edx
    add edi, 16
    
.skip:
    add esi, 16
    dec ecx
    jnz .lp
    
.fin:
    mov edx, edi
    sub edx, lru_buffer
    shr edx, 4
    mov [num_cashe_file], dl
    
    pop edx
    pop edi
    pop esi
    pop ecx
    ret
