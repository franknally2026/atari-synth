; ----- display list: GR.8 (ANTIC mode $0F), 192 lines, two LMS regions ------
; Fixed 1KB-aligned home, clear of linetab ($3000) and the framebuffer ($4000+),
; and within one 1KB block (ANTIC's DL counter is 10-bit).
        org $3C00
dlist
        .byte $70,$70,$F0       ; 24 blank lines; DLI -> the title-bar kernel
        .byte $4F               ; LMS + mode F  (scanline 0 = title row)
        .word FB1
        :29 .byte $0F           ; scanlines 1-29
        .byte $8F               ; 30  + DLI -> colour band 1 from scanline 31
        :19 .byte $0F           ; 31-49
        .byte $8F               ; 50  -> band 2
        :19 .byte $0F           ; 51-69
        .byte $8F               ; 70  -> band 3
        :19 .byte $0F           ; 71-89
        .byte $8F               ; 90  -> band 4
        :11 .byte $0F           ; 91-101 (102 total from FB1)
        .byte $4F               ; scanline 102: LMS FB2
        .word FB2
        :2 .byte $0F            ; 103-104
        .byte $8F               ; 105 -> band 5
        :17 .byte $0F           ; 106-122
        .byte $8F               ; 123 -> hint strip from HINTSCAN
        :7 .byte $0F            ; 124-130
        .byte $8F               ; 131 -> keyboard
        :51 .byte $0F           ; 132-182
        .byte $8F               ; 183 -> the keys' front edge, shaded
        :8 .byte $0F            ; 184-191 (90 total from FB2)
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
txt_swing  .byte "SWING",$FF
txt_play   .byte "PLAY",$FF
txt_stop   .byte "STOP",$FF
txt_rec    .byte "RECORD",$FF
txt_blk3   .byte "      ",$FF      ; 6 spaces -> clears the "RECORD" badge

; context hint strings (drawn on the HINTSCAN row); hint_col centres each
hint_d0    .byte "TAB=NEXT PAGE   OPTION=HOLD",$FF   ; default (27 chars)
hint_d1    .byte "START=PLAY SEL=REC X=XPOSE SH+<=CLEAR",$FF ; sequencer page (37)
hint_d2    .byte "RETURN=SAVE  SHIFT+S/G=DISK SAVE/LOAD",$FF ; PRESET selected (37)
hint_d3    .byte "SPACE=REST  BKSP=UNDO  OPTION=ACCENT",$FF ; step entry (35 chars)
hint_d4    .byte "ANY KEY = BACK TO THE PANEL",$FF   ; help page (27 chars)
hint_lo    .byte <hint_d0,<hint_d1,<hint_d2,<hint_d3,<hint_d4,<hint_d5
hint_hi    .byte >hint_d0,>hint_d1,>hint_d2,>hint_d3,>hint_d4,>hint_d5
hint_col   .byte 6,1,1,2,6,3                     ; centre col per hint = (40-len)/2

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
        .byte $07,$06,$06,$05,$05,$05,$04,$04,$04,$04,$03,$03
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
