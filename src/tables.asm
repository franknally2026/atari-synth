; ============================================================================
;  TABLES
; ============================================================================
octave_base
        .byte 0,12,24,36,48
wave_base                       ; SQUARE pure tone, GRIT 5-bit poly, BUZZ 4-bit poly, NOISE 17-bit
        .byte $A0,$20,$C0,$80
clock_names
        .byte "NORMAL","15 KHZ","16-BIT","MIXED "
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
;   16 LFO DEST 17 LFO SHAPE 18 PITCH ENV                         (page1, cont.)
;   19 TEMPO 20 DRUM 21 RHYTHM 22 SWING                           (page2 + grid)
param_lo
        .byte <wave_idx,<volume,<octave,<clock15,<lfo_rate,<lfo_depth
        .byte <atk_rate,<dec_rate,<sus_level,<rel_rate,<arp_rate,<arp_mode
        .byte <detune,<hpf_cut,<porta_rate,<preset_slot,<lfo_dest,<lfo_shape,<pitch_env
        .byte <tempo,<drum_dec,<drum_beat,<swing,<song_sel,<bass_vol
param_hi
        .byte >wave_idx,>volume,>octave,>clock15,>lfo_rate,>lfo_depth
        .byte >atk_rate,>dec_rate,>sus_level,>rel_rate,>arp_rate,>arp_mode
        .byte >detune,>hpf_cut,>porta_rate,>preset_slot,>lfo_dest,>lfo_shape,>pitch_env
        .byte >tempo,>drum_dec,>drum_beat,>swing,>song_sel,>bass_vol
param_max
        .byte 3,15,4,3,15,15, 15,15,15,15,15,3, 15,15,15,3,2,3,15, 15,15,15,15, 0,15
; (SONG's range in param_max / param_maxp1 is set by the directory: song_dir)
param_maxp1
        .byte 4,16,5,4,16,16, 16,16,16,16,16,4, 16,16,16,4,3,4,16, 16,16,16,16, 1,16

; ----- parameter descriptor tables (NPARAM entries) -------------------------
; INDEX ORDER == VISUAL ORDER so UP/DOWN steps through the panel as drawn
; (left column top->bottom, then right column). Layout: see param_lo above.
; Pages 1 and 2 reuse the page-0 grid positions, so every table is indexed by
; the absolute param number.
p_kind
        .byte K_WAVE,K_KNOB,K_OCT,K_CLK,K_KNOB,K_KNOB     ; 0 WAVE 1 VOL 2 OCT 3 CLK 4 LFOR 5 LFOD
        .byte K_KNOB,K_KNOB,K_KNOB,K_KNOB,K_KNOB,K_KNOB   ; 6 ATK 7 DEC 8 SUS 9 REL 10 ARP 11 ARPM
        .byte K_KNOB,K_KNOB,K_KNOB,K_KNOB                 ; 12 DETUNE 13 HPF 14 GLIDE 15 PRESET
        .byte K_CLK,K_CLK,K_KNOB                          ; 16 LFO DEST 17 LFO SHAPE 18 PITCH ENV
        .byte K_BPM,K_KNOB,K_KNOB,K_KNOB                  ; 19 TEMPO 20 DRUM 21 RHYTHM 22 SWING
        .byte K_CLK,K_KNOB                                ; 23 SONG 24 BASS
p_scan
        .byte 16,36,56,76,96,110, 16,36,56,76,96,110
        .byte 16,16,36,36,56,56,76, 16,16,36,36, 96,96
p_lblcol
        .byte 1,1,1,1,1,1, 21,21,21,21,21,21
        .byte 1,21,1,21,1,21,1, 1,21,1,21, 1,21
p_knobcx
        .byte 86,86,86,86,86,86, 246,246,246,246,246,246
        .byte 86,246,86,246,86,246,86, 86,246,86,246, 86,246
p_numcol
        .byte 13,13,13,13,13,13, 33,33,33,33,33,33
        .byte 13,33,13,33,13,33,13, 13,33,13,33, 13,33
p_vaddr_lo
        .byte <wave_idx,<volume,<octave,<clock15,<lfo_rate,<lfo_depth
        .byte <atk_rate,<dec_rate,<sus_level,<rel_rate,<arp_rate,<arp_mode
        .byte <detune,<hpf_cut,<porta_rate,<preset_slot,<lfo_dest,<lfo_shape,<pitch_env
        .byte <tempo,<drum_dec,<drum_beat,<swing,<song_sel,<bass_vol
p_vaddr_hi
        .byte >wave_idx,>volume,>octave,>clock15,>lfo_rate,>lfo_depth
        .byte >atk_rate,>dec_rate,>sus_level,>rel_rate,>arp_rate,>arp_mode
        .byte >detune,>hpf_cut,>porta_rate,>preset_slot,>lfo_dest,>lfo_shape,>pitch_env
        .byte >tempo,>drum_dec,>drum_beat,>swing,>song_sel,>bass_vol
p_lblptr_lo
        .byte <txt_wave,<txt_vol,<txt_oct,<txt_clk,<txt_lfor,<txt_lfod
        .byte <txt_atk,<txt_dec,<txt_sus,<txt_rel,<txt_arp,<txt_arpm
        .byte <txt_det,<txt_hpf,<txt_porta,<txt_preset,<txt_lfodst,<txt_lfoshp,<txt_penv
        .byte <txt_tempo,<txt_drum,<txt_dbeat,<txt_swing,<txt_song,<txt_bass
p_lblptr_hi
        .byte >txt_wave,>txt_vol,>txt_oct,>txt_clk,>txt_lfor,>txt_lfod
        .byte >txt_atk,>txt_dec,>txt_sus,>txt_rel,>txt_arp,>txt_arpm
        .byte >txt_det,>txt_hpf,>txt_porta,>txt_preset,>txt_lfodst,>txt_lfoshp,>txt_penv
        .byte >txt_tempo,>txt_drum,>txt_dbeat,>txt_swing,>txt_song,>txt_bass
; Char index of each label's shortcut letter (underlined). FIRST-LETTER scheme
; (2026-06-15): shortcut = first letter of the name where possible; piano-key first
; letters (W O R P T) need SHIFT; screen-1 params win letter collisions.
;   WAVE ^W0  VOL V0  OCT ^O0  CLK C0  LFOR L0  LFOD ^L0  ATK K5  DEC D0  SUS S0
;   REL ^R0  ARPEGGIO A0  ARP MODE ^A0  DETUNE N4  HP FILTER H0  GLIDE G0
;   PRESET ^P0  TEMPO ^T0  DRUM ^D0  RHYTHM ^H1  SWING ^N3
p_hl
        .byte 0,0,0,0,0,0
        .byte 5,0,0,0,0,0
        .byte 4,0,0,0,1,8,1, 0,0,1,3, 3,0
; 1 = this param's shortcut is a SHIFT+letter (drawn opposite video to its label)
p_hl_shift
        .byte 1,0,1,0,0,1
        .byte 0,0,0,1,0,1
        .byte 0,0,0,1,0,1,1, 1,1,1,1, 1,0
; bit 0 = inert in 16-BIT (channels 3/4 are paired): HP FILTER(13), GLIDE(14), DRUM(20),
; RHYTHM(21); bit 1 = inert in MIXED too (ch1 is half of a pair): HP FILTER, GLIDE.
; Struck through so users don't twiddle dead ones.
p_inert16
        .byte 0,0,0,0,0,0
        .byte 0,0,0,0,0,0
        .byte 0,3,3,0,0,0,0, 0,1,1,0, 0,0
; shortcut key -> param jump (read_navkeys). Letter is a FREE key (not piano)
; underlined in the label. These are BASE KBCODEs (modifier bits masked off):
; read_navkeys masks KBCODE to #$3F before matching, and uses the parallel
; shortcut_sh flag to tell a plain letter from its Shift twin (some share a base
; code, e.g. L and ^L both $00). The Shift entries used to carry bit7 ($80); the
; modifier is now handled by shortcut_sh, so the matrix is hardware-agnostic.
shortcut_kc
        .byte $10,$12,$00,$05,$3A,$3E,$3F,$23,$39,$3D,$38
;             V   C   L   K   D   S   A   N   H   G   F          (plain)
        .byte $2E,$08,$00,$28,$3F,$0A,$2D,$3A,$39,$2A,$0D,$23
;             ^W  ^O  ^L  ^R  ^A  ^P  ^T  ^D  ^H  ^E  ^I  ^N    (shift, base codes)
        .byte $15,$3D
;             B   ^G   (BASS, SONG)
; 1 = this shortcut requires Shift (parallel to shortcut_kc / shortcut_param)
shortcut_sh
        .byte 0,0,0,0,0,0,0,0,0,0,0
        .byte 1,1,1,1,1,1,1,1,1,1,1,1
        .byte 0,1
shortcut_param
        .byte 1,  3,  4,  6,  7,  8,  10, 12, 13, 14, 16
;             VOL CLK LFR ATK DEC SUS ARP DET HPF GLI LDS
        .byte 0,  2,  5,  9,  11, 15, 19, 20, 21, 17, 18, 22
;             WAV OCT LFD REL ARM PRE TMP DRM RHY LSH PEN SWG
        .byte 24, 23
;             BAS SNG
; effect params that render value 0 as "OFF": LFO DEPTH(5) ARPEGGIO(10) DETUNE(12)
;                                             HP FILTER(13) GLIDE(14) PITCH ENV(18) DRUM(20)
p_zoff
        .byte 0,0,0,0,0,1
        .byte 0,0,0,0,1,0
        .byte 1,1,1,0,0,0,1, 0,1,0,1, 0,1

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
