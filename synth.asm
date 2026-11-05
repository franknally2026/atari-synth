; ============================================================================
;  ATARI POKEY SYNTH  -  GR.8 bitmap UI
;  Keyboard-playable 4-voice POKEY synth with an ADSR envelope and a drawn
;  control panel (knobs + switches up top, a piano keyboard along the bottom).
;
;  Play:   white keys Q W E R T Y U I O P  (naturals C D E F G A B C D E)
;          black keys 2 3 5 6 7 9 0         (sharps  C# D# F# G# A# C# D#)
;  Panel:  joystick UP/DOWN selects a parameter, LEFT/RIGHT adjusts it.
;
;  Video:  GR.8 (ANTIC mode $0F), 320x192, 1bpp, custom display list.
;  Target: PAL Atari XL/XE.  Assemble with MADS.
; ============================================================================

; ----- OS / hardware equates ------------------------------------------------
RTCLOK  = $12           ; frame counter; +2 ($14) ticks every VBI
ATRACT  = $4D           ; attract-mode timer (clear to suppress colour cycling)
CRSINH  = $02F0         ; cursor inhibit
NOCLIK  = $02DB         ; key-click disable
STICK0  = $0278         ; OS joystick-0 shadow, active low
STRIG0  = $D010         ; joystick-0 trigger (fire), 0 = pressed
SDLSTL  = $0230         ; OS display-list pointer (shadow)
SDMCTL  = $022F         ; OS DMACTL shadow
COLOR1  = $02C5         ; COLPF1 shadow (hi-res foreground luminance)
COLOR2  = $02C6         ; COLPF2 shadow (background)
COLOR4  = $02C8         ; COLBK shadow (border); OS VBI copies it to $D01A each frame

CONSOL  = $D01F         ; console keys START/SELECT/OPTION (read, active low)
KBCODE  = $D209         ; raw keyboard scan code
SKSTAT  = $D20F         ; serial/keyboard status (read)
SKCTL   = $D20F         ; serial/keyboard control (write)
SKRES   = $D20A         ; write (any value) clears SKSTAT serial/keyboard status latches
IRQEN   = $D20E         ; POKEY IRQ enable (write); shadow = POKMSK
POKMSK  = $0010         ; OS shadow of IRQEN (the OS IRQ handler reads this)
AUDF1   = $D200         ; channel-1 frequency divisor
AUDC1   = $D201         ; channel-1 control (distortion | volume)
AUDCTL  = $D208         ; POKEY global audio control

ROMFONT = $E000         ; OS ROM character set (8 bytes/glyph, screen-code index)
; DEMO: DLI colour-band hardware registers
WSYNC   = $D40A         ; wait for horizontal sync (write)
COLPF2  = $D018         ; playfield-2 colour (hi-res: hue of fg + bg)
NMIEN   = $D40E         ; NMI enable (bit7 = DLI, bit6 = VBI)
VCOUNT  = $D40B         ; ANTIC vertical line counter (scanline / 2)
; player/missile graphics (P6): focus bar + sequencer playhead
HPOSP0  = $D000         ; player 0..3 horizontal positions (no OS shadow)
SIZEP0  = $D008         ; player 0..3 widths (0 normal, 1 double, 3 quad)
GRACTL  = $D01D         ; GTIA: bit1 = player DMA latch on
PMBASE  = $D407         ; ANTIC: PM base page
PCOLR0  = $02C0         ; player 0..3 colour shadows (OS VBI copies them)
GPRIOR  = $026F         ; PRIOR shadow
PMG     = $6800         ; 2KB-aligned PM area, single-line: players at +$400..
PM_P0   = PMG+$400      ; player 0 graphics (256 bytes / player)
; CIO (P5 disk presets): IOCB #1 = $0350 (indexed from the IOCB #0 fields, X=$10)
CIOV    = $E456
ICCOM   = $0342
ICBAL   = $0344
ICBAH   = $0345
ICBLL   = $0348
ICBLH   = $0349
ICAX1   = $034A
ICAX2   = $034B
VDSLST  = $0200         ; DLI vector
FB1     = $4000         ; framebuffer region 1 (scan lines 0..101)
FB2     = $5000         ; framebuffer region 2 (scan lines 102..191)
linetab_lo = $6000      ; 192 bytes: low byte of each scan line's address
linetab_hi = $60C0      ; 192 bytes: high byte
                        ; NOTE: kept ABOVE the framebuffers ($4000-$5E0F) and clear
                        ; of the program/descriptor tables ($2000-$3D59). The old
                        ; $3000 scratch collided with the param_*/p_* tables once the
                        ; code grew past $3000 (build_linetab clobbered the label
                        ; pointers -> draw_page_labels looped forever). Don't move it
                        ; back into program space.

KBTOP   = 132           ; piano keyboard top scan line (shifted down 8 from 124 to
                        ; open a hint-line row at HINTSCAN; uses the slack below
                        ; the keyboard, so the keys stay full size)
HINTSCAN = 124          ; context-sensitive hint line, just above the keyboard

; ----- zero-page pointers (free OS scratch $CB-$D1) -------------------------
scrptr  = $CB           ; word: general dest pointer
srcptr  = $CD           ; word: source (font / table / string)
adjptr  = $CF           ; word: blit dest line / apply_adjust target

; ----- work variables (free RAM, page 6) ------------------------------------
cur_param   = $0600     ; selected panel parameter 0..NPARAM-1
wave_idx    = $0601     ; 0..3  -> SQUARE/GRIT/BUZZ/NOISE
volume      = $0602     ; 0..15 (envelope peak)
octave      = $0603     ; 0..4  (centre 2 = +0)
clock15     = $0604     ; clock/range mode: 0 NORMAL, 1 15KHZ, 2 16-BIT
prev_pressed= $0605
rep_timer   = $0606
note_idx    = $0607     ; current note 0..16, or $FF = none
prev_note   = $0608     ; last highlighted note
pressed     = $0609
edge        = $060A
delta       = $060B
tmpA        = $060C
tmp2        = $060D
cnt         = $060E

; ADSR params (0..15)
atk_rate    = $062C
dec_rate    = $062D
sus_level   = $062E
rel_rate    = $062F
sus_clamp   = $0630

; voices (4)
voice_note  = $0610     ; 4: absolute chromatic index
voice_level = $0614     ; 4: envelope level 0..15
held_voice  = $0618
last_voice  = $0619
vfreq       = $061C
vctl        = $061D
prev_held   = $061E
voice_phase = $0620     ; 4: PH_*
voice_count = $0624     ; 4: frames to next step

; graphics scratch
xlo     = $0640
xhi     = $0641
py      = $0642
s0      = $0643
s1      = $0644
s_dy    = $0645
s_kc    = $0646
s_pc    = $0647
bc_code = $0648
bc_col  = $0649
bc_scan = $064A
bc_inv  = $064B
psi     = $064C
pcnt    = $064D
kcx     = $064E
kcy     = $064F
kfrm    = $0650
rw      = $0651
rh      = $0652
r_x     = $0653
r_xh    = $0654
r_y     = $0655
wxl     = $0656
wxh     = $0657
prev_param = $0658
prev_wave  = $0659
prev_vol   = $065A
prev_oct   = $065B
prev_atk   = $065C
prev_dec   = $065D
prev_sus   = $065E
prev_rel   = $065F
prev_clk   = $0660
pmode      = $0661      ; plot mode: 0 = set pixel, $FF = clear pixel
bc_mode    = $0662      ; blit mode: 0 = set (white on black), $FF = clear (black on white)

; LFO (vibrato) state
lfo_rate    = $0663     ; 0..15 panel param
lfo_depth   = $0664     ; 0..15 panel param
lfo_phase   = $0665     ; LFO phase accumulator (0..255 = one cycle; 0 = zero
                        ; crossing, so poking 0 restarts it cleanly)
lfo_offset  = $0668     ; signed vibrato offset (-8..+8) before pitch scaling
                        ; ($0666/$0667/$0669/$066A: free, old triangle state)
; draw_param scratch (NOT touched by draw_knob/num2)
dp_val      = $066B
dp_numcol   = $066C
dp_scan     = $066D
; DETUNE (fat pitch)
detune      = $066E     ; 0..15 panel param
prev_disp   = $0670     ; NPARAM bytes ($0670-$0682): last displayed value
                        ; ($06C1-$06C4: free, old per-voice detune table)
; arpeggiator
arp_rate    = $0684     ; 0 = off, 1..15 = step speed
arp_step    = $0685     ; pattern position 0..3
arp_timer   = $0686     ; frames to next arp step
; --- new feature work vars (allocated above the sequencer block at $06B5+ so
;     they stay clear of prev_disp, which grows with NPARAM) ---
arp_mode    = $06B5     ; arpeggiator pattern: 0 UP, 1 DOWN, 2 MINOR, 3 OCTAVE
porta_rate  = $06B6     ; portamento (glide): 0 off, 1..15 = AUDF step every N frames
porta_timer = $06B7     ; frames to next glide step
porta_cur   = $06B8     ; 4: current (gliding) AUDF per voice
porta_step  = $06BC     ; 1 on frames where the glide advances one step
drum_dec    = $06BD     ; DRUM param: 0 off, 1..15 = decay frames per level step
drum_level  = $06BE     ; current drum envelope level (0 = drum channel free)
drum_timer  = $06BF     ; frames to next drum decay step
hpf_cut     = $06C0     ; HP filter: 0 off, 1..15 cutoff (uses ch3 as the clock)
preset_slot = $06C5     ; PRESET param: selected patch slot 0..3
prev_preset = $06C6     ; last slot (detect selection change -> load)
preset_fp   = $06C7     ; previous fire-button state (edge detect for save)
drum_key    = $06C8     ; previous drum-key ('1') state (edge detect for live hit)
drum_beat   = $06C9     ; DRUMBEAT param: 0 off, 1..15 auto drum-machine rate
dbeat_timer = $06CA     ; frames to next tempo beat
dbeat_cnt   = $06CB     ; tempo beats remaining until the next auto drum hit
preset_bank = $6180     ; 4 slots x NSAVE bytes of saved params, just above linetab.
                        ; (It used to sit at $0700 -- DOS 2.x's FMS code lives there,
                        ; so seeding the bank wrecked DOS and a RESET -> DOSINI crashed.)
sustain_ped = $0687     ; 1 while OPTION held -> notes don't release
vlimit      = $0688     ; active voice count: 4 (8-bit) or 2 (16-bit)
prev_clkm   = $0689     ; previous clock mode (detect change -> reset voices)
nlo         = $068A     ; 16-bit divider scratch (low/high)
nhi         = $068B
tempo       = $068C     ; sequencer tempo (0..15), page-2 param
page        = $068D     ; current panel page (cur_param / 12)
prev_page   = $068E
pg_base     = $068F     ; first param index of current page
pg_end      = $0690     ; one past last param index of current page
; step sequencer
seq_notes   = $0691     ; 16 steps: semitone 0..16, or $FF = rest
seq_play    = $06A1     ; 0 stopped / 1 playing
seq_rec     = $06A2     ; 0 / 1 record-armed
seq_pos     = $06A3     ; play head 0..15
seq_wpos    = $06A4     ; record write head 0..15
seq_timer   = $06A5     ; frames to next step
seq_prevn   = $06A6     ; previous note (record onset edge)
prev_spos   = $06A7     ; last drawn play head (display diff)
prev_splay  = $06A8
prev_srec   = $06A9
seq_dirty   = $06AA     ; 1 = step grid needs full redraw
con_now     = $06AB     ; console keys pressed bits (active high)
con_prev    = $06AC
; per-voice level meters (VU bars at the top, scan 9-13)
prev_vmeter = $06AD     ; 4: last drawn level per voice (incremental redraw)
dm_lo       = $06B1     ; meter draw scratch: lower envelope level
dm_hi       = $06B2     ; meter draw scratch: higher envelope level
seq_len     = $06B3     ; playback loop length = number of recorded steps (1..16)
rec_latch   = $06B4     ; real-time record: note played since last step ($FF=none)
hl_idx      = $06CC     ; DEMO: char index in current label to highlight
; $06CD free (was dli_idx: the DLI now picks its band from VCOUNT)
kbd_dir     = $06CE     ; arrow-key direction bits (mirrors STICK0: U/D/L/R) for update_input
nav_prev    = $06CF     ; last nav-key KBCODE ($FF=none); edge-detect Tab/Return
dp_zoff     = $06D0     ; draw_param: 1 = this param renders value 0 as "OFF"
prev_hint   = $06D1     ; last drawn hint-line id ($FF = force redraw)
pl_inv      = $06D2     ; print_label base inverse: $FF = focused param (inverse video)
hl_shift    = $06D3     ; 1 = the shortcut char is a SHIFT key (drawn opposite video)
saved_flash = $06D4     ; >0 = show "SAVED" over the PRESET name for this many frames
base8       = $06D5     ; 16-bit vibrato/detune scale = note AUDF16 >> 6
acclo       = $06D6     ; add_scaled16 product (low)
acchi       = $06D7     ; add_scaled16 product (high)
scl_sgn     = $06D8     ; add_scaled16 saved signed offset
dct_col     = $06D9     ; draw_clk_toggle: clock-name start column (from p_knobcx)
dct_scan    = $06DA     ; draw_clk_toggle: clock-name scanline (from p_scan)
nav_base    = $06DB     ; read_navkeys: KBCODE with the Shift/Ctrl bits masked off
nav_shift   = $06DC     ; read_navkeys: 1 = a modifier (Shift) is held this frame
seq_voice   = $06DD     ; voice gated by the SEQUENCER ($FF = none). The live key
                        ; gates held_voice; keeping the two apart lets you hold a
                        ; live note over playback (and stops steps cutting it off)
alim        = $06DE     ; voices the allocator may use this frame (1..4): 4 normal,
                        ; 3 with DRUM (ch4 reserved), 2 with HP FILTER (ch3/ch4 are
                        ; the filter clocks), 1 with HPF+DRUM, 2 in 16-bit
unison      = $06DF     ; 1 = DETUNE>0: each note sounds a detuned voice PAIR (x, x^1)
seq_stepped = $06E1     ; 1 on frames where the sequencer clock advanced a step
dv_raw      = $06E2     ; scale_off: signed offset in / result out
dv_audf     = $06E3     ; scale_off: note AUDF the offset is scaled to
sc_mag      = $06E4     ; scale_off: |offset| (shifted out bit by bit)
sc_bl       = $06E5     ; scale_off: multiplicand (lo/hi)
sc_bh       = $06E6
flash_msg   = $06E7     ; PRESET-cell flash text: 0 SAVED, 1 WROTE, 2 READ, 3 ERROR
pm_prevp    = $06E8     ; param the PMG focus bar is drawn under ($FF = hidden)
pm_len      = $06E9     ; pmg_tick: focused label length
dk_y        = $06EA     ; disk_load: saved-param index within a slot
dk_t        = $06EB     ; dodge16: 8 * (N_hi mod 31)
alloc_skip  = $06EC     ; trigger_note: voice the allocator should avoid ($FF none)
nav_kc      = $06ED     ; read_navkeys: this frame's KBCODE (read once)
rd_clr      = $06EE     ; progressive redraw: next panel line to clear (124 = done)
rd_lbl      = $06EF     ; progressive redraw: next label to draw (pg_end = done)
hint_pos    = $06F0     ; next hint character to draw ($FF = hint complete)
ht_n        = $06F1     ; hint_tick: characters left this frame

NPARAM = 19             ; 0-11 VOICE screen, 12-15 FX/PATCH, 16-18 SEQUENCER
NSAVE  = 18             ; saved params per preset = all 19 except PRESET (skipped by index)
PRESET_IDX = 15         ; PRESET param's index in the new layout
PG2BASE = 16            ; first param index on page 2 (the third page)
PER_PAGE = 12
K_KNOB = 0              ; 0..15 value -> knob + 2-digit number
K_OCT  = 1              ; octave (0..4) -> knob + signed number
K_WAVE = 2              ; waveform icon selector
K_CLK  = 3              ; NORM|15K toggle

PH_IDLE    = 0
PH_ATTACK  = 1
PH_DECAY   = 2
PH_SUSTAIN = 3
PH_RELEASE = 4

REPDELAY = 15
REPFAST  = 4
DECAYRATE = 4
NUMKEYS  = 17
OCT8MAX  = 2            ; highest OCTAVE (centre +0) in the 8-bit clock modes
NSHORT   = 19           ; 12 plain (page 0 + DETUNE) + 7 Shift (the rest) = all 19

; --- DEMO: shortcut-letter highlight style (0 = inverse video, 1 = underline)
HL_STYLE = 1

; --- DLI colour-band palette (0 = cool blue/green, 1 = warm orange/gold)
; EMU_KBD_IRQ: 0 = shipping/real-hardware build (no POKEY IRQs — fixes bugs #2/#3).
; 1 = test-only build that enables the keyboard IRQ so the headless AltirraSDL bridge
; can inject cooked keys (its CanPushKey gate needs IRQEN bit6). Build the test binary
; with `mads -d:EMU_KBD_IRQ=1 ...`. NEVER ship EMU_KBD_IRQ=1 — it dead-keys real hw.
    .ifndef EMU_KBD_IRQ
EMU_KBD_IRQ = 0
    .endif

PALETTE = 0
    .if PALETTE = 0
TITLE_COL = $90         ; band A (title row): blue hue, near-black bg + bright text
PANEL_COL = $C0         ; band B (panel): green hue
KBD_COL   = $00         ; band C (keyboard): neutral white
    .else
TITLE_COL = $30         ; band A: red-orange hue
PANEL_COL = $F0         ; band B: gold hue
KBD_COL   = $00         ; band C: neutral white
    .endif

; ----------------------------------------------------------------------------
        org $2000

main
        lda #0                  ; page 6 = all work variables: start from zero like a
        tax                     ; cold boot (a DOS menu / warm start can leave junk,
zp6_clr                         ; e.g. a stale saved_flash or nav_prev)
        sta $0600,x
        inx
        bne zp6_clr
        lda #1
        sta CRSINH
        lda #$FF
        sta NOCLIK
        ; ---- known, launcher-independent POKEY state ----------------------
        ; Don't inherit whatever a cartridge / flash-cart / DOS left in POKEY.
        ; Silence all four channels and clear AUDCTL up front so there's no stray
        ; tone or leftover join/clock config before the engine's first frame.
        lda #0
        sta AUDCTL              ; no joins, 64kHz base (update_sound re-sets per mode)
        ldx #7
clr_pokey
        sta AUDF1,x             ; AUDF1/AUDC1 .. AUDF4/AUDC4 ($D200-$D207) = 0
        dex
        bpl clr_pokey
        lda #$03                ; keyboard scan + debounce; serial OFF
        sta SKCTL
        ; IRQ enables: NONE (verified on real hardware 2026-06-17). The synth POLLS
        ; KBCODE/SKSTAT/CONSOL every frame; KBCODE is kept current by POKEY's keyboard
        ; SCAN logic (SKCTL bit1, set above), independent of the keyboard IRQ. Turning
        ; the keyboard IRQ OFF removes the OS keyboard ISR, whose VBI auto-repeat fired
        ; the console-speaker key-click on a timer (real-hw bug #3 "sounds on a regular
        ; interval") and whose debounce desynced with our direct KBCODE poll after a
        ; few presses (real-hw bug #2 "keyboard stops after changing params"). Both
        ; bugs are gone on real hardware with IRQEN=0. (Enabling the keyboard IRQ and
        ; servicing it with our own minimal handler was tried and DEAD the keyboard on
        ; real hardware — do NOT re-enable it.) IRQEN=0 also covers INHERITING the
        ; launcher's serial/timer enables: in 16-BIT mode AUDCTL=$78 clocks ch1/ch3 at
        ; 1.79MHz through POKEY's serial/timer logic, and a stray serial/timer IRQ
        ; would fire faster than its handler returns and HARD-LOCK the machine.
        ; NOTE: the headless AltirraSDL test bridge injects cooked keys through POKEY's
        ; key queue, which only releases a key to KBCODE while the keyboard IRQ is
        ; enabled (ATPokeyEmulator::CanPushKey tests mIRQST & mIRQEN & $40). So the
        ; emulator key-injection tests need a build with the IRQ on; see EMU_KBD_IRQ.
    .if EMU_KBD_IRQ
        lda #$40                ; EMU TEST BUILD ONLY: keyboard IRQ on so AltirraSDL can
    .else                       ; inject cooked keys. NEVER ship this — it dead-keys real hw.
        lda #$00                ; shipping/real-hw: no POKEY IRQs (fixes bugs #2/#3)
    .endif
        sta POKMSK
        sta IRQEN

        jsr gr8_init            ; set up GR.8 + clear
        jsr hi_init             ; colour bands + PMG + flash text (high segment)

        ; parameter defaults
        lda #0
        sta cur_param
        sta wave_idx
        sta clock15
        sta prev_pressed
        lda #10
        sta volume
        lda #2
        sta octave
        lda #$FF
        sta note_idx
        sta prev_note
        sta held_voice
        sta prev_held
        lda #REPDELAY
        sta rep_timer
        lda #3
        sta last_voice
        ldx #3
init_voice
        lda #0
        sta voice_level,x
        sta voice_phase,x
        lda #1
        sta voice_count,x
        dex
        bpl init_voice
        lda #0
        sta atk_rate
        lda #2
        sta dec_rate
        lda #8
        sta sus_level
        lda #3
        sta rel_rate

        lda #8                  ; LFO defaults: mid rate, off (depth 0)
        sta lfo_rate
        lda #0
        sta lfo_depth
        sta lfo_offset
        lda #0
        sta detune
        sta arp_rate
        sta arp_step
        sta arp_mode
        sta porta_rate          ; portamento off; glide state cleared
        sta porta_cur
        sta porta_cur+1
        sta porta_cur+2
        sta porta_cur+3
        sta porta_step
        sta drum_dec            ; drum off, idle
        sta drum_level
        sta hpf_cut             ; high-pass filter off
        sta preset_slot         ; preset slot 0, no load/fire pending
        sta prev_preset
        sta preset_fp
        sta drum_key
        sta drum_beat           ; auto drum-beat off
        sta sustain_ped
        sta prev_clkm
        sta page
        sta seq_play
        sta seq_rec
        sta seq_pos
        sta seq_wpos
        sta con_prev
        lda #8
        sta tempo
        lda #1
        sta porta_timer
        sta drum_timer
        sta dbeat_timer
        sta dbeat_cnt
        lda #0
        sta lfo_phase           ; LFO starts at its zero crossing
        sta seq_stepped
        lda #$FF
        sta seq_voice           ; sequencer gate: nothing held
        sta prev_page           ; force first-frame page render
        sta prev_hint           ; force first-frame hint-line draw
        sta seq_prevn
        sta prev_spos
        ldx #15                 ; clear sequencer pattern
        lda #$FF
seq_init
        sta seq_notes,x
        dex
        bpl seq_init
        lda #1
        sta arp_timer
        sta seq_timer
        lda #16                  ; default loop length (empty pattern = silence)
        sta seq_len
        lda #$FF
        sta rec_latch
        ldx #3                   ; VU meters start empty (match cleared screen)
        lda #0
vm_init
        sta prev_vmeter,x
        dex
        bpl vm_init

        lda #$FF                 ; force first-frame redraw of every widget
        sta prev_param
        ldx #NPARAM-1
init_prev
        sta prev_disp,x
        dex
        bpl init_prev

        ldx #4*NSAVE-1           ; copy factory presets into the editable bank
preset_copy
        lda preset_factory,x
        sta preset_bank,x
        dex
        bpl preset_copy
        jsr preset_load          ; boot sound == slot 0 (INIT), which the PRESET
                                 ; cell shows -- the defaults above used to differ
                                 ; from INIT (boot used SQUARE, INIT then used PURE), so re-selecting INIT
                                 ; changed the sound

        jsr draw_static_gfx     ; panel labels + piano keyboard (once)

loop
        jsr wait_vbl            ; sync, then draw starting at the frame top
        lda #0
        sta ATRACT
        jsr pmg_tick            ; PMG focus bar + playhead (cheap unless they move)
        jsr mode_sync           ; voice limits + clock-change reset
lp_same
        ; Keep the keyboard scan healthy on real hardware. In 16-BIT mode AUDCTL=$78
        ; clocks POKEY's serial logic, which latches stale serial-status bits and wedges
        ; the keyboard debounce after a few frames — without this, 16-BIT mode stops
        ; responding to the keyboard. Clear the status latches and re-assert the scan
        ; config every frame: cheap, idempotent, and harmless (bit1 stays high, so the
        ; live key is never dropped). REQUIRED for 16-BIT — verified on real hardware.
        sta SKRES               ; (any write) clear stale serial/keyboard status latches
        lda #$03
        sta SKCTL               ; keyboard scan + debounce, serial off
        jsr read_keyboard
        jsr read_console
        jsr read_navkeys        ; arrows -> kbd_dir; Tab = page flip; Return = save
        jsr trigger_voices
        jsr drum_key_tick       ; '1' key -> live drum hit (edge)
        jsr update_input
        jsr preset_tick         ; PRESET knob -> load; fire on PRESET -> save
        jsr saved_flash_tick    ; tick the "SAVED" flash on the PRESET cell
        jsr mode_sync           ; AGAIN: update_input / preset_tick may have just
                                ; changed CLOCK/DRUM/HPF/DETUNE. Everything below
                                ; (arp/seq allocation, update_sound's voice loop)
                                ; must see THIS frame's limits -- a stale vlimit=4
                                ; on the frame CLOCK became 16-BIT ran the 16-bit
                                ; output for voices 2/3 at Y=8/12, i.e. it wrote
                                ; AUDCTL/STIMER/SKRES/POTGO and SKCTL=0 / IRQEN=nhi
                                ; (POKEY reset + stray IRQ enables)
        jsr lfo_tick
        jsr arp_tick
        jsr seq_tick
        jsr drum_beat_tick      ; DRUMBEAT -> auto drum-machine pulse (tempo-synced)
        jsr update_sound
        jsr drum_tick           ; drum overrides channel 4 while a hit rings
        jsr update_display
        jmp loop

; mode_sync: derive the per-frame voice limits from the current params and, on
; a CLOCK change, silence every voice. Called at the top of the frame and again
; after the input handlers, so the engine never runs with stale limits.
mode_sync
        ; 8-bit modes (NORMAL / 15 KHZ): cap OCTAVE at +0. Above that the 8-bit
        ; AUDF dividers drop to 2..14 and neighbouring keys share one divider (up
        ; to a semitone+ out of tune). One clamp here covers the knob, presets and
        ; a CLOCK change away from 16-BIT. The high octaves stay in 16-BIT.
        lda clock15
        cmp #2
        beq ms_octok
        lda octave
        cmp #OCT8MAX+1
        bcc ms_octok
        lda #OCT8MAX
        sta octave
ms_octok
        ; voice count: 16-bit mode (clock 2) uses 2 voices, else 4
        ldx #4
        lda clock15
        cmp #2
        bne ms_vl
        ldx #2
ms_vl
        stx vlimit
        ; allocator limit: which voices a NEW note may take. Channels 3/4 double as
        ; the HP-filter clocks and channel 4 as the drum, so a melody note there
        ; would be silenced or stomped. (16-bit: both pairs are voices; FX inert.)
        cpx #2
        beq ms_alim             ; 16-bit -> alim = 2
        ldx #4
        lda drum_dec
        beq ms_nodrum
        ldx #3                  ; DRUM on -> ch4 belongs to the drum
ms_nodrum
        lda hpf_cut
        beq ms_alim
        ldx #2                  ; HPF on -> ch3 (and ch4) clock the filters
        lda drum_dec
        beq ms_alim
        ldx #1                  ; HPF + DRUM -> only ch1 is filtered & free
ms_alim
        stx alim
        ldy #0                  ; DETUNE -> unison pairs (needs >= 2 voices)
        lda detune
        beq ms_uni
        cpx #2
        bcc ms_uni
        iny
ms_uni
        sty unison
        ; reset all voices when the clock/range mode changes (avoid stuck notes)
        lda clock15
        cmp prev_clkm
        beq ms_same
        sta prev_clkm
        lda #$FF                ; clock mode changed -> force a panel redraw so the
        sta prev_page           ; 16-bit inert-strikes refresh on the current page
        ldx #3
ms_clr
        lda #0
        sta voice_level,x
        sta voice_phase,x
        dex
        bpl ms_clr
        lda #$FF
        sta held_voice
        sta seq_voice
        sta prev_held           ; drop the live-key edge too, so a note HELD across
                                ; the clock change re-triggers in the new mode instead
                                ; of staying silent until the key is released/repressed
        ldx vlimit              ; next note -> voice 0 (and keep last_voice valid
        dex                     ; for the new vlimit after a mode change)
        stx last_voice
ms_same
        rts

; ============================================================================
;  ENGINE
; ============================================================================
read_keyboard
        lda SKSTAT
        and #$04
        bne rk_none
        lda KBCODE
        cmp #$40                ; bit6 (Ctrl = arrows) or bit7 (Shift = shortcuts) set
        bcs rk_none             ; -> a nav/shortcut key, never a piano note. Without
                                ; this, masking #$3F collapsed e.g. Shift+W ($AE) onto
                                ; W's note ($2E) and blipped a note on every shortcut.
        and #$3F
        ldx #NUMKEYS-1
rk_search
        cmp key_scan,x
        beq rk_found
        dex
        bpl rk_search
        cmp #$1F                ; not a pitched key: '1' = the DRUM trigger key
        beq rk_drum
rk_none
        lda #$FF
        sta note_idx
        rts
rk_drum
        lda #$FD                ; $FD = "drum note": flows through live-hit,
        sta note_idx            ; sequencer record (drum lane) and playback
        rts
rk_found
        stx note_idx
        rts

; Console keys (CONSOL $D01F, active low): OPTION (bit2) = sustain pedal (level),
; START (bit0) = play/stop, SELECT (bit1) = record arm (edge-triggered).
; Independent of the scanned key matrix, so they work while a note key is down.
read_console
        lda CONSOL
        eor #$07                ; now 1 = pressed
        and #$07
        sta con_now
        and #$04                ; OPTION -> sustain pedal (level)
        beq rc_noopt
        lda #1
        bne rc_setopt
rc_noopt
        lda #0
rc_setopt
        sta sustain_ped
        lda con_prev            ; edges = now & ~prev
        eor #$FF
        and con_now
        sta tmpA
        and #$01                ; START edge -> toggle play
        beq rc_nostart
        jsr seq_toggle_play
rc_nostart
        lda tmpA
        and #$02                ; SELECT edge -> toggle record
        beq rc_nosel
        jsr seq_toggle_rec
rc_nosel
        lda con_now
        sta con_prev
        rts

; Navigation keys (laptop play, no joystick needed).
;
; HARDWARE NOTE (verified on a real Atari, 2026-06-16): KBCODE's modifier bits
; and the arrow keys do NOT match the atari800/Altirra convention this code was
; first written against:
;   * Shift sets KBCODE bit6 ($40)  (the emulator used bit7 $80).
;   * The arrow keys read BARE -- Up=$0E Down=$0F Left=$06 Right=$07 -- with NO
;     modifier bit (the emulator delivered Ctrl+arrow as $4E/$4F/$46/$47).
; So we mask KBCODE to #$3F (base code) and match arrows/Tab/Return/shortcuts on
; the base, and treat ANY modifier bit (#$C0) as Shift. Masking the base makes
; the arrows work whether they arrive bare ($06) or Ctrl-modified ($46), and the
; #$C0 test catches Shift whether it lands on bit6 (hardware) or bit7 (emulator),
; so the same binary is correct in both places. Shift is matched (not ignored)
; because plain and Shift letter shortcuts share base codes (e.g. L and ^L).
; Arrows set kbd_dir level bits -> update_input gives them the same nav/adjust/
; auto-repeat as the joystick. Tab/Return are edge-triggered via nav_prev.
;   base: Up=$0E Down=$0F Left=$06 Right=$07   Tab=$2C (page flip)  Return=$0C
read_navkeys
        lda #0
        sta kbd_dir
        lda SKSTAT
        and #$04
        beq rn_haskey           ; (rn_none is out of beq range from here)
        jmp rn_none
rn_haskey
        lda KBCODE              ; ONE read per frame: base, Shift flag and edge
        sta nav_kc              ; detection must all see the same key
        and #$3F                ; base code (drop Shift/Ctrl modifier bits)
        sta nav_base
        lda nav_kc
        and #$C0                ; any modifier bit set -> treat as Shift
        beq rn_sh0
        lda #1
rn_sh0
        sta nav_shift
        lda nav_base
        cmp #$0E                ; UP    ('-')
        bne rn_n1
        lda #$01
        sta kbd_dir
        jmp rn_seen
rn_n1
        cmp #$0F                ; DOWN  ('=')
        bne rn_n2
        lda #$02
        sta kbd_dir
        jmp rn_seen
rn_n2
        cmp #$06                ; LEFT  ('+')
        bne rn_n3
        lda #$04
        sta kbd_dir
        jmp rn_seen
rn_n3
        cmp #$07                ; RIGHT ('*')
        bne rn_n4
        lda #$08
        sta kbd_dir
        jmp rn_seen
rn_n4
        ; Tab / Return / Space / Backspace act once per press. The edge test
        ; compares the RAW KBCODE with last frame's (as the shortcuts do): the
        ; old test compared nav_prev with the bare base code, which never matches
        ; while Shift/Ctrl is held -> Shift+Tab flipped pages 50x a second.
        ldx nav_kc
        cpx nav_prev
        bne rn_fresh
        jmp rn_seen             ; still held -> nothing new
rn_fresh
        cmp #$2C                ; Tab -> next page, Shift+Tab -> previous page
        bne rn_n5
        lda nav_shift
        bne rn_tab_back
        jsr page_flip
        jmp rn_seen
rn_tab_back
        jsr page_flip_back
        jmp rn_seen
rn_n5
        cmp #$0C                ; Return -> save preset (joystick-fire substitute)
        bne rn_n6
        jsr nav_save_preset
        jmp rn_seen
rn_n6
        cmp #$21                ; Space -> step entry: enter a REST step
        bne rn_n7
        jsr seq_is_stepentry
        bne rn_short
        lda #$FF
        jsr seq_step_write
        jmp rn_seen
rn_n7
        cmp #$34                ; Backspace -> step entry: delete the last step
        bne rn_n8
        jsr seq_is_stepentry
        bne rn_short
        jsr seq_step_back
        jmp rn_seen
rn_n8
        jsr hi_navkeys          ; Shift+< CLEAR, Shift+S/G disk (high segment)
        bcc rn_short            ; C clear -> not one of them
        jmp rn_seen
rn_short
        ; letter shortcut: a free letter underlined in a param's label jumps the
        ; selection straight to that param. Match on the base code AND the Shift
        ; flag (a plain letter and its Shift twin share a base code).
        ldx #NSHORT-1
rn_short_l
        lda shortcut_sh,x
        cmp nav_shift
        bne rn_short_nx
        lda nav_base
        cmp shortcut_kc,x
        beq rn_short_hit
rn_short_nx
        dex
        bpl rn_short_l
        jmp rn_seen             ; not a shortcut key
rn_short_hit
        lda nav_kc              ; held across frames -> no re-jump (edge detect)
        cmp nav_prev
        beq rn_seen
        lda shortcut_param,x    ; jump (cur_param drives the page too)
        sta cur_param
rn_seen
        lda nav_kc              ; remember this frame's key for next-frame edge detect
        sta nav_prev
        rts
rn_none
        lda #$FF
        sta nav_prev
        rts

; Tab: jump the selection to the first param of the next page (0->1->2->0).
; update_display derives the page from cur_param, so this is all it takes.
page_flip
        lda cur_param
        cmp #PER_PAGE           ; page 0 (0..11) -> page 1
        bcc pf_to1
        cmp #PG2BASE            ; page 1 (12..15) -> page 2
        bcc pf_to2
        lda #0                  ; page 2 -> wrap to page 0
        sta cur_param
        rts
pf_to1
        lda #PER_PAGE
        sta cur_param
        rts
pf_to2
        lda #PG2BASE
        sta cur_param
        rts

; Shift+Tab: jump to the first param of the PREVIOUS page (0->2->1->0).
page_flip_back
        lda cur_param
        cmp #PER_PAGE           ; page 0 -> page 2
        bcc pf_to2
        cmp #PG2BASE            ; page 1 -> page 0
        bcc pfb_to0
        lda #PER_PAGE           ; page 2 -> page 1
        sta cur_param
        rts
pfb_to0
        lda #0
        sta cur_param
        rts

; Return mirrors the joystick fire button: save the patch, but only while the
; PRESET param is selected. Keep prev_preset in sync so preset_tick won't reload.
nav_save_preset
        lda cur_param
        cmp #PRESET_IDX         ; PRESET param index
        bne nsp_done
        jsr preset_save
        lda preset_slot
        sta prev_preset
nsp_done
        rts

seq_toggle_play
        lda seq_play
        eor #1
        sta seq_play
        bne stp_start
        lda #$FF                ; just stopped -> release the sequencer's note
        sta seq_voice
        rts
stp_start
        lda #0                  ; just started: from step 0, fire soon
        sta seq_pos
        lda #1
        sta seq_timer
        sta dbeat_cnt           ; RHYTHM restarts with the pattern (hit on step 0)
        rts

; SELECT = real-time record. Arming is NON-destructive: the pattern is kept and
; new notes are layered on top (overdub across takes). Shift+< (CLEAR) wipes it.
; Arming while the loop plays punches in seamlessly (no restart); arming while
; stopped starts the clock from step 0 with a one-step lead-in. Disarming punches
; out but keeps the loop playing. To step-enter instead, stop the clock (START)
; while still armed -> rec + stopped writes one step per key, appending after
; the existing steps.
seq_toggle_rec
        lda seq_rec
        eor #1
        sta seq_rec
        beq str_done            ; just disarmed -> punch out, keep playing
        lda seq_len             ; step entry appends after the recorded steps
        cmp #16                 ; (a full 16-step loop -> start over at step 0)
        bcc str_wp
        lda #0
str_wp
        sta seq_wpos
        lda #$FF
        sta rec_latch
        lda #1
        sta seq_dirty
        lda seq_play
        bne str_done            ; already playing -> punch in on the running loop
        lda #0
        sta seq_pos             ; stopped -> record from step 0
        lda #1
        sta seq_play            ; run the clock -> real-time record
        sta dbeat_cnt           ; RHYTHM restarts with the pattern (as START does)
        lda #16                 ; one full step of lead-in so step 0 is playable
        sec
        sbc tempo
        asl
        clc
        adc #2
        sta seq_timer
str_done
        rts

; ----------------------------------------------------------------------------
;  Step sequencer: record note onsets into a 16-step pattern; when playing,
;  step at the TEMPO rate and trigger each step's note via trigger_note.
; ----------------------------------------------------------------------------
; step entry: write A at the write head, advance it (wrap at 16) and grow the
; loop length to the furthest step written.
seq_step_write
        ldx seq_wpos
        sta seq_notes,x
        inx
        cpx seq_len             ; grow loop length to the furthest step filled
        bcc sq_nolen
        stx seq_len
sq_nolen
        cpx #16
        bne sq_wok
        ldx #0
sq_wok
        stx seq_wpos
        lda #1
        sta seq_dirty
        rts

; step entry Backspace: step the write head back one, blank that step and, if
; it was the last step of the loop, shorten the loop. No-op at step 0.
seq_step_back
        ldx seq_wpos
        bne ssb_go
        ldx seq_len             ; head wrapped to 0 after a full 16-step entry:
        cpx #16                 ; the last step written is step 15
        bne ssb_done
ssb_go
        dex
        stx seq_wpos
        lda #$FF
        sta seq_notes,x
        inx
        cpx seq_len             ; deleted the final step -> loop ends before it
        bne ssb_dirty
        dex
        stx seq_len
ssb_dirty
        lda #1
        sta seq_dirty
ssb_done
        rts

; Z flag set (BEQ) <=> step entry is active (record armed, clock stopped)
seq_is_stepentry
        lda seq_rec
        beq sie_no
        lda seq_play
        rts                     ; play=0 -> Z set
sie_no
        lda #1                  ; Z clear
        rts

seq_tick
        lda seq_rec             ; --- record: detect a new note onset ---
        beq sq_norec
        lda note_idx
        cmp #$FF
        beq sq_recdone
        cmp seq_prevn
        beq sq_recdone          ; same held note -> not a new onset
        ldy seq_play
        bne sq_latch            ; PLAYING+REC = real-time: latch; clock writes it
        jsr seq_step_write      ; STOPPED+REC = step entry: write here, advance
        lda note_idx
        jmp sq_recdone
sq_latch
        sta rec_latch           ; real-time: remember the onset for the clock
        lda note_idx
sq_recdone
        sta seq_prevn
        jmp sq_play
sq_norec
        lda #$FF
        sta seq_prevn
        sta rec_latch           ; not armed -> drop any pending latch
sq_play
        lda seq_play            ; --- play / real-time clock ---
        bne sq_playing
        lda #$FF                ; clock stopped -> the sequencer owns no voice
        sta seq_voice           ; (self-healing: whatever stopped the clock, an
        rts                     ; orphaned gate can't keep a note ringing)
sq_playing
        dec seq_timer
        beq sq_step
        rts
sq_step
        lda #1                  ; tell drum_beat_tick a step boundary passed
        sta seq_stepped
        lda #16                 ; reload: interval = (16-tempo)*2 + 2 frames
        sec
        sbc tempo
        asl
        clc
        adc #2
        sta seq_timer
        ldx seq_pos             ; play this step's EXISTING note (timing reference)
        lda seq_notes,x
        cmp #$FE                ; TIE -> a held note continues: do NOT re-strike,
        beq sq_nostep           ; let the sustaining voice ring on (no blips)
        cmp #$FD                ; DRUM hit step
        bne sq_nodrum
        jsr drum_hit
        jmp sq_nostep
sq_nodrum
        cmp #$FF
        bne sq_playnote
sq_restrel
        lda #$FF                ; rest step -> release the SEQUENCER's voice. A note
        sta seq_voice           ; you hold live has its own gate and keeps ringing.
        jmp sq_nostep
sq_playnote
        sta tmpA
        lda seq_rec             ; while RECORDING, don't let the clock re-strike a note
        beq sq_pn_go            ; you're already holding live -> that would double it
        lda tmpA                ; (two unison voices) and re-attack your sustained note
        cmp note_idx            ; every loop. note_idx is the live semitone; tmpA is the
        beq sq_restrel          ; step's. Same -> skip the clock trigger (and let go
sq_pn_go                        ; of the previous step's voice); keep monitoring.
        ldy octave
        lda octave_base,y
        clc
        adc tmpA
        jsr trig_seq            ; (avoids the live key's voice)
        stx seq_voice           ; the sequencer gates its own note
sq_nostep
        lda seq_rec             ; real-time: capture the live note into this step
        beq sq_adv
        lda rec_latch           ; a NEW onset latched since the last tick?
        cmp #$FF
        bne sq_cap              ; yes -> write the struck note (re-attack)
        lda note_idx            ; else still holding the same key?
        cmp #$FF
        beq sq_adv              ; nothing held -> leave step (rest)
        cmp #$FD                ; a HELD drum key is a one-shot, not a sustain: don't
        beq sq_adv              ; smear it into ties (leave following steps as rests)
        ldx seq_pos             ; held pitch -> extend with a TIE, but ONLY into a
        lda seq_notes,x         ; REST. On a later loop this step already holds the
        cmp #$FF                ; struck note (or its ties); rewriting it as a tie
        bne sq_adv              ; would wipe the attack and play back silent. Leave it.
        lda #$FE                ; held pitch over a rest -> TIE (sustains on playback)
sq_cap
        ldx seq_pos
        sta seq_notes,x
        lda seq_len             ; a real-time take on an empty pattern spans the
        bne sq_haslen           ; whole 16-step loop: pin the length (0 = "16") so a
        lda #16                 ; later step-entry edit (stop while armed) can't
        sta seq_len             ; shrink the loop to the steps it wrote
sq_haslen
        lda #1
        sta seq_dirty
        lda #$FF
        sta rec_latch           ; consume the latch
sq_adv
        inc seq_pos             ; wrap at the recorded length (or 16 if empty)
        ldx seq_len
        bne sq_lim
        ldx #16
sq_lim
        cpx seq_pos
        bne sq_done
        lda #0
        sta seq_pos
sq_done
        rts

; Unified directional input: up/down navigate, left/right adjust. ALL FOUR now
; auto-repeat off one rep_timer (was: U/D edge-only, L/R repeated). Arrow keys are
; merged in via kbd_dir (read_navkeys) so they drive the exact same path.
update_input
        lda STICK0
        and #$0F
        eor #$0F                ; bit0=up bit1=down bit2=left bit3=right (active high)
        ora kbd_dir             ; merge arrow keys -> identical nav/adjust/repeat
        sta pressed
        lda prev_pressed
        eor #$FF
        and pressed
        sta edge                ; freshly-pressed directions this frame
        lda pressed
        and #$0F
        bne ui_held
        lda #REPDELAY           ; nothing held -> re-arm the initial delay
        sta rep_timer
        jmp ui_done
ui_held
        lda edge
        and #$0F
        bne ui_fresh            ; a fresh press -> act immediately
        dec rep_timer
        bne ui_done             ; still counting down -> no action this frame
        lda #REPFAST            ; timer expired -> repeat at the fast rate
        sta rep_timer
        jmp ui_act
ui_fresh
        lda #REPDELAY
        sta rep_timer
ui_act
        lda pressed             ; UP -> previous param (wrap)
        and #$01
        beq ui_a_nodn
        dec cur_param
        bpl ui_a_nodn
        lda #NPARAM-1
        sta cur_param
ui_a_nodn
        lda pressed             ; DOWN -> next param (wrap)
        and #$02
        beq ui_a_nolr
        inc cur_param
        lda cur_param
        cmp #NPARAM
        bne ui_a_nolr
        lda #0
        sta cur_param
ui_a_nolr
        lda pressed             ; a diagonal moved the selection: don't also
        and #$03                ; adjust the param we just landed on
        bne ui_done
        lda pressed             ; LEFT -> value -1
        and #$04
        beq ui_a_tryr
        lda #$FF
        sta delta
        jsr apply_adjust
        jmp ui_done
ui_a_tryr
        lda pressed             ; RIGHT -> value +1
        and #$08
        beq ui_done
        lda #$01
        sta delta
        jsr apply_adjust
ui_done
        lda pressed
        sta prev_pressed
        rts

apply_adjust
        ldx cur_param
        lda param_lo,x
        sta adjptr
        lda param_hi,x
        sta adjptr+1
        ldy #0
        lda (adjptr),y
        clc
        adc delta
        bmi aa_lo
        cmp param_maxp1,x
        bcc aa_store
        lda param_max,x
        jmp aa_store
aa_lo
        lda #0
aa_store
        ldy #0
        sta (adjptr),y
        rts

; Live keyboard -> voices. The live key owns its OWN gate (held_voice); the
; sequencer gates seq_voice, so the two never fight: a step can't cut off a note
; you are holding, and playing along doesn't silence the running pattern.
trigger_voices
        lda arp_rate
        beq tv_live
        lda #$FF                ; ARP on -> arp_tick triggers notes instead. Forget
        sta prev_held           ; the last live note, so the same key re-fires once
        rts                     ; ARP is switched off again
tv_live
        lda note_idx
        cmp #$FD                ; $FD(drum)/$FE/$FF are not pitched notes -> no
        bcc tv_keydown          ; voice trigger (the drum is handled separately)
        lda #$FF                ; no pitched live key: clear the edge (so the SAME
        sta prev_held           ; note re-fires on its next press) and release the
        sta held_voice          ; live gate
tv_done
        rts
tv_keydown
        cmp prev_held
        beq tv_done
        sta prev_held
        ldy octave              ; abs note = octave base + semitone
        lda octave_base,y
        clc
        adc note_idx
        jsr trig_live           ; (avoids the sequencer's voice)
        stx held_voice          ; live gate -> the new note's (base) voice
        rts

; trigger_note: A = absolute chromatic index -> start a note.
; Returns X = the voice to GATE (the caller stores it in held_voice/seq_voice).
; In UNISON (DETUNE>0) the note sounds on a voice pair (X, X^1); update_sound
; gates the partner along with X.
trigger_note
        cmp #65                 ; clamp to chromatic table (0..64)
        bcc tn_ok
        lda #64
tn_ok
        sta tmpA
        lda porta_rate          ; GLIDE on (8-bit only: inert in 16-bit, where the
        beq tn_alloc            ; pairs are joined) -> MONOPHONIC glide on voice 0
        lda clock15
        cmp #2
        beq tn_alloc
        ldx #0
        jsr tn_glide_v
        lda unison              ; unison -> voice 1 glides alongside, detuned
        beq tn_g1
        ldx #1
        jsr tn_glide_v
        ldx #0
tn_g1
        rts
tn_alloc
        jmp alloc_hi            ; round-robin that skips the OTHER owner's voice

; start voice X on note tmpA from silence (preserves X)
tn_start
        lda tmpA
        sta voice_note,x
        lda #0
        sta voice_level,x
        lda #PH_ATTACK
        sta voice_phase,x
        lda #1                  ; first envelope step next frame (ATTACK 0 = instant)
        sta voice_count,x
        rts

; glide voice X to note tmpA (preserves X). An idle voice snaps its glide origin
; to the target (no swoop on the first note) and attacks from silence. A sounding
; voice plays LEGATO: the pitch slides from where it is and the envelope is NOT
; restarted from 0 (that used to click/dip on every glided note); a releasing
; voice re-attacks from its current level.
tn_glide_v
        lda voice_phase,x
        bne tn_legato
        ldy tmpA
        jsr note_audf8
        sta porta_cur,x
        jmp tn_start
tn_legato
        lda tmpA
        sta voice_note,x
        lda voice_phase,x
        cmp #PH_RELEASE
        bne tn_leg_done         ; still gated -> just slide
        lda #PH_ATTACK
        sta voice_phase,x
        lda #1
        sta voice_count,x
tn_leg_done
        rts

; ----------------------------------------------------------------------------
;  Arpeggiator: while a key is held and ARP > 0, retrigger a chord pattern
;  (root, +4, +7, +12) from the held note, one step every (16-rate) frames.
; ----------------------------------------------------------------------------
arp_tick
        lda arp_rate
        bne at_on
        rts                     ; ARP off
at_on
        lda note_idx
        cmp #$FD                ; pitched key held? ($FD = the drum key '1', which
        bcc at_held             ; must NOT arpeggiate -- it used to wrap the note
        lda #0                  ; index and play a random pitch); no key -> idle
        sta arp_step
        lda #1
        sta arp_timer
        lda #$FF                ; release the live gate (the sequencer's own gate
        sta held_voice          ; is untouched, so a running pattern keeps playing)
        rts
at_held
        dec arp_timer
        beq at_step
        rts
at_step
        lda #16                 ; reload step interval = 16 - rate (min 1)
        sec
        sbc arp_rate
        bne at_rok
        lda #1
at_rok
        sta arp_timer
        ldy octave              ; base = octave base + held semitone
        lda octave_base,y
        clc
        adc note_idx
        sta tmp2
        lda arp_mode            ; interval = arp_modes[mode*4 + step]
        asl
        asl
        clc
        adc arp_step
        tay
        lda arp_modes,y
        clc
        adc tmp2                ; note = base + interval
        jsr trig_live
        stx held_voice
        lda arp_step            ; advance pattern position 0..3
        clc
        adc #1
        and #3
        sta arp_step
        rts
; arpeggiator patterns, 4 steps each, indexed mode*4 + step
arp_modes
        .byte 0,4,7,12          ; 0 UP    (major arp up)
        .byte 12,7,4,0          ; 1 DOWN  (major arp down)
        .byte 0,3,7,12          ; 2 MINOR (minor arp up)
        .byte 0,12,0,12         ; 3 OCT   (octave jump)

; ----------------------------------------------------------------------------
;  Drum voice: a noise-percussion hit on channel 4 (its own subsystem, not the
;  ADSR voice engine). Triggered by a $FD sequencer step. DRUM param = decay
;  length (0 = off). 8-bit clock modes only (in 16-bit, channel 4 is a joined
;  high channel). drum_tick runs after update_sound and overrides channel 4
;  while a hit rings; when it ends, voice 3's normal output resumes.
; ----------------------------------------------------------------------------
DRUM_AUDF = $1E                 ; noise tone of the drum (fixed)
drum_hit
        lda drum_dec            ; DRUM = 0 -> off
        beq dh_off
        lda clock15             ; no drum in 16-bit mode (channel 4 is paired)
        cmp #2
        beq dh_off
        lda #15
        sta drum_level
        lda drum_dec            ; full level held for one decay interval first
        clc                     ; (+1: drum_tick runs later in this same frame
        adc #1                  ; and decrements it once before emitting)
        sta drum_timer
dh_off
        rts
drum_tick
        lda drum_level
        bne dt_active
        rts                     ; idle -> leave channel 4 to voice 3
dt_active
        lda drum_dec            ; DRUM turned off -> silence any ringing drum
        beq dt_kill
        lda clock15             ; 16-bit reclaimed channel 4 -> drop the drum
        cmp #2
        bne dt_decay
dt_kill
        lda #0
        sta drum_level
        rts
dt_decay
        dec drum_timer
        bne dt_emit
        lda drum_dec            ; reload decay interval (DRUM param)
        sta drum_timer
        dec drum_level
dt_emit
        lda #DRUM_AUDF
        sta AUDF1+6             ; channel 4 frequency
        lda drum_level          ; AUDC = distortion 0 (white-ish noise) | level
        sta AUDC1+6
        rts

; live drum hit from the '1' key: fire on a fresh press (read_keyboard sets
; note_idx=$FD while '1' is held). Recording captures the $FD via the normal
; sequencer path, so this just gives the immediate audible hit.
drum_key_tick
        lda note_idx
        cmp #$FD
        bne dk_up
        lda drum_key
        bne dk_done             ; still held -> no re-fire
        jsr drum_hit
        lda #1
        sta drum_key
        rts
dk_up
        lda #0
        sta drum_key
dk_done
        rts

; auto drum-machine: when RHYTHM>0, fire the drum every (16-RHYTHM) tempo
; beats (tempo beat = the sequencer step interval). While a pattern plays it
; counts the sequencer's own steps (locked to the pattern, restarts on START);
; otherwise it free-runs on the tempo. Needs DRUM>0 for the hit to sound.
drum_beat_tick
        lda drum_beat
        beq dbt_done            ; off
        lda seq_play            ; pattern running -> count the SEQUENCER's steps, so
        beq dbt_free            ; the rhythm locks to the pattern instead of drifting
        lda seq_stepped         ; against it (it used to free-run on its own timer)
        beq dbt_done
        bne dbt_beat
dbt_free
        dec dbeat_timer
        bne dbt_done
        lda #16                 ; reload one tempo beat = (16-tempo)*2 + 2 frames
        sec
        sbc tempo
        asl
        clc
        adc #2
        sta dbeat_timer
dbt_beat
        dec dbeat_cnt
        bne dbt_done
        lda #16                 ; reload spacing = 16 - DRUMBEAT (min 1) and fire
        sec
        sbc drum_beat
        bne dbt_sok
        lda #1
dbt_sok
        sta dbeat_cnt
        jsr drum_hit
dbt_done
        lda #0
        sta seq_stepped         ; consumed (set again by the next seq step)
        rts

; ----------------------------------------------------------------------------
;  Presets: 4 slots of the 18 sound params (everything except PRESET itself).
;  Selecting a slot with the PRESET knob LOADS it live; pressing FIRE while the
;  PRESET param is selected SAVES the current sound into the slot. The bank is
;  seeded from preset_factory at boot. param_lo/param_hi give each param's
;  address, so save/load just walk those tables.
; ----------------------------------------------------------------------------
preset_tick
        lda STRIG0              ; fire-now: STRIG0 active low (0 = pressed)
        eor #$01
        and #$01
        sta tmpA                ; tmpA = 1 if pressed (survives jsr preset_save,
                                ; which only touches tmp2 — NOT tmpA)
        ldx cur_param
        cpx #PRESET_IDX         ; PRESET param selected?
        bne pt_load
        lda tmpA
        beq pt_load
        lda preset_fp           ; require a fresh press (edge), not a hold
        bne pt_load
        jsr preset_save
        lda preset_slot         ; keep prev in sync so we don't reload after save
        sta prev_preset
pt_load
        lda tmpA                ; remember fire state for next-frame edge detect
        sta preset_fp
        lda preset_slot         ; selection changed -> load that slot
        cmp prev_preset
        beq pt_done
        sta prev_preset
        jsr preset_load
pt_done
        rts

; bank offset of the current slot (slot * NSAVE = slot*18) -> tmp2
preset_offset
        lda preset_slot
        asl                     ; *16
        asl
        asl
        asl
        clc
        adc preset_slot         ; *17
        clc
        adc preset_slot         ; *18 = NSAVE
        sta tmp2
        rts
preset_save
        lda #0                  ; flash text = "SAVED"
        sta flash_msg
        lda #40                 ; trigger the "SAVED" flash (~0.8s) on the PRESET cell
        sta saved_flash
        lda #$FF
        sta prev_disp+PRESET_IDX ; force the PRESET value cell to redraw -> "SAVED"
        jsr preset_offset
        ldx #0
ps_loop
        cpx #PRESET_IDX
        beq ps_skip             ; never save PRESET (the slot selector) into a slot
        lda param_lo,x
        sta srcptr
        lda param_hi,x
        sta srcptr+1
        ldy #0
        lda (srcptr),y          ; current param value
        ldy tmp2
        sta preset_bank,y       ; -> bank slot
        inc tmp2
ps_skip
        inx
        cpx #NPARAM
        bne ps_loop
        rts
preset_load
        jsr preset_offset
        ldx #0
pl_loop
        cpx #PRESET_IDX
        beq pl_skip             ; PRESET is not stored -> leave the selector alone
        lda param_lo,x
        sta srcptr
        lda param_hi,x
        sta srcptr+1
        ldy tmp2
        lda preset_bank,y       ; saved value
        ldy #0
        sta (srcptr),y          ; -> param
        inc tmp2
pl_skip
        inx
        cpx #NPARAM
        bne pl_loop
        rts
; factory patches: NSAVE(18) bytes each, in the saved-param order (all params in
; index order EXCEPT PRESET, which the save/load loop skips):
;   wave vol oct clk lfor lfod atk dec sus rel arp arpm det hpf glide tempo drum rhythm
preset_factory
        .byte 0,10,2,0,8,0, 0,2,8,3,0,0, 0,0,0,8,0,0        ; 0 INIT (== boot defaults)
        .byte 0,12,2,0,4,5, 6,4,14,8,0,0, 6,0,0,8,0,0       ; 1 PAD
        .byte 0,13,2,0,9,8, 0,2,10,3,0,0, 0,4,6,8,0,0       ; 2 LEAD (glide+HP)
        .byte 0,12,2,0,8,0, 0,0,8,2,9,0, 8,0,0,10,0,0       ; 3 ARP

update_sound
        lda sus_level
        cmp volume
        bcc us_susok
        lda volume
us_susok
        sta sus_clamp
        ; portamento step gate: advance the glide one step every porta_rate
        ; frames (off -> emit snaps to target)
        lda #0
        sta porta_step
        lda porta_rate
        beq us_porta_rdy
        dec porta_timer
        bne us_porta_rdy
        sta porta_timer         ; A still = porta_rate -> reload
        lda #1
        sta porta_step
us_porta_rdy
        ldx #0
us_voice
        lda voice_phase,x
        bne us_active_voice
        jmp us_output           ; idle voice -> level 0 -> silenced in us_output
us_active_voice
        ; GATE: a voice keeps sounding while the live key (held_voice) or the
        ; sequencer (seq_voice) holds it -- or, in UNISON, holds its pair partner.
        txa
        cmp held_voice
        beq us_tick
        cmp seq_voice
        beq us_tick
        ldy unison
        beq us_nogate
        eor #1                  ; partner index (held_voice=$FF never matches)
        cmp held_voice
        beq us_tick
        cmp seq_voice
        beq us_tick
us_nogate
        lda sustain_ped         ; OPTION held -> hold this voice, don't release
        bne us_tick
        lda voice_phase,x
        cmp #PH_RELEASE
        beq us_tick
        lda #PH_RELEASE
        sta voice_phase,x
        lda #1                  ; first release step THIS frame: the leftover
        sta voice_count,x       ; attack/decay count used to hold the level for
us_tick                         ; up to 16 more frames
        dec voice_count,x
        beq us_step
        jmp us_output
us_step
        ldy voice_phase,x
        lda us_jmp_lo-1,y
        sta adjptr
        lda us_jmp_hi-1,y
        sta adjptr+1
        jmp (adjptr)
us_release
        lda rel_rate
        clc
        adc #1
        sta voice_count,x
        lda voice_level,x
        beq us_rel_idle
        dec voice_level,x
        lda voice_level,x
        bne us_rel_done
us_rel_idle
        lda #PH_IDLE
        sta voice_phase,x
us_rel_done
        jmp us_output
us_attack
        lda atk_rate            ; ATTACK 0 = INSTANT: jump straight to the peak
        beq us_atk_peak         ; (it used to ramp 1 level/frame = 200ms at VOL 10,
        sta voice_count,x       ; so nothing could ever sound percussive).
        inc voice_level,x       ; ATTACK n: one level every n frames
        lda voice_level,x
        cmp volume
        bcc us_atk_done
us_atk_peak
        lda volume
        sta voice_level,x
        lda #PH_DECAY
        sta voice_phase,x
        lda dec_rate
        clc
        adc #1
        sta voice_count,x
us_atk_done
        jmp us_output
us_decay
        lda dec_rate
        clc
        adc #1
        sta voice_count,x
        lda voice_level,x
        cmp sus_clamp
        bcc us_dec_sus
        beq us_dec_sus
        dec voice_level,x
        lda voice_level,x
        cmp sus_clamp
        bne us_dec_done
us_dec_sus
        lda sus_clamp
        sta voice_level,x
        lda #PH_SUSTAIN
        sta voice_phase,x
us_dec_done
        jmp us_output
us_sustain
        lda #1
        sta voice_count,x
        lda sus_clamp
        sta voice_level,x
us_output
        lda clock15
        cmp #2
        bne us_out8
        jmp us_out16            ; 16-bit (joined-pair) path
us_out8
        ; ---- 8-bit output (4 voices, one channel each) ----
        lda voice_level,x
        bne us_emit8
        txa                     ; idle -> silence this channel
        asl
        tay
        lda #0
        sta AUDC1,y
        jmp us_next
us_emit8
        ldy voice_note,x
        jsr note_audf8          ; target AUDF for this note (per clock)
        sta tmpA
        lda porta_rate          ; --- portamento glide ---
        beq us_pt_snap          ; off -> snap to target
        lda porta_step
        beq us_pt_use           ; not a glide-step frame -> hold current
        lda porta_cur,x         ; step toward the target by max(1, distance/8):
        cmp tmpA                ; big leaps no longer crawl one AUDF unit at a
        beq us_pt_use           ; time (an octave at the bottom took ~2s even at
        bcs us_pt_dn            ; GLIDE 1), small ones still glide smoothly
        lda tmpA                ; cur < target
        sec
        sbc porta_cur,x
        lsr
        lsr
        lsr
        bne us_pt_up1
        lda #1
us_pt_up1
        clc
        adc porta_cur,x
        sta porta_cur,x
        jmp us_pt_use
us_pt_dn
        sec                     ; cur > target (A = cur)
        sbc tmpA
        lsr
        lsr
        lsr
        bne us_pt_dn1
        lda #1
us_pt_dn1
        sta tmp2
        lda porta_cur,x
        sec
        sbc tmp2
        sta porta_cur,x
        jmp us_pt_use
us_pt_snap
        lda tmpA
        sta porta_cur,x
us_pt_use
        lda porta_cur,x
        sta vfreq
        sta dv_audf
        ; vibrato, scaled to the note: offset * AUDF / 128. A fixed AUDF offset
        ; was ~1 semitone on low notes but 4+ semitones on high ones (and wrapped
        ; the byte at the top -> octave jumps); scaling keeps the depth musical
        ; everywhere, and add_clamp saturates instead of wrapping.
        lda lfo_offset
        sta dv_raw
        ldy #7
        jsr scale_off
        jsr add_clamp
        ; DETUNE: in unison the ODD voice of each pair is pulled flat by
        ; detune * AUDF / 512 (~0..3% -> a chorus beat), the even voice stays in tune
        lda unison
        beq us_nodet
        txa
        and #1
        beq us_nodet
        lda detune
        sta dv_raw
        ldy #9
        jsr scale_off
        bne us_det_on           ; offset rounds to 0 (high note / small DETUNE):
        txa                     ; MUTE the partner. Two channels at the identical
        asl                     ; pitch can sit out of phase and CANCEL in POKEY's
        tay                     ; summed output (near-silence) -- a copy adds
        lda #0                  ; nothing, so drop it
        sta AUDC1,y
        jmp us_next
us_det_on
        jsr add_clamp
us_nodet
        ldy wave_idx            ; GRIT/BUZZ: dodge the silent dividers (tables below)
        dey
        beq us_dd               ; 1 GRIT
        dey
        bne us_buzz_ok          ; 0 SQUARE / 3 NOISE: no dead dividers
us_dd
        lda vfreq
        lsr
        lsr
        lsr
        tay                     ; Y = AUDF >> 3 (bitmap byte)
        lda vfreq
        and #7
        sta tmp2
        lda wave_idx
        cmp #1
        beq us_ddgrit
        lda clock15
        bne us_bz15
        lda buzz_dead_n,y
        jmp us_bzchk
us_ddgrit
        lda grit_dead,y         ; GRIT: same set in NORMAL and 15 KHZ
        jmp us_bzchk
us_bz15
        lda buzz_dead_15,y
us_bzchk
        ldy tmp2
        and bitmask_tab,y
        beq us_buzz_ok
        txa                     ; dead divider -> move ONE step: a base (even)
        lsr                     ; voice goes sharper, an odd one (the unison
        bcs us_dd_up            ; partner, which sits flatter) goes flatter, so
        dec vfreq               ; a dodged base can't land on its partner's AUDF
        jmp us_buzz_ok          ; (dead values are >= 4 and >= 5 apart: no wrap,
us_dd_up                        ; and the neighbour is never dead)
        inc vfreq
us_buzz_ok
        ldy wave_idx
        lda wave_base,y
        ora voice_level,x
        sta vctl
        txa
        asl
        tay
        lda vfreq
        sta AUDF1,y
        lda vctl
        sta AUDC1,y
        jmp us_next
        ; ---- 16-bit output: voice x -> channel pair (2x lo, 2x+1 hi) ----
        ; AUDF lo->lo channel, hi->hi channel; volume on the HIGH channel.
us_out16
        txa
        asl
        asl
        tay                     ; Y = x*4 = low-channel offset
        lda voice_level,x
        bne us_emit16
        lda #0                  ; idle -> silence both channels of the pair
        sta AUDC1,y
        sta AUDC1+2,y
        jmp us_next
us_emit16
        ldy voice_note,x        ; N = chrom16[note]
        lda chrom16_lo,y
        sta nlo
        lda chrom16_hi,y
        sta nhi
        ; 16-bit notes use a big AUDF (hundreds..thousands), so the raw +-7 LFO /
        ; +-9 detune offsets that are huge in 8-bit are inaudible here. Scale them
        ; to the note: base8 = AUDF16 >> 6, then offset' = offset * base8 makes the
        ; wobble a fixed % of pitch at any note (and can't wrap a high note).
        lda nhi
        asl
        asl
        sta base8               ; nhi << 2  (max ~208)
        lda nlo
        lsr
        lsr
        lsr
        lsr
        lsr
        lsr                     ; nlo >> 6  (0..3)
        clc
        adc base8
        sta base8               ; base8 = AUDF16 >> 6
        lda base8               ; vibrato, scaled to the note: offset * AUDF16/128
        pha                     ; (same depth per DEPTH step as the 8-bit path)
        lsr
        sta base8
        lda lfo_offset
        jsr add_scaled16        ; (preserves X = voice index)
        pla
        sta base8
        lda unison              ; detune (unison partner = odd voice), scaled
        beq us16_nodet          ; to the note: detune * (AUDF16 >> 9)
        txa
        and #1
        beq us16_nodet
        lda base8
        pha
        lsr
        lsr
        lsr
        sta base8
        bne us16_det_on         ; scaled step 0 -> identical pitch -> mute the
        pla                     ; partner pair (phase cancellation, see 8-bit)
        sta base8
        txa
        asl
        asl
        tay
        lda #0
        sta AUDC1,y
        sta AUDC1+2,y
        jmp us_next
us16_det_on
        lda detune
        jsr add_scaled16
        pla
        sta base8
us16_nodet
        jsr dodge16             ; GRIT/BUZZ: step off a silent 16-bit divider
        ldy wave_idx            ; AUDC for the audible (high) channel
        lda wave_base,y
        ora voice_level,x
        sta vctl
        txa
        asl
        asl
        tay                     ; Y = x*4
        lda nlo
        sta AUDF1,y             ; low byte -> low channel
        lda #0
        sta AUDC1,y             ; low channel silent
        lda nhi
        sta AUDF1+2,y           ; high byte -> high channel
        lda vctl
        sta AUDC1+2,y           ; output on high channel
us_next
        inx
        cpx vlimit
        beq us_loopdone
        jmp us_voice
us_loopdone
        ldx clock15
        lda audctl_tab,x
        ; high-pass filter (8-bit modes): channel 1 is high-passed, clocked by
        ; channel 3. Sacrifice voice 2's channel 3 as the (silent) cutoff clock.
        ; Higher HPF -> smaller AUDF3 -> higher cutoff -> more low-end removed.
        ldy hpf_cut
        beq us_nohp
        cpx #2                  ; not available in 16-bit (channel 3 is paired)
        beq us_nohp
        ora #$04                ; AUDCTL bit2: high-pass ch1 via ch3
        ldy drum_dec            ; DRUM off -> ch4 is free: also high-pass ch2 via
        bne us_hp1              ; ch4 (bit1), so voices 0 AND 1 are both filtered
        ora #$02                ; (the allocator limits notes to them: alim)
us_hp1
        sta AUDCTL
        lda #16                 ; AUDF3 = (16 - HPF) * 4  (cutoff clock)
        sec
        sbc hpf_cut
        asl
        asl
        sta AUDF1+4             ; channel 3 frequency = cutoff
        ldy #$A0                ; pure tone, volume 0 -> runs as clock, silent
        sty AUDC1+4             ; channel 3 control
        ldy drum_dec
        bne us_hp_done
        sta AUDF1+6             ; channel 4 = the same cutoff clock for ch2
        lda #$A0
        sta AUDC1+6
us_hp_done
        rts
us_nohp
        sta AUDCTL
        rts
audctl_tab
        .byte $00,$01,$78       ; NORMAL / 15kHz / 16-bit (join+1.79MHz both pairs)

us_jmp_lo
        .byte <us_attack, <us_decay, <us_sustain, <us_release
us_jmp_hi
        .byte >us_attack, >us_decay, >us_sustain, >us_release

wait_vbl
        ldx RTCLOK+2            ; spin until the OS VBI ticks the frame counter, so the
wv_l
        cpx RTCLOK+2           ; frame's drawing starts at the top of the display
        beq wv_l               ; (tear-free panel updates)
        rts

; add_scaled16: nlo:nhi += (signed A) * base8, as a signed 16-bit add. Used by the
; 16-bit output path to apply LFO vibrato and detune scaled to the note's pitch.
; A = signed offset (small, +-0..15). Preserves X. Clobbers A/Y.
add_scaled16
        sta scl_sgn             ; remember the sign
        bne as_go
        rts                     ; offset 0 -> nothing
as_go
        bpl as_pos
        eor #$FF                ; A = magnitude of a negative offset
        clc
        adc #1
as_pos
        tay                     ; Y = magnitude (loop count)
        lda #0
        sta acclo
        sta acchi
as_mul
        clc                     ; acc += base8  (acc = base8 * magnitude)
        lda acclo
        adc base8
        sta acclo
        lda acchi
        adc #0
        sta acchi
        dey
        bne as_mul
        lda scl_sgn
        bmi as_sub
        clc                     ; positive -> nlo:nhi += acc
        lda nlo
        adc acclo
        sta nlo
        lda nhi
        adc acchi
        sta nhi
        rts
as_sub
        sec                     ; negative -> nlo:nhi -= acc
        lda nlo
        sbc acclo
        sta nlo
        lda nhi
        sbc acchi
        sta nhi
        rts

; ----------------------------------------------------------------------------
;  LFO (vibrato): a phase accumulator. RATE picks the phase increment per frame
;  (lfo_inc: ~0.2 Hz .. ~10.5 Hz at 50 fps), DEPTH the amplitude. The old
;  triangle-counter LFO tied the speed to the depth (full depth could not go
;  faster than ~1.8 Hz, too slow for a vibrato); now they are independent.
;  lfo_offset = round(tri * depth / 128), tri = -64..+63 -> -8..+8 at DEPTH 15.
; ----------------------------------------------------------------------------
lfo_tick
        lda lfo_depth           ; depth 0 -> LFO fully off, instantly flat
        bne lt_on
        sta lfo_offset
        rts
lt_on
        ldy lfo_rate
        lda lfo_phase
        clc
        adc lfo_inc,y
        sta lfo_phase
        clc
        adc #64                 ; q = phase+64 -> phase 0 is the rising zero crossing
        bpl lt_up               ; q 0..127 -> rising half
        eor #$FF                ; q 128..255 -> 127..0 (falling half)
lt_up
        sec
        sbc #64                 ; tri = -64..+63
        php                     ; remember the sign
        bpl lt_mag
        eor #$FF
        clc
        adc #1
lt_mag
        sta dv_audf             ; |tri| * depth / 128 (rounded)
        lda lfo_depth
        sta dv_raw
        ldy #7
        jsr scale_off
        plp
        bpl lt_set
        eor #$FF
        clc
        adc #1
lt_set
        sta lfo_offset
        rts
lfo_inc                         ; phase step per frame for LFO RATE 0..15
        .byte 1,2,3,4,6,8,10,13,16,20,24,28,33,39,46,54

; scale_off: A = signed round(dv_raw * dv_audf / 2^Y), dv_raw = -15..+15,
; dv_audf = 0..255, Y = shift (>= 1). Shift-and-add over the 4-bit magnitude.
; Preserves X. Used to scale vibrato/detune offsets to the note's pitch.
scale_off
        lda dv_raw
        bne so_go
        rts                     ; 0 -> 0
so_go
        bpl so_pos
        eor #$FF
        clc
        adc #1
so_pos
        sta sc_mag
        lda #0
        sta acclo
        sta acchi
        sta sc_bh
        lda dv_audf
        sta sc_bl
so_mul
        lsr sc_mag
        bcc so_nadd
        clc
        lda acclo
        adc sc_bl
        sta acclo
        lda acchi
        adc sc_bh
        sta acchi
so_nadd
        asl sc_bl
        rol sc_bh
        lda sc_mag
        bne so_mul
        clc                     ; rounding: + 2^(Y-1)
        lda acclo
        adc so_rnd_lo,y
        sta acclo
        lda acchi
        adc so_rnd_hi,y
        sta acchi
so_sh
        lsr acchi
        ror acclo
        dey
        bne so_sh
        lda dv_raw
        bpl so_out
        lda acclo
        eor #$FF
        clc
        adc #1
        rts
so_out
        lda acclo
        rts

so_rnd_lo                       ; 2^(Y-1) for Y = 0..9 (only 7 and 9 used)
        .byte 0,1,2,4,8,16,32,64,128,0
so_rnd_hi
        .byte 0,0,0,0,0,0,0,0,0,1

; add_clamp: vfreq += signed A, saturating at 0 / 255 (never wraps). Preserves X.
add_clamp
        cmp #0
        beq ac_done
        bmi ac_neg
        clc
        adc vfreq
        bcc ac_st
        lda #$FF                ; overflow -> lowest pitch the byte allows
        bne ac_st
ac_neg
        clc
        adc vfreq               ; carry set <=> vfreq >= |A| (no borrow)
        bcs ac_st
        lda #0                  ; underflow -> highest pitch
ac_st
        sta vfreq
ac_done
        rts

; ============================================================================
;  GR.8 SETUP
; ============================================================================
gr8_init
        jsr build_linetab
        jsr clear_fb
        lda #$00                ; black background + border
        sta COLOR2
        sta COLOR4
        lda #$0E                ; bright foreground (luminance in hi-res)
        sta COLOR1
        lda #<dlist
        sta SDLSTL
        lda #>dlist
        sta SDLSTL+1
        lda #$22                ; normal width + screen DMA (OS VBI -> DMACTL)
        sta SDMCTL
        ; colour bands (DLI) + PMG are installed by hi_init right after this
        rts

; build the 192-entry scan-line address table (hides the FB1/FB2 split)
build_linetab
        lda #<FB1
        sta scrptr
        lda #>FB1
        sta scrptr+1
        ldx #0
blt1
        lda scrptr
        sta linetab_lo,x
        lda scrptr+1
        sta linetab_hi,x
        clc
        lda scrptr
        adc #40
        sta scrptr
        bcc blt1n
        inc scrptr+1
blt1n
        inx
        cpx #102
        bne blt1
        lda #<FB2
        sta scrptr
        lda #>FB2
        sta scrptr+1
blt2
        lda scrptr
        sta linetab_lo,x
        lda scrptr+1
        sta linetab_hi,x
        clc
        lda scrptr
        adc #40
        sta scrptr
        bcc blt2n
        inc scrptr+1
blt2n
        inx
        cpx #192
        bne blt2
        rts

; zero the framebuffer ($4000-$5FFF, 8K, covers both regions)
clear_fb
        lda #<FB1
        sta scrptr
        lda #>FB1
        sta scrptr+1
        lda #0
        ldx #32
        tay
cf_l
        sta (scrptr),y
        iny
        bne cf_l
        inc scrptr+1
        dex
        bne cf_l
        rts

; ============================================================================
;  GRAPHICS PRIMITIVES
; ============================================================================
; set one pixel: x = xhi:xlo (0..319), y = py (0..191)
plot
        lda xlo
        lsr
        lsr
        lsr
        sta tmpA                ; xlo>>3
        lda xhi
        beq pl_nohi
        lda tmpA
        clc
        adc #32                 ; + 256/8
        sta tmpA
pl_nohi
        ldy py
        lda linetab_lo,y
        clc
        adc tmpA
        sta scrptr
        lda linetab_hi,y
        adc #0
        sta scrptr+1
        lda xlo
        and #7
        tax
        lda bitmask_tab,x
        ldy pmode
        bne pl_clear
        ldy #0
        ora (scrptr),y
        sta (scrptr),y
        rts
pl_clear
        eor #$FF
        ldy #0
        and (scrptr),y
        sta (scrptr),y
        rts

; horizontal run of A pixels from (xlo:xhi,py), advancing x
hline
        sta s0
hl_l
        jsr plot
        inc xlo
        bne hl_nc
        inc xhi
hl_nc
        dec s0
        bne hl_l
        rts

; vertical run of A pixels from (xlo:xhi,py) downward
vline
        sta s0
vl_l
        jsr plot
        inc py
        dec s0
        bne vl_l
        rts

; rectangle outline: left=xlo:xhi, top=py, width=rw, height=rh
rect
        lda xlo
        sta r_x
        lda xhi
        sta r_xh
        lda py
        sta r_y
        lda rw                  ; top edge
        jsr hline
        lda r_x                 ; bottom edge
        sta xlo
        lda r_xh
        sta xhi
        lda r_y
        clc
        adc rh
        sec
        sbc #1
        sta py
        lda rw
        jsr hline
        lda r_x                 ; left edge
        sta xlo
        lda r_xh
        sta xhi
        lda r_y
        sta py
        lda rh
        jsr vline
        clc                     ; right edge x = left + rw - 1
        lda r_x
        adc rw
        sta xlo
        lda r_xh
        adc #0
        sta xhi
        sec
        lda xlo
        sbc #1
        sta xlo
        lda xhi
        sbc #0
        sta xhi
        lda r_y
        sta py
        lda rh
        jsr vline
        rts

; filled rectangle: left=xlo:xhi, top=py, width=rw, height=rh
fillrect
        lda xlo
        sta r_x
        lda xhi
        sta r_xh
        ldx rh
fr_l
        lda r_x
        sta xlo
        lda r_xh
        sta xhi
        txa
        pha
        lda rw
        jsr hline
        pla
        tax
        inc py
        dex
        bne fr_l
        rts

; ============================================================================
;  TEXT (blit 8x8 ROM-font glyphs; screen-code index)
; ============================================================================
; blit glyph bc_code at byte column bc_col, scan line bc_scan (EOR bc_inv)
; uses scrptr for the font pointer so the caller's srcptr (string) survives
blit_char
        lda bc_code
        sta s0
        lda #0
        sta s1
        asl s0
        rol s1
        asl s0
        rol s1
        asl s0
        rol s1                  ; s1:s0 = code*8
        lda s0
        sta scrptr
        lda s1
        clc
        adc #>ROMFONT
        sta scrptr+1
blit_glyph                      ; alt entry: scrptr already -> an 8-byte glyph bitmap
        ldx #0
bc_l
        txa
        clc
        adc bc_scan
        tay
        lda linetab_lo,y
        clc
        adc bc_col
        sta adjptr
        lda linetab_hi,y
        adc #0
        sta adjptr+1
        txa
        tay
        lda (scrptr),y
        eor bc_inv
        ldy bc_mode
        beq bc_set
        eor #$FF                ; clear mode: dest AND (NOT glyph)
        ldy #0
        and (adjptr),y
        sta (adjptr),y
        jmp bc_step
bc_set
        ldy #0
        sta (adjptr),y
bc_step
        inx
        cpx #8
        bne bc_l
        rts

; print $FF-terminated screen-code string srcptr at bc_col,bc_scan
print_strz
        lda #0
        sta psi
ps_l
        ldy psi
        lda (srcptr),y
        cmp #$FF
        beq ps_done
        sta bc_code
        jsr blit_char
        inc bc_col
        inc psi
        jmp ps_l
ps_done
        rts

; print pcnt screen-code bytes from srcptr at bc_col,bc_scan
print_n
        lda #0
        sta psi
pn_l
        ldy psi
        lda (srcptr),y
        sta bc_code
        jsr blit_char
        inc bc_col
        inc psi
        lda psi
        cmp pcnt
        bne pn_l
        rts

; draw A (0..99) as two digits at bc_col,bc_scan (advances bc_col by 2)
num2
        ldx #0
n2_l
        cmp #10
        bcc n2_done
        sec
        sbc #10
        inx
        jmp n2_l
n2_done
        pha
        txa
        clc
        adc #$10
        sta bc_code
        jsr blit_char
        inc bc_col
        pla
        clc
        adc #$10
        sta bc_code
        jsr blit_char
        inc bc_col
        rts

; ============================================================================
;  KNOB  (ring + pointer; centre kcx,kcy, position kfrm 0..15)
; ============================================================================
draw_knob
        jsr clr_knob_box
        lda #0
        sta pmode
        sta xhi
        ldx #0
dkc
        stx s_dy
        lda hw_tab,x
        sta s0                  ; half-width for this row
        lda kcy                 ; upper row cy-dy
        sec
        sbc s_dy
        sta py
        lda kcx
        sec
        sbc s0
        sta xlo
        jsr plot
        lda kcx
        clc
        adc s0
        sta xlo
        jsr plot
        lda kcy                 ; lower row cy+dy
        clc
        adc s_dy
        sta py
        lda kcx
        sec
        sbc s0
        sta xlo
        jsr plot
        lda kcx
        clc
        adc s0
        sta xlo
        jsr plot
        ldx s_dy
        inx
        cpx #7
        bne dkc
        ldx kfrm                ; pointer: rim, mid, centre
        lda kcx
        clc
        adc kn_ex,x
        sta xlo
        lda kcy
        clc
        adc kn_ey,x
        sta py
        jsr plot
        ldx kfrm
        lda kcx
        clc
        adc kn_mx,x
        sta xlo
        lda kcy
        clc
        adc kn_my,x
        sta py
        jsr plot
        lda kcx
        sta xlo
        lda kcy
        sta py
        jsr plot
        rts

; clear a 3-byte x 14-row box around the knob centre (erase before redraw)
clr_knob_box
        lda kcx
        lsr
        lsr
        lsr
        sta s0                  ; start byte column = the ring's own column. (It
                                ; used to start one column further left, wiping the
                                ; last letter of 9-char labels: "LFO DEPT", "HP FILTE")
        lda kcy
        sec
        sbc #7
        sta s1                  ; top scan line
        ldx #14
ckb_row
        ldy s1
        lda linetab_lo,y
        clc
        adc s0
        sta scrptr
        lda linetab_hi,y
        adc #0
        sta scrptr+1
        lda #0
        ldy #0
        sta (scrptr),y
        ldy #1
        sta (scrptr),y
        ldy #2
        sta (scrptr),y
        inc s1
        dex
        bne ckb_row
        rts

; ============================================================================
;  STATIC LAYOUT  (drawn once)
; ============================================================================
draw_static_gfx
        lda #0
        sta bc_inv
        sta bc_mode
        ; title
        lda #<txt_title
        sta srcptr
        lda #>txt_title
        sta srcptr+1
        lda #11
        sta bc_col
        lda #0
        sta bc_scan
        jsr print_strz
        ; (parameter labels are drawn per-page by update_display on page change)
        ; NOTE label (top-right, on the title line)
        lda #<txt_note
        sta srcptr
        lda #>txt_note
        sta srcptr+1
        lda #30
        sta bc_col
        lda #0
        sta bc_scan
        jsr print_strz
        jsr draw_keyboard
        rts

draw_keyboard
        ; white keys: 10 FILLED rectangles, 28x56, pitch 30, from x=10
        lda #0
        sta pmode
        lda #10
        sta wxl
        lda #0
        sta wxh
        ldx #0
dkw
        stx s_kc
        lda wxl
        sta xlo
        lda wxh
        sta xhi
        lda #KBTOP
        sta py
        lda #28
        sta rw
        lda #56
        sta rh
        jsr fillrect
        clc
        lda wxl
        adc #30
        sta wxl
        lda wxh
        adc #0
        sta wxh
        ldx s_kc
        inx
        cpx #10
        bne dkw
        ; black keys: CLEAR 7 rectangles, 16x34 (black notches at the top)
        lda #$FF
        sta pmode
        ldx #0
dkb
        stx s_kc
        lda blackx_lo,x
        sta xlo
        lda blackx_hi,x
        sta xhi
        lda #KBTOP
        sta py
        lda #16
        sta rw
        lda #34
        sta rh
        jsr fillrect
        ldx s_kc
        inx
        cpx #7
        bne dkb
        lda #0
        sta pmode
        sta bc_inv
        ; white-key letters ON the keys (black on white)
        lda #$FF
        sta bc_mode
        ldx #0
dwl
        stx s_kc
        lda white_lblcol,x
        sta bc_col
        lda #KBTOP+36
        sta bc_scan
        lda white_lblch,x
        sta bc_code
        jsr blit_char
        ldx s_kc
        inx
        cpx #10
        bne dwl
        ; black-key numbers ON the black keys (white on black)
        lda #0
        sta bc_mode
        ldx #0
dbl
        stx s_kc
        lda black_lblcol,x
        sta bc_col
        lda #KBTOP+4
        sta bc_scan
        lda black_lblch,x
        sta bc_code
        jsr blit_char
        ldx s_kc
        inx
        cpx #7
        bne dbl
        rts

; ============================================================================
;  PER-FRAME DISPLAY
; ============================================================================
; redraw only the widgets whose value changed this frame (no per-frame
; clear/redraw -> no flicker, low cost).
update_display
        lda #0
        sta bc_inv
        sta bc_mode
        ; page ranges: 0 = 0..11 (VOICE), 1 = 12..15 (FX/PATCH),
        ; 2 = 16..NPARAM-1 (SEQUENCER: TEMPO/DRUM/RHYTHM + step grid)
        lda cur_param
        cmp #PER_PAGE
        bcc ud_pg0
        cmp #PG2BASE
        bcc ud_pg1
        lda #PG2BASE            ; page 2
        sta pg_base
        lda #NPARAM
        sta pg_end
        lda #2
        sta page
        jmp ud_pgset
ud_pg1
        lda #PER_PAGE           ; page 1 (FX/PATCH)
        sta pg_base
        lda #PG2BASE
        sta pg_end
        lda #1
        sta page
        jmp ud_pgset
ud_pg0
        lda #0
        sta pg_base
        sta page
        lda #PER_PAGE
        sta pg_end
ud_pgset
        ; page change -> clear panel, redraw labels, force value + marker redraw
        lda page
        cmp prev_page
        beq ud_pgsame
        sta prev_page
        lda #8                  ; PROGRESSIVE redraw (ud_progress): the panel
        sta rd_clr              ; is cleared in chunks, then the labels, then
        lda pg_base             ; the values one per frame -- a full page used to
        sta rd_lbl              ; take ~260k cycles in ONE pass (10 frames with
        ldx pg_base             ; the sequencer/arp/envelopes frozen)
        lda #$FF
ud_rst
        sta prev_disp,x
        inx
        cpx pg_end
        bne ud_rst
        lda cur_param           ; labels already drawn (focused) above -> sync
        sta prev_param          ; prev_param so ud_pgsame doesn't redraw them again
        lda #$FF
        sta prev_spos           ; force sequencer grid/transport redraw on page 2
        sta prev_splay
        sta prev_srec
        lda #1
        sta seq_dirty
        ldx #3                  ; clear_panel wiped the VU bars -> redraw from 0
        lda #0
ud_pgvm
        sta prev_vmeter,x
        dex
        bpl ud_pgvm
ud_pgsame
        jsr ud_progress         ; C=1: page still being cleared / labelled
        bcc ud_ready
ud_busy
        jsr hint_update
        jmp ud_donote0          ; (meters/grid wait: the clear would wipe them)
ud_ready
        ; focus highlight: when the selection moves, redraw just the old and the
        ; new label (it used to redraw the whole page's labels: ~90k cycles)
        lda cur_param
        cmp prev_param
        beq ud_nomk
        jsr focus_labels        ; (two labels: the rest of the panel waits a frame)
        rts
ud_nomk
        ; per-parameter value redraw on change (current page only)
        ldx pg_base
ud_pl
        stx s_kc
        lda p_vaddr_lo,x
        sta srcptr
        lda p_vaddr_hi,x
        sta srcptr+1
        ldy #0
        lda (srcptr),y          ; current value
        cmp prev_disp,x
        beq ud_pn
        sta prev_disp,x
        jsr draw_param          ; ONE widget per frame (a preset load or a page
        rts                     ; change redraws 4-12 of them, ~10k cycles each;
                                ; grid, hint, meters and note name wait a frame)
ud_pn
        ldx s_kc
        inx
        cpx pg_end
        bne ud_pl
        ; sequencer grid (step cells + play head + transport) on the last page
        lda page
        cmp #2
        bne ud_noseq
        lda seq_dirty           ; a full grid redraw (16 cells) is heavy: skip
        pha                     ; the meters in that frame
        jsr seq_draw
        pla
        beq ud_noseq
        rts                     ; (full grid: the rest waits a frame)
ud_noseq
        jsr hint_update         ; context-sensitive hint line above the keyboard
        lda note_idx            ; a note change (name + key indicator) takes this
        cmp prev_note           ; frame's slot; the meters catch up next frame
        bne ud_donote0
        jmp draw_meters         ; per-voice VU bars (both pages)
ud_donote0
        ; NOTE name + active-key indicator (on note change)
        lda note_idx
        cmp prev_note
        beq ud_donote
        sta prev_note
        jsr draw_note
        jsr key_indicator
ud_donote
        rts

; ----------------------------------------------------------------------------
;  Sequencer page (page 2) display: 16 step cells (block = note, '.' = rest),
;  a play-head marker above the active step, and PLAY/STOP + REC status.
; ----------------------------------------------------------------------------
seq_draw
        lda #0
        sta bc_inv
        sta bc_mode
        lda seq_dirty           ; full step grid redraw when the pattern changed
        beq sd_nogrid
        lda #0
        sta seq_dirty
        ldx #0
        lda #0                  ; custom step glyphs draw as-is (no inverse)
        sta bc_inv
        ldx #0
sd_cell
        stx s_kc
        txa                     ; col = 4 + step*2
        asl
        clc
        adc #4
        sta bc_col
        lda #56
        sta bc_scan
        ldx s_kc
        ; map the step value -> custom-glyph index (0 rest,1 note,2 tie,3 drum)
        lda seq_notes,x
        cmp #$FF
        bne sd_n1
        lda #0                  ; rest -> dot
        beq sd_putcell
sd_n1
        cmp #$FE
        bne sd_n2
        lda #2                  ; tie -> bar
        bne sd_putcell
sd_n2
        cmp #$FD
        bne sd_note
        lda #3                  ; drum -> diamond
        bne sd_putcell
sd_note
        lda #1                  ; pitched note -> filled square
sd_putcell
        asl                     ; index*8 -> offset into seq_glyphs (8 bytes each)
        asl
        asl
        clc
        adc #<seq_glyphs
        sta scrptr
        lda #0
        adc #>seq_glyphs
        sta scrptr+1
        jsr blit_glyph          ; blit our custom 8x8 bitmap at bc_col/bc_scan
        ldx s_kc
        inx
        cpx #16
        bne sd_cell
sd_nogrid
        lda seq_play            ; transport text on change
        cmp prev_splay
        bne sd_txt
        lda seq_rec
        cmp prev_srec
        beq sd_phead
sd_txt
        lda seq_play
        sta prev_splay
        lda seq_rec
        sta prev_srec
        lda seq_play
        beq sd_stop
        lda #<txt_play
        sta srcptr
        lda #>txt_play
        sta srcptr+1
        jmp sd_pput
sd_stop
        lda #<txt_stop
        sta srcptr
        lda #>txt_stop
        sta srcptr+1
sd_pput
        lda #4
        sta bc_col
        lda #72
        sta bc_scan
        jsr print_strz
        lda seq_rec
        beq sd_norec
        lda #<txt_rec
        sta srcptr
        lda #>txt_rec
        sta srcptr+1
        jmp sd_rput
sd_norec
        lda #<txt_blk3
        sta srcptr
        lda #>txt_blk3
        sta srcptr+1
sd_rput
        lda #10
        sta bc_col
        lda #72
        sta bc_scan
        jsr print_strz
sd_phead
        ; the ↓ head marks the active step: the WRITE head during step entry
        ; (rec armed + stopped), else the PLAY/clock head (playback or real-time).
        lda seq_rec
        beq sd_ph_useplay
        lda seq_play
        bne sd_ph_useplay       ; real-time record -> clock head, not write head
        lda seq_wpos
        jmp sd_ph_have
sd_ph_useplay
        lda seq_pos
sd_ph_have
        sta tmpA                ; tmpA = step to mark (survives blit_char)
        cmp prev_spos
        beq sd_done
        lda prev_spos
        cmp #16
        bcs sd_ph_new           ; previous head invalid ($FF) -> nothing to erase
        asl
        clc
        adc #4
        sta bc_col
        lda #48
        sta bc_scan
        lda #$00
        sta bc_code
        jsr blit_char
sd_ph_new
        lda tmpA
        asl
        clc
        adc #4
        sta bc_col
        lda #48
        sta bc_scan
        lda #$5D                ; down-arrow marker (distinct from note blocks)
        sta bc_code
        jsr blit_char
        lda tmpA
        sta prev_spos
sd_done
        rts

; ----------------------------------------------------------------------------
;  Per-voice level meters: 4 horizontal VU bars at scan 9-13, bar width =
;  voice envelope level * 3 px. Drawn INCREMENTALLY -- each frame only the
;  delta between the old and new level is set/cleared, so meters animating
;  with the envelopes cost a few pixels per voice, not a full redraw.
; ----------------------------------------------------------------------------
draw_meters
        ldx #0
dm_loop
        stx s_kc
        lda voice_level,x
        cmp prev_vmeter,x
        bne dm_go               ; (C from this cmp survives bne/jmp)
        jmp dm_next
dm_go
        ; BALLISTICS: move the bar at most ONE level per frame toward the voice.
        ; Drawing is per-pixel, so a full jump (instant ATTACK 0 -> 12 levels =
        ; 36px x 5 rows, twice in unison) blew the frame budget and slipped the
        ; sequencer/arp clocks by a frame. One level/frame bounds the cost.
        bcc dm_fall
        lda prev_vmeter,x       ; rising -> old + 1
        clc
        adc #1
        jmp dm_lim
dm_fall
        lda prev_vmeter,x       ; falling -> old - 1
        sec
        sbc #1
dm_lim
        ldy prev_vmeter,x       ; old level
        sty tmp2
        sta prev_vmeter,x       ; store new
        cmp tmp2                ; new - old
        bcs dm_rise
        lda #$FF                ; level fell -> CLEAR from new to old
        sta pmode
        lda tmp2
        sta dm_hi               ; hi = old
        lda prev_vmeter,x
        sta dm_lo               ; lo = new
        jmp dm_calc
dm_rise
        lda #0                  ; level rose -> SET from old to new
        sta pmode
        lda tmp2
        sta dm_lo               ; lo = old
        lda prev_vmeter,x
        sta dm_hi               ; hi = new
dm_calc
        ldx s_kc
        lda dm_lo               ; xlo = met_x[v] + lo*3
        asl
        clc
        adc dm_lo
        clc
        adc met_x,x
        sta xlo
        lda #0
        sta xhi
        lda dm_hi               ; rw = (hi - lo)*3
        sec
        sbc dm_lo
        sta tmpA
        asl
        clc
        adc tmpA
        sta rw
        lda #9
        sta py
        lda #5
        sta rh
        jsr fillrect
dm_next
        ldx s_kc
        inx
        cpx #4
        beq dm_end
        jmp dm_loop
dm_end
        lda #0
        sta pmode
        rts
met_x   .byte 4,72,140,208

; clear the panel area (scan 8..123); leaves title row and keyboard intact
; draw one parameter label
draw_label1                     ; X = param: its label (focus = inverse) + strike
        lda #0
        sta bc_inv
        sta bc_mode
        stx s_kc
        lda p_lblptr_lo,x
        sta srcptr
        lda p_lblptr_hi,x
        sta srcptr+1
        lda p_lblcol,x
        sta bc_col
        lda p_scan,x
        sta bc_scan
        lda p_hl,x
        sta hl_idx
        lda p_hl_shift,x        ; is this param's shortcut a Shift+letter?
        sta hl_shift
        lda #0                  ; focus highlight: inverse the selected param's label
        cpx cur_param
        bne dpgl_inv
        lda #$FF
dpgl_inv
        sta pl_inv
        jsr print_label         ; (leaves bc_col at the label's end column)
        lda clock15             ; 16-bit mode disables some FX -> strike them through
        cmp #2
        bne dpgl_next
        ldx s_kc
        lda p_inert16,x
        beq dpgl_next
        jsr draw_strike
dpgl_next
        rts

; strike a horizontal line through the label just drawn (cols p_lblcol..bc_col at
; the cell's middle row) -> the "this control is inert in 16-bit mode" marker.
draw_strike
        lda bc_scan
        clc
        adc #3
        tay
        lda linetab_lo,y
        sta adjptr
        lda linetab_hi,y
        sta adjptr+1
        ldx s_kc
        ldy p_lblcol,x
ds_l
        cpy bc_col
        bcs ds_done
        lda pl_inv              ; normal label: a lit line; focused (inverse)
        eor #$FF                ; label: a dark line (a lit one was invisible)
        sta (adjptr),y
        iny
        jmp ds_l
ds_done
        rts

; Print a label. The char at index hl_idx is the shortcut key, drawn highlighted
; (HL_STYLE 1 = underline). pl_inv ($FF) renders the whole label in inverse video
; -> the FOCUS highlight for the selected param (underline=shortcut, inverse=focus).
print_label
        lda #0
        sta psi
        lda pl_inv              ; base inverse for every cell (focus highlight)
        sta bc_inv
pl_l
        ldy psi
        lda (srcptr),y
        cmp #$FF
        beq pl_done
        sta bc_code
        lda psi
        cmp hl_idx
        bne pl_normal
    .if HL_STYLE = 0
        lda pl_inv              ; shortcut char = opposite of the label's base
        eor #$FF
        sta bc_inv
        jsr blit_char
        lda pl_inv
        sta bc_inv
    .else
        lda hl_shift            ; SHIFT shortcut -> draw the char OPPOSITE the
        beq pl_sc_draw          ; label's video (the cue for "add Shift")
        lda pl_inv
        eor #$FF
        sta bc_inv
pl_sc_draw
        jsr blit_char           ; glyph + underline beneath it
        jsr draw_underline
        lda pl_inv              ; restore base video for the remaining chars
        sta bc_inv
    .endif
        jmp pl_adv
pl_normal
        jsr blit_char
pl_adv
        inc bc_col
        inc psi
        jmp pl_l
pl_done
        lda #0                  ; leave bc_inv clean (num2/knob draws assume 0)
        sta bc_inv
        rts

; DEMO: underline the glyph cell at bc_col, bottom row of bc_scan
draw_underline
        lda bc_scan
        clc
        adc #7
        tay
        lda linetab_lo,y
        clc
        adc bc_col
        sta adjptr
        lda linetab_hi,y
        adc #0
        sta adjptr+1
        ldy #0
        lda #$FF
        sta (adjptr),y
        rts

; draw one parameter widget; X = param index
draw_param
        lda p_kind,x
        cmp #K_WAVE
        bne dp_n1
        jmp draw_wave_selector
dp_n1
        cmp #K_CLK
        bne dp_chkpre
        jmp draw_clk_toggle
dp_chkpre
        cpx #PRESET_IDX         ; PRESET -> knob + name (INIT/PAD/LEAD/ARP) or SAVED
        bne dp_n2
        jmp draw_preset_widget
dp_n2
        lda p_knobcx,x          ; KNOB / OCT: common knob setup
        sta kcx
        lda p_scan,x
        clc
        adc #5
        sta kcy
        lda p_numcol,x
        sta dp_numcol
        lda p_scan,x
        sta dp_scan
        lda p_zoff,x            ; capture before draw_knob clobbers X
        sta dp_zoff
        lda p_vaddr_lo,x
        sta srcptr
        lda p_vaddr_hi,x
        sta srcptr+1
        ldy #0
        lda (srcptr),y
        sta dp_val
        lda p_kind,x
        cmp #K_OCT
        beq dp_oct
        lda dp_val              ; --- K_KNOB ---
        sta kfrm
        jsr draw_knob
        lda dp_numcol
        sta bc_col
        lda dp_scan
        sta bc_scan
        lda dp_zoff             ; OFF-capable param sitting at 0 -> show "OFF"
        beq dp_num
        lda dp_val
        bne dp_num
        jsr draw_off
        rts
dp_num
        lda dp_val
        jsr num2                ; num2 leaves bc_col at the 3rd cell
        lda dp_zoff             ; OFF-capable -> clear the 3rd cell ("OFF" leftover)
        beq dp_knobdone
        lda #0
        sta bc_code
        jsr blit_char
dp_knobdone
        rts
dp_oct
        ldy dp_val              ; --- K_OCT ---
        lda oct_knob16,y
        sta kfrm
        jsr draw_knob
        lda dp_numcol
        sta bc_col
        lda dp_scan
        sta bc_scan
        jsr draw_octave_num
        rts

; Context-sensitive hint line. Pick an id from what's selected, and only redraw
; when it changes (prev_hint):  2 = PRESET selected -> save tip,
; 1 = sequencer page -> transport tip,  0 = default -> nav/hold tip.
hint_update
        lda cur_param
        cmp #PRESET_IDX         ; PRESET param selected?
        bne hu_n1
        lda #2
        jmp hu_have
hu_n1
        jsr seq_is_stepentry    ; step entry (armed + stopped) -> editing keys
        bne hu_nse
        lda #3
        jmp hu_have
hu_nse
        lda page
        cmp #2                  ; sequencer page (now the last page)?
        bne hu_n2
        lda #1
        jmp hu_have
hu_n2
        lda #0
hu_have
        cmp prev_hint
        beq hu_done
        sta prev_hint
        jsr draw_hint
hu_done
        jmp hint_tick           ; draw the hint a few characters per frame

; draw the hint string for id in prev_hint, centred on the HINTSCAN row
draw_hint                       ; clear the row; hint_tick then draws the text
        jsr clear_hint          ; progressively (a 37-char hint is ~35k cycles:
        lda #0                  ; more than a frame in one go)
        sta hint_pos
        rts

; blank the 8-scanline hint row (full 40-byte width) before redrawing
clear_hint
        lda #HINTSCAN
        sta s1
        ldx #8
ch_row
        ldy s1
        lda linetab_lo,y
        sta scrptr
        lda linetab_hi,y
        sta scrptr+1
        ldy #39
        lda #0
ch_col
        sta (scrptr),y
        dey
        bpl ch_col
        inc s1
        dex
        bne ch_row
        rts

; PRESET widget: knob (slot 0..3) + the slot NAME (INIT/PAD/LEAD/ARP), or a brief
; "SAVED" flash right after a save. X = PRESET_IDX (15) on entry. Names are 5 cells wide (padded)
; so they overwrite each other and "SAVED" cleanly.
draw_preset_widget
        lda p_knobcx,x
        sta kcx
        lda p_scan,x
        clc
        adc #5
        sta kcy
        lda p_numcol,x
        sta dp_numcol
        lda p_scan,x
        sta dp_scan
        lda preset_slot
        sta kfrm
        jsr draw_knob
        lda #0
        sta bc_inv
        sta bc_mode
        lda dp_numcol
        sta bc_col
        lda dp_scan
        sta bc_scan
        lda saved_flash
        beq dpw_name
        ldy flash_msg           ; SAVED / WROTE / READ / ERROR
        lda flash_lo,y
        sta srcptr
        lda flash_hi,y
        sta srcptr+1
        jmp dpw_print
dpw_name
        ldy preset_slot
        lda preset_name_lo,y
        sta srcptr
        lda preset_name_hi,y
        sta srcptr+1
dpw_print
        jsr print_strz
        rts

; tick the SAVED flash; when it expires, force the PRESET name to redraw
saved_flash_tick
        lda saved_flash
        beq sft_done
        dec saved_flash
        bne sft_done
        lda #$FF                ; flash ended -> force PRESET value cell to redraw
        sta prev_disp+PRESET_IDX
sft_done
        rts

; "OFF" (3 chars) at bc_col/bc_scan -> shown for effect params at value 0
draw_off
        lda #$2F                ; 'O'
        sta bc_code
        jsr blit_char
        inc bc_col
        lda #$26                ; 'F'
        sta bc_code
        jsr blit_char
        inc bc_col
        lda #$26                ; 'F'
        sta bc_code
        jsr blit_char
        rts

; NOTE name (3 chars) at col 35, scan 0 -- blank when silent
draw_note
        lda #35
        sta bc_col
        lda #0
        sta bc_scan
        lda note_idx
        cmp #$FD                ; the drum key '1' -> "DRM" (it has no pitch; the
        bne dn_notdrum          ; octave math below turned $FD into a bogus name)
        lda #<txt_drm
        sta srcptr
        lda #>txt_drm
        sta srcptr+1
        jmp print_strz
dn_notdrum
        cmp #$FF
        bne dn_play
        lda #$00                ; blank 3 cells
        sta bc_code
        jsr blit_char
        inc bc_col
        jsr blit_char
        inc bc_col
        jsr blit_char
        rts
dn_play
        ldx octave
        lda octave_base,x
        clc
        adc note_idx
        ldx #0
dn_div
        cmp #12
        bcc dn_div_done
        sec
        sbc #12
        inx
        jmp dn_div
dn_div_done
        ; A = semitone 0..11, X = octave step.  NB: blit_char clobbers X/s0/s1,
        ; so hold our values in tmpA/tmp2 (which blit_char does not touch).
        asl                     ; semitone*2 -> note_names index
        sta tmpA
        txa
        clc
        adc #2                  ; chromatic table is labelled from octave 2 (C2..)
        ; Note indices are labelled from C2, the pitch the 15 KHZ (chrom15) and
        ; 16-BIT tables play. NORMAL's table sounds TWO octaves higher (8-bit
        ; AUDF can't reach the low octaves at 64 kHz), so the displayed octave
        ; must match what's actually heard: add 2 in NORMAL mode only.
        ldy clock15
        bne dn_oct_done         ; 15KHZ(1) / 16-BIT(2): label already correct
        clc
        adc #2                  ; NORMAL(0): +2 octaves to match the real pitch
dn_oct_done
        clc
        adc #$10                ; octave digit screen code
        sta tmp2
        ldx tmpA                ; name char 1
        lda note_names,x
        sta bc_code
        jsr blit_char
        inc bc_col
        ldx tmpA                ; name char 2
        lda note_names+1,x
        sta bc_code
        jsr blit_char
        inc bc_col
        lda tmp2                ; octave digit
        sta bc_code
        jsr blit_char
        rts

; octave value as sign + digit at bc_col,bc_scan.  NB: blit_char clobbers
; A/X/Y/s0/s1, so the sign char goes in tmpA and the digit in tmp2 first,
; then both are blitted (no live value kept across a blit_char call).
draw_octave_num
        lda octave
        sec
        sbc #2                  ; A = n (-2..+2)
        bmi don_neg
        beq don_zero
        lda #$0B                ; n > 0: '+'
        sta tmpA
        lda octave              ; digit = n = octave-2
        sec
        sbc #2
        clc
        adc #$10
        sta tmp2
        jmp don_emit
don_zero
        lda #$00                ; n = 0: blank sign, '0'
        sta tmpA
        lda #$10
        sta tmp2
        jmp don_emit
don_neg
        lda #$0D                ; n < 0: '-'
        sta tmpA
        lda #2                  ; digit = -n = 2 - octave
        sec
        sbc octave
        clc
        adc #$10
        sta tmp2
don_emit
        lda tmpA
        sta bc_code
        jsr blit_char
        inc bc_col
        lda tmp2
        sta bc_code
        jsr blit_char
        rts

; active-key indicator: clear a strip below the keys, draw a bar at the key
key_indicator
        ; clear strip y=188..191 (4 rows, full 40 bytes) -- the keys end at
        ; KBTOP+55 = 187 (the strip used to start at 186 and cut them short)
        lda #188
        sta s1
        ldx #4
ki_clr
        ldy s1
        lda linetab_lo,y
        sta scrptr
        lda linetab_hi,y
        sta scrptr+1
        ldy #39
        lda #0
ki_clr2
        sta (scrptr),y
        dey
        bpl ki_clr2
        inc s1
        dex
        bne ki_clr
        ; draw bar at active key (if any)
        lda note_idx
        cmp #NUMKEYS            ; only the 17 piano keys have a bar ($FD = drum key
        bcs ki_done             ; used to index past key_xind_* -> stray pixels)
        tax
        lda key_xind_lo,x
        sec
        sbc #4                  ; centre-4
        sta xlo
        lda key_xind_hi,x
        sbc #0
        sta xhi
        lda #189
        sta py
        lda #8
        sta rw
        lda #3
        sta rh
        lda #0
        sta pmode
        jsr fillrect
ki_done
        rts

; OR a bitmap into the framebuffer: srcptr=data, s0=wbytes, s1=hrows,
; bc_col=dest byte column, bc_scan=top scan line
blit_bitmap
        lda #0
        sta psi
        ldx #0
bbm_row
        txa
        clc
        adc bc_scan
        tay
        lda linetab_lo,y
        clc
        adc bc_col
        sta adjptr
        lda linetab_hi,y
        adc #0
        sta adjptr+1
        ldy #0
bbm_col
        sty s_dy
        ldy psi
        lda (srcptr),y
        ldy s_dy
        ora (adjptr),y
        sta (adjptr),y
        inc psi
        ldy s_dy
        iny
        cpy s0
        bne bbm_col
        inx
        cpx s1
        bne bbm_row
        rts

; WAVEFORM selector: 4 waveform icons, the active one boxed
draw_wave_selector
        lda #16                 ; clear icon strip: byte cols 9..18, 14 rows
        sta s1
        ldx #14
dws_clr
        ldy s1
        lda linetab_lo,y
        clc
        adc #9
        sta scrptr
        lda linetab_hi,y
        adc #0
        sta scrptr+1
        ldy #9
        lda #0
dws_clr2
        sta (scrptr),y
        dey
        bpl dws_clr2
        inc s1
        dex
        bne dws_clr
        ldx #0                  ; draw 4 icons (16x8)
dws_ic
        stx s_pc
        lda icon_ptr_lo,x
        sta srcptr
        lda icon_ptr_hi,x
        sta srcptr+1
        lda icon_col,x
        sta bc_col
        lda #18
        sta bc_scan
        lda #2
        sta s0
        lda #8
        sta s1
        jsr blit_bitmap
        ldx s_pc
        inx
        cpx #4
        bne dws_ic
        ldx wave_idx            ; box around the active icon
        lda icon_col,x
        asl
        asl
        asl                     ; byte col -> pixel x
        sec
        sbc #2
        sta xlo
        lda #0
        sta xhi
        sta pmode
        lda #16
        sta py
        lda #19
        sta rw
        lda #12
        sta rh
        jsr rect
        rts

; CLOCK mode: show the active mode name (NORMAL / 15 KHZ / 16-BIT)
draw_clk_toggle
        ; CLOCK is a toggle (no knob): show the 6-char mode name in this param's
        ; OWN value area. Read the position from the tables (X = param index) so it
        ; follows CLOCK wherever the layout puts it -- it used to be hardcoded to the
        ; old right-column/scan-56 slot, which now belongs to SUSTAIN (the "R08L" bug).
        lda p_knobcx,x          ; name start col = knob centre / 8
        lsr
        lsr
        lsr
        sta dct_col
        lda p_scan,x
        sta dct_scan
        lda dct_scan            ; clear 10 cols from (dct_col-1), 14 rows from scan-2
        sec
        sbc #2
        sta s1
        ldx #14
dct_clr
        ldy s1
        lda dct_col
        sec
        sbc #1
        clc
        adc linetab_lo,y
        sta scrptr
        lda linetab_hi,y
        adc #0
        sta scrptr+1
        ldy #9
        lda #0
dct_clr2
        sta (scrptr),y
        dey
        bpl dct_clr2
        inc s1
        dex
        bne dct_clr
        lda #0
        sta bc_inv
        sta bc_mode
        lda clock15             ; name = clock_names[mode*6]
        jsr mul6
        clc
        adc #<clock_names
        sta srcptr
        lda #>clock_names
        adc #0
        sta srcptr+1
        lda dct_col
        sta bc_col
        lda dct_scan
        sta bc_scan
        lda #6
        sta pcnt
        jsr print_n
        rts

; A * 6 -> A
mul6
        sta tmpA
        asl
        sta tmp2
        lda tmpA
        asl
        asl
        clc
        adc tmp2
        rts

; ============================================================================
;  TABLES
; ============================================================================
octave_base
        .byte 0,12,24,36,48
wave_base                       ; SQUARE pure tone, GRIT 5-bit poly, BUZZ 4-bit poly, NOISE 17-bit
        .byte $A0,$20,$C0,$80
clock_names
        .byte "NORMAL","15 KHZ","16-BIT"
note_names
        .byte "C C#D D#E F F#G G#A A#B "


key_scan
        .byte $2F,$1E,$2E,$1A,$2A,$28,$1D,$2D,$1B,$2B,$33,$0B,$0D,$30,$08,$32,$0A

; apply_adjust parameter table (one entry per param, index = cur_param)
; NB: param_lo/hi MUST have one entry per param (0..NPARAM-1). They previously
; omitted TEMPO (index 12) -> apply_adjust read past the table when adjusting
; TEMPO via the joystick (wrote stray RAM). Now includes TEMPO + ARPMODE.
; NEW LAYOUT (2026-06-15): screen 1 VOICE = 0..11, screen 2 FX/PATCH = 12..15,
; screen 3 SEQUENCER/RHYTHM = 16..18 (+ step grid). Index order == visual order.
;   0 WAVEFORM 1 VOLUME 2 OCTAVE 3 CLOCK 4 LFO RATE 5 LFO DEPTH   (page0 left col)
;   6 ATTACK 7 DECAY 8 SUSTAIN 9 RELEASE 10 ARPEGGIO 11 ARP MODE  (page0 right col)
;   12 DETUNE 13 HP FILTER 14 GLIDE 15 PRESET                     (page1)
;   16 TEMPO 17 DRUM 18 RHYTHM                                    (page2 + grid)
param_lo
        .byte <wave_idx,<volume,<octave,<clock15,<lfo_rate,<lfo_depth
        .byte <atk_rate,<dec_rate,<sus_level,<rel_rate,<arp_rate,<arp_mode
        .byte <detune,<hpf_cut,<porta_rate,<preset_slot, <tempo,<drum_dec,<drum_beat
param_hi
        .byte >wave_idx,>volume,>octave,>clock15,>lfo_rate,>lfo_depth
        .byte >atk_rate,>dec_rate,>sus_level,>rel_rate,>arp_rate,>arp_mode
        .byte >detune,>hpf_cut,>porta_rate,>preset_slot, >tempo,>drum_dec,>drum_beat
param_max
        .byte 3,15,4,2,15,15, 15,15,15,15,15,3, 15,15,15,3, 15,15,15
param_maxp1
        .byte 4,16,5,3,16,16, 16,16,16,16,16,4, 16,16,16,4, 16,16,16

; ----- parameter descriptor tables (NPARAM entries) -------------------------
; INDEX ORDER == VISUAL ORDER so UP/DOWN steps through the panel as drawn
; (left column top->bottom, then right column). Layout: see param_lo above.
; Pages 1 and 2 reuse the page-0 grid positions, so every table is indexed by
; the absolute param number.
p_kind
        .byte K_WAVE,K_KNOB,K_OCT,K_CLK,K_KNOB,K_KNOB     ; 0 WAVE 1 VOL 2 OCT 3 CLK 4 LFOR 5 LFOD
        .byte K_KNOB,K_KNOB,K_KNOB,K_KNOB,K_KNOB,K_KNOB   ; 6 ATK 7 DEC 8 SUS 9 REL 10 ARP 11 ARPM
        .byte K_KNOB,K_KNOB,K_KNOB,K_KNOB                 ; 12 DETUNE 13 HPF 14 GLIDE 15 PRESET
        .byte K_KNOB,K_KNOB,K_KNOB                        ; 16 TEMPO 17 DRUM 18 RHYTHM
p_scan
        .byte 16,36,56,76,96,110, 16,36,56,76,96,110
        .byte 16,16,36,36, 16,16,36
p_lblcol
        .byte 1,1,1,1,1,1, 21,21,21,21,21,21
        .byte 1,21,1,21, 1,21,1
p_knobcx
        .byte 86,86,86,86,86,86, 246,246,246,246,246,246
        .byte 86,246,86,246, 86,246,86
p_numcol
        .byte 13,13,13,13,13,13, 33,33,33,33,33,33
        .byte 13,33,13,33, 13,33,13
p_vaddr_lo
        .byte <wave_idx,<volume,<octave,<clock15,<lfo_rate,<lfo_depth
        .byte <atk_rate,<dec_rate,<sus_level,<rel_rate,<arp_rate,<arp_mode
        .byte <detune,<hpf_cut,<porta_rate,<preset_slot, <tempo,<drum_dec,<drum_beat
p_vaddr_hi
        .byte >wave_idx,>volume,>octave,>clock15,>lfo_rate,>lfo_depth
        .byte >atk_rate,>dec_rate,>sus_level,>rel_rate,>arp_rate,>arp_mode
        .byte >detune,>hpf_cut,>porta_rate,>preset_slot, >tempo,>drum_dec,>drum_beat
p_lblptr_lo
        .byte <txt_wave,<txt_vol,<txt_oct,<txt_clk,<txt_lfor,<txt_lfod
        .byte <txt_atk,<txt_dec,<txt_sus,<txt_rel,<txt_arp,<txt_arpm
        .byte <txt_det,<txt_hpf,<txt_porta,<txt_preset, <txt_tempo,<txt_drum,<txt_dbeat
p_lblptr_hi
        .byte >txt_wave,>txt_vol,>txt_oct,>txt_clk,>txt_lfor,>txt_lfod
        .byte >txt_atk,>txt_dec,>txt_sus,>txt_rel,>txt_arp,>txt_arpm
        .byte >txt_det,>txt_hpf,>txt_porta,>txt_preset, >txt_tempo,>txt_drum,>txt_dbeat
; Char index of each label's shortcut letter (underlined). FIRST-LETTER scheme
; (2026-06-15): shortcut = first letter of the name where possible; piano-key first
; letters (W O R P T) need SHIFT; screen-1 params win letter collisions.
;   WAVE ^W0  VOL V0  OCT ^O0  CLK C0  LFOR L0  LFOD ^L0  ATK K5  DEC D0  SUS S0
;   REL ^R0  ARPEGGIO A0  ARP MODE ^A0  DETUNE N4  HP FILTER H0  GLIDE G0
;   PRESET ^P0  TEMPO ^T0  DRUM ^D0  RHYTHM ^H1
p_hl
        .byte 0,0,0,0,0,0
        .byte 5,0,0,0,0,0
        .byte 4,0,0,0, 0,0,1
; 1 = this param's shortcut is a SHIFT+letter (drawn opposite video to its label)
p_hl_shift
        .byte 1,0,1,0,0,1
        .byte 0,0,0,1,0,1
        .byte 0,0,0,1, 1,1,1
; 1 = inert in 16-BIT clock mode (channels 3/4 are paired): HP FILTER(13), GLIDE(14),
; DRUM(17), RHYTHM(18). Struck through when clock15 = 2 so users don't twiddle dead ones.
p_inert16
        .byte 0,0,0,0,0,0
        .byte 0,0,0,0,0,0
        .byte 0,1,1,0, 0,1,1
; shortcut key -> param jump (read_navkeys). Letter is a FREE key (not piano)
; underlined in the label. These are BASE KBCODEs (modifier bits masked off):
; read_navkeys masks KBCODE to #$3F before matching, and uses the parallel
; shortcut_sh flag to tell a plain letter from its Shift twin (some share a base
; code, e.g. L and ^L both $00). The Shift entries used to carry bit7 ($80); the
; modifier is now handled by shortcut_sh, so the matrix is hardware-agnostic.
shortcut_kc
        .byte $10,$12,$00,$05,$3A,$3E,$3F,$23,$39,$3D
;             V   C   L   K   D   S   A   N   H   G              (plain)
        .byte $2E,$08,$00,$28,$3F,$0A,$2D,$3A,$39
;             ^W  ^O  ^L  ^R  ^A  ^P  ^T  ^D  ^H                (shift, base codes)
; 1 = this shortcut requires Shift (parallel to shortcut_kc / shortcut_param)
shortcut_sh
        .byte 0,0,0,0,0,0,0,0,0,0
        .byte 1,1,1,1,1,1,1,1,1
shortcut_param
        .byte 1,  3,  4,  6,  7,  8,  10, 12, 13, 14
;             VOL CLK LFR ATK DEC SUS ARP DET HPF GLI
        .byte 0,  2,  5,  9,  11, 15, 16, 17, 18
;             WAV OCT LFD REL ARM PRE TMP DRM RHY
; effect params that render value 0 as "OFF": LFO DEPTH(5) ARPEGGIO(10) DETUNE(12)
;                                             HP FILTER(13) GLIDE(14) DRUM(17)
p_zoff
        .byte 0,0,0,0,0,1
        .byte 0,0,0,0,1,0
        .byte 1,1,1,0, 0,1,0

; knob geometry
bitmask_tab
        .byte $80,$40,$20,$10,$08,$04,$02,$01
hw_tab                          ; half-width per |dy| 0..6
        .byte 6,6,6,5,4,3,0
; pointer rim offsets (16 directions, clockwise from up), signed
kn_ex
        .byte 0,2,4,5,5,5,4,2,0,$FE,$FC,$FB,$FB,$FB,$FC,$FE
kn_ey
        .byte $FB,$FB,$FC,$FE,0,2,4,5,5,5,4,2,0,$FE,$FC,$FB
kn_mx
        .byte 0,1,2,3,3,3,2,1,0,$FF,$FE,$FD,$FD,$FD,$FE,$FF
kn_my
        .byte $FD,$FD,$FE,$FF,0,1,2,3,3,3,2,1,0,$FF,$FE,$FD
oct_knob16                      ; octave 0..4 -> knob position
        .byte 0,4,8,12,15

; keyboard layout
blackx_lo
        .byte 32,62,122,152,182,242,16
blackx_hi
        .byte 0,0,0,0,0,0,1
white_lblcol
        .byte 2,6,10,13,17,21,25,28,32,36
white_lblch                     ; Q W E R T Y U I O P (screen codes)
        .byte $31,$37,$25,$32,$34,$39,$35,$29,$2F,$30
black_lblcol                    ; byte col centering each number on its 16px black key
        .byte 4,8,16,19,23,31,34
black_lblch                     ; 2 3 5 6 7 9 0 (screen codes)
        .byte $12,$13,$15,$16,$17,$19,$10
; active-key indicator centre x per semitone 0..16
key_xind_lo
        .byte 24,40,54,70,84,114,130,144,160,174,190,204,234,250,8,24,38
key_xind_hi
        .byte 0,0,0,0,0,0,0,0,0,0,0,0,0,0,1,1,1

; waveform icons (16x8, 2 bytes/row) for the WAVEFORM selector
icon_sq                         ; square / pulse
        .byte $F8,$3F,$08,$20,$08,$20,$08,$20,$08,$20,$08,$20,$08,$20,$0F,$E0
icon_grit                       ; irregular pulse train (GRIT, 5-bit poly)
        .byte $F7,$CE,$14,$4A,$14,$4A,$14,$4A,$14,$4A,$14,$4A,$14,$4A,$1C,$7B
icon_saw                        ; sawtooth (BUZZ)
        .byte $01,$01,$03,$03,$05,$05,$09,$09,$11,$11,$21,$21,$41,$41,$81,$81
icon_noise                      ; scattered dots (NOISE)
        .byte $20,$40,$00,$04,$04,$00,$80,$10,$01,$01,$10,$00,$00,$82,$42,$08
icon_col
        .byte 10,12,14,16       ; dest byte column of each icon
icon_ptr_lo
        .byte <icon_sq,<icon_grit,<icon_saw,<icon_noise
icon_ptr_hi
        .byte >icon_sq,>icon_grit,>icon_saw,>icon_noise

; ----- display list: GR.8 (ANTIC mode $0F), 192 lines, two LMS regions ------
; Fixed 1KB-aligned home, clear of linetab ($3000) and the framebuffer ($4000+),
; and within one 1KB block (ANTIC's DL counter is 10-bit).
        org $3C00
dlist
        .byte $70,$70,$70       ; 24 blank lines
        .byte $4F               ; LMS + mode F  (scanline 0 = title row)
        .word FB1
        :6 .byte $0F            ; scanlines 1-6
        .byte $8F               ; scanline 7 + DLI -> panel colour from scanline 8
        :94 .byte $0F           ; scanlines 8-101 (102 total from FB1)
        .byte $4F               ; scanline 102: LMS FB2
        .word FB2
        :20 .byte $0F           ; scanlines 103-122
        .byte $8F               ; scanline 123 + DLI -> keyboard colour from HINTSCAN
        :68 .byte $0F           ; scanlines 124-191 (90 total from FB2)
        .byte $41               ; JVB
        .word dlist

; ----- custom step-cell glyphs (8 bytes each, MSB = leftmost pixel) ----------
; index 0 rest, 1 note, 2 tie, 3 drum.  blit via blit_glyph (scrptr -> entry).
seq_glyphs
        .byte $00,$00,$00,$18,$18,$00,$00,$00   ; 0 REST  - small centred dot
        .byte $00,$18,$14,$10,$10,$70,$70,$00   ; 1 NOTE  - eighth note (head+stem+flag)
        .byte $00,$00,$00,$7E,$7E,$00,$00,$00   ; 2 TIE   - centred horizontal bar
        .byte $00,$42,$24,$18,$18,$24,$42,$00   ; 3 DRUM  - X (percussion hit)

; ----- text labels (screen codes, $FF-terminated) ---------------------------
txt_title  .byte "ATARI POKEY SYNTH",$FF
txt_wave   .byte "WAVEFORM",$FF
txt_vol    .byte "VOLUME",$FF
txt_oct    .byte "OCTAVE",$FF
txt_atk    .byte "ATTACK",$FF
txt_dec    .byte "DECAY",$FF
txt_sus    .byte "SUSTAIN",$FF
txt_rel    .byte "RELEASE",$FF
txt_clk    .byte "CLOCK",$FF
txt_note   .byte "NOTE",$FF
txt_drm    .byte "DRM",$FF
txt_norm   .byte "NORM",$FF
txt_15k    .byte "15K",$FF
txt_lfor   .byte "LFO RATE",$FF
txt_lfod   .byte "LFO DEPTH",$FF
txt_det    .byte "DETUNE",$FF
txt_arp    .byte "ARPEGGIO",$FF
txt_tempo  .byte "TEMPO",$FF
txt_arpm   .byte "ARP MODE",$FF
txt_porta  .byte "GLIDE",$FF
txt_drum   .byte "DRUM",$FF
txt_hpf    .byte "HP FILTER",$FF
txt_preset .byte "PRESET",$FF
txt_dbeat  .byte "RHYTHM",$FF
txt_play   .byte "PLAY",$FF
txt_stop   .byte "STOP",$FF
txt_rec    .byte "RECORD",$FF
txt_blk3   .byte "      ",$FF      ; 6 spaces -> clears the "RECORD" badge

; context hint strings (drawn on the HINTSCAN row); hint_col centres each
hint_d0    .byte "TAB=NEXT PAGE   OPTION=HOLD",$FF   ; default (27 chars)
hint_d1    .byte "START=PLAY  SELECT=REC  SHIFT+<=CLEAR",$FF ; sequencer page (37)
hint_d2    .byte "RETURN=SAVE  SHIFT+S/G=DISK SAVE/LOAD",$FF ; PRESET selected (37)
hint_d3    .byte "SPACE=REST   BACKSPACE=UNDO",$FF   ; step entry (27 chars)
hint_lo    .byte <hint_d0,<hint_d1,<hint_d2,<hint_d3
hint_hi    .byte >hint_d0,>hint_d1,>hint_d2,>hint_d3
hint_col   .byte 6,1,1,6                       ; centre col per hint = (40-len)/2

; PRESET slot names (5 cells, space-padded so they overwrite cleanly) + SAVED flash
txt_saved  .byte "SAVED",$FF
pn_init    .byte "INIT ",$FF
pn_pad     .byte "PAD  ",$FF
pn_lead    .byte "LEAD ",$FF
pn_arp     .byte "ARP  ",$FF
preset_name_lo .byte <pn_init,<pn_pad,<pn_lead,<pn_arp
preset_name_hi .byte >pn_init,>pn_pad,>pn_lead,>pn_arp

; ----- pitch tables (placed after the display list: the code/data block
;       below $3C00 is nearly full; $3E4D-$3FFF is free) -----------------
; chromatic AUDF divisors for NORMAL (64 kHz, 1773447/28 Hz): index 0 sounds C4
; (two octaves above the C2 label); 15 KHZ uses chrom15 below
chromatic
        .byte $78,$71,$6B,$65,$5F,$5A,$55,$50,$4B,$47,$43,$3F
        .byte $3C,$38,$35,$32,$2F,$2C,$2A,$27,$25,$23,$21,$1F
        .byte $1D,$1C,$1A,$18,$17,$16,$14,$13,$12,$11,$10,$0F
        .byte $0E,$0D,$0C,$0C,$0B,$0A,$0A,$09,$09,$08,$07,$07
        .byte $07,$06,$06,$05,$05,$05,$04,$04,$04,$03,$03,$03
        .byte $03,$03,$02,$02,$02

; 15 KHZ chromatic AUDF divisors (1773447/114 Hz base), C2..E7. The NORMAL
; table above used to serve 15 KHZ too, but 114/28 = 4.07 (not 4) left every
; 15 KHZ note ~30 cents flat.
chrom15
        .byte $76,$6F,$69,$63,$5D,$58,$53,$4E,$4A,$46,$42,$3E
        .byte $3A,$37,$34,$31,$2E,$2C,$29,$27,$24,$22,$20,$1E
        .byte $1D,$1B,$19,$18,$17,$15,$14,$13,$12,$11,$10,$0F
        .byte $0E,$0D,$0C,$0C,$0B,$0A,$0A,$09,$08,$08,$07,$07
        .byte $06,$06,$06,$05,$05,$05,$04,$04,$04,$03,$03,$03
        .byte $03,$03,$02,$02,$02

; 16-bit chromatic dividers, PAL 1.79 MHz clock, C2..E7 (index 0 = C2)
; POKEY's joined-pair fast-clock period is (n+1)+6 = n+7 master cycles
; (6-cycle chain-setup overhead), so n = round(master / (2*f) - 7).
chrom16_lo
        .byte $EE,$F5,$27,$81,$01,$A5,$6B,$51,$55,$76,$B2,$07
        .byte $74,$F7,$90,$3D,$FD,$CF,$B2,$A5,$A7,$B8,$D5,$00
        .byte $36,$78,$C5,$1B,$7B,$E4,$56,$CF,$50,$D8,$67,$FC
        .byte $98,$39,$DF,$8A,$3A,$EF,$A7,$64,$25,$E9,$B0,$7B
        .byte $48,$19,$EC,$C2,$9A,$74,$50,$2F,$0F,$F1,$D5,$BA
        .byte $A1,$89,$72,$5D,$49
chrom16_hi
        .byte $34,$31,$2F,$2C,$2A,$27,$25,$23,$21,$1F,$1D,$1C
        .byte $1A,$18,$17,$16,$14,$13,$12,$11,$10,$0F,$0E,$0E
        .byte $0D,$0C,$0B,$0B,$0A,$09,$09,$08,$08,$07,$07,$06
        .byte $06,$06,$05,$05,$05,$04,$04,$04,$04,$03,$03,$03
        .byte $03,$03,$02,$02,$02,$02,$02,$02,$02,$01,$01,$01
        .byte $01,$01,$01,$01,$01

; BUZZ (4-bit poly, period 15 clocks) goes SILENT when the channel period is a
; multiple of 15 CPU clocks: every tick samples the same poly bit. NORMAL ticks
; every 28 clocks -> silent iff (AUDF+1)%15==0 (AUDF 14/29/44 -- incl. the Q-key C at the default octave);
; 15 KHZ ticks every 114 -> silent iff (AUDF+1)%5==0. One bit per AUDF value.
buzz_dead_n
        .byte $00,$02,$00,$04,$00,$08,$00,$10,$00,$20,$00,$40,$00,$80,$01,$00
        .byte $02,$00,$04,$00,$08,$00,$10,$00,$20,$00,$40,$00,$80,$01,$00,$02
buzz_dead_15
        .byte $08,$42,$10,$84,$21,$08,$42,$10,$84,$21,$08,$42,$10,$84,$21,$08
        .byte $42,$10,$84,$21,$08,$42,$10,$84,$21,$08,$42,$10,$84,$21,$08,$42
; GRIT (5-bit poly, period 31 clocks) gates the tone with the poly bit sampled
; at each underflow; a period that is a multiple of 31 clocks samples the SAME
; bit every time -> a plain square or silence, never the gritty tone. NORMAL (28)
; and 15 KHZ (114) are both coprime with 31 -> dead iff (AUDF+1)%31==0.
grit_dead
        .byte $00,$00,$00,$02,$00,$00,$00,$04,$00,$00,$00,$08,$00,$00,$00,$10
        .byte $00,$00,$00,$20,$00,$00,$00,$40,$00,$00,$00,$80,$00,$00,$01,$00

; ============================================================================
;  HIGH SEGMENT ($6200-$67FF): sequencer CLEAR, disk presets, colour (DLI+PMG)
;  The block below $3C00 is full. $6180-$61C7 is the preset bank, $6800-$6FFF
;  the PM graphics area (both runtime-only, not loaded).
; ============================================================================
        org $6200

FOCUS_COL = $36         ; focus bar: orange; the inverse label reads dark-on-light
HEAD_COL  = $86         ; playhead: blue
DISK_LEN  = 4+4*NSAVE   ; file = 4-byte magic + the 4-slot bank

; one-time setup, after gr8_init: flash text, colour bands, players
hi_init
        lda #0
        sta flash_msg
        lda #$FF
        sta nav_prev            ; no key seen yet
        sta hint_pos            ; no hint pending (prev_hint=$FF until the first)
        ; --- DLI colour bands: title / panel / keyboard (+hint line) ---
        lda #<dli_band_h
        sta VDSLST
        lda #>dli_band_h
        sta VDSLST+1
        lda #TITLE_COL          ; top band comes from the shadow each frame
        sta COLOR2
        lda #$C0                ; DLI + VBI
        sta NMIEN
        ; --- players: P0+P1 quad width = focus bar, P2 normal = playhead ---
        lda #0
        tax
hi_clr
        sta PMG+$300,x          ; missiles + players 0-3
        sta PMG+$400,x
        sta PMG+$500,x
        sta PMG+$600,x
        sta PMG+$700,x
        inx
        bne hi_clr
        stx HPOSP0              ; X = 0 -> all off screen
        stx HPOSP0+1
        stx HPOSP0+2
        stx HPOSP0+3
        stx SIZEP0+2
        lda #3
        sta SIZEP0
        sta SIZEP0+1
        lda #>PMG
        sta PMBASE
        lda #FOCUS_COL
        sta PCOLR0
        sta PCOLR0+1
        lda #HEAD_COL
        sta PCOLR0+2
        lda #1                  ; players over the playfield. In hi-res a lit
        sta GPRIOR              ; pixel keeps COLPF1's luminance but takes the
                                ; player's hue -> the label stays readable, tinted
        ldx #15                 ; playhead shape: one 8px step cell + the head
        lda #$F0                ; arrow row above it (scanlines 48-63)
hi_ph
        sta PM_P0+$200+32+48,x
        dex
        bpl hi_ph
        lda #2
        sta GRACTL              ; player DMA on (no missiles)
        lda #$3A                ; normal width + screen + player DMA, single-line PM
        sta SDMCTL
        lda #$FF
        sta pm_prevp
        rts

; DLI on scanlines 7 and 123. The band is chosen from VCOUNT, not a counter, so
; a frame that overruns (or a late install) can never shift the colours.
dli_band_h
        pha
        lda VCOUNT
        cmp #48                 ; line 7 -> VCOUNT ~19, line 123 -> ~77
        lda #PANEL_COL
        bcc db_set
        lda #KBD_COL
db_set
        sta WSYNC
        sta COLPF2
        pla
        rti

; ---- per-frame PMG update (top of the main loop) ----------------------------
pmg_tick
        ldx cur_param           ; focus bar only once the param's page is shown
        txa
        ldy #0
        cmp #PER_PAGE
        bcc pt_pg
        iny
        cmp #PG2BASE
        bcc pt_pg
        iny
pt_pg
        cpy page
        beq pt_vis
        ldx #$FF
pt_vis
        cpx pm_prevp
        bne pt_chg
        jmp pt_head             ; unchanged -> nothing to redraw
pt_chg
        ldy pm_prevp            ; erase the old bar (8 rows of P0 and P1)
        cpy #$FF
        beq pt_new
        lda p_scan,y
        clc
        adc #32                 ; PM row = scanline + 32 (24 blank + 8 top lines)
        tay
        lda #8
        sta pm_len
        lda #0
pt_er
        sta PM_P0,y
        sta PM_P0+$100,y
        iny
        dec pm_len
        bne pt_er
pt_new
        stx pm_prevp
        cpx #$FF
        bne pt_draw
        lda #0
        sta HPOSP0
        sta HPOSP0+1
        jmp pt_head
pt_draw
        lda p_lblptr_lo,x       ; label length -> bar width in character cells:
        sta srcptr              ; a quad-width player bit is exactly one 8px cell
        lda p_lblptr_hi,x
        sta srcptr+1
        ldy #0
pt_len
        lda (srcptr),y
        cmp #$FF
        beq pt_lend
        iny
        bne pt_len
pt_lend
        sty pm_len
        lda p_lblcol,x          ; x position: 48 + col*4 colour clocks
        asl
        asl
        adc #48
        sta HPOSP0
        adc #32                 ; P1 continues 8 cells to the right
        sta HPOSP0+1
        lda p_scan,x
        clc
        adc #32
        tax                     ; X = first PM row
        ldy #8
pt_row
        lda pm_len              ; P0 mask = first min(8,len) cells
        cmp #8
        bcc pt_m0
        lda #8
pt_m0
        stx tmpA
        tax
        lda cell_mask,x
        ldx tmpA
        sta PM_P0,x
        lda pm_len              ; P1 mask = the cells past 8
        sec
        sbc #8
        bcs pt_m1
        lda #0
pt_m1
        stx tmpA
        tax
        lda cell_mask,x
        ldx tmpA
        sta PM_P0+$100,x
        inx
        dey
        bne pt_row
pt_head
        lda page                ; playhead: sequencer page, clock running or
        cmp #2                  ; step entry; same step as the down-arrow head
        bne pt_hoff
        lda seq_play
        bne pt_hplay
        lda seq_rec
        beq pt_hoff
        lda seq_wpos            ; step entry -> write head
        jmp pt_hpos
pt_hplay
        lda seq_pos
pt_hpos
        asl                     ; byte col = 4 + step*2 -> 48 + col*4
        asl
        asl
        adc #64
        sta HPOSP0+2
        rts
pt_hoff
        lda #0
        sta HPOSP0+2
        rts
cell_mask
        .byte $00,$80,$C0,$E0,$F0,$F8,$FC,$FE,$FF

; 8-bit target AUDF for note Y in the current clock (preserves X/Y)
note_audf8
        lda clock15
        cmp #1
        beq na_15
        lda chromatic,y
        rts
na_15
        lda chrom15,y
        rts

; ---- progressive page redraw (called by update_display every frame) ---------
; C=1 while the panel is still being cleared (RD_CHUNK lines a frame) or
; labelled (one label a frame); C=0 once done. Keeps a page change inside the
; frame budget so the sequencer / arp / envelopes never stall.
RD_CHUNK = 20
ud_progress
        lda rd_clr
        cmp #124
        bcs up_lbl
        ldx #RD_CHUNK
up_cl
        ldy rd_clr
        lda linetab_lo,y
        sta scrptr
        lda linetab_hi,y
        sta scrptr+1
        ldy #39
        lda #0
up_c2
        sta (scrptr),y
        dey
        bpl up_c2
        inc rd_clr
        lda rd_clr
        cmp #124
        beq up_busy
        dex
        bne up_cl
up_busy
        sec
        rts
up_lbl
        lda rd_lbl
        cmp pg_end
        bcs up_done
        tax
        jsr draw_label1
        inc rd_lbl
        sec
        rts
up_done
        clc
        rts

; hint line: HINT_CHUNK characters a frame from hint_pos
HINT_CHUNK = 6
hint_tick
        lda hint_pos
        cmp #$FF
        beq ht_done
        ldx prev_hint
        lda hint_lo,x
        sta srcptr
        lda hint_hi,x
        sta srcptr+1
        lda hint_col,x
        clc
        adc hint_pos
        sta bc_col
        lda #HINTSCAN
        sta bc_scan
        lda #0
        sta bc_inv
        sta bc_mode
        lda #HINT_CHUNK
        sta ht_n
ht_l
        ldy hint_pos
        lda (srcptr),y
        cmp #$FF
        beq ht_end
        sta bc_code
        jsr blit_char           ; (keeps srcptr, like print_strz relies on)
        inc bc_col
        inc hint_pos
        dec ht_n
        bne ht_l
ht_done
        rts
ht_end
        lda #$FF
        sta hint_pos
        rts

; focus moved: redraw the old label (normal) and the new one (inverse), each
; only if it is on the shown page
focus_labels
        ldx prev_param
        lda cur_param
        sta prev_param
        jsr fl_one
        ldx cur_param
fl_one
        cpx pg_base
        bcc fl_off
        cpx pg_end
        bcs fl_off
        jmp draw_label1
fl_off
        rts

; ---- voice allocation --------------------------------------------------------
; The live key / arpeggiator gate held_voice, the sequencer gates seq_voice.
; Plain round-robin used to hand out whichever voice came next -- including
; the one the OTHER owner was still sounding, so a sequencer step re-pitched a
; held live note (and a live note re-pitched a ringing sequencer tie). Each
; caller now names the gate to avoid; the allocator skips that voice (pair in
; unison) when another one is available. Only when there is no other voice
; (HPF+DRUM = 1 voice, 16-BIT unison = 1 pair) does the newest note steal it.
trig_live                       ; live key / arp: keep off the sequencer's voice
        pha
        lda seq_voice
        sta alloc_skip
        pla
        jmp trigger_note
trig_seq                        ; sequencer: keep off the live key's voice
        pha
        lda held_voice
        sta alloc_skip
        pla
        jmp trigger_note

alloc_hi
        lda unison
        bne ah_pair
        ldx last_voice
        jsr ah_next             ; X = next voice in the round-robin
        cpx alloc_skip
        bne ah_take
        jsr ah_next             ; owned by the other gate -> the one after
ah_take                         ; (alim 1: wraps back to the same voice)
        stx last_voice
        jmp tn_start            ; returns X = voice
ah_next
        inx
        cpx alim                ; alim: HPF/DRUM reserve ch3/ch4; a stale
        bcc ah_nr               ; last_voice >= alim must still wrap
        ldx #0
ah_nr
        rts
ah_pair
        lda last_voice
        jsr ah_pnext            ; X = partner (odd) of the next pair
        txa
        eor alloc_skip          ; same pair as the avoided gate <=> the two
        cmp #2                  ; indices differ only in bit 0 ($FF never does)
        bcs ah_ptake
        txa
        jsr ah_pnext            ; -> the pair after (or the same if only one fits)
ah_ptake
        stx last_voice
        jsr tn_start            ; partner (gets the detune offset)
        dex
        jmp tn_start            ; base voice; returns X = base = the gate owner
ah_pnext                        ; A = a voice -> X = partner of the following pair
        ora #1
        tax
        inx
        inx
        cpx alim
        bcc ah_pn
        ldx #1                  ; doesn't fit -> wrap to pair (0,1)
ah_pn
        rts

; ---- 16-bit dead dividers ----------------------------------------------------
; A joined pair's high channel underflows every N+7 CPU clocks; the poly
; distortions sample their counter at each underflow, so a period that is a
; multiple of the poly length always reads the SAME bit -> silence (or a plain
; square). BUZZ (4-bit poly, 15): dead iff (N+7)%15==0, e.g. notes 3/15/27.
; GRIT (5-bit poly, 31): dead iff (N+7)%31==0. Checked on the FINAL divider
; (after vibrato/detune) each frame; a dead one moves to N+1 (inaudibly flat).
; In: nlo/nhi. Preserves X.
dodge16
        ldy wave_idx
        cpy #1
        beq d16_grit
        cpy #2
        bne d16_ok
        lda nlo                 ; BUZZ: 256 == 1 (mod 15) -> fold hi into lo
        clc
        adc nhi
        adc #0                  ; carry = +256 == +1
        clc
        adc #7
        adc #0
        sec
d16_m15
        sbc #15
        bcs d16_m15
        cmp #$F1                ; remainder 0 <=> ended on -15
        beq d16_bump
d16_ok
        rts
d16_grit
        lda nhi                 ; GRIT: 256 == 8 (mod 31)
        sec
d16_h
        sbc #31
        bcs d16_h
        adc #31                 ; C=0 -> nhi mod 31
        asl
        asl
        asl
        sta dk_t                ; 8 * (nhi mod 31) <= 240
        lda nlo
        clc
        adc #7
        bcc d16_g1
        adc #7                  ; carry: +256 == +8 (7 + C)
d16_g1
        clc
        adc dk_t
        bcc d16_g2
        adc #7
d16_g2
        sec
d16_m31
        sbc #31
        bcs d16_m31
        cmp #$E1                ; remainder 0 <=> ended on -31
        bne d16_ok
d16_bump
        txa                     ; even (base) voice -> N-1, odd (unison partner,
        lsr                     ; the flatter one) -> N+1: never onto the partner
        bcs d16_up
        lda nlo
        bne d16_dn
        dec nhi
d16_dn
        dec nlo
        rts
d16_up
        inc nlo
        bne d16_ok
        inc nhi
        rts

; ---- extra nav keys (from read_navkeys, fresh press only) -------------------
; C set = handled. Shift+< = CLEAR pattern; Shift+S / Shift+G (PRESET selected)
; = save / load the preset bank to / from disk.
hi_navkeys
        lda nav_shift
        beq hn_no
        lda nav_base
        cmp #$36                ; '<' (Shift+< is the Atari CLEAR key)
        bne hn_n1
        jsr seq_clear
        sec
        rts
hn_n1
        ldx cur_param
        cpx #PRESET_IDX         ; disk keys only while PRESET is selected
        bne hn_no
        cmp #$3E                ; S
        bne hn_n2
        jsr disk_save
        sec
        rts
hn_n2
        cmp #$3D                ; G
        bne hn_no
        jsr disk_load
        sec
        rts
hn_no
        clc
        rts

; CLEAR: wipe the pattern and the loop length; the transport keeps its state.
seq_clear
        ldx #15
        lda #$FF
scl_l
        sta seq_notes,x
        dex
        bpl scl_l
        sta seq_voice           ; release the sequencer's note
        sta rec_latch           ; (prev_spos is kept: seq_draw erases the old head)
        lda #0
        sta seq_wpos
        sta seq_len
        lda #1
        sta seq_dirty
        rts

; ---- disk presets: D:SYNTH.PRE = "SYN1" + 4 slots x NSAVE bytes ------------
; Blocking (~1-3 s): sound is silenced first and the main loop resumes after.
disk_save
        jsr disk_pre
        ldx #3                  ; buffer = magic + bank
dsv_m
        lda disk_magic,x
        sta disk_buf,x
        dex
        bpl dsv_m
        ldx #4*NSAVE-1
dsv_b
        lda preset_bank,x
        sta disk_buf+4,x
        dex
        bpl dsv_b
        lda #8                  ; open for write
        jsr disk_open
        bmi dsk_err
        lda #$0B                ; PUT BYTES
        jsr disk_xfer
        bmi dsk_err
        jsr disk_close          ; close writes the last sector -> check it too
        bmi dsk_err
        lda #1                  ; "WROTE"
        jmp dsk_done

disk_load
        jsr disk_pre
        lda #4                  ; open for read
        jsr disk_open
        bmi dsk_err
        lda #$07                ; GET BYTES (a short file -> EOF error)
        jsr disk_xfer
        bpl dld_rok
        cpy #136                ; some DOSes flag EOF on a read that ends exactly
        bne dsk_err             ; at the end of the file: fine if every byte came
        lda ICBLL,x             ; (X = $10 still: CIO preserves it)
        cmp #<DISK_LEN
        bne dsk_err
dld_rok
        jsr disk_close
        ldx #3
dld_m
        lda disk_buf,x          ; not our file -> error, bank untouched
        cmp disk_magic,x
        bne dsk_err
        dex
        bpl dld_m
        ldx #0                  ; copy into the bank, clamping every value to
        ldy #0                  ; its param's range (a corrupt file can't index
dld_c                           ; past a table)
        sty dk_y
        tya                     ; saved index -> param index (PRESET is skipped)
        cmp #PRESET_IDX
        bcc dld_pi
        adc #0                  ; C=1 -> +1
dld_pi
        tay
        lda disk_buf+4,x
        cmp param_maxp1,y
        bcc dld_ok
        lda param_max,y
dld_ok
        sta preset_bank,x
        ldy dk_y
        iny
        cpy #NSAVE
        bne dld_nx
        ldy #0
dld_nx
        inx
        cpx #4*NSAVE
        bne dld_c
        jsr preset_load         ; apply the selected slot from the new bank
        lda preset_slot
        sta prev_preset
        lda #2                  ; "READ"
        jmp dsk_done
dsk_err
        jsr disk_close          ; always leave IOCB #1 closed
        lda #3                  ; "ERROR"
dsk_done
        sta flash_msg
        lda #100                ; flash the result on the PRESET cell (~2 s)
        sta saved_flash
        lda #$FF
        sta prev_disp+PRESET_IDX
        ; SIO borrowed POKEY (AUDCTL, channels 3/4, SKCTL) and the IRQ enables;
        ; put back what the synth expects. update_sound rewrites AUDCTL/AUDCx and
        ; the main loop re-asserts SKRES/SKCTL every frame.
    .if EMU_KBD_IRQ
        lda #$40
    .else
        lda #$00                ; real hw: no POKEY IRQs (see init)
    .endif
        sta POKMSK
        sta IRQEN
        rts

disk_pre                        ; silence every voice before the blocking I/O
        lda #0
        sta AUDCTL
        ldx #3
dpr_l
        sta voice_level,x
        dex
        bpl dpr_l
        ldx #7
dpr_c
        sta AUDF1,x
        dex
        bpl dpr_c
        rts

disk_open                       ; A = ICAX1 (4 read / 8 write); N set on error
        pha
        jsr disk_close          ; IOCB #1 may have been left open
        pla
        ldx #$10
        sta ICAX1,x
        lda #0
        sta ICAX2,x
        lda #<disk_name
        sta ICBAL,x
        lda #>disk_name
        sta ICBAH,x
        lda #3                  ; OPEN
        sta ICCOM,x
        jmp CIOV

disk_xfer                       ; A = command; moves DISK_LEN bytes via disk_buf
        ldx #$10
        sta ICCOM,x
        lda #<disk_buf
        sta ICBAL,x
        lda #>disk_buf
        sta ICBAH,x
        lda #<DISK_LEN
        sta ICBLL,x
        lda #>DISK_LEN
        sta ICBLH,x
        jmp CIOV

disk_close
        ldx #$10
        lda #$0C                ; CLOSE
        sta ICCOM,x
        jmp CIOV

disk_name  .byte 'D:SYNTH.PRE',$9B      ; ATASCII (single quotes), EOL-terminated
disk_magic .byte 'SYN1'

; PRESET-cell flash texts (5 cells, like the slot names)
txt_wrote  .byte "WROTE",$FF
txt_read   .byte "READ ",$FF
txt_error  .byte "ERROR",$FF
flash_lo   .byte <txt_saved,<txt_wrote,<txt_read,<txt_error
flash_hi   .byte >txt_saved,>txt_wrote,>txt_read,>txt_error

disk_buf   .ds DISK_LEN

        run main
