; bringup.s : phase 2 test, runs in menu mode as the menu ROM ($0000, 16 KB).
; Checks the work RAM, programs the TMS9918A in Graphics I, draws a tile
; banner and a ball sprite that the joystick moves; counts VDP NMIs (frame
; interrupt) and cycles the backdrop colour every 32 frames.
;   joystick: directions move the ball
;   button 1: copy the test cartridge to PSRAM and boot the BIOS (yellow screen
;             = the BIOS started the cartridge)
;   button 2: boot the BIOS with whatever is in the cartridge area (no cartridge:
;             the ColecoVision title screen)
;   S2 / pin 86: back to this program
;   RAM test failed: only the backdrop, dark red, nothing else is drawn
VD = $BE
VC = $BF
frame = $C000
sx = $C001
sy = $C002
.org 0
  di
  im 1
  ld sp,$DFF0
  jp start
.org $66
nmi:
  push af
  in a,(VC)          ; read status: clears F
  ld a,(frame)
  inc a
  ld (frame),a
  pop af
  retn
start:
  ; work RAM test: 256 bytes at $C100 with two patterns
  ld hl,$C100
  ld b,0
  ld a,$55
t1:
  ld (hl),a
  inc hl
  djnz t1
  ld hl,$C100
  ld b,0
t2:
  ld a,(hl)
  cp $55
  jp nz,bad
  ld (hl),$AA
  inc hl
  djnz t2
  ld hl,$C100
  ld b,0
t3:
  ld a,(hl)
  cp $AA
  jp nz,bad
  inc hl
  djnz t3
  xor a
  ld (frame),a
  ld a,100
  ld (sx),a
  ld a,80
  ld (sy),a
  call vdpregs
  ; patterns at $0000: blank, ball, solid
  ld hl,$0000
  call setw
  ld hl,ball
  ld b,8
  call blank8
  ld b,8
  call copy
  ld b,8
  call solid8
  ; colour table $2000: white on dark blue for groups 0..3, black on yellow after
  ld hl,$2000
  call setw
  ld b,32
cl:
  ld a,$F4
  out (VD),a
  nop
  djnz cl
  ; name table row 6 and 8: alternating ball, solid
  ld hl,$3800 + 6 * 32
  call setw
  ld b,32
  ld c,1
nr:
  ld a,c
  out (VD),a
  ld a,3
  xor c
  ld c,a
  djnz nr
  ld hl,$3800 + 8 * 32
  call setw
  ld b,32
nr2:
  ld a,2
  out (VD),a
  nop
  djnz nr2
  ; sprite pattern 0 at $1800
  ld hl,$1800
  call setw
  ld hl,ball
  ld b,8
  call copy
  ; display on, NMI on
  ld a,$E0
  out (VC),a
  ld a,$81
  out (VC),a
  ld a,$FF
  out ($C0),a        ; joystick mode
  ld a,(frame)
  ld d,a
main:
  ld a,(frame)
  cp d
  jr z,main
  ld d,a
  in a,($FC)
  ld b,a
  bit 6,b            ; button 1: boot with the test cartridge
  jp z,boot_cart
  out ($80),a        ; keypad mode: bit 6 = button 2
  in a,($FC)
  ld c,a
  ld a,$FF
  out ($C0),a        ; back to joystick mode
  bit 6,c
  jp z,boot_bios
  ld a,(sx)
  bit 1,b            ; right
  jr nz,nr_
  inc a
nr_:
  bit 3,b            ; left
  jr nz,nl_
  dec a
nl_:
  ld (sx),a
  ld c,a
  ld a,(sy)
  bit 2,b            ; down
  jr nz,nd_
  inc a
nd_:
  bit 0,b            ; up
  jr nz,nu_
  dec a
nu_:
  ld (sy),a
  ld e,a
  ld l,8             ; colour: medium red
  ; sprite attribute $3B00: y x name colour, then end marker
  push hl
  ld hl,$3B00
  call setw
  pop hl
  ld a,e
  out (VD),a
  nop
  ld a,c
  out (VD),a
  nop
  xor a
  out (VD),a
  nop
  ld a,l
  out (VD),a
  nop
  ld a,$D0
  out (VD),a
  ; backdrop: frame / 32 (colour 1..15)
  ld a,d
  rrca
  rrca
  rrca
  rrca
  rrca
  and 15
  or 1
  out (VC),a
  ld a,$87
  out (VC),a
  jr main
boot_cart:
  ld hl,testcart
  ld de,$8000
  ld bc,testcart_end - testcart
  ldir
boot_bios:
  xor a
  out ($18),a        ; leave the menu: reset and run the game
  jr $
bad:
  call vdpregs
  ld a,6
  out (VC),a
  ld a,$87
  out (VC),a
  jr $
; ---------------------------------------------------------------
vdpregs:
  ld hl,regs
  ld b,8
  ld c,0
rl:
  ld a,(hl)
  out (VC),a
  ld a,c
  or $80
  out (VC),a
  inc hl
  inc c
  djnz rl
  ret
; VRAM write address = HL
setw:
  ld a,l
  out (VC),a
  ld a,h
  or $40
  out (VC),a
  ret
blank8:
  xor a
bl8:
  out (VD),a
  nop
  djnz bl8
  ret
solid8:
  ld a,$FF
  jr bl8
copy:                ; HL -> VRAM, B bytes
cp8:
  ld a,(hl)
  out (VD),a
  inc hl
  djnz cp8
  ret
ball:
  .db $3C,$42,$A5,$81,$A5,$99,$42,$3C
regs:
  .db $00,$80,$0E,$80,$00,$76,$03,$04
testcart:
  .incbin "testcart.bin"
testcart_end:
