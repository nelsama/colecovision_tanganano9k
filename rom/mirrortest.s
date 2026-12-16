; mirrortest.s : 8 KB test cartridge. The marker $5A sits at $9FF0 (end of the file); the loader must
; repeat the file over $A000-$FFFF, so $BFF0, $DFF0 and $FFF0 must read $5A as well.
; Backdrop dark green (12) = mirrored, dark red (6) = not.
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
  ld a,($BFF0)
  cp $5A
  jr nz,bad
  ld a,($DFF0)
  cp $5A
  jr nz,bad
  ld a,($FFF0)
  cp $5A
  jr nz,bad
  ld a,12
  jr show
bad:
  ld a,6
show:
  out ($BF),a
  ld a,$87
  out ($BF),a
loop:
  jr loop
.org $9FF0
  .db $5A
