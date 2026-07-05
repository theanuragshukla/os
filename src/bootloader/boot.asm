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

	mov sp, 0x7C00

	; reading sectors from disk
	MOV [ebr_drive_number], dl
	; the lba of sector we are trying to read, need to convert it to chs for int13
	MOV ax,1
	MOV cl,1
	MOV bx, 0x7E00
	call disk_read

	mov si, os_boot_msg
	call print

	hlt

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

	DIV word [bdb_sectors_per_track]
	DIV word [bdb_heads]
	; head
	MOV dh, dl

	; cylinder [move to top 8 bits, then need to shift]
	MOV ch, al 
	SHL ch, 2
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
	
os_boot_msg: DB "Hello world from my bootloader!", 0x0D, 0x0A, 0
read_failure: DB "Failed to read disk!", 0x0D, 0x0A, 0
	
TIMES 510-($-$$) DB 0
DW 0AA55h
