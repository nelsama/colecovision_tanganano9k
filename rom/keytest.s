; keytest.s : test cartridge: polls controller 1 in keypad mode the way the BIOS does and
; shows the low nibble as the backdrop colour (F = no key, white; key 1 = D, magenta).
.org $8000
  .db $55,$AA
  .dw 0,0,0,0
  .dw start
  .db $C9,0,0
  .db $C9,0,0
  .db $C9,0,0
  .db $C9,0,0
  .db $C9,0,0
  .db $C9,0,0
  .db $C9,0,0
  .db $ED,$45,0
start:
  di
  ld sp,$7400
  ld a,$80
  out ($BF),a
  ld a,$81
  out ($BF),a
loop:
  out ($80),a        ; keypad mode
  in a,($FC)
  and $0F
  out ($BF),a
  ld a,$87
  out ($BF),a
  jr loop
.org $83FF
  .db 0
