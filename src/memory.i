; SAM MOD player - memory layout

inst.buffer:    equ 0x4f00
                                        ; 256K
page.mod:                   equ 0x01    ; 0x01
page.mod.megabyte:          equ 0x00    ;       in external memory
page.create.burstplayer:    equ 0x19    ; 0x09  can be reclaimed
page.burstplayer:           equ 0x1a    ; 0x0a
page.tracker:               equ 0x1c    ; 0x0c
page.dos:                   equ 0x1d    ; 0x0d
page.screen:                equ 0x1e    ; 0x0e
page.loader:                equ 0x1f    ; 0x0f
page.demo:                  equ 0x1f    ; 0x0f
    demo.setup:                 equ 0x6000

;---------------------------------------------------------------
; page.burstplayer

    burstplayer.create:         equ 0x8000
    burstplayer.device:         equ 0x8003
    burstplayer.port:           equ 0x8004
    burstplayer.amiga:          equ 0x8005
    burstplayer.ram:            equ 0x8006
    burstplayer.page:           equ 0x8007

    bp.device.engine:           equ 8       ; SAMantha (docs/sample-engine.md)

    bp.id:                      equ 53      ; "BUR"
    bp.device:                  equ 105
    bp.pointers:                equ 106     ; offsets to variables located in burst page
    bp.ptr.addr.tracker:        equ 106
    bp.ptr.page.tracker:        equ 108
    bp.ptr.addr.demo:           equ 110
    bp.ptr.page.demo:           equ 112
    bp.ptr.addr.enable:         equ 114
    bp.ptr.addr.exit:           equ 116

    bp.pointers.sample:         equ 118
    bp.pointers.length:         equ 12

;---------------------------------------------------------------
; page.tracker:

    tracker.init:               equ 0x8000  ; initialise tracker routine
    tracker.install.mod:        equ 0x8003  ; install mod by adding "runways"
    tracker.ptr.addr.demo:      equ 0x8006  ; address of foreground program (>32k)
    tracker.ptr.page.demo:      equ 0x8008  ; page of foreground program
    tracker.ptr.page.mod:       equ 0x8009  ; page mod loaded in at (at 32k)
    tracker.octaves:            equ 0x800a  ; 3 or 5 octave mode
    tracker.samples:            equ 0x800b  ; [15|31]
    tracker.ram:                equ 0x800c  ; XXXRR

;---------------------------------------------------------------
; store for current pattern row + other common variables
; there are 256 bytes reserved for this

var:                    equ 256

mod.current.row:        equ var + 0     ; 16 bytes of current row being played
frame.palette:          equ var + 16    ; 16 byte palette set at start frame
frame.screen:           equ var + 32    ; screen page (+mode) set at start of frame, 0 = no change
int.routine:            equ var + 33    ; address (>32K) or interrupt routine
int.rtn.pag:            equ var + 35    ; -1 = no interrupt else page

c1.on:                  equ var + 36    ; channel 1 on/off
c2.on:                  equ var + 37    ; channel 2 on/off
c3.on:                  equ var + 38    ; channel 3 on/off
c4.on:                  equ var + 39    ; channel 4 on/off
vol.update:             equ var + 40    ; when set do extra burst volume update to ensure
                                        ; burstplayer acts on changed value of c?.on.

countint:               equ var + 41    ; user frame counter
song.tick.fraction:     equ var + 42    ; 1/256 frame counter for tracker
song.tick:              equ var + 43    ; frame counter for tracker
song.speed:             equ var + 44    ; song speed in frames
song.bpm:               equ var + 45    ; bpm speed (relative to 125)
song.position:          equ var + 47    ; position in songtable (0-127)
pattern.num:            equ var + 48    ; pattern being played (0-255)
pattern.row:            equ var + 49    ; row being played (0-63)
enable.burst:           equ var + 50    ; start burstplayer
exit.burst:             equ var + 52    ; stop burstplayer and exit
disable.pos:            equ var + 54    ; disable "B" command (jump) + looping
mstatus:                equ var + 55    ; 0=playing, 1=stopped
song.position.max:      equ var + 56    ; the Radio Station (disable.pos 2): 0 at a tune's start, then 1
                                        ; (its map of rows played, tracker.s row.map, has been cleared)

; SAMantha - written by hooks in the tracker's channel routines (for
; every device), read once a frame by the engine runtime (burstplayer.s)

se.channels:            equ var + 0x40  ; se.ch.len bytes per channel
    se.ch.flags:            equ 0       ; se.ch.flag.*, cleared by the engine runtime
        se.ch.flag.trigger:     equ %01 ; note started (position in burst player variables)
        se.ch.flag.loop:        equ %10 ; new sample without note
    se.ch.period:           equ 1       ; amiga period
    se.ch.volume:           equ 3       ; [0x00-0x3f], 0 = channel muted
    se.ch.entry:            equ 4       ; st.end of the channel's sample in sample.table
    se.ch.len:              equ 6

assert se.channels + 4 * se.ch.len <= var + @var.size

; sample.table entry (tracker.s) offsets used by the engine runtime

st.engine.start:        equ 0           ; offset, page
st.engine.end:          equ 3           ; offset, page - end of first play
st.engine.loop.start:   equ 7           ; offset, page
st.engine.loop.len:     equ 13          ; words, 1 = not looped, 0 = empty sample

@var.size:              equ 0x80

ldir.far.buffer:        equ var + @var.size                     ; used by ldir.from.far / ldir.to.far, can be used for other purposes if not used
far.ldir.buffer:        equ ldir.far.buffer                     ; bp2
@ldir.far.size:         equ 0x80

volume.table:           equ ldir.far.buffer + @ldir.far.size    ; 32 volume tables * 256 bytes = 8K
assert volume.table == 0x200
@volume.table.size:     equ 0x20 * 0x100

; with SAMantha the volume tables aren't used: the equaliser is there (devices/eq.i)

    eq.show:                equ volume.table + 0    ; the tracker screen has been drawn
    eq.step:                equ volume.table + 3    ; each pass of the demo's loop, a = the screen. nz = @eq.numbers
    eq.key:                 equ volume.table + 6    ; E
    eq.palette:             equ volume.table + 9    ; after a change of frame.palette
    eq.byte:                equ volume.table + 12   ; a = a byte from the board (0x14-0x16: the setting it keeps)
    eq.text:                equ volume.table + 15   ; a channel's row is about to be printed at hl
    eq.back:                equ volume.table + 18   ; ... and has been: hl as it was then
    eq.mode:                equ volume.table + 21   ; 0 off, 1 bars, 2 scope

pitch.table:            equ volume.table + @volume.table.size   ; 1024 pitches * 2 bytes = 2K
@pitch.table.size:      equ 2 * 0x400

get.pattern.row:        equ pitch.table + @pitch.table.size     ; copies AHL -> mod.current.row, 16 bytes
@get.pattern.row.size:  equ 49

far.call:               equ get.pattern.row + @get.pattern.row.size ; call CHL, C=set with return page!
@far.call.size:         equ 19

ldir.from.far:          equ far.call + @far.call.size           ; copy BHL to buffer, C bytes (max 128)
@ldir.from.far.size:    equ 27

ldir.to.far:            equ ldir.from.far + @ldir.from.far.size ; copy buffer to BDE, C bytes (max 128)
@ldir.to.far.size:      equ 27

; these do not need to be 256 aligned since all outs should be outi
; bp.audio_buffer ( 208 * 2 * 2) if QSS -> 208 * 4 * 2

bp.audio_buffer.bytes:  equ 208     ; 312 lines per frame / 1.5 lines per sample = 208 bytes per frame
bp.audio_buffer.1:      equ ldir.to.far + @ldir.to.far.size         ; 2 * 208
bp.audio_buffer.2:      equ bp.audio_buffer.1 + ( bp.audio_buffer.bytes * 2 )
bp.audio_buffer.2.qss:  equ bp.audio_buffer.1 + ( bp.audio_buffer.bytes * 4 )

burstplayer.start:      equ 0x8000

;---------------------------------------------------------------
; page.screen:

    screen:                 equ 0x8000
    screen.free:            equ 0x8000 + 0x1800 ; 2K free memory
    screen.attributes:      equ screen + 0x2000

    keys.base:              equ screen.free + 0x740 ; 0x9f40, up to screen.attributes: the web page's keys (keys.s)
        keys.in:                equ keys.base + 2   ; a = row -> port.keyboard
        keys.status:            equ keys.base + 14  ; a = row -> port.status
        keys.back:              equ keys.base + 23  ; z = ESC
        keys.return:            equ keys.base + 31  ; z = RETURN, or 0
        keys.up:                equ keys.base + 47  ; let the web page's key go
        keys.poll:              equ keys.base + 56  ; once a pass: the next key
    screen.width:           equ 0x20
    multi.part.base:        equ 0x8000 + 0x3800 ; 2K for multi-part loader code (loader/multipart.s)

    ; the Radio Station (loader/radio.s): its variables at the end of that
    ; 2K, shared with the demo (which runs with the screen page in section C
    ; too, so it sees them at the same addresses)
    radio.vars:             equ multi.part.base + 0x7f9 ; 0xbff9, up to loader.overlay
        radio.on:               equ radio.vars + 0  ; 1 = the radio is playing
        radio.action:           equ radio.vars + 1  ; why the demo stopped: radio.action.*
            radio.action.ended:     equ 0           ;   the tune ended (or its time was up)
            radio.action.next:      equ 1           ;   N: the next tune
            radio.action.stop:      equ 2           ;   ESC: the radio off, back to the file list
        radio.load.vector:      equ radio.vars + 2  ; ADOS overlay: loads the MOD named at hl (ados.s)
        radio.said:             equ radio.vars + 4  ; 1 = the board's been told the player has loaded (radio.browse)
    radio.vars.len:         equ 5

    screen.24.rows:         equ ( 8 * screen.width )
    screen.32.rows:         equ ( 6 * screen.width )

;---------------------------------------------------------------
; page.loader:

    loader.device:      equ 0xc011
    loader.font_high:   equ 0xc012

