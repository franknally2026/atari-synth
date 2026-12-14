; ============================================================================
;  HIGH SEGMENT ($6200-$67FF): sequencer CLEAR, disk presets, colour (DLI+PMG)
;  The block below $3C00 is full. $6180-$61C7 is the preset bank, $6800-$6FFF
;  the PM graphics area (both runtime-only, not loaded).
; ============================================================================
        org $6200

FOCUS_COL = $36         ; focus bar: orange; the inverse label reads dark-on-light
HEAD_COL  = $86         ; playhead: blue
BANK_LEN  = 4+4*NSAVE   ; 4-byte magic + the 4-slot bank (= a whole SYN2 file)
DISK_PAT  = BANK_LEN    ; then the pattern: seq_len, SWING, 16 notes, 16 drum-lane bytes
DISK_LEN  = BANK_LEN+34 ; a SYN3 file

; one-time setup, after gr8_init: flash text, colour bands, players
hi_init
        lda #0
        sta flash_msg
        lda #$FF
        sta nav_prev            ; no key seen yet
        sta hint_pos            ; no hint pending (prev_hint=$FF until the first)
        ; --- DLI colour bands: title / panel / keyboard (+hint line) ---
        lda #<dli_h
        sta VDSLST
        lda #>dli_h
        sta VDSLST+1
        lda #$FF
        sta kl_prev             ; key light off
        lda #KEYL_COL
        sta PCOLR0+3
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
        lda #1                  ; P3 double width = the piano key light
        sta SIZEP0+3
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
        lda rd_clr              ; ... and its label is drawn (during a page redraw
        cmp #124                ; the bar used to appear under a blank panel)
        bcc pt_hide
        cpx rd_lbl
        bcc pt_shown
pt_hide
        ldx #$FF
pt_shown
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
        cpy #65
        bcs na_low
na_go
        lda clock15
        cmp #1
        beq na_15
        lda chromatic,y
        rts
na_15
        lda chrom15,y
        rts
na_low                          ; a song's A0..B1 (16-BIT only) in an 8-bit
        sty na_t                ; mode: two octaves up (65..79 -> A2..B3)
        tya                     ; instead of reading past the table
        sbc #56                 ; (C=1)
        tay
        jsr na_go
        ldy na_t
        rts

; ---- progressive page redraw (called by update_display every frame) ---------
; C=1 while the panel is still being cleared (RD_CHUNK lines a frame) or
; labelled (one label a frame); C=0 once done. Keeps a page change inside the
; frame budget so the sequencer / arp / envelopes never stall.
RD_CHUNK = 18                   ; 124 lines in 7 frames either way (20 or 18); 18 keeps the
                                ; first frame of a page flip ~600 cycles clear of the budget
ud_progress
        lda rd_clr
        cmp #124
        bcs up_lbl
        ldx #RD_CHUNK
        lda #$FF                ; the clear wipes the envelope picture -> redraw it
        sta env_sig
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
        jsr trigger_note
        lda #0                  ; a live note is never attenuated
        beq set_vatt
trig_seq                        ; sequencer: keep off the live key's voice
        pha
        lda held_voice
        sta alloc_skip
        pla
        jsr trigger_note
        lda seq_att             ; accent: levels off an unmarked step (sq_playnote)
set_vatt                        ; A -> vatt of voice X (and its unison partner)
        sta vatt,x
        ldy unison
        beq sv_done
        pha
        txa
        eor #1
        tay
        pla
        sta vatt,y
sv_done
        rts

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

; ---- channel ownership (8-bit modes) -----------------------------------------
; Channel 3 is the HP-filter clock when HPF is on; channel 4 is the second
; filter clock (HPF without DRUM) or the drum. alim keeps NEW notes off them,
; but a note already sounding there when the param was switched on used to stay:
; silent or stomped, its key still "held", and writing its AUDF/AUDC every frame
; just before the real owner did. ch_evict (from mode_sync) stops such a voice
; and hands its gate back, so a held key re-triggers on a free voice next frame.
ch_evict
        lda clock15
        cmp #2
        beq ce_done             ; 16-bit: channels 3/4 are voice 1's pair
        lda hpf_cut
        beq ce_v3
        ldx #2
        jsr ce_one
ce_v3
        lda hpf_cut
        ora drum_dec
        beq ce_done
        ldx #3
ce_one
        lda voice_phase,x
        beq ce_done
        lda #0
        sta voice_level,x
        sta voice_phase,x
        cpx seq_voice
        bne ce_live
        lda #$FF                ; the sequencer's next step takes a free voice
        sta seq_voice
ce_live
        cpx held_voice
        bne ce_done
        lda #$FF                ; live key: forget the edge -> trigger_voices
        sta held_voice          ; re-strikes the held note on a free voice
        sta prev_held
ce_done
        rts

; C set <=> channel X+1 (X = 2 or 3) is written later this frame by the HPF
; clock or the drum, so the voice loop must leave it alone. Preserves X.
ch_owned
        lda hpf_cut
        beq co_drum
        cpx #2
        beq co_yes              ; HPF: channel 3 is the cutoff clock
        lda drum_dec
        beq co_yes              ; HPF without DRUM: channel 4 clocks channel 2's filter
co_drum
        cpx #3
        bne co_no
        lda drum_level
        bne co_yes              ; a drum hit is ringing on channel 4
co_no
        clc
        rts
co_yes
        sec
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
        cpx #SONG_IDX           ; Shift+S on SONG: save the sound into the song
        bne hn_pre
        cmp #$3E                ; S
        bne hn_no
        jsr song_save
        sec
        rts
hn_pre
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
        jmp nav_more            ; unshifted < / > = OCTAVE down / up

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
        sta drum_latch
        lda #0
        sta seq_wpos
        sta seq_len
        sta seq_xpose           ; and the transposition
        ldx #15
scl_d
        sta seq_drum,x          ; and the drum lane
        dex
        bpl scl_d
        lda #3
        sta seq_dirty
        rts

; ---- disk: D:SYNTH.PRE = "SYN3" + 4 slots x NSAVE bytes + the pattern --------
; (older files still load: "SYN2" = the bank alone, "SYN1" = 18 params a slot,
; see dld_spread; neither touches the pattern in memory)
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
        jsr dsv_pattern         ; + the pattern, its length and SWING
        lda #8                  ; open for write
        jsr disk_open
        bmi dsk_e1
        lda #$0B                ; PUT BYTES
        jsr disk_xfer
        bmi dsk_e1
        jsr disk_close          ; close writes the last sector -> check it too
        bmi dsk_e1
        lda #1                  ; "WROTE"
        jmp dsk_done

dsk_e1
        jmp dsk_err             ; (branch relay)

disk_load
        jsr disk_pre
        lda #4                  ; open for read
        jsr disk_open
        bmi dsk_e1
        lda #$07                ; GET BYTES
        jsr disk_xfer
        bpl dld_rok
        cpy #136                ; EOF: a SYN1 file is shorter than the buffer, and
        bne dsk_e1             ; some DOSes flag EOF on a read that ends exactly
dld_rok                         ; at the end of the file
        lda ICBLL,x             ; bytes actually read (X = $10 still: CIO keeps it)
        pha
        jsr disk_close
        pla
        ldy #'3'
        cmp #<DISK_LEN
        beq dld_magic
        ldy #'2'
        cmp #<BANK_LEN          ; a SYN2 file: the bank, no pattern
        beq dld_magic
        cmp #4+4*18             ; a SYN1 file: 18 params a slot
        bne dsk_err
        ldy #'1'
dld_magic
        sty disk_ver
        tya                     ; "SYN" + the version this length must have
        cmp disk_buf+3          ; (not our file -> error, bank untouched)
        bne dsk_err
        ldx #2
dld_m
        lda disk_buf,x
        cmp disk_magic,x
        bne dsk_err
        dex
        bpl dld_m
        cpy #'1'
        bne dld_cur
        jsr dld_spread          ; old layout -> the current one
dld_cur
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
        lda disk_ver
        cmp #'3'
        bne dld_nopat
        jsr dld_pattern         ; SYN3: the pattern too
dld_nopat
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
disk_magic .byte 'SYN3'

; PRESET-cell flash texts (5 cells, like the slot names)
txt_wrote  .byte "WROTE",$FF
txt_read   .byte "READ ",$FF
txt_error  .byte "ERROR",$FF
flash_lo   .byte <txt_saved,<txt_wrote,<txt_read,<txt_error
flash_hi   .byte >txt_saved,>txt_wrote,>txt_read,>txt_error

disk_buf   .ds DISK_LEN
