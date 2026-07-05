ORG 0x7C00
BITS 16

JMP SHORT main
NOP


bdb_oem: DB 'MSWIN4.1'
bdb_bytes_per_sector: DW 512
bdb_sector_per_cluster: DB 1
bdb_reserved_sectors: DW 1
bdb_fat_count: DB 2
bdb_dir_entry_counts: DW 0E0h
bdb_total_sectors: DW 2880
bdb_media_descriptor_type: DB 0F0h
bdb_sectors_per_fat: DW 9
bdb_sectors_per_track: DW 18
bdb_heads: DW 2
bdb_hidden_sectors: DD 0
bdb_large_sector_count: DD 0

ebr_drive_number: DB 0
									DB 0
ebr_signature:		DB 29h
ebr_volume_id:		DB 12h,34h,56h,78h
ebr_volume_label:	DB 'TEMP OS    '
ebr_system_id:		DB 'FAT12   '




main:
	; initialize the registers with 0 
	mov ax, 0
	mov ds, ax
	mov es, ax
	mov ss, ax

	mov sp, 0x7C00 ; stack grows from here

	mov si, os_boot_msg
	call print

	; LOAD KERNEL
	; - calculate location [LBA] of the kernel
	; [reserved][FAT1 + FAT2][ROOT_DIR][DATA]
	; reserved: 1 sector
	; FAT: 9*2  = 18 sectors
	; ROOT DIR: [bdb_dir_entry_counts] entries of size 32B 
	; DATA:

	mov ax, [bdb_sectors_per_fat]
	mov bl, [bdb_fat_count]
	xor bh, bh
	mul bx
	add ax, [bdb_reserved_sectors] ; LBA of ROOT_DIR
	
	push ax

	; size of ROOT_DIR
	mov ax, [bdb_dir_entry_counts]
	shl ax, 5

	xor dx, dx
	div word [bdb_bytes_per_sector]

	test dx, dx
	JZ afterRootDir
	INC ax

afterRootDir:
	mov cl, al ; no. of sectors to read (ROOT_DIR size)
	pop ax ; LBA of ROOT_DIR
	mov dl, [ebr_drive_number]
	mov bx, buffer
	call disk_read

	; ROOT_DIR loaded at [buffer]

	xor bx, bx
	mov di, buffer

	; search for file_kernel_bin


search_kernel:
	mov si, file_kernel_bin
	mov cx, 11 ; size of name
	push di
	repe cmpsb ; compare si and di, while match and count (cx) >0
	pop di
	JE kernel_found
	add di, 32
	inc bx
	cmp bx, [bdb_dir_entry_counts]
	jl search_kernel
	jmp kernel_not_found

kernel_not_found:
	mov si, kernel_not_found_msg
	call print
	HLT
	JMP halt
	
kernel_found:
	; found the kernel
	; dir entry : di 32Bytes
	; first_cluster: Bytes 26-27
	; file_size: Bytes 28-32

	mov ax, [di+26]
	mov [kernel_cluster], ax

	; Loading FAT in buffer
	mov ax, [bdb_reserved_sectors]
	mov bx, buffer
	mov cl, [bdb_sectors_per_fat]
	mov dl, [ebr_drive_number]
	call disk_read

	; Loading kernel in memory
	mov bx, kernel_load_segemet
	mov es, bx
	mov bx, kernel_load_offset

load_kernel_loop:
	mov ax, [kernel_cluster]
	add ax, 31 ; hardcoded for floppy disk
	mov cl, 1
	mov dl, [ebr_drive_number]
	call disk_read

	add bx, [bdb_bytes_per_sector]
	; NOTE: the FAT12 entry is 12 bits, so we need to read 1.5 bytes for each cluster
	mov ax, [kernel_cluster] ; next cluster = (cluster*3)/2
	mov cx, 3
	mul cx
	mov cx, 2
	div cx

	mov si, buffer
	add si, ax
	mov ax, [ds:si]

	or dx, dx
	jz even

odd:
	shr ax, 4
	jmp next_cluster_after
even:
	and ax, 0x0fff

next_cluster_after:
	cmp ax, 0x0ff8
	JAE read_finish

	mov [kernel_cluster], ax
	jmp load_kernel_loop

read_finish:
	mov dl, [ebr_drive_number]
	mov ax, kernel_load_segemet
	mov ds, ax
	mov es, ax

	JMP kernel_load_segemet:kernel_load_offset

	HLT

halt:
	JMP halt

; INPUT: LBA index in ax
; OUTPUT: 
;		cx [bits 0-5]: sectoe number
;		cx [bits 6-15]: cylinder
;		dh: head
lba2chs:
	PUSH ax
	PUSH dx
	XOR dx,dx

	;Sector = (LBA mod SectorsPerTrack)+1
	DIV word [bdb_sectors_per_track]
	INC dx
	MOV cx, dx
	; reset dx for further use
	XOR dx, dx
	;Cylinder = (LBA/SectorsPerTrack)/NumHeads
	;Head = (LBA/SectorsPerTrack) mod NumHeads

	DIV word [bdb_heads]
	; head
	MOV dh, dl

	; cylinder [move to top 6 bits, then need to shift]
	MOV ch, al 
	SHL ah, 6
	; sector needs 10 bits, can't MOV, so just OR
	OR cl, ah

	POP ax
	MOV dl, al
	POP ax

	RET

	

disk_read:
	; convert lba -> chs
	PUSH ax
	PUSH bx
	PUSH cx
	PUSH dx
	PUSH di

	call lba2chs
	; call interrupt
	MOV ah, 02h
	; disk read should be tried at least 3 times; convention
	MOV di, 3 ; counter
	; fall through next block [retry]

retry:
	; set carry, as a error flag, (some bios doesn't do it on its own)
	STC
	INT 13h
	JNC done_read
	; if there is an error, reset disk and retry again
	call disk_reset

	DEC di
	TEST di, di
	JNZ retry

fail_disk_read:
	MOV si, read_failure
	call print
	HLT
	JMP halt


done_read:
	POP di
	POP dx
	POP cx
	POP bx
	POP ax
	RET

disk_reset:
	; save all general purpose registors
	PUSHA
	; int 13h, 0 -> reset disk interrupt
	MOV ah, 0
	STC
	INT 13h
	JC fail_disk_read
	POPA
	RET


print:
	push si
	push ax
	push bx

print_loop:
	lodsb
	or al, al
	jz done_print

	mov ah, 0x0E
	mov bh, 0
	int 0x10

	JMP print_loop

done_print:
	pop bx
	pop ax
	pop si
	ret
	
os_boot_msg: DB "Loading...", 0x0D, 0x0A, 0
read_failure: DB "Failed to read disk!", 0x0D, 0x0A, 0
file_kernel_bin: DB "KERNEL  BIN" ; 11 char [8 + 3] for FAT12
kernel_not_found_msg: DB "Kernel not found!", 0x0D, 0x0A, 0
kernel_cluster: DW 0

kernel_load_segemet EQU 0x2000
kernel_load_offset EQU 0

TIMES 510-($-$$) DB 0
DW 0AA55h


; NOTE: the above code will fit in 512B, starting from 0x7c00 which ends at 0x7DFF
; which means that the below buffer label will start at address 0x7E00
; an empty buffer label costs 0B in final binary
buffer:
