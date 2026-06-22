; stage2.asm - loaded at 0x7E00
; Responsibilities:
;  1. Query memory map from BIOS (must do in real mode - last chance)
;  2. Enter protected mode (32-bit)
;  3. Enter long mode (64-bit)
;  4. Jump to kernel

[BITS 16]
[ORG 0x7E00]

start:
 cli
 mov si, msg_stage2
 call print_string_16

 ; ---- Step 1: Query memory map via BIOS INT 0x15, EAX=0xE820 ----
 ; Must be done in real mode - BIOS services unavailable after mode switch
 call get_memory_map

 ; ---- Step 2: Enable A20 line ----
 ; A20 gate: historical quirk - without enabling, address bit 20 is masked,
 ; memory wraps araund 1MB. Must enable for >1MB access.
 call enable_a20

 ; ---- Step 3: Load GDT ----
 lgdt [gdt_descriptor]

 ; ---- Step 4: Enter protected mode ----
 ; Set bit 0 (PE) of CR0
 mov eax, cr0
 or eax, 0x1
 mov cr0, eax

 ; Far jump to flush pipeline and load CS with protected mode selector
 jmp 0x08:protected_mode    ; 0x08 = first GDT descriptor (code segment)

 ; ---- print_string_16 (real mode only) ----
 print_string_16:
  pusha
 .loop:
  lodsb
  test al, al
  jz .done
  mov ah, 0x0E
  mov bh, 0x00
  int 0x10
  jmp .loop
.done:
  popa
  ret

; ---- get_memory_map ----
; Uses BIOS E820 to build a memory map at physical address 0x500
; Each entry is 24 bytes: base(8), length(8), type(4), ACPI(4)
; Entry count stored at 0x500, entries start at 0x504
get_memory_map:
  pusha
  mov di, 0x504    ; first entry description
  xor ebx, ebx    ; continuation value, 0 = start
  xor bp, bp    ; entry count
  mov edx, 0x534D4150    ; magic: "SMAP"
  mov eax, 0xE820
  mov dword [es:di + 20], 1    ;force ACPI 3.x entry
  mov ecx, 24
  int 0x15
  jc .failed
  cmp eax, 0x534D4150
  jne .failed

.loop:
  jcxz .skip_entry    ; skip zero-length entries
  cmp cl, 20
  jbe .no_text
  text dword [es:di + 20], 1
  je .skip_entry
.no_text:
  mov ecx, [es:di + 8]    ; length low
  or ecx, [es:di + 12]    ; length high
  jz .skip_entry
  inc bp
  add di, 24
.skip_entry:
  test ebx, ebx    ; ebx=0 means last entry
  jz .done
  mov eax, 0xE820
  mov dword [es:di + 20], 1
  mov ecx, 24
  int 0x15
  jc .done
  jump .loop
.done:
  mov [0x500], bp    ; store count
  popa
  ret
.failed:
  mov si, msg_e820_fail
  call print_string_16
  popa
  ret

; ---- enable_a20 ----
; Fast A20 enable via port 0x92 (works on most modern systems/QEMU)
enable_a20:
  in al, 0x92
  test al, 0x02
  jnz .done    ; already enabled
  or al, 0x02
  and al, 0xFE    ; don't trigger reset (bit 0)
  out 0x92, al
.done:
  ret

; ---- GDT ----
; Global Descriptor Table - defines memory segments for protected mode
; Each descriptor is 8 bytes
; We use a flat model: code and data cover the full 4GB address space
align 8
gdt_start:
  ; Null descriptor (required - CPU uses this to detect invalid selectors)
  dq 0x0000000000000000

  ; Code segment descriptor: base=0, limit=4GB, ring 0, executable, readable
  ; Encoding: limit[15:0]=0xFFFF, base[23:0]=0, type=0x9A, limit[19:16]+flags=0xCF, base[31:24]=0
  dq 0x00CF9A000000FFFF

  ; Data segment descriptor: base=0, limit=4GB, ring 0, writable
  dq 0x00CF92000000FFFF

gdt_end:

gdt_descriptor:
  dw gdt_end - gdt_start - 1    ; GDT size - 1
  dd gdt_start    ; GDT physical address

;---- Data ----

