; ----- OS / hardware equates ------------------------------------------------
RTCLOK  = $12           ; frame counter; +2 ($14) ticks every VBI
ATRACT  = $4D           ; attract-mode timer (clear to suppress colour cycling)
CRSINH  = $02F0         ; cursor inhibit
NOCLIK  = $02DB         ; key-click disable
STICK0  = $0278         ; OS joystick-0 shadow, active low
PADDL0  = $0270         ; OS paddle-0 shadow (POT0: 228 = fully left / no paddle)
RANDOM  = $D20A         ; POKEY random number (read)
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
PALREG  = $D014         ; GTIA PAL flag (read): bits 1-3 = 000 on PAL, 111 on NTSC
COLPF1  = $D017         ; playfield-1 colour (hi-res: luminance of lit pixels)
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
lfo_dest    = $0666     ; LFO DEST param: 0 PITCH, 1 VOLUME, 2 FILTER
lfo_shape   = $0667     ; LFO SHAPE param: 0 TRIANG, 1 SQUARE, 2 RAMP, 3 RANDOM
pitch_env   = $0669     ; PITCH ENV param: 0 off, 1..15 = steps sharp at note-on
                        ; ($066A: free)
; draw_param scratch (NOT touched by draw_knob/num2)
dp_val      = $066B
dp_numcol   = $066C
dp_scan     = $066D
; DETUNE (fat pitch)
detune      = $066E     ; 0..15 panel param
                        ; ($0670-$0682: free, prev_disp moved to V2)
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
swing       = $06CA     ; SWING param: 0 off, 1..15 = odd steps come swing/32 of a step late
dbeat_cnt   = $06CB     ; tempo beats remaining until the next auto drum hit
preset_bank = $6180     ; 4 slots x NSAVE bytes of saved params, just above linetab.
                        ; (It used to sit at $0700 -- DOS 2.x's FMS code lives there,
                        ; so seeding the bank wrecked DOS and a RESET -> DOSINI crashed.)
sustain_ped = $0687     ; 1 while OPTION held -> notes don't release
vlimit      = $0688     ; active voice count: 4 (8-bit) or 2 (16-bit)
prev_clkm   = $0689     ; previous clock mode (detect change -> reset voices)
nlo         = $068A     ; 16-bit divider scratch (low/high)
nhi         = $068B
tempo       = $068C     ; TEMPO param 0..15 -> BPM via bpm_tab (Sequencer page)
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
                        ; ($06A5: free, old step frame timer -- see tempo_lo/hi)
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
frame_tick  = $06F2     ; wait_vbl: the RTCLOK tick the last pass started on
dct_p       = $06F3     ; draw_clk_toggle: the param being drawn

; ----- second work-variable page (the unused start of the PM area; zeroed at
;       start-up with page 6). Used by the feature segment (src/features.asm).
V2          = $6800
prev_disp   = V2        ; NPARAM bytes: last displayed value of each param
seq_drum    = V2+$20    ; 16 steps: drum lane (0 none, 1 snare, 2 kick, 3 hat)
tempo_lo    = V2+$30    ; tempo clock phase (a step per carry out of the high byte)
tempo_hi    = V2+$31
tk          = V2+$32    ; 1 on frames where the tempo clock ticked
seq_cnt     = V2+$33    ; count-in steps left before step 0 (0 = none)
seq_first   = V2+$34    ; 1 from START/arm until step 0's tick has been played
drum_latch  = V2+$35    ; real-time record: drum-lane value hit since the last tick ($FF none)
drum_id     = V2+$36    ; sound of the ringing drum hit (0 snare, 1 kick, 2 hat)
drum_f      = V2+$37    ; its current AUDF (the kick sweeps)
lfo_val     = V2+$38    ; LFO output, signed, after DEPTH (-8..+8)
lfo_att     = V2+$39    ; tremolo: levels to subtract this frame
lfo_hold    = V2+$3A    ; RANDOM shape: the held value
penv        = V2+$3C    ; 4: pitch-envelope steps left per voice
pad_last    = V2+$40    ; paddle: the pot value last acted on
prev_dnote  = V2+$41    ; NOTE field: what it shows (abs note / drum code / $FF)
prev_dclk   = V2+$42    ;   ... and the clock mode it was drawn for
dnote       = V2+$43    ; NOTE field: what it should show
env_sig     = V2+$44    ; 5: ATTACK/DECAY/SUSTAIN/RELEASE/VOLUME the picture shows
click_n     = V2+$49    ; metronome clicks sounded (wraps; for tests)
ck_d        = V2+$4A    ; click: half-period delay
ln_dx       = V2+$4B    ; line_to scratch
ln_ty       = V2+$4C
ln_d        = V2+$4D
ln_n        = V2+$4E
ln_sus      = V2+$4F
swing_pend  = V2+$50    ; 1 = an odd step's tick is being held back (SWING)
vatt        = V2+$51    ; 4: levels taken off each voice (an unaccented sequencer note)
seq_att     = V2+$55    ; ... the value for the step being played
seq_xmode   = V2+$56    ; 1 = TRANSPOSE mode: a key re-roots the playing pattern
seq_xpose   = V2+$57    ; semitones added to every pattern note (0..16)
title_add   = V2+$59    ; luminance added to the title bar this frame (beat pulse)
beat_fl     = V2+$5A    ; frames the beat pulse has left
kl_prev     = V2+$5B    ; piano key the key light is on ($FF = none)
ntsc        = V2+$5F    ; 1 = NTSC machine (60 Hz, 1.7898 MHz): see ntsc_init
ntsc_cnt    = V2+$60    ; NTSC: frames until the next one whose time step is skipped
disk_ver    = V2+$61    ; disk_load: version digit of the file being read ('1'..'3')
; ----- song player (src/song.asm) -----
song_sel    = V2+$62    ; SONG param: 0 off, 1..2 built-in, 3 disk
bass_vol    = V2+$63    ; BASS param: bass level (0 = off)
song_prevplay = V2+$64  ; 1 while the song runs (edge: restart from the top)
song_wait   = V2+$65    ; ticks until the next event
song_q      = V2+$66    ; tempo phase quarter (top 2 bits of tempo_hi) last frame
song_n      = V2+$67    ; ticks left to process this frame
bass_ch     = V2+$68    ; voice / channel the bass owns ($FF none)
bass_note   = V2+$69
bass_lvl    = V2+$6A
bass_gate   = V2+$6B    ; 1 = bass note held
bass_cnt    = V2+$6C    ; frames to the next decay step
song_prevsel = V2+$6D   ; SONG value last applied
song_fp     = V2+$6E    ; fire button last frame (SONG disk load)
song_base_lo = V2+$6F   ; start of the selected song's stream (hi 0 = no song)
song_base_hi = V2+$70
song_ld     = V2+$71    ; menu entry whose song is in song_buf (0 = none)
song_cnt    = V2+$73    ; songs in the menu (directory)
song_dirok  = V2+$74    ; 1 = the directory has been read (or tried)
song_idle   = V2+$75    ; frames the SONG knob must still rest before a load
song_new    = V2+$76    ; 1 = a song has just been read into song_buf
song_low    = V2+$77    ; 1 while lead_on triggers a song's A0..B1 note (65..79)
na_t        = V2+$78    ; note_audf8: the caller's Y
dn_ob       = V2+$79    ; draw_note: the octave of index 0
song_flen   = V2+$7A    ; 2: bytes of the loaded song file (for song_save)
song_att    = V2+$7C    ; levels the song's melody plays below VOLUME (dynamics)
song_flash  = V2+$7D    ; frames left of the SAVED / ERROR flash on the SONG cell
song_ev     = V2+$72    ; events left in this tick (runaway guard)
help_on     = V2+$5C    ; 1 = the help page is shown (HELP or ?; any key leaves)
help_ln     = V2+$5D    ; help page: next text line to draw
help_ch     = V2+$5E    ;   ... and the next character in it
prev_sx     = V2+$58    ; transpose badge as drawn (mode<<7 | amount; $FF = redraw)

NPARAM = 25             ; 0-11 VOICE screen, 12-18 FX/PATCH, 19-24 SEQUENCER
NSAVE  = 21             ; saved params per preset = params 0..21 except PRESET (skipped by
                        ; index). SWING (22) belongs to the pattern, not the patch.
LFODEST_IDX = 16        ; LFO DEST param's index
PRESET_IDX = 15         ; PRESET param's index in the new layout
SONG_IDX = 23           ; SONG / BASS: the song player (src/song.asm)
BASS_IDX = 24
PG2BASE = 19            ; first param index on page 2 (the third page)
PER_PAGE = 12
K_KNOB = 0              ; 0..15 value -> knob + 2-digit number
K_OCT  = 1              ; octave (0..4) -> knob + signed number
K_WAVE = 2              ; waveform icon selector
K_CLK  = 3              ; named value (CLOCK, LFO DEST, LFO SHAPE): 6-char name
K_BPM  = 4              ; TEMPO: knob + BPM number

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
NSHORT   = 25           ; 12 plain + 13 Shift = all 25 params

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
