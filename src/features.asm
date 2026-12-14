; ============================================================================
;  FEATURE SEGMENT ($7000-): tempo clock, sequencer (nearest-step recording,
;  count-in + metronome, drum lane), drum sounds, LFO shapes/destinations,
;  pitch envelope, paddle knob, octave keys, NOTE field, envelope picture,
;  BPM / named-value widgets.
;  Work variables for this segment live at V2 ($6800, the unused start of the
;  PM area), zeroed at start-up like page 6.
; ============================================================================
        org $7000

DRUM_LO = $FB           ; note_idx codes $FB..$FD are the drum keys (8 / 4 / 1)
CK_NORM = 100           ; metronome click half-period (delay loops): ~1.8 kHz
CK_ACC  = 60            ; accented click (step 0 / first count-in beat): ~2.9 kHz

; one-time setup (after hi_init)
feat_init
        jsr song_init
        lda PADDL0              ; paddle: start from where the knob is, so the
        sta pad_last            ; first frame doesn't move a param
        lda #$FF
        sta drum_latch
        sta env_sig             ; envelope picture: draw on the first idle frame
; NTSC: the machine runs 60 frames a second on a 1.7898 MHz clock (PAL: 50 and
; 1.7734). Everything timed in frames (envelopes, LFO, tempo, arpeggio, glide,
; drums) would run 20 % fast and the 16-BIT notes 16 cents sharp. So on NTSC
; the main loop skips the time step of every 6th frame (5 of 6 = 50 a second on
; average) and the 16-bit divider table is replaced. The 8-bit clock modes stay
; 16 cents sharp: their dividers are too coarse for a correction that small.
ntsc_init
        lda PALREG
        and #$0E
        beq ni_done             ; PAL
        lda #1
        sta ntsc
        lda #6
        sta ntsc_cnt
        ldx #64
ni_copy
        lda chrom16n_lo,x
        sta chrom16_lo,x
        lda chrom16n_hi,x
        sta chrom16_hi,x
        dex
        bpl ni_copy
ni_done
        rts
; C set <=> this frame's time step is to be skipped (NTSC, every 6th frame)
ntsc_skip
        lda ntsc
        beq ns_no
        dec ntsc_cnt
        bne ns_no
        lda #6
        sta ntsc_cnt
        sec
        rts
ns_no
        clc
        rts
; 16-bit chromatic dividers for the NTSC clock: n = round(1789772.5 / (2 f) - 7)
chrom16n_lo
        .byte $6B,$6B,$96,$EA,$64,$03,$C4,$A5,$A4,$C0,$F8,$49
        .byte $B2,$32,$C8,$72,$2F,$FE,$DE,$CF,$CF,$DD,$F8,$21
        .byte $55,$96,$E0,$35,$94,$FB,$6C,$E4,$64,$EB,$79,$0D
        .byte $A7,$47,$ED,$97,$46,$FA,$B2,$6E,$2E,$F2,$B9,$83
        .byte $50,$20,$F3,$C8,$A0,$7A,$56,$34,$14,$F5,$D9,$BE
        .byte $A5,$8D,$76,$61,$4C
chrom16n_hi
        .byte $35,$32,$2F,$2C,$2A,$28,$25,$23,$21,$1F,$1D,$1C
        .byte $1A,$19,$17,$16,$15,$13,$12,$11,$10,$0F,$0E,$0E
        .byte $0D,$0C,$0B,$0B,$0A,$09,$09,$08,$08,$07,$07,$07
        .byte $06,$06,$05,$05,$05,$04,$04,$04,$04,$03,$03,$03
        .byte $03,$03,$02,$02,$02,$02,$02,$02,$02,$01,$01,$01
        .byte $01,$01,$01,$01,$01

; ----------------------------------------------------------------------------
;  Tempo clock: a 16-bit phase accumulator. TEMPO picks the BPM (bpm_tab); a
;  step is a sixteenth note, so the phase gains BPM*4/60/50 of a step per frame
;  and a step falls on every carry. (The old clock counted (16-TEMPO)*2+2
;  whole frames: only 16 unevenly spaced speeds, three of them in the whole
;  94-190 BPM range.) tk = 1 on frames where the clock ticked.
; ----------------------------------------------------------------------------
tempo_tick
        ldx tempo
        lda #0
        sta tk
        clc
        lda tempo_lo
        adc tinc_lo,x
        sta tempo_lo
        lda tempo_hi
        adc tinc_hi,x
        sta tempo_hi
        bcc tt_pend
        lda swing               ; SWING: the off-beat (odd) steps of a playing
        beq tt_go               ; pattern are held back until the phase reaches
        lda seq_play            ; swing/32 of a step; the even steps stay on the
        beq tt_go               ; grid, so the bar keeps its length
        lda seq_cnt
        bne tt_go
        lda seq_pos
        lsr
        bcc tt_go
        lda #1
        sta swing_pend
tt_pend
        lda swing_pend
        beq tt_done
        lda swing
        asl
        asl
        asl
        cmp tempo_hi
        beq tt_go
        bcs tt_done             ; not there yet
tt_go
        lda #0
        sta swing_pend
        inc tk
tt_done
        rts
; BPM per TEMPO value, and the phase increment = round(BPM * 65536 / 750)
bpm_tab
        .byte 30,40,50,60,70,80,90,100,110,120,130,140,150,160,180,200
tinc_lo
        .byte <2621,<3495,<4369,<5243,<6117,<6991,<7864,<8738
        .byte <9612,<10486,<11360,<12233,<13107,<13981,<15729,<17476
tinc_hi
        .byte >2621,>3495,>4369,>5243,>6117,>6991,>7864,>8738
        .byte >9612,>10486,>11360,>12233,>13107,>13981,>15729,>17476

; make the tempo clock tick on this frame (tempo_tick runs later in the frame)
seq_fire
        lda #0
        sta swing_pend
        lda #$FF
        sta tempo_lo
        sta tempo_hi
        rts

; accent: mark step X if OPTION is held, else clear its mark (bit 7 of the
; drum-lane byte). Preserves X.
acc_mark
        lda seq_drum,x
        and #$7F
        sta seq_drum,x
        lda con_now
        and #$04
        beq am_done
        lda seq_drum,x
        ora #$80
        sta seq_drum,x
am_done
        rts
; write drum-lane value A to step X, keeping the step's accent mark
drum_put
        sta tmpA
        lda seq_drum,x
        and #$80
        ora tmpA
        sta seq_drum,x
        rts

; metronome click on the console speaker (GTIA CONSOL bit 3): costs no POKEY
; channel. A = half-period delay. Bits 0-2 are written 0, as the console-key
; read requires. Leaves the speaker where the OS VBI parks it (8).
click
        sta ck_d
        ldx #6
ck_l
        txa
        and #1
        asl
        asl
        asl
        sta CONSOL
        ldy ck_d
ck_w
        dey
        bne ck_w
        dex
        bne ck_l
        lda #8
        sta CONSOL
        inc click_n
        rts

; ----------------------------------------------------------------------------
;  Sequencer transport
; ----------------------------------------------------------------------------
seq_toggle_play
        lda seq_play
        eor #1
        sta seq_play
        bne stp_start
        sta seq_cnt             ; (A = 0) stopped: no count-in pending
        lda #$FF                ; and release the sequencer's note
        sta seq_voice
        rts
stp_start
        lda #0                  ; just started: from step 0, on this frame
        sta seq_pos
        sta seq_cnt
        lda #1
        sta dbeat_cnt           ; RHYTHM restarts with the pattern (hit on step 0)
        sta seq_first
        jmp seq_fire

; SELECT = record arm (non-destructive; Shift+< clears). Arming while the loop
; plays punches in; arming while stopped starts the clock with a ONE-BAR
; COUNT-IN (4 clicks, a beat = 4 steps) and then records from step 0. To
; step-enter instead, stop the clock (START) while armed.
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
        sta drum_latch
        lda #3
        sta seq_dirty
        lda #0                  ; record at the pitch you play: transpose back to 0
        sta seq_xpose
        lda seq_play
        bne str_done            ; already playing -> punch in on the running loop
        lda #0
        sta seq_pos
        lda #1
        sta seq_play
        sta dbeat_cnt
        sta seq_first
        lda #16                 ; 16 steps = 4 beats of count-in before step 0
        sta seq_cnt
        jmp seq_fire
str_done
        rts

; step entry: write note-lane value A (drum lane cleared) at the write head,
; advance it (wrap at 16) and grow the loop to the furthest step written.
seq_step_write
        ldy #0
seq_step_w2                     ; A = note-lane value, Y = drum-lane value
        ldx seq_wpos
        sta seq_notes,x
        tya
        sta seq_drum,x
        jsr acc_mark
        inx
        cpx seq_len
        bcc sq_nolen
        stx seq_len
sq_nolen
        cpx #16
        bne sq_wok
        ldx #0
sq_wok
        stx seq_wpos
        lda #3
        sta seq_dirty
        rts

; step entry Backspace: step the write head back, blank that step (both lanes)
; and, if it was the last step of the loop, shorten the loop. No-op at step 0.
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
        lda #0
        sta seq_drum,x
        inx
        cpx seq_len
        bne ssb_dirty
        dex
        stx seq_len
ssb_dirty
        lda #3
        sta seq_dirty
ssb_done
        rts

; Z flag set (BEQ) <=> step entry is active (record armed, clock stopped)
seq_is_stepentry
        lda seq_rec
        beq sie_no
        lda seq_play
        rts
sie_no
        lda #1
        rts

; drum key code ($FD/$FC/$FB) -> drum-lane value (1 snare / 2 kick / 3 hat)
drum_lane_val
        eor #$FF
        clc
        adc #$FF                ; = $FE - code
        rts

; a real-time take pins an empty loop to 16 steps; mark both grid rows dirty
sq_pin
        lda seq_len
        bne sq_haslen
        lda #16
        sta seq_len
sq_haslen
        lda #3
        sta seq_dirty
        rts

; Real-time onset (A = note_idx, clock running, armed): quantise to the NEAREST
; step. In the first half of a step interval the tick has just passed, so the
; note belongs to the step that just played and is written there at once; in
; the second half it is latched and the next tick writes it. (It used to be
; latched always: playing 1 frame late put the note a whole step late.)
seq_onset
        ldy seq_cnt
        bne so_done             ; still counting in -> not part of the take
        ldy seq_first
        bne so_latch            ; before step 0's tick -> it is for step 0
        ldy swing_pend
        bne so_latch            ; a swung step is still to come -> it is for that
        ldy tempo_hi
        bmi so_latch            ; second half of the interval -> next tick
        ldx seq_pos             ; first half -> the step that just played
        bne so_prev
        ldx seq_len
        bne so_prev
        ldx #16
so_prev
        dex
        cmp #DRUM_LO
        bcs so_dnow
        sta seq_notes,x
        jsr acc_mark
        jmp sq_pin
so_dnow
        jsr drum_lane_val
        jsr drum_put
        jmp sq_pin
so_latch
        cmp #DRUM_LO
        bcs so_dlatch
        sta rec_latch
so_done
        rts
so_dlatch
        jsr drum_lane_val
        sta drum_latch
        rts

; ----------------------------------------------------------------------------
;  Pattern transpose. In TRANSPOSE mode (key X), while a pattern plays and
;  record is not armed, a piano key does not sound: it becomes the pattern's
;  new root (Q = as recorded). The amount stays when the mode is left, so you
;  can re-root the loop and then play over it. A = note_idx; C set = taken.
; ----------------------------------------------------------------------------
xpose_key
        ldy seq_xmode
        beq xk_no
        ldy seq_play
        beq xk_no
        ldy seq_rec
        bne xk_no
        sta seq_xpose
        lda #$FF
        sta held_voice
        sec
        rts
xk_no
        clc
        rts

; transport row badge: "XPOSE nn" (inverse while the mode is on, plain while a
; transposition is left in force, blank otherwise). Redrawn on change only.
xpose_draw
        lda seq_xmode
        beq xd_m
        lda #$80
xd_m
        ora seq_xpose
        cmp prev_sx
        beq xd_done
        sta prev_sx
        tax
        beq xd_blank
        lda #0
        cpx #$80
        bcc xd_inv
        lda #$FF
xd_inv
        sta bc_inv
        lda #<txt_xpose
        ldx #>txt_xpose
        bne xd_put
xd_blank
        lda #<txt_blk8
        ldx #>txt_blk8
xd_put
        sta srcptr
        stx srcptr+1
        lda #18
        sta bc_col
        lda #72
        sta bc_scan
        jsr print_strz
        lda #0
        sta bc_inv
        lda prev_sx
        beq xd_done
        lda seq_xpose           ; two digits
        ldx #$10
        cmp #10
        bcc xd_d
        sbc #10
        inx
xd_d
        pha
        stx bc_code
        lda #24
        sta bc_col
        lda #72
        sta bc_scan
        jsr blit_char
        pla
        clc
        adc #$10
        sta bc_code
        lda #25
        sta bc_col
        lda #72
        sta bc_scan
        jsr blit_char
xd_done
        rts
txt_xpose  .byte "XPOSE ",$FF
txt_blk8   .byte "        ",$FF

; ----------------------------------------------------------------------------
;  Sequencer tick: record onsets, and on each tempo tick play the step under
;  the head (drum lane + note lane), capture what was played, advance.
; ----------------------------------------------------------------------------
seq_tick
        lda seq_rec             ; --- record: detect a new onset ---
        beq sq_norec
        lda note_idx
        cmp #$FF
        beq sq_recdone
        cmp seq_prevn
        beq sq_recdone          ; same held key -> not a new onset
        ldy seq_play
        bne sq_rt
        cmp #DRUM_LO            ; STOPPED+REC = step entry
        bcc sq_se_note
        jsr drum_lane_val       ; a drum key: its lane, a rest in the note lane
        tay
        lda #$FF
        jsr seq_step_w2
        jmp sq_se_done
sq_se_note
        jsr seq_step_write
sq_se_done
        lda note_idx
        jmp sq_recdone
sq_rt
        jsr seq_onset           ; PLAYING+REC = real time
        lda note_idx
sq_recdone
        sta seq_prevn
        jmp sq_play
sq_norec
        lda #$FF
        sta seq_prevn
        sta rec_latch           ; not armed -> drop any pending latch
        sta drum_latch
sq_play
        lda seq_play            ; --- play / real-time clock ---
        bne sq_playing
        lda #$FF                ; clock stopped -> the sequencer owns no voice
        sta seq_voice
        rts
sq_playing
        lda tk
        bne sq_ticked
        rts
sq_ticked
        lda seq_cnt             ; count-in: click on each beat, play nothing
        beq sq_step
        and #3
        bne sq_cnt1
        ldy #CK_NORM
        lda seq_cnt
        cmp #16
        bne sq_cck
        ldy #CK_ACC
sq_cck
        tya
        jsr click
sq_cnt1
        dec seq_cnt
        rts
sq_step
        lda seq_pos             ; beat pulse: the title bar brightens on every
        and #3                  ; beat, more on the first step of the pattern
        bne sq_nopulse
        ldy #4
        lda seq_pos
        bne sq_pulse
        ldy #6
sq_pulse
        sty title_add
        lda #3
        sta beat_fl
sq_nopulse
        lda #0
        sta seq_first
        lda #1                  ; tell drum_beat_tick a step boundary passed
        sta seq_stepped
        lda seq_rec             ; metronome while armed: every beat (4 steps)
        beq sq_noclk
        lda seq_pos
        and #3
        bne sq_noclk
        ldy #CK_NORM
        lda seq_pos
        bne sq_ck
        ldy #CK_ACC
sq_ck
        tya
        jsr click
sq_noclk
        ldx seq_pos
        lda seq_drum,x          ; drum lane: independent of the note lane, so a
        and #$7F                ; step can carry a drum hit AND a note (bit 7 =
        beq sq_nolane           ; the step's accent mark)
        sec
        sbc #1
        jsr drum_hit_id
        ldx seq_pos
sq_nolane
        ldy song_base_hi        ; a SONG is selected: its lead owns the sequencer's
        bne sq_nostep           ; voice, the note lane is silent (drums still play)
        lda seq_notes,x
        cmp #$FE                ; TIE -> the held note rings on
        beq sq_nostep
        cmp #$FD                ; (old patterns: a drum hit in the note lane)
        bne sq_nodrum
        jsr drum_hit
        jmp sq_nostep
sq_nodrum
        cmp #$FF
        bne sq_playnote
sq_restrel
        lda #$FF                ; rest -> release the SEQUENCER's voice
        sta seq_voice
        jmp sq_nostep
sq_playnote
        sta tmpA
        lda seq_rec             ; while RECORDING, don't let the clock re-strike a
        beq sq_pn_go            ; note you are holding live
        lda tmpA
        cmp note_idx
        beq sq_restrel
sq_pn_go
        ldx #15                 ; ACCENT: once any step is marked, the unmarked
        lda #0                  ; ones play 3 levels down
sq_acc
        ora seq_drum,x
        dex
        bpl sq_acc
        asl                     ; C = some step carries a mark
        lda #0
        bcc sq_att
        ldx seq_pos
        ldy seq_drum,x
        bmi sq_att              ; this one is accented -> full level
        lda #3
sq_att
        sta seq_att
        ldy octave
        lda octave_base,y
        clc
        adc tmpA
        clc
        adc seq_xpose           ; pattern transpose (trigger_note clamps the top)
        jsr trig_seq            ; (avoids the live key's voice)
        stx seq_voice
sq_nostep
        lda seq_rec             ; real time: capture into this step
        beq sq_adv
        lda drum_latch          ; a drum onset latched since the last tick?
        cmp #$FF
        beq sq_nodl
        ldx seq_pos
        jsr drum_put
        jsr sq_pin
        lda #$FF
        sta drum_latch
sq_nodl
        lda rec_latch           ; a NEW note onset latched?
        cmp #$FF
        bne sq_cap
        lda note_idx            ; else still holding a pitched key?
        cmp #DRUM_LO            ; (none, or a drum key: a one-shot, never a tie)
        bcs sq_adv
        ldx seq_pos             ; held pitch -> extend with a TIE, only into a REST
        lda seq_notes,x
        cmp #$FF
        bne sq_adv
        lda #$FE
sq_cap
        ldx seq_pos
        sta seq_notes,x
        cmp #$FE                ; (a tie keeps the mark its step has)
        beq sq_capd
        jsr acc_mark
sq_capd
        jsr sq_pin
        lda #$FF
        sta rec_latch
sq_adv
        inc seq_pos             ; wrap at the recorded length (or 16 if empty)
        ldx seq_len
        bne sq_lim
        ldx #16
sq_lim
        cpx seq_pos             ; wrap at pos >= len (not only ==: a head left past
        beq sq_wrap             ; a shortened loop would otherwise run on through
        bcs sq_done             ; page 6 as if it were pattern data)
sq_wrap
        lda #0
        sta seq_pos
sq_done
        rts

; ----------------------------------------------------------------------------
;  Drum voice on channel 4 (8-bit clock modes). Three sounds:
;    0 SNARE  key 1  5+17-bit noise, fixed pitch          (the original drum)
;    1 KICK   key 4  pure tone whose pitch falls as it decays
;    2 HAT    key 8  white noise, high, half the decay time
;  DRUM = decay length (0 = off). drum_tick runs after update_sound and owns
;  channel 4 while a hit rings (ch_owned keeps the voice loop off it).
; ----------------------------------------------------------------------------
drum_hit
        lda #0
drum_hit_id                     ; A = sound 0..2
        tay
        lda drum_dec            ; DRUM = 0 -> off
        beq dh_off
        lda clock15             ; no drum in 16-bit mode (channel 4 is paired)
        cmp #2
        beq dh_off
        sty drum_id
        lda drum_f0,y
        sta drum_f
        lda #15
        sta drum_level
        jsr drum_rate           ; full level held for one decay interval first
        clc                     ; (+1: drum_tick runs later in this same frame
        adc #1                  ; and decrements it once before emitting)
        sta drum_timer
dh_off
        rts
drum_rate                       ; A = frames per level step for the current sound
        lda drum_dec
        ldy drum_id
        cpy #2
        bne dr_ok
        lsr                     ; hat: half as long (at least 1)
        bne dr_ok
        lda #1
dr_ok
        rts
drum_tick
        lda drum_level
        bne dt_active
        rts                     ; idle -> channel 4 is voice 3's
dt_active
        lda clock15             ; 16-bit reclaimed channel 4 -> drop the drum (the
        cmp #2                  ; 16-bit output already wrote the pair this frame)
        beq dt_kill
        lda drum_dec            ; DRUM turned off -> silence the ringing drum NOW:
        bne dt_decay            ; update_sound left channel 4 to the drum this frame
        sta AUDC1+6             ; (A = 0)
dt_kill
        lda #0
        sta drum_level
        rts
dt_decay
        dec drum_timer
        bne dt_emit
        jsr drum_rate
        sta drum_timer
        dec drum_level
dt_emit
        ldy drum_id
        lda drum_f
        sta AUDF1+6
        clc
        adc drum_sw,y           ; kick: AUDF rises = pitch falls (saturating)
        bcc dt_f
        lda #$FF
dt_f
        sta drum_f
        lda drum_dist,y
        ora drum_level
        sta AUDC1+6
        rts
drum_f0   .byte $1E,$70,$03     ; start AUDF
drum_sw   .byte 0,14,0          ; AUDF added per frame
drum_dist .byte $00,$A0,$80     ; AUDC distortion bits

; live drum hit from the drum keys: fire on a fresh press (read_keyboard sets
; note_idx = $FD/$FC/$FB while 1/4/8 is held). drum_key = the code last fired.
drum_key_tick
        lda note_idx
        cmp #DRUM_LO
        bcc dk_up
        cmp #$FE
        bcs dk_up
        cmp drum_key
        beq dk_done             ; still held -> no re-fire
        sta drum_key
        eor #$FF
        clc
        adc #$FE                ; sound = $FD - code
        jmp drum_hit_id
dk_up
        lda #0
        sta drum_key
dk_done
        rts

; auto drum-machine: when RHYTHM>0, fire the snare every (16-RHYTHM) steps.
; While a pattern plays it counts the sequencer's own steps (locked to the
; pattern, restarts on START); otherwise it counts the free-running tempo clock.
drum_beat_tick
        lda drum_beat
        beq dbt_done
        lda seq_play
        beq dbt_free
        lda seq_stepped
        beq dbt_done
        bne dbt_beat
dbt_free
        lda tk
        beq dbt_done
dbt_beat
        dec dbeat_cnt
        bne dbt_done
        lda #16                 ; reload spacing = 16 - RHYTHM (min 1) and fire
        sec
        sbc drum_beat
        bne dbt_sok
        lda #1
dbt_sok
        sta dbeat_cnt
        jsr drum_hit
dbt_done
        lda #0
        sta seq_stepped
        rts

; ----------------------------------------------------------------------------
;  LFO: a phase accumulator (lfo_inc: ~0.2 .. ~10.5 Hz at 50 fps).
;  LFO SHAPE  0 TRIANG  1 SQUARE  2 RAMP (rising)  3 RANDOM (new value per cycle)
;  LFO DEST   0 PITCH (vibrato, lfo_offset)  1 VOLUME (tremolo, lfo_att)
;             2 FILTER (HP cutoff sweep, lfo_val added to the cutoff clock)
;  lfo_val = round(shape * depth / 128), shape = -64..+63 -> -8..+8 at DEPTH 15.
; ----------------------------------------------------------------------------
lfo_tick
        lda #0
        sta lfo_att
        sta lfo_val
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
        php                     ; C = the phase wrapped (a new cycle starts)
        ldy lfo_shape
        beq lt_tri
        dey
        beq lt_sq
        dey
        beq lt_ramp
        plp                     ; RANDOM: sample POKEY's noise once per cycle
        bcc lt_rheld
        lda RANDOM
        lsr
        sec
        sbc #64
        sta lfo_hold
lt_rheld
        lda lfo_hold
        jmp lt_have
lt_sq
        plp
        lda lfo_phase
        bmi lt_sqn
        lda #63
        bne lt_have
lt_sqn
        lda #$C0                ; -64
        bne lt_have
lt_ramp
        plp
        lda lfo_phase
        lsr
        sec
        sbc #64
        jmp lt_have
lt_tri
        plp
        lda lfo_phase
        clc
        adc #64                 ; q = phase+64 -> phase 0 is the rising zero crossing
        bpl lt_up
        eor #$FF                ; q 128..255 -> 127..0 (falling half)
lt_up
        sec
        sbc #64
lt_have                         ; A = shape value -64..+63
        tax                     ; (sets N from the value; scale_off keeps X)
        php
        bpl lt_mag
        eor #$FF
        clc
        adc #1
lt_mag
        sta dv_audf             ; |shape| * depth / 128 (rounded)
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
        sta lfo_val
        ldy lfo_dest
        bne lt_other
        sta lfo_offset          ; PITCH
        rts
lt_other
        ldx #0
        stx lfo_offset
        dey
        bne lt_done             ; FILTER: hpf_cutoff reads lfo_val
        lda lfo_depth           ; VOLUME: attenuation = (peak - value) / 2, so the
        lsr                     ; level dips from full by up to depth/2 levels
        sec
        sbc lfo_val
        bpl lt_att
        lda #0
lt_att
        lsr
        sta lfo_att
lt_done
        rts
lfo_inc                         ; phase step per frame for LFO RATE 0..15
        .byte 1,2,3,4,6,8,10,13,16,20,24,28,33,39,46,54

; vctl = distortion | (voice level - tremolo). Preserves X.
mk_vctl
        lda voice_level,x
        sec
        sbc lfo_att
        bcc mv_zero
        sbc vatt,x              ; an unaccented sequencer note (C is set)
        bcs mv_ok
mv_zero
        lda #0
mv_ok
        ldy wave_idx
        ora wave_base,y
        sta vctl
        rts

; A = HP-filter cutoff clock value: (16 - HPF) * 4, plus the LFO when it is
; routed to the filter (never below 1)
hpf_cutoff
        lda #16
        sec
        sbc hpf_cut
        asl
        asl
        ldy lfo_dest
        cpy #2
        bne hc_done
        clc
        adc lfo_val
        bmi hc_min
        bne hc_done
hc_min
        lda #1
hc_done
        rts

; ----------------------------------------------------------------------------
;  Pitch envelope: a new note starts PITCH ENV steps sharp (each step = 1/64
;  of the divider, ~27 cents) and falls back one step per frame -> plucks,
;  zaps, toms. penv = steps left, per voice.
; ----------------------------------------------------------------------------
pe_start                        ; (tail of tn_start; preserves X)
        lda pitch_env
        sta penv,x
        rts
pe_apply8                       ; 8-bit: vfreq -= penv * AUDF / 64
        lda penv,x
        beq pe_done
        dec penv,x
        eor #$FF
        clc
        adc #1
        sta dv_raw
        ldy #6
        jsr scale_off
        jmp add_clamp
pe_apply16                      ; 16-bit: N -= penv * (N >> 6)
        lda penv,x
        beq pe_done
        dec penv,x
        eor #$FF
        clc
        adc #1
        jmp add_scaled16
pe_done
        rts

; ----------------------------------------------------------------------------
;  Disk: a SYN1 bank (4 x 18 params) sitting in disk_buf+4 -> the current
;  4 x 21 layout. The three params added after PRESET (LFO DEST, LFO SHAPE,
;  PITCH ENV) come in as 0; TEMPO/DRUM/RHYTHM move up. Works down from the end
;  so nothing is overwritten before it is read.
; ----------------------------------------------------------------------------
dld_spread
        ldx #4*18-1             ; source index
        ldy #4*NSAVE-1          ; destination index
ds_slot
        lda #3                  ; TEMPO DRUM RHYTHM
        jsr ds_copy
        lda #0                  ; the three new params
        sta disk_buf+4,y
        dey
        sta disk_buf+4,y
        dey
        sta disk_buf+4,y
        dey
        lda #15                 ; WAVEFORM .. GLIDE
        jsr ds_copy
        cpy #$FF
        bne ds_slot
        rts
ds_copy
        sta tmpA
ds_c
        lda disk_buf+4,x
        sta disk_buf+4,y
        dex
        dey
        dec tmpA
        bne ds_c
        rts

; ----------------------------------------------------------------------------
;  Paddle 0 as a knob for the selected param. Acts only when the pot MOVES
;  (>= 4 counts), so with no paddle plugged in (a steady 228) and against pot
;  jitter it does nothing, and the keys/joystick keep working alongside.
;  Fully clockwise (pot 0) = the param's maximum.
; ----------------------------------------------------------------------------
paddle_tick
        lda PADDL0
        sec
        sbc pad_last
        bcs pd_abs
        eor #$FF
        adc #1
pd_abs
        cmp #4
        bcc pd_done
        lda PADDL0
        sta pad_last
        lda #228                ; v = 228 - pot, stretched to 0..255
        sec
        sbc pad_last
        bcs pd_v
        lda #0
pd_v
        sta tmpA
        lsr
        lsr
        lsr
        clc
        adc tmpA
        bcc pd_s
        lda #$FF
pd_s
        sta dv_audf
        ldx cur_param
        lda param_max,x
        sta dv_raw
        ldy #8
        jsr scale_off           ; round(v * max / 256), keeps X
        cmp param_maxp1,x
        bcc pd_st
        lda param_max,x
pd_st
        sta tmp2
        lda param_lo,x
        sta adjptr
        lda param_hi,x
        sta adjptr+1
        ldy #0
        lda tmp2
        sta (adjptr),y
pd_done
        rts

; ----------------------------------------------------------------------------
;  Extra unshifted keys (from hi_navkeys, fresh press): < and > step OCTAVE
;  from anywhere, without leaving the selected param. C set = handled.
; ----------------------------------------------------------------------------
nav_more
        lda nav_shift
        bne nm_no
        lda nav_base
        cmp #$36                ; <
        bne nm_n1
        lda octave
        beq nm_yes
        dec octave
nm_yes
        sec
        rts
nm_n1
        cmp #$37                ; >
        bne nm_n2
        lda octave
        cmp #4                  ; (mode_sync caps it at +0 in the 8-bit modes)
        bcs nm_yes
        inc octave
        sec
        rts
nm_n2
        cmp #$16                ; X = TRANSPOSE mode on / off
        bne nm_no
        lda seq_xmode
        eor #1
        sta seq_xmode
        sec
        rts
nm_no
        clc
        rts

; ----------------------------------------------------------------------------
;  NOTE field: shows what is SOUNDING -- the live key's note as it was struck
;  (an OCTAVE change only affects the next note, and the name with it), else
;  the sequencer's current note, else blank. It is redrawn on a CLOCK change,
;  which re-strikes a held key and changes the octave digit.
;  dnote = absolute note 0..64, a drum code, or $FF.
; ----------------------------------------------------------------------------
calc_dnote                      ; Z set <=> the field already shows this
        lda note_idx
        cmp #$FF
        beq cd_seq
        cmp #DRUM_LO
        bcs cd_have
        ldy arp_rate            ; arpeggiating: show the held root, not every step
        bne cd_root
        ldy held_voice          ; the note the live key is actually sounding
        cpy #$FF
        beq cd_root
        lda voice_note,y
        jmp cd_have
cd_root
        ldy octave
        clc
        adc octave_base,y
        jmp cd_have
cd_seq
        ldy seq_voice
        cpy #$FF
        beq cd_have
        lda voice_note,y
cd_have
        sta dnote
        cmp prev_dnote
        bne cd_done
        lda clock15
        cmp prev_dclk
cd_done
        rts
note_changed                    ; Z clear <=> the key bar or NOTE field is stale
        lda note_idx
        cmp prev_note
        bne nc_done
        jmp calc_dnote
nc_done
        rts
note_redraw
        lda note_idx
        cmp prev_note
        beq nr_name
        sta prev_note
        jsr key_indicator
nr_name
        jsr calc_dnote
        beq nr_done
        lda dnote
        sta prev_dnote
        lda clock15
        sta prev_dclk
        jmp draw_note
nr_done
        rts

; NOTE name (3 chars) at col 35, scan 0
draw_note
        lda #0
        sta bc_inv
        sta bc_mode
        sta bc_scan
        lda #35
        sta bc_col
        lda dnote
        cmp #DRUM_LO
        bcc dn_play
        cmp #$FF
        beq dn_blank
        eor #$FF                ; drum key: its name
        clc
        adc #$FE                ; sound = $FD - code
        tax
        lda dname_lo,x
        sta srcptr
        lda dname_hi,x
        sta srcptr+1
        jmp print_strz
dn_blank
        lda #$00                ; blank 3 cells
        sta bc_code
        jsr blit_char
        inc bc_col
        jsr blit_char
        inc bc_col
        jmp blit_char
dn_play
        ldy #2                  ; index 0 is C2 ...
        cmp #65
        bcc dn_p0
        sbc #56                 ; ... a song's A0..B1 (65..79) -> 9..23 from C0
        ldy #0
dn_p0
        sty dn_ob
        ldx #0
dn_div
        cmp #12
        bcc dn_div_done
        sec
        sbc #12
        inx
        jmp dn_div
dn_div_done
        ; A = semitone 0..11, X = octave step. blit_char clobbers X/s0/s1, so
        ; the values are held in tmpA/tmp2.
        asl
        sta tmpA
        txa
        clc
        adc dn_ob               ; the table is labelled from C2 (15 KHZ / 16-BIT)
        ldy clock15
        bne dn_oct_done
        clc
        adc #2                  ; NORMAL sounds two octaves higher
dn_oct_done
        clc
        adc #$10
        sta tmp2
        ldx tmpA
        lda note_names,x
        sta bc_code
        jsr blit_char
        inc bc_col
        ldx tmpA
        lda note_names+1,x
        sta bc_code
        jsr blit_char
        inc bc_col
        lda tmp2
        sta bc_code
        jmp blit_char
txt_kik    .byte "KIK",$FF
txt_hat    .byte "HAT",$FF
dname_lo   .byte <txt_drm,<txt_kik,<txt_hat
dname_hi   .byte >txt_drm,>txt_kik,>txt_hat

; ----------------------------------------------------------------------------
;  Sequencer grid, second row (scan 64): the drum lane. S / K / H or blank.
; ----------------------------------------------------------------------------
seq_drumrow
        lda #0
        sta bc_inv
        sta bc_mode
        ldx #0
sdr_cell
        stx s_kc
        txa
        asl
        clc
        adc #4
        sta bc_col
        lda #64
        sta bc_scan
        lda seq_drum,x
        asl                     ; C = accent mark -> the cell in inverse video
        lda #0
        bcc sdr_inv
        lda #$FF
sdr_inv
        sta bc_inv
        lda seq_drum,x
        and #$7F
        tay
        cpy #4
        bcc sdr_ok
        ldy #0
sdr_ok
        lda lane_char,y
        sta bc_code
        jsr blit_char
        ldx s_kc
        inx
        cpx #16
        bne sdr_cell
        lda #0
        sta bc_inv
        rts
lane_char  .byte $00,$33,$2B,$28        ; blank, S, K, H (screen codes)

; ----------------------------------------------------------------------------
;  Widgets
; ----------------------------------------------------------------------------
; TEMPO: knob + the tempo in BPM (3 digits). X = param index.
draw_bpm
        lda p_knobcx,x
        sta kcx
        lda p_scan,x
        sta dp_scan
        clc
        adc #5
        sta kcy
        lda p_numcol,x
        sta dp_numcol
        lda tempo
        sta kfrm
        jsr draw_knob
        lda #0
        sta bc_inv
        sta bc_mode
        lda dp_numcol
        sta bc_col
        lda dp_scan
        sta bc_scan
        ldx tempo
        lda bpm_tab,x
        ldy #0
db_h
        cmp #100
        bcc db_hd
        sbc #100
        iny
        bne db_h
db_hd
        pha
        tya
        beq db_put              ; leading zero -> blank
        clc
        adc #$10
db_put
        sta bc_code
        jsr blit_char
        inc bc_col
        pla
        jmp num2

; named-value widgets (CLOCK, LFO DEST, LFO SHAPE): srcptr -> the 6-character
; name of param dct_p's current value
name_ptr
        ldx dct_p
        lda p_vaddr_lo,x
        sta srcptr
        lda p_vaddr_hi,x
        sta srcptr+1
        ldy #0
        lda (srcptr),y
        jsr mul6                ; (keeps X)
        ldy #0
        cpx #3                  ; CLOCK
        beq np_have
        iny
        cpx #LFODEST_IDX
        beq np_have
        iny
        cpx #SONG_IDX
        bne np_have
        iny
np_have
        clc
        adc names_lo,y
        sta srcptr
        lda names_hi,y
        adc #0
        sta srcptr+1
        rts
names_lo   .byte <clock_names,<dest_names,<shape_names,<song_names
names_hi   .byte >clock_names,>dest_names,>shape_names,>song_names
dest_names
        .byte "PITCH ","VOLUME","FILTER"
shape_names
        .byte "TRIANG","SQUARE","RAMP  ","RANDOM"
txt_lfodst .byte "LFO DEST",$FF
txt_lfoshp .byte "LFO SHAPE",$FF
txt_penv   .byte "PITCH ENV",$FF

; ----------------------------------------------------------------------------
;  Envelope picture (Voice page): the ADSR shape, 32x32 pixels at x 128..159,
;  scans 40..71, redrawn when ATTACK/DECAY/SUSTAIN/RELEASE/VOLUME change.
;  Level 0..15 -> 2 pixels per level; A/D/R are 1..8 pixels wide, S is 8.
; ----------------------------------------------------------------------------
ENV_X   = 128
ENV_BOT = 71
env_or_meters                   ; the idle display slot: picture if stale, else VU
        lda page
        bne eo_meters
        ldx #3
eo_cmp
        lda atk_rate,x
        cmp env_sig,x
        bne env_draw
        dex
        bpl eo_cmp
        lda volume
        cmp env_sig+4
        bne env_draw
eo_meters
        jmp draw_meters
env_draw
        ldx #3                  ; remember what is drawn
ed_sig
        lda atk_rate,x
        sta env_sig,x
        dex
        bpl ed_sig
        lda volume
        sta env_sig+4
        lda #ENV_BOT-31         ; clear the box: byte cols 16..19, 32 rows
        sta s1
        ldx #32
ed_clr
        ldy s1
        lda linetab_lo,y
        clc
        adc #ENV_X/8
        sta scrptr
        lda linetab_hi,y
        adc #0
        sta scrptr+1
        lda #0
        ldy #3
ed_c2
        sta (scrptr),y
        dey
        bpl ed_c2
        inc s1
        dex
        bne ed_clr
        lda #0
        sta pmode
        sta xhi
        lda #ENV_X
        sta xlo
        lda #ENV_BOT
        sta py
        jsr plot
        lda atk_rate            ; attack: up to VOLUME
        lsr
        tay
        iny
        lda volume
        jsr line_to
        lda sus_level           ; decay: down to min(SUSTAIN, VOLUME)
        cmp volume
        bcc ed_sus
        lda volume
ed_sus
        sta ln_sus
        lda dec_rate
        lsr
        tay
        iny
        lda ln_sus
        jsr line_to
        ldy #8                  ; sustain: held
        lda ln_sus
        jsr line_to
        lda rel_rate            ; release: down to silence
        lsr
        tay
        iny
        lda #0
        ; (falls through)
; line from the current point to (x + Y, level A), one column at a time; each
; column moves y by ceil(remaining rise / remaining columns), so it ends exactly
; on the target
line_to
        sty ln_dx
        asl
        sta tmp2
        lda #ENV_BOT
        sec
        sbc tmp2
        sta ln_ty
ln_col
        inc xlo
        ldx #1                  ; direction: +1 = down the screen
        lda ln_ty
        sec
        sbc py
        bcs ln_dir
        eor #$FF
        adc #1
        ldx #$FF
ln_dir
        stx ln_d
        ldx #0                  ; n = ceil(distance / columns left)
ln_q
        cmp #1
        bcc ln_qd
        inx
        sec
        sbc ln_dx
        bcs ln_q
ln_qd
        stx ln_n
        txa
        beq ln_one
ln_step
        lda py
        clc
        adc ln_d
        sta py
        jsr plot
        dec ln_n
        bne ln_step
        beq ln_next
ln_one
        jsr plot
ln_next
        dec ln_dx
        bne ln_col
        rts

; ----------------------------------------------------------------------------
;  Colour. GR.8 has one hue per scanline, so the colour comes from display-list
;  interrupts: a kernel recolours each of the 16 lines of the title bar and the
;  level meters, and one DLI per panel row starts a new band. Each DLI finds
;  its band from VCOUNT (not a counter), so an overrun frame cannot shift the
;  bands. Every register used is saved (the main loop is interrupted mid-draw).
;  Cost: 17 lines of WSYNC at the top + 8 DLIs of about one line each =
;  ~2800 cycles a frame.
; ----------------------------------------------------------------------------
KEYL_COL = $36          ; key light: the live key (orange)
SEQL_COL = $88          ; ... the sequencer's note (blue)

dli_h
        pha
        txa
        pha
        ldx VCOUNT
        cpx #16
        bcc dli_top
        lda dli_bg-16,x
        sta WSYNC
        sta COLPF2
        lda dli_fg-16,x
        sta COLPF1
        pla
        tax
        pla
        rti
dli_top                         ; fired on the last blank line: the title bar
        ldx #0                  ; (scanlines 0-7, brighter on a beat) ...
        clc
dt_l
        lda title_bg,x
        adc title_add           ; (C stays clear: cpx below, X < 8)
        sta WSYNC
        sta COLPF2
        inx
        cpx #8
        bne dt_l
dt_m                            ; ... the meters (8-15) and the first panel
        lda title_bg,x          ; band (entry 16)
        sta WSYNC
        sta COLPF2
        lda title_fg,x
        sta COLPF1
        inx
        cpx #17
        bne dt_m
        pla
        tax
        pla
        rti
;                 title bar (0-7)                  meters (8-15)                  band 0
title_bg
        .byte $70,$82,$94,$96,$96,$94,$82,$70,  $00,$C0,$C0,$C0,$C0,$C0,$00,$00,  $80
title_fg                        ; (the title lines keep the shadow's $0E)
        .byte $0E,$0E,$0E,$0E,$0E,$0E,$0E,$0E,  $0C,$0C,$0C,$0C,$0C,$0C,$0C,$0C,  $0C
; colours by VCOUNT 16.. : each DLI's whole neighbourhood maps to its band
dli_bg
        :20 .byte $90           ; VCOUNT 31: band 1 (scanline 31-50)
        :10 .byte $A0           ; 41: band 2
        :10 .byte $B0           ; 51: band 3
        :9  .byte $C0           ; 61: band 4
        :8  .byte $C0           ; 68: band 5
        :6  .byte $22           ; 77: hint strip
        :22 .byte $00           ; 81: keyboard (neutral white)
        :12 .byte $00           ; 107: the front edge of the keys (shaded)
dli_fg
        :20 .byte $0C
        :10 .byte $0C
        :10 .byte $0C
        :9  .byte $0C
        :8  .byte $0C
        :6  .byte $0E
        :22 .byte $0E
        :12 .byte $08

; per-frame colour state: let the beat pulse die away
colour_tick
        lda beat_fl
        beq ct_done
        dec beat_fl
        bne ct_done
        lda #0
        sta title_add
ct_done
; key light: player 3 over the piano key that is sounding -- the live key in
; orange, else the sequencer's note (when it is one of the 17 keys) in blue.
; Redrawn only when the key changes.
key_light
        lda note_idx
        ldy #KEYL_COL
        cmp #NUMKEYS
        bcc kl_have
        lda #$FF
        ldx seq_voice
        cpx #$FF
        beq kl_have
        ldy octave
        lda voice_note,x
        sec
        sbc octave_base,y
        ldy #SEQL_COL
        cmp #NUMKEYS
        bcc kl_have
        lda #$FF
kl_have
        cmp kl_prev
        beq kl_done
        sta kl_prev
        sty PCOLR0+3
        lda #0
        ldx #55
kl_e
        sta PM_P0+$300+32+132,x
        dex
        bpl kl_e
        ldx kl_prev
        cpx #$FF
        beq kl_off
        lda key_hpos,x
        sta HPOSP0+3
        lda key_black,x
        bne kl_blk
        lda #$FE                ; white key: the 28 px below the black keys
        ldx #19
kl_w
        sta PM_P0+$300+32+168,x
        dex
        bpl kl_w
        rts
kl_blk
        lda #$F0                ; black key: its 16 x 34 px
        ldx #33
kl_b
        sta PM_P0+$300+32+132,x
        dex
        bpl kl_b
        rts
kl_off
        lda #0
        sta HPOSP0+3
kl_done
        rts
key_hpos                        ; player x of each key's left edge (48 + x/2)
        .byte 53,64,68,79,83,98,109,113,124,128,139,143,158,169,173,184,188
key_black
        .byte 0,1,0,1,0,0,1,0,1,0,1,0,0,1,0,1,0

; ----------------------------------------------------------------------------
;  Help page: HELP (XL/XE) or ? shows every key on one screen, in place of the
;  panel; any key goes back (the arrows excepted). The engine keeps running:
;  a playing pattern plays on. It is drawn like a page change: the progressive
;  clear, then one line of text a frame.
; ----------------------------------------------------------------------------
HELP_N = 13
help_key                        ; A = base code of a fresh key. C set = consumed
        ldy help_on
        beq hk_closed
        ldy #0
        sty help_on
        sec
        rts
hk_closed
        cmp #$11                ; HELP
        beq hk_open
        cmp #$26                ; ? = Shift+/
        bne hk_no
        ldy nav_shift
        beq hk_no
hk_open
        ldy #1
        sty help_on
        sec
        rts
hk_no
        clc
        rts
help_tick                       ; up to 16 characters a frame (a whole 40-column
        ldx help_ln             ; line is ~28k cycles: more than a frame)
        cpx #HELP_N
        bcc ht_line
        jmp hint_update
ht_line
        lda help_lo,x
        sta srcptr
        lda help_hi,x
        sta srcptr+1
        txa
        asl
        asl
        asl
        clc
        adc #16
        sta bc_scan
        lda help_ch
        sta bc_col
        lda #16
        sta ht_n
ht_c
        ldy help_ch
        lda (srcptr),y
        cmp #$FF
        beq ht_eol
        sta bc_code
        jsr blit_char
        inc bc_col
        inc help_ch
        dec ht_n
        bne ht_c
        rts
ht_eol
        lda #0
        sta help_ch
        inc help_ln
        rts
help_lo    .byte <help_t0,<help_t1,<help_t2,<help_t3,<help_t4,<help_t5,<help_t6,<help_t7,<help_t8,<help_t9,<help_t10,<help_t11,<help_t12
help_hi    .byte >help_t0,>help_t1,>help_t2,>help_t3,>help_t4,>help_t5,>help_t6,>help_t7,>help_t8,>help_t9,>help_t10,>help_t11,>help_t12
help_t0   .byte "KEYS    Q-P WHITE NOTES  2-0 BLACK NOTES",$FF
help_t1   .byte "        1 4 8 DRUMS      < > OCTAVE",$FF
help_t2   .byte "PANEL   ARROWS/JOYSTICK  SELECT + ADJUST",$FF
help_t3   .byte "        TAB  NEXT PAGE   LETTER  JUMP",$FF
help_t4   .byte "        PADDLE  TURNS THE SELECTED KNOB",$FF
help_t5   .byte "SEQ     START  PLAY/STOP",$FF
help_t6   .byte "        SELECT  RECORD   (+START: STEPS)",$FF
help_t7   .byte "        OPTION  ACCENT   X  TRANSPOSE",$FF
help_t8   .byte "        SPACE  REST      BKSP  UNDO",$FF
help_t9   .byte "        SHIFT+<  CLEAR THE PATTERN",$FF
help_t10  .byte "PRESET  RETURN/FIRE  SAVE TO THE SLOT",$FF
help_t11  .byte "        SHIFT+S/G  DISK SAVE / LOAD",$FF
help_t12  .byte "OPTION  HOLD NOTES (SUSTAIN PEDAL)",$FF

; ----------------------------------------------------------------------------
;  Disk: the pattern part of a SYN3 file (disk_buf+DISK_PAT: loop length,
;  SWING, 16 note-lane bytes, 16 drum-lane bytes). On load every byte is
;  checked, so a damaged file cannot plant a value the sequencer would index
;  a table with.
; ----------------------------------------------------------------------------
dsv_pattern
        lda seq_len
        sta disk_buf+DISK_PAT
        lda swing
        sta disk_buf+DISK_PAT+1
        ldx #15
dsp_l
        lda seq_notes,x
        sta disk_buf+DISK_PAT+2,x
        lda seq_drum,x
        sta disk_buf+DISK_PAT+18,x
        dex
        bpl dsp_l
        rts
dld_pattern
        lda disk_buf+DISK_PAT
        cmp #17
        bcc dlp_len
        lda #16
dlp_len
        sta seq_len
        lda disk_buf+DISK_PAT+1
        cmp #16
        bcc dlp_sw
        lda #0
dlp_sw
        sta swing
        ldx #15
dlp_l
        lda disk_buf+DISK_PAT+2,x
        cmp #NUMKEYS            ; a note 0..16,
        bcc dlp_n
        cmp #$FD                ; or drum / tie / rest
        bcs dlp_n
        lda #$FF
dlp_n
        sta seq_notes,x
        lda disk_buf+DISK_PAT+18,x
        tay
        and #$7F                ; drum 0..3 (bit 7 = accent)
        cmp #4
        tya
        bcc dlp_d
        and #$80
dlp_d
        sta seq_drum,x
        dex
        bpl dlp_l
        lda #0
        sta seq_wpos
        sta seq_xpose
        lda #$FF                ; release the sequencer's note; no take pending
        sta seq_voice
        sta rec_latch
        sta drum_latch
        lda #3
        sta seq_dirty
        rts
