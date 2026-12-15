; testcart.s : the smallest cartridge for the BIOS. Header 55 AA = no title
; screen. Turns the display off and paints the backdrop light yellow.
.org $8000
  .db $55,$AA
  .dw 0,0,0,0          ; sprite name table, sprite order, work buffer, controllers
  .dw start            ; $800A: start address
  .db $C9,0,0          ; $800C RST 08
  .db $C9,0,0          ; $800F RST 10
  .db $C9,0,0          ; $8012 RST 18
  .db $C9,0,0          ; $8015 RST 20
  .db $C9,0,0          ; $8018 RST 28
  .db $C9,0,0          ; $801B RST 30
  .db $C9,0,0          ; $801E RST 38
  .db $ED,$45,0        ; $8021 NMI: retn
start:
  di
  ld sp,$7400
  ld a,$80
  out ($BF),a
  ld a,$81
  out ($BF),a          ; R1 = $80: display off, no interrupt
  ld a,$0B
  out ($BF),a
  ld a,$87
  out ($BF),a          ; R7 = 11: light yellow
  jr $
