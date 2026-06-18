; stage1.asm - MBR bootloader
; Loaded by BIOS at 0x7C00, 512 bytes max, real mode

[BITS 16]
[ORG 0x7C00]

start:
 ; Disable interrupts while setting up segments and stack
 cli

 ; Zero out segment registers - in real mode, physical address = segment*16 + offset
 ; We want a flat view: all segments base 0
 xor ax, ax
 mov ds, ax
 mov es, ax
 mov ss, ax

 ; Set up stack just below our bootloader
 ; Stack grows downward from 0x7C00, giving ~30KB of stack space
 mov sp, 0x7C00

 ; Save boot drive number - BIOS puts it in DL before jumping to us
 mov [boot_drive], dl

 ; Re-enable interrupts - safe now that segments and stack are set
 sti

 ; Print a message so we know stage1 is alive
 mov si, msg_stage1
 call print_string

 ; Load stage2 from disk into memory at 0x7E00
 ; (immediately after stage1 which ends at 0x7DFF)
 call load_stage2

 ; Jump to stage2
 jmp 0x0000:0x7E00

 ; Should never reach here
 cli
 hlt

; ---- print_string ----
; Prints a null-terminated string using BIOS interrupt 0x10 (teletype output)
; Input: SI = pointer to string
print_string:
 pusha    ; save all general-purpose registers
.loop:
 lodsb    ; load byte at [SI] into AL, increment SI
 test al, al    ;check for null terminator
 jz .done
 mov ah, 0x0E    ; BIOS teletype function
 mov bh, 0x00    ; page number
 int 0x10    ; BIOS video interrupt
 jmp .loop
.done:
 popa
 ret

; ---- load_stage2 ----
; Loads stage2 from disk using BIOS interrupt 0x13 (disk services)
; Reads sectors from the boot drive into memory at 0x7E00
load_stage2:
 pusha

 mov ah, 0x02    ; BIOS function: read sectors
 mov al, 4    ; number of sectors to read (4 * 512 = 2048 bytes for stage2)
 mov ch, 0    ; cylinder 0
 mov cl, 2    ; start from sector 2 (sector 1 is our MBR)
 mov dh, 0    ; head 0
 mov bx, 0x7E00    ; destination address ES:BX = 0x0000:0x7E00

 int 0x13    ; BIOS disk interrupt
 jc disk_error    ; carry flag set = error

 popa
 ret

disk_error:
 mov si, msg_disk_error
 call print_string
 cli
 hlt

; ---- Data ----
boot_drive: db 0
msg_stage1: db "Stage1 OK", 0x0D, 0x0A, 0
msg_disk_error: db "Disk error!", 0x0D, 0x0A, 0

; ---- Boot signature ----
; Pad to 510 bytes, then write 0xAA55 signature
times 510 - ($ - $$) db 0
dw 0xAA55

