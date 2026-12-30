; SAMantha - the equaliser behind the tracker screen (F4): key E, off / bars / scope

; Runs in the burst page (section A), where the burst player's volume tables would be: SAMantha doesn't use them. engine.setup
; puts it there. The demo calls it through the table at its start (memory.i, eq.*); the screen page is in section C then.

; Nothing here touches the text's pixels: the screen is mode 2, 8 x 1 attributes.
; - bars: as the board's OLED, four side by side over the whole screen: 21 segments of 5 lines, one behind each line of text, 7
;   characters wide, the top one held. A segment is its attributes' paper set to 7 (15 where the text is bright); those two
;   colours are changed down the screen by line interrupts, so they go from green to red
; - scope: what each channel is playing, 104 sample bytes, behind its own section, as pixels in ink 7 wherever there is no
;   text on that line of a character. Two channels are redrawn a pass. The new trace is made in memory first, then each byte
;   on the screen goes straight from the old one to it: nothing is wiped, so the TV never catches a gap

eq.source:

    org volume.table

eq.code:

    assert $ == eq.show
    jp @eq.show
    assert $ == eq.step
    jp @eq.step
    assert $ == eq.key
    jp @eq.key
    assert $ == eq.palette
    jp @eq.palette
    assert $ == eq.byte
    jp @eq.byte
    assert $ == eq.text
    jp @eq.text
    assert $ == eq.back
    jp @eq.back
    assert $ == eq.mode
    defb 1                          ; 0 off, 1 bars, 2 scope. Bars unless the board says otherwise

@eq.active:    defb 0                  ; the mode on the screen now
@eq.shown:     defb 0                  ; 1 = the tracker screen is up
@eq.dirty:     defb 0                  ; 1 = the channel numbers' line needs doing (the demo)
@eq.asked:     defb 0                  ; 1 = the board has been asked for its setting
@eq.lines:     defb 0                  ; 1 = line interrupts wanted

    @eq.pen:       equ 7
    @eq.ytab:      equ 0x2000          ; sample / 4 -> line (64)
    @eq.row:       equ 0x40            ; + line: line * 32, low bytes in ytab's page, high in buf's
    @eq.buf:       equ 0x2181          ; the samples, then their lines
    @eq.blues:     equ 0x0e            ; page: a screen address's low byte -> its text's attribute
    @eq.width:     equ 104
    @eq.buf.end:   equ @eq.buf + @eq.width - 0x2100 ; its low byte
    @eq.cols:      equ @eq.width / 8
    @eq.new.at:    equ 0x1000          ; the trace being made, empty but for that: 64 bytes a character column
    @eq.new.len:   equ @eq.cols * 0x40
    @eq.ranges:    equ @eq.new.at + @eq.new.len ; each column's first and last line: the 4 channels, then the new one
    @eq.range.len: equ @eq.cols * 2
    @eq.new.range: equ @eq.ranges + 4 * @eq.range.len
    @eq.segs:      equ 21

;-------------------------------------------------------------------------------
@eq.show:

 ; the tracker screen has just been drawn

    ld hl,screen.attributes         ; its top line's green uses pen 7 at its edges: lighter there
    ld b,5 * screen.width
 @eq.green:
    ld a,(hl)
    cp @eq.pen
    jr nz,$+4
    ld (hl),0x41
    inc hl
    djnz @eq.green

    ld a,1
    ld (@eq.shown),a

    ld bc,@eq.blues * 0x100         ; the scope's tables
 @eq.tab.blue:
    ld a,c
    rlca
    rlca
    rlca
    and 7
    ld hl,@eq.blue
    add a,l
    ld l,a
    jr nc,$+3
    inc h
    ld a,(hl)
    ld (bc),a
    inc c
    jr nz,@eq.tab.blue
    ld hl,0
    ld bc,@eq.ytab + @eq.row
    ld de,screen.width
 @eq.tab.row:
    ld a,l
    ld (bc),a
    inc b
    ld a,h
    ld (bc),a
    dec b
    add hl,de
    inc c
    bit 7,c
    jr z,@eq.tab.row

    ld hl,@eq.asked
    ld a,(hl)
    or a
    jr nz,@eq.start
    inc (hl)
    ld hl,@eq.txt.ask
    call @eq.send

@eq.start:

 ; eq.mode on a clean screen

    ld hl,@eq.bar.state
    ld b,@eq.bar.state.len
    call @eq.zero
    ld hl,@eq.new.at                   ; no trace
    ld de,@eq.new.at + 1
    ld bc,@eq.new.len - 1
    ld (hl),0
    ldir
    inc hl
    ld b,5 * @eq.cols                  ; no lines: first 63, last 0
 @eq.no.lines:
    ld (hl),63
    inc hl
    ld (hl),0
    inc hl
    djnz @eq.no.lines
    xor a
    ld (@eq.sig + 0),a              ; and drawn anew
    ld (@eq.sig + 8),a
    ld (@eq.sig + 16),a
    ld (@eq.sig + 24),a
    ld a,(eq.mode)
    ld (@eq.active),a
    ld a,1
    ld (@eq.dirty),a
    ld a,(countint)
    ld (@eq.last),a

;-------------------------------------------------------------------------------
@eq.palette:

 ; the frame palette's pens 7 and 15 (after set.palette too)

    xor a
    ld (@eq.lines),a
    ld a,0xff
    out (port.line_interrupt),a

    ld a,(frame.palette + 1)
    or a
    ld hl,0
    jr z,@eq.set.pens                  ; key C: the screen is black
    ld hl,0x774d                    ; as demo.palette
    ld a,(@eq.active)
    dec a
    jr z,@eq.pal.bars
    dec a
    jr nz,@eq.set.pens
    ld l,0x14                       ; the scope: dim blue
    jr @eq.set.pens
 @eq.pal.bars:
    inc a
    ld (@eq.lines),a
    ld hl,0x0202                    ; the top segments: red (all as dim as the SAM has them)
 @eq.set.pens:
    ld a,l
    ld (frame.palette + 7),a
    ld a,h
    ld (frame.palette + 15),a
    ret

@eq.zero:
    ld (hl),0
    inc hl
    djnz @eq.zero
    ret

;-------------------------------------------------------------------------------
@eq.key:

 ; E: the next one, and the board remembers it

    ld a,(eq.mode)
    inc a
    cp 3
    jr c,$+3
    xor a
    push af
    call @eq.set
    pop af
    add a,"0"
    ld (@eq.txt.set.n),a
    ld hl,@eq.txt.set

@eq.send:

 ; a command to the board, if it's there (its answer goes by: @eq.poll)

    in a,(196)
    and %11000100
    cp  %01000100
    ret nz
 @eq.send.lp:
    ld a,(hl)
    or a
    ret z
    inc hl
    ld c,a
    ld de,0
 @eq.send.wait:
    in a,(196)
    and %00000010                   ; TXE
    jr nz,@eq.send.go
    dec de
    ld a,d
    or e
    jr nz,@eq.send.wait
 @eq.send.go:
    ld a,c
    out (197),a
    jr @eq.send.lp

@eq.txt.ask:   defm "AT$RADIO=EQ"
            defb 13,0
@eq.txt.set:   defm "AT$RADIO=EQ,"
@eq.txt.set.n: defm "0"
            defb 13,0

;-------------------------------------------------------------------------------
@eq.byte:

 ; a byte from the board: 0x14-0x16 is the setting it keeps. All registers kept

    push af
    sub 0x14
    cp 3
    jr nc,@eq.byte.x
    push bc
    push de
    push hl
    push ix
    ld hl,eq.mode
    cp (hl)
    call nz,@eq.set
    pop ix
    pop hl
    pop de
    pop bc
 @eq.byte.x:
    pop af
    ret

;-------------------------------------------------------------------------------
@eq.set:

 ; a = the new mode

    push af
    call @eq.clear
    pop af
    ld (eq.mode),a
    ld a,(@eq.shown)
    or a
    jp nz,@eq.start
    ret

@eq.clear:

 ; what's on the screen off it

    ld a,(@eq.active)
    dec a
    jr z,@eq.clear.bars
    dec a
    ret nz
    ld b,4
 @eq.clear.scope:
    push bc
    ld a,b
    dec a
    call @eq.update                    ; to the new one, which is empty
    pop bc
    djnz @eq.clear.scope
    ret

 @eq.clear.bars:
    ld ix,@eq.bar.state
    ld b,4
 @eq.clear.bar:
    push bc
    ld (ix + bs.n),0
    ld (ix + bs.top),0
    ld a,4
    sub b
    call @eq.bar.draw
    ld de,bs.len
    add ix,de
    pop bc
    djnz @eq.clear.bar
    ret

;-------------------------------------------------------------------------------
@eq.step:

 ; each pass of the demo's loop. a = the screen that's up
 ; output: nz = do the channel numbers' line (eq.mode 1: numbers, else blank)

    cp 4
    jr z,@eq.tracker
    ld a,(@eq.shown)
    or a
    ret z
    xor a                           ; another screen now: it has drawn itself
    ld (@eq.shown),a
    ld (@eq.active),a
    call @eq.palette
    xor a
    ret

 @eq.tracker:
    ld a,(radio.on)                 ; (the radio reads the board's bytes itself: radio.demo.poll)
    or a
    call z,@eq.poll

    ld a,(@eq.active)
    dec a
    jr z,@eq.do.bars
    dec a
    jr nz,@eq.step.x
    call @eq.scope                  ; two channels a pass: the rest of the demo's loop takes time too
    call @eq.scope
    jr @eq.step.x
 @eq.do.bars:
    call @eq.bars
 @eq.step.x:
    ld hl,@eq.dirty
    ld a,(hl)
    ld (hl),0
    or a
    ret

@eq.poll:
    in a,(196)
    and %11000101
    cp  %01000101                   ; a byte waiting
    ret nz
    in a,(197)
    jp @eq.byte

;===============================================================================
; bars

    bs.level:   equ 0               ; the loudest since the last look (the interrupt)
    bs.h:       equ 1               ; height, 6 a segment
    bs.cap:     equ 2               ; the held top
    bs.hold:    equ 3               ; frames it's held for yet
    bs.n:       equ 4               ; segments wanted
    bs.top:     equ 5               ; the held segment wanted (0 none, 1-21)
    bs.sn:      equ 6               ; ... and those on the screen
    bs.stop:    equ 7
    bs.len:     equ 8

@eq.bar.state:     defs 4 * bs.len
@eq.bar.state.len: equ $ - @eq.bar.state

@eq.bars:

    ld hl,@eq.last
    ld a,(countint)
    ld b,(hl)
    ld (hl),a
    sub b
    ret z                           ; once a frame
    cp 10
    jr c,$+4
    ld a,10
    ld (@eq.frames),a

    ld ix,@eq.bar.state
    ld c,0
 @eq.bars.lp:
    push bc

 @eq.frames: equ $+1
    ld b,1
 @eq.fall:
    ld a,(ix + bs.h)                ; 25 segments a second
    sub 3
    jr nc,$+3
    xor a
    ld (ix + bs.h),a
    ld a,(ix + bs.hold)             ; the top: 0.4 s, then 8 a second
    or a
    jr z,@eq.cap.fall
    dec (ix + bs.hold)
    jr @eq.fall.next
 @eq.cap.fall:
    ld a,(ix + bs.cap)
    or a
    jr z,@eq.fall.next
    dec (ix + bs.cap)
 @eq.fall.next:
    djnz @eq.fall

    ld a,(ix + bs.level)
    ld (ix + bs.level),0
    ld hl,@eq.level
    add a,l
    ld l,a
    jr nc,$+3
    inc h
    ld a,(hl)
    cp (ix + bs.h)
    jr c,$+5
    ld (ix + bs.h),a
    ld a,(ix + bs.h)
    cp (ix + bs.cap)
    jr c,@eq.cap.stays
    ld (ix + bs.cap),a
    ld (ix + bs.hold),20
 @eq.cap.stays:

    call @eq.to.segs
    ld (ix + bs.n),a
    ld a,(ix + bs.cap)
    call @eq.to.segs
    ld (ix + bs.top),a

    ld a,c
    call @eq.bar.draw
    ld de,bs.len
    add ix,de
    pop bc
    inc c
    ld a,c
    cp 4
    jr c,@eq.bars.lp
    ret

 @eq.to.segs:                          ; a = (a + 3) / 6
    add a,3
    ld e,0xff
    inc e
    sub 6
    jr nc,$-3
    ld a,e
    ret

;-------------------------------------------------------------------------------
@eq.bar.draw:

 ; the segments that changed. a = channel, ix = its state

    add a,a
    add a,a
    add a,a
    ld (@eq.bar.col),a

    ld a,(ix + bs.n)
    cp (ix + bs.sn)
    jr nz,@eq.bar.go
    ld a,(ix + bs.top)
    cp (ix + bs.stop)
    ret z
 @eq.bar.go:

    ld b,@eq.segs                      ; b = segment 21 (top) - 1, d = the line of text it's behind
    ld d,screen.attributes / 0x100
 @eq.seg.lp:
    ld l,(ix + bs.n)
    ld h,(ix + bs.top)
    call @eq.lit
    ld c,a
    ld l,(ix + bs.sn)
    ld h,(ix + bs.stop)
    call @eq.lit
    cp c
    call nz,@eq.seg.set                ; c = what it should be
    inc d
    djnz @eq.seg.lp

    ld a,(ix + bs.n)
    ld (ix + bs.sn),a
    ld a,(ix + bs.top)
    ld (ix + bs.stop),a
    ret

 @eq.lit:                              ; a = 0x38 if segment b is lit: b <= l or b = h
    ld a,b
    cp h
    jr z,@eq.lit.yes
    ld a,l
    cp b
    ld a,0
    ret c
 @eq.lit.yes:
    ld a,@eq.pen * 8
    ret

 @eq.seg.set:
    push bc
    ld h,d
 @eq.bar.col: equ $+1
    ld l,0
    ld b,5
 @eq.seg.line:
    push bc
    ld b,7
 @eq.seg.cell:
    ld a,(hl)
    and %11000111
    or c
    ld (hl),a
    inc l
    djnz @eq.seg.cell
    ld a,l
    add a,screen.width - 7
    ld l,a
    pop bc
    djnz @eq.seg.line
    pop bc
    ret

@eq.last:      defb 0

@eq.level:                             ; 0-127 -> square root, 126 = all 21 segments (quiet notes still show)
    defb 0,11,16,19,22,25,27,30,32,34,35,37,39,40,42,43
    defb 45,46,47,49,50,51,52,54,55,56,57,58,59,60,61,62
    defb 63,64,65,66,67,68,69,70,71,72,72,73,74,75,76,77
    defb 77,78,79,80,81,81,82,83,84,84,85,86,87,87,88,89
    defb 89,90,91,92,92,93,94,94,95,96,96,97,97,98,99,99
    defb 100,101,101,102,102,103,104,104,105,105,106,107,107,108,108,109
    defb 110,110,111,111,112,112,113,113,114,115,115,116,116,117,117,118
    defb 118,119,119,120,120,121,121,122,122,123,123,124,125,125,126,126

;===============================================================================
; in the frame interrupt (engine.interrupt), after the channels have been sent

eq.frame:

    ld a,(@eq.active)
    dec a
    jr nz,@eq.frame.pages

    ld a,se.peak
    out (port.sample_engine.index),a
    ld hl,@eq.bar.state + bs.level
    ld de,bs.len
    ld b,4
 @eq.peak:
    in a,(port.sample_engine.data)
    cp (hl)
    jr c,$+3
    ld (hl),a
    add hl,de
    djnz @eq.peak
    ret

 @eq.frame.pages:                      ; the scope may be reading samples: its pages back
 @eq.xpage: equ $+1
    ld a,0
    out (port.xmpr.c),a
    inc a
    out (port.xmpr.d),a
    ret

eq.frame.lines:

 ; early in the frame interrupt: the bars' colours start again at the top

    ld a,(@eq.active)
    cp 2
    jr z,@eq.redo
    ld a,(@eq.lines)
    or a
    ret z
    ld hl,@eq.line.list
    ld (@eq.line.ptr),hl
    ld a,(hl)
    out (port.line_interrupt),a
    ret

@eq.redo:

 ; the interrupted program was between looking at a character and writing to it: back to the look, as the text there may
 ; change now. (Interrupts can't be off for that: held up over 128 T, one is lost, and the tune runs slow)

    ld hl,2 * 12                    ; 11 registers pushed and our return address (engine.interrupt)
    add hl,sp
    ld e,(hl)
    inc hl
    ld d,(hl)                       ; de = where it was, hl = its high byte
    push hl
    ld hl,0 - @eq.cell.lp - 1
    add hl,de
    ld a,h
    or a
    jr nz,@eq.redo.not
    ld a,l
    cp @eq.cell.end - @eq.cell.lp - 1
    ld de,@eq.cell.lp
    jr nc,@eq.redo.not
 @eq.redo.it:
    pop hl
    ld (hl),d
    dec hl
    ld (hl),e
    ret
 @eq.redo.not:
    pop hl
    ret

eq.line:

 ; a line interrupt: pens 7 and 15 to the next colour. af is saved

    ld a,(@eq.lines)
    or a
    ret z
    push bc
    push hl
 @eq.line.ptr: equ $+1
    ld hl,@eq.line.list
    inc hl
    ld a,(hl)
    ld bc,7 * 0x100 + port.clut
    out (c),a
    ld b,15
    out (c),a
    inc hl
    ld (@eq.line.ptr),hl
    ld a,(hl)
    out (port.line_interrupt),a
    pop hl
    pop bc
    ret

@eq.line.list:                         ; after which line, pens 7 and 15 (the gap under a segment)
    defb  4 * 8 + 5, 0x0a           ; dull red
    defb  7 * 8 + 5, 0x06           ; yellow
    defb 13 * 8 + 5, 0x04           ; green
    defb 0xff

;===============================================================================
; scope

    ; from the interrupt, 16 bytes a channel (@eq.new)

    sn.start:   equ 0               ; linear address
    sn.len:     equ 3               ; words
    sn.loop:    equ 5               ; offset, page
    sn.looplen: equ 8               ; words
    sn.flags:   equ 10              ; bit 0 a note, 1 a loop, 2 stopped

@eq.new:           defs 4 * 16

    ; what's playing, 16 bytes a channel (@eq.play)

    sp.pos:     equ 0               ; linear address
    sp.left:    equ 3               ; bytes to the end of the block
    sp.loop:    equ 6               ; linear address
    sp.looplen: equ 9               ; bytes
    sp.state:   equ 12              ; 0 silent, 1 playing, 2 in its loop
    sp.last:    equ 13              ; countint at the last look

@eq.play:          defs 4 * 16

@eq.turn:          defb 0

@eq.hook.new.hl:                       ; hl = @eq.new + c (channel * 16)
    ld hl,@eq.new
    ld a,l
    add a,c
    ld l,a
    ret nc
    inc h
    ret

eq.hook.loop:

 ; a channel's loop has been sent. iy = st.end of the sample, c = channel * 16

    push hl
    call @eq.hook.new.hl
    ld de,sn.loop
    add hl,de
    ld a,(iy + st.engine.loop.start - st.engine.end + 0)
    ld (hl),a
    inc hl
    ld a,(iy + st.engine.loop.start - st.engine.end + 1)
    ld (hl),a
    inc hl
    ld a,(iy + st.engine.loop.start - st.engine.end + 2)
    ld (hl),a
    inc hl
    ld a,(iy + st.engine.loop.len - st.engine.end + 0)
    ld (hl),a
    inc hl
    ld a,(iy + st.engine.loop.len - st.engine.end + 1)
    ld (hl),a
    inc hl
    set 1,(hl)
    pop hl
    ret

eq.hook.note:

 ; a note has started. hl = its start (linear, 3) and length (words, 2)

    push bc
    ex de,hl
    call @eq.hook.new.hl
    push hl
    ex de,hl
    ld bc,5
    ldir
    pop hl
    ld bc,sn.flags
    add hl,bc
    set 0,(hl)
    res 2,(hl)
    pop bc
    ret

eq.hook.stop:

    call @eq.hook.new.hl
    ld de,sn.flags
    add hl,de
    ld (hl),4
    ret

;-------------------------------------------------------------------------------
@eq.scope:

 ; the next channel

    ld hl,@eq.turn
    ld a,(hl)
    inc a
    and 3
    ld (hl),a

    push af
    call @eq.follow
    call @eq.same
    jr nz,@eq.scope.new
    pop af
    ret
 @eq.scope.new:
    call @eq.fill
    call @eq.make.ytab
    call @eq.trace
    pop af
    jp @eq.update

;-------------------------------------------------------------------------------
@eq.follow:

 ; where channel a is in its sample. output: ix = its @eq.play

    ld (@eq.chan.no),a
    add a,a
    add a,a
    add a,a
    add a,a
    ld e,a
    ld d,0
    ld ix,@eq.play
    add ix,de
    ld iy,@eq.new
    add iy,de

    ld b,(iy + sn.flags)
    ld (iy + sn.flags),0
    bit 2,b
    jr z,$+6
    ld (ix + sp.state),0

    bit 1,b
    jr z,@eq.no.loop
    ld a,(iy + sn.loop + 2)         ; page and offset -> linear
    ld h,(iy + sn.loop + 1)
    sla h
    sla h
    srl a
    rr h
    srl a
    rr h
    ld (ix + sp.loop + 2),a
    ld (ix + sp.loop + 1),h
    ld a,(iy + sn.loop + 0)
    ld (ix + sp.loop + 0),a
    ld l,(iy + sn.looplen + 0)
    ld h,(iy + sn.looplen + 1)
    xor a
    add hl,hl
    rla
    ld (ix + sp.looplen + 0),l
    ld (ix + sp.looplen + 1),h
    ld (ix + sp.looplen + 2),a
 @eq.no.loop:

    ld a,(countint)
    ld c,a
    bit 0,b
    jr z,@eq.no.note
    ld a,(iy + sn.start + 0)
    ld (ix + sp.pos + 0),a
    ld a,(iy + sn.start + 1)
    ld (ix + sp.pos + 1),a
    ld a,(iy + sn.start + 2)
    ld (ix + sp.pos + 2),a
    ld l,(iy + sn.len + 0)
    ld h,(iy + sn.len + 1)
    xor a
    add hl,hl
    rla
    ld (ix + sp.left + 0),l
    ld (ix + sp.left + 1),h
    ld (ix + sp.left + 2),a
    ld (ix + sp.state),1
    ld (ix + sp.last),c
    ret

 @eq.no.note:
    ld a,c
    sub (ix + sp.last)
    ld (ix + sp.last),c
    ld b,a
    or a
    ret z
    ld a,(ix + sp.state)
    or a
    ret z
    ld a,b
    cp 16
    jr c,$+4
    ld b,16
    push bc

    call @eq.tracker.channel           ; bytes a frame = 70938 / period
    inc hl
    ld e,(hl)
    inc hl
    ld d,(hl)
    srl d
    rr e
    ld a,d
    or a
    jr nz,@eq.period.ok
    ld a,e
    cp 28
    jr nc,@eq.period.ok
    ld e,28
 @eq.period.ok:
    ld bc,35469
    call @eq.divide                    ; bc
    pop af                          ; frames
    ld hl,0
 @eq.times:
    add hl,bc
    dec a
    jr nz,@eq.times
    ex de,hl                        ; de = bytes played since

    ld l,(ix + sp.left + 0)
    ld h,(ix + sp.left + 1)
    ld a,(ix + sp.left + 2)
    or a
    sbc hl,de
    sbc a,0
    jr c,@eq.ended
    ld b,a
    or h
    or l
    jr z,@eq.ended
    ld (ix + sp.left + 0),l
    ld (ix + sp.left + 1),h
    ld (ix + sp.left + 2),b
    ld l,(ix + sp.pos + 0)
    ld h,(ix + sp.pos + 1)
    add hl,de
    ld (ix + sp.pos + 0),l
    ld (ix + sp.pos + 1),h
    ret nc
    inc (ix + sp.pos + 2)
    ret

 @eq.ended:                            ; hl = - bytes into the loop
    call @eq.one.shot
    jr nz,@eq.loops
    ld (ix + sp.state),0
    ret
 @eq.loops:
    ld (ix + sp.state),2
    xor a
    sub l
    ld c,a
    ld a,0
    sbc a,h
    ld b,a                          ; bc = bytes into it
    ld l,c
    ld h,b
    ld e,(ix + sp.looplen + 0)
    ld d,(ix + sp.looplen + 1)
    ld a,(ix + sp.looplen + 2)
    or a
    jr nz,$+5
    call @eq.divide                    ; hl = the remainder
    push hl
    ld e,(ix + sp.loop + 0)
    ld d,(ix + sp.loop + 1)
    ld a,(ix + sp.loop + 2)
    add hl,de
    adc a,0
    ld (ix + sp.pos + 0),l
    ld (ix + sp.pos + 1),h
    ld (ix + sp.pos + 2),a
    pop de
    ld l,(ix + sp.looplen + 0)
    ld h,(ix + sp.looplen + 1)
    ld a,(ix + sp.looplen + 2)
    or a
    sbc hl,de
    sbc a,0
    ld (ix + sp.left + 0),l
    ld (ix + sp.left + 1),h
    ld (ix + sp.left + 2),a
    ret

 @eq.one.shot:                         ; z = no loop (1 word, which is silent). hl kept
    ld a,(ix + sp.looplen + 0)
    and 0xfc
    or (ix + sp.looplen + 1)
    or (ix + sp.looplen + 2)
    ret

 @eq.tracker.channel:                  ; hl = se.channels + @eq.chan.no * se.ch.len
    ld a,(@eq.chan.no)
    add a,a
    ld e,a
    add a,a
    add a,e
    ld e,a
    ld d,0
    ld hl,se.channels
    add hl,de
    ret

 @eq.chan.no:  defb 0

@eq.divide:                            ; bc / de -> bc, remainder hl
    ld hl,0
    ld a,16
 @eq.div.lp:
    sla c
    rl b
    adc hl,hl
    jr c,@eq.div.over
    sbc hl,de
    jr nc,@eq.div.one
    add hl,de
    dec a
    jr nz,@eq.div.lp
    ret
 @eq.div.over:
    or a
    sbc hl,de
 @eq.div.one:
    inc c
    dec a
    jr nz,@eq.div.lp
    ret

;-------------------------------------------------------------------------------
@eq.same:

 ; a silent channel's picture, and a short loop's at the same volume, stays: drawn again only each 8th time (the text has
 ; been printed over it). output: z = leave it. ix = its @eq.play, kept

    ld a,(@eq.chan.no)
    add a,a
    add a,a
    add a,a
    ld e,a
    ld d,0
    ld hl,@eq.sig
    add hl,de                       ; hl = times left, then what it was like
    push hl
    ld c,0                          ; c = 0 while nothing differs
    inc hl
    ld a,(ix + sp.state)
    call @eq.same.one
    push hl
    call @eq.tracker.channel
    inc hl
    inc hl
    inc hl
    ld a,(hl)
    pop hl
    call @eq.same.one
    ld a,(ix + sp.loop + 0)
    call @eq.same.one
    ld a,(ix + sp.loop + 1)
    call @eq.same.one
    ld a,(ix + sp.loop + 2)
    call @eq.same.one
    ld a,(ix + sp.looplen + 0)
    call @eq.same.one
    pop hl

    ld a,(ix + sp.state)
    or a
    jr z,@eq.same.still
    dec a
    jr z,@eq.same.new               ; playing on through its sample
    ld a,(ix + sp.looplen + 1)
    and 0xfe
    or (ix + sp.looplen + 2)
    jr nz,@eq.same.new              ; a long loop
 @eq.same.still:
    ld a,c
    or a
    jr nz,@eq.same.new
    ld a,(hl)
    or a
    jr z,@eq.same.new
    dec (hl)
    xor a
    ret
 @eq.same.new:
    ld (hl),7
    or 1
    ret

 @eq.same.one:
    cp (hl)
    ld (hl),a
    inc hl
    ret z
    ld c,1
    ret

@eq.sig:    defs 4 * 8

;-------------------------------------------------------------------------------
@eq.fill:

 ; @eq.buf = the next @eq.width bytes channel ix plays

    ld a,(ix + sp.state)
    or a
    jp z,@eq.fill.silent

    ld hl,@eq.buf
    ld (@eq.fill.to),hl
    ld a,@eq.width
    ld (@eq.fill.need),a

    push ix
    pop hl                          ; sp.pos, sp.left
    ld a,(ix + sp.state)
    cp 2
    jr nz,@eq.fill.from
    ld a,(ix + sp.looplen + 2)      ; a short loop: always from its start, so it stands still
    or a
    jr nz,@eq.fill.from
    ld a,(ix + sp.looplen + 1)
    cp 2
    jr nc,@eq.fill.from
 @eq.fill.loop:
    push ix
    pop hl
    ld de,sp.loop
    add hl,de

 @eq.fill.from:                        ; hl = address (3), bytes (3)
    ld e,(hl)
    inc hl
    ld d,(hl)
    inc hl
    ld a,(hl)
    inc hl
    push hl
    ld h,d
    add hl,hl
    rla
    add hl,hl
    rla                             ; page
    ld (@eq.xpage),a
    out (port.xmpr.c),a
    inc a
    out (port.xmpr.d),a
    ld a,d
    and 0x3f
    or 0x80
    ld d,a                          ; de = the address in section C
    pop hl
    ld c,(hl)                       ; the fewer of what's there and what's needed
    inc hl
    ld a,(hl)
    inc hl
    or (hl)
 @eq.fill.need: equ $+1
    ld b,0
    jr nz,@eq.fill.all
    ld a,c
    or a
    jr z,@eq.fill.silent.rest
    cp b
    jr c,@eq.fill.n
 @eq.fill.all:
    ld a,b
 @eq.fill.n:
    ld c,a
    ld a,b
    sub c
    ld (@eq.fill.need),a
    ld b,0
    ex de,hl
 @eq.fill.to: equ $+1
    ld de,0
    in a,(port.hmpr)
    ld (@eq.fill.hmpr),a
    ld a,high.memory.external
    out (port.hmpr),a
    ldir
 @eq.fill.hmpr: equ $+1
    ld a,0
    out (port.hmpr),a
    ld (@eq.fill.to),de
    ld a,(@eq.fill.need)
    or a
    ret z
    call @eq.one.shot
    jr nz,@eq.fill.loop
 @eq.fill.silent.rest:
    ld hl,(@eq.fill.to)
    ld a,(@eq.fill.need)
    ld b,a
    jp @eq.zero

 @eq.fill.silent:
    ld hl,@eq.buf
    ld b,@eq.width
    jp @eq.zero

;-------------------------------------------------------------------------------
@eq.make.ytab:

 ; line = 32 - sample / 4 * volume / 64

    call @eq.tracker.channel
    inc hl
    inc hl
    inc hl
    ld l,(hl)
    ld h,0
    add hl,hl
    add hl,hl
    ex de,hl                        ; de = volume / 64
    ld hl,0x2080
    ld bc,@eq.ytab
 @eq.y.up:
    ld a,h
    ld (bc),a
    or a
    sbc hl,de
    inc c
    bit 5,c
    jr z,@eq.y.up
    ld hl,0x2080
    ld c,63
 @eq.y.down:
    add hl,de
    ld a,h
    cp 64
    jr c,$+4
    ld a,63
    ld (bc),a
    dec c
    bit 5,c
    jr nz,@eq.y.down
    ret

;-------------------------------------------------------------------------------
@eq.cell.off:

 ; hl = screen address of a bit of the trace: it goes and the text's attribute comes back. a kept

    push af
    push bc
    ld b,@eq.blues
    ld c,l
    ld a,(bc)
    pop bc
    ld (hl),0
    set 5,h
    ld (hl),a
    res 5,h
    pop af
    ret

@eq.blue:  defb 1,2,3,2,1,0,0,0        ; the demo's colours, 1

;-------------------------------------------------------------------------------
@eq.trace:

 ; @eq.buf -> the new trace

    ld hl,@eq.buf                   ; samples -> lines
    ld d,@eq.ytab / 0x100
    ld b,@eq.width
 @eq.to.lines:
    ld a,(hl)
    rrca
    rrca
    and 0x3f
    ld e,a
    ld a,(de)
    ld (hl),a
    inc l
    djnz @eq.to.lines

    ld hl,@eq.buf
    ld a,(hl)
    dec l
    ld (hl),a                       ; (the one before the first: the same)
    inc l
    ld de,@eq.new.at                   ; de = where the trace is: the column's 64 bytes, + line
    ld e,a
    ld ix,@eq.new.range
    ld c,0x80

 @eq.x.column:
    defb 0xfd,0x63                  ; ld iyh,e: its first line
    defb 0xfd,0x6b                  ; ld iyl,e: its last
 @eq.x.lp:
    ld a,(hl)                       ; from next to the last one to this one
    dec l
    sub (hl)
    inc l
    inc l                           ; (carry kept, zero not)
    jr c,@eq.x.higher
    or a
    jr z,@eq.x.same
    ld b,a
 @eq.x.down:
    inc e
    ld a,(de)
    or c
    ld (de),a
    djnz @eq.x.down
    ld a,e
    defb 0xfd,0xbd                  ; cp iyl
    jr c,@eq.x.next
    defb 0xfd,0x6f                  ; ld iyl,a
    jr @eq.x.next
 @eq.x.same:
    ld a,(de)
    or c
    ld (de),a
    jr @eq.x.next
 @eq.x.higher:
    neg
    ld b,a
 @eq.x.up:
    dec e
    ld a,(de)
    or c
    ld (de),a
    djnz @eq.x.up
    ld a,e
    defb 0xfd,0xbc                  ; cp iyh
    jr nc,@eq.x.next
    defb 0xfd,0x67                  ; ld iyh,a
 @eq.x.next:
    rrc c
    jr nc,@eq.x.lp

    defb 0xfd,0x7c                  ; ld a,iyh
    and 0x3f
    ld (ix + 0),a
    defb 0xfd,0x7d                  ; ld a,iyl
    and 0x3f
    ld (ix + 1),a
    inc ix
    inc ix
    ld a,e
    add a,0x40
    ld e,a
    jr nc,$+3
    inc d
    ld a,l
    cp @eq.buf.end
    jr nz,@eq.x.column
    ret

;-------------------------------------------------------------------------------
@eq.update:

 ; channel a's trace on the screen -> the new one, which is emptied

    add a,a
    add a,a
    ld e,a
    ld d,0
    ld hl,@eq.sections
    add hl,de
    ld de,@eq.u.screen
    ld bc,4
    ldir
    ld hl,@eq.new.at
    ld (@eq.u.new),hl
    ld hl,@eq.new.range
    ld (@eq.u.new.range),hl
    ld a,@eq.cols

 @eq.u.column:
    push af
 @eq.u.new.range: equ $+1
    ld hl,0
    ld de,(@eq.u.range)
    ld c,(hl)                       ; b, c = the new one's lines, last and first; and the range is empty again
    ld (hl),63
    inc hl
    ld b,(hl)
    ld (hl),0
    inc hl
    ld (@eq.u.new.range),hl
    ex de,hl
    ld e,(hl)                       ; d, e = the old one's
    ld (hl),c
    inc hl
    ld d,(hl)
    ld (hl),b
    inc hl
    ld (@eq.u.range),hl

    ld a,b                          ; apart: the new piece, then the old one, and not what's between
    cp e
    jr c,@eq.u.apart
    ld a,d
    cp c
    jr c,@eq.u.apart
    cp b                            ; else all of it in one go
    jr nc,$+3
    ld a,b
    ld b,a
    ld a,e
    cp c
    jr nc,$+3
    ld c,a
    call @eq.piece
    jr @eq.u.next
 @eq.u.apart:
    push de
    call @eq.piece
    pop bc
    call @eq.piece

 @eq.u.next:
    ld de,0x40
    ld hl,(@eq.u.new)
    add hl,de
    ld (@eq.u.new),hl
    ld hl,@eq.u.screen                 ; (a section's first line starts a page: no carry)
    inc (hl)
    pop af
    dec a
    jr nz,@eq.u.column
    ret

@eq.piece:

 ; a column's lines c to b (none if b < c)

    ld a,b
    sub c
    ret c
    inc a
    defb 0xfd,0x6f                  ; ld iyl,a
    ld b,0
 @eq.u.new: equ $+1
    ld hl,0
    add hl,bc
    ex de,hl
    ld hl,@eq.ytab + @eq.row
    add hl,bc
    ld a,(hl)
    inc h
    ld h,(hl)
    ld l,a
    ld bc,(@eq.u.screen)
    add hl,bc
    ld b,@eq.blues

 @eq.cell.lp:                       ; to @eq.cell.end: done again from here if the frame interrupt, which prints the text,
    ld a,(de)                       ; comes part way (@eq.redo). So its order matters, and nothing's on the stack
    ld c,a
    set 5,h
    ld a,(hl)
    cp @eq.pen
    jr z,@eq.cell.trace
    ld a,c
    or a
    jr z,@eq.cell.end
    res 5,h
    ld a,(hl)
    or a
    jr nz,@eq.cell.end                 ; text: the trace goes behind it
    set 5,h
    ld (hl),@eq.pen
    res 5,h
    ld (hl),c
    jr @eq.cell.end
 @eq.cell.trace:
    res 5,h
    ld (hl),c
    ld a,c
    or a
    jr nz,@eq.cell.end
    set 5,h                         ; none here now: the text's attribute
    ld c,l
    ld a,(bc)
    ld (hl),a
 @eq.cell.end:
    xor a
    ld (de),a
    res 5,h
    inc e
    ld a,l
    add a,screen.width
    ld l,a
    jr nc,$+3
    inc h
    defb 0xfd,0x2d                  ; dec iyl
    jr nz,@eq.cell.lp
    ret

@eq.u.screen:  defw 0                  ; as @eq.sections
@eq.u.range:   defw 0

@eq.sections:                          ; channels 1 2 / 4 3: the screen, the lines of the trace there now
    defw screen +  3 * screen.24.rows + 2,  @eq.ranges + 0 * @eq.range.len
    defw screen +  3 * screen.24.rows + 17, @eq.ranges + 1 * @eq.range.len
    defw screen + 13 * screen.24.rows + 17, @eq.ranges + 2 * @eq.range.len
    defw screen + 13 * screen.24.rows + 2,  @eq.ranges + 3 * @eq.range.len

;-------------------------------------------------------------------------------
@eq.text:

 ; the interrupt is about to print a channel's row at hl: the trace off those characters, and kept. All registers kept

    push af
    ld a,(@eq.active)
    cp 2
    jr nz,@eq.text.x
    push bc
    push de
    push hl
    ld de,@eq.kept
    ld b,5
 @eq.text.line:
    push bc
    ld b,11
 @eq.text.cell:
    set 5,h
    ld a,(hl)
    res 5,h
    cp @eq.pen
    ld a,0
    jr nz,@eq.text.none
    ld a,(hl)
    call @eq.cell.off
 @eq.text.none:
    ld (de),a
    inc de
    inc l
    djnz @eq.text.cell
    ld a,l
    add a,screen.width - 11
    ld l,a
    pop bc
    djnz @eq.text.line
    pop hl
    pop de
    pop bc
 @eq.text.x:
    pop af
    ret

;-------------------------------------------------------------------------------
@eq.back:

 ; ... and has printed it: the trace back where that left room. All registers kept

    push af
    ld a,(@eq.active)
    cp 2
    jr nz,@eq.back.x
    push bc
    push de
    push hl
    ld de,@eq.kept
    ld b,5
 @eq.back.line:
    push bc
    ld b,11
 @eq.back.cell:
    ld a,(de)
    or a
    jr z,@eq.back.next
    ld c,a
    ld a,(hl)
    or a
    jr nz,@eq.back.next
    set 5,h
    ld (hl),@eq.pen
    res 5,h
    ld (hl),c
 @eq.back.next:
    inc de
    inc l
    djnz @eq.back.cell
    ld a,l
    add a,screen.width - 11
    ld l,a
    pop bc
    djnz @eq.back.line
    pop hl
    pop de
    pop bc
 @eq.back.x:
    pop af
    ret

@eq.kept:      defs 5 * 11

eq.len: equ $ - eq.code

    assert $ <= @eq.blues * 0x100
    assert @eq.new.range + @eq.range.len <= @eq.ytab
    assert @eq.new.at \ 0x100 == 0
    assert @eq.buf + @eq.width <= pitch.table

    org eq.source + eq.len
