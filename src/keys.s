; SAM MOD player - keys typed on the web page of the samfpga board (its Input tab)

; The board gives them one at a time on port 200 (samfpga docs/web-keys.md). keys.poll, once a pass of the loader's and the
; demo's key loops, takes the next one and keeps it "down" for that pass; keys.in and keys.status read a row of the real
; keyboard with that key pressed too. So the player's tests of its keys are the same for both, and every key works.

; boot.s puts this in the screen page after the loader's work space (keys.base, memory.i): the loader and the demo both
; have that page in section C whenever they read keys.

keys.port:  equ 200                 ; 0 = no key, 0xff = no board

;-------------------------------------------------------------------------------
@now:   defb 0, 0xff                ; row (as keyboard.i), its bits with the key's at 0 (0xff: no key)

    assert $ == keys.in
; input:  a = row
; output: a = port.keyboard. All other registers kept
    push hl
    ld hl,(@now)
    cp l
    in a,(port.keyboard)            ; (flags kept)
 @row.end:
    jr nz,@not.row.k
    and h
 @not.row.k:
    pop hl
    ret

    assert $ == keys.status
; as keys.in, for port.status (the F keys, ESC, + and -)
    push hl
    ld hl,(@now)
    cp l
    in a,(port.status)
    jr @row.end

    assert $ == keys.back
; output: z = ESC is down
    ld a,keyboard.caps_tab_esc
    call keys.status
    and %00100000
    ret

    assert $ == keys.return
; output: z = RETURN is down, or 0 (joystick 1's fire)
    ld a,keyboard.hjkl_return
    call keys.in
    and %00001
    ret z
    ld a,keyboard.67890
    call keys.in
    and %00001
    ret

    assert $ == keys.up
; the web page's key let go (for loops that wait for that). All registers kept
    push hl
    ld hl,0xff00
    ld (@now),hl
    pop hl
    ret

    assert $ == keys.poll
; the next key. One pass up after each, so the same key twice is two presses. Changes af, hl
    ld hl,@now + 1
    ld a,(hl)
    ld (hl),0xff
    inc a
    ret nz
    in a,(keys.port)
    cp 0x61                         ; a-z -> A-Z (F0-F9, 0xc0-0xc9, stay as they are)
    jr c,@upper
    and 0xdf
 @upper:
    push bc
    push de
    ld b,@table.len
    ld hl,@table
 @find:
    cp (hl)
    inc hl
    ld e,(hl)
    inc hl
    ld d,(hl)
    inc hl
    jr z,@found
    djnz @find
    jr @none
 @found:
    ld (@now),de
 @none:
    pop de
    pop bc
    ret

@table:
    defb  8,   keyboard.cursors_cntrl,    %11110111     ; left
    defb  9,   keyboard.cursors_cntrl,    %11101111     ; right
    defb 10,   keyboard.cursors_cntrl,    %11111011     ; down
    defb 11,   keyboard.cursors_cntrl,    %11111101     ; up
    defb 13,   keyboard.hjkl_return,      %11111110
    defb 27,   keyboard.caps_tab_esc,     %11011111
    defb "+",  keyboard.delete_plus_minus,%10111111
    defb "-",  keyboard.delete_plus_minus,%11011111
    defb "0",  keyboard.67890,            %11111110
    defb "1",  keyboard.12345,            %11111110
    defb "2",  keyboard.12345,            %11111101
    defb "3",  keyboard.12345,            %11111011
    defb "4",  keyboard.12345,            %11110111
    defb "6",  keyboard.67890,            %11101111
    defb "7",  keyboard.67890,            %11110111
    defb "8",  keyboard.67890,            %11111011
    defb "9",  keyboard.67890,            %11111101
    defb "C",  keyboard.vcxz_shift,       %11110111
    defb "E",  keyboard.trewq,            %11111011
    defb "F",  keyboard.gfdsa,            %11110111
    defb "L",  keyboard.hjkl_return,      %11111101
    defb "N",  keyboard.bnm_symbol_space, %11110111
    defb "P",  keyboard.yuiop,            %11111110
    defb "S",  keyboard.gfdsa,            %11111101
    defb 0xc1, keyboard.f3_f2_f1,         %11011111
    defb 0xc2, keyboard.f3_f2_f1,         %10111111
    defb 0xc3, keyboard.f3_f2_f1,         %01111111
    defb 0xc4, keyboard.f6_f5_f4,         %11011111
    defb 0xc5, keyboard.f6_f5_f4,         %10111111
    defb 0xc6, keyboard.f6_f5_f4,         %01111111
    defb 0xc9, keyboard.f9_f8_f7,         %01111111
@table.len: equ ( $ - @table ) / 3

    assert $ <= screen.attributes
