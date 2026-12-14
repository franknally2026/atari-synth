; ============================================================================
;  SONG SEGMENT ($8000-): the MIDI song player (see docs/MIDI_PLAYER.md).
;  A song = a 44-byte header (name, suggested patch, drum groove) + a byte
;  stream of lead / bass note events and waits in ticks (a 64th note = a
;  quarter of a sequencer step, taken from the tempo clock's phase).
;  The LEAD plays through the normal voice engine on the sequencer's gate
;  (seq_voice), so every knob shapes it live. The BASS is a separate fixed
;  square sound on a channel of its own (bass_ch), like the drum.
;  Everything here stays below $9C00 (OS screen memory / BASIC ROM).
; ============================================================================
        org $8000

SONG_HDR = 44                   ; name 6, patch 21, reserved 1, groove 16
SONG_EVMAX = 32                 ; events read in one tick at most (a bad file
                                ; without waits can't hang the frame)
BASS_DECAY = 8                  ; frames per level of the held bass decay

; one-time setup (from feat_init)
song_init
        lda #$FF
        sta bass_ch
        lda #10
        sta bass_vol
        ldx #5                  ; menu entry 0 = OFF (no directory read yet)
si_off
        lda txt_off,x
        sta song_names,x
        dex
        bpl si_off
        lda #'D'
        sta song_fname
        lda #':'
        sta song_fname+1
        lda PALREG              ; NTSC: the A0..B1 dividers for its clock
        and #$0E
        beq si_pal
        ldx #14
si_ntsc
        lda chrom16xn_lo,x
        sta chrom16x_lo,x
        lda chrom16xn_hi,x
        sta chrom16x_hi,x
        dex
        bpl si_ntsc
si_pal
        rts

; ----------------------------------------------------------------------------
;  The SONG menu (after preset_tick). Songs live on disk as D:*.SNG. The
;  directory is read the first time SONG is selected (and again on Return at
;  OFF); the knob scrolls the names and the song loads once the knob has
;  rested ~1 s, or at once on Return / fire. A loaded song plays until the
;  next one has loaded.
; ----------------------------------------------------------------------------
SONG_REST = 50                  ; frames the knob must rest before a load

song_sel_tick
        lda song_flash          ; SAVED / ERROR shown long enough -> the name again
        beq sst_nofl
        dec song_flash
        bne sst_nofl
        lda song_ld
        beq sst_nofl
        jsr song_nm_restore
sst_nofl
        lda song_new            ; a song has just arrived in song_buf
        beq sst_nonew
        lda #0
        sta song_new
        jsr song_apply
sst_nonew
        lda cur_param
        cmp #SONG_IDX
        bne sst_knob
        lda song_dirok          ; first visit: read the disk's directory
        bne sst_fire
        jsr song_dir
sst_fire
        lda STRIG0              ; fire on SONG = Return (edge)
        eor #1
        and #1
        ldx song_fp
        sta song_fp
        beq sst_knob
        txa
        bne sst_knob
        jsr song_return
sst_knob
        lda song_sel
        cmp song_prevsel
        beq sst_rest
        sta song_prevsel
        tax
        bne sst_moved
        jmp song_off            ; OFF: stop and forget the song at once
sst_moved
        lda #SONG_REST
        sta song_idle
        rts
sst_rest
        lda song_idle           ; knob at rest long enough -> load it
        beq sst_done
        dec song_idle
        bne sst_done
        lda song_sel
        beq sst_done
        cmp song_ld
        beq sst_done
        jmp song_load
sst_done
        rts

; Return on SONG (from nav_save_preset, and fire): at OFF (or with no songs)
; read the directory again -- a new disk; else load the song shown now.
song_return
        lda cur_param
        cmp #SONG_IDX
        bne sr_done
        lda #0
        sta song_idle
        lda song_sel
        bne sr_load
        jmp song_dir
sr_load
        jmp song_load
sr_done
        rts

; SONG back to OFF: no song (the pattern's note lane plays again)
song_off
        lda #0
        sta song_ld
        sta song_idle
        sta song_base_hi
        sta song_prevplay
        sta bass_gate
        lda #$FF
        sta seq_voice
        rts

; a song is in song_buf: apply its patch and, if the pattern is empty, its
; drum groove, and point the player at its stream (restarts if playing)
song_apply
        lda #0
        sta song_prevplay       ; song_tick restarts it if the clock runs
        sta bass_gate
        lda #$FF                ; the old song's lead note goes
        sta seq_voice
        lda #<[song_buf+4]
        sta srcptr
        lda #>[song_buf+4]
        sta srcptr+1
        ldy #6                  ; header +6: the 21-value patch, each clamped
        ldx #0                  ; to its parameter's range
ss_patch
        cpx #PRESET_IDX
        beq ss_pskip
        lda param_lo,x
        sta song_wr+1
        lda param_hi,x
        sta song_wr+2
        lda (srcptr),y
        cmp param_maxp1,x
        bcc ss_pok
        lda param_max,x
ss_pok
song_wr
        sta $FFFF               ; (operand patched above)
        iny
ss_pskip
        inx
        cpx #NSAVE+1
        bne ss_patch
        lda (srcptr),y          ; header +27: the song's BASS level (0 = leave BASS)
        beq ss_nobass
        cmp #16
        bcc ss_bass
        lda #15
ss_bass
        sta bass_vol
ss_nobass
        lda seq_len             ; an empty pattern takes the song's groove
        bne ss_nogroove
        ldy #28
        ldx #0
        lda #0
        sta tmpA
ss_gr
        lda (srcptr),y
        and #$83                ; drum 0..3 + the accent bit, nothing else
        sta seq_drum,x
        ora tmpA
        sta tmpA
        iny
        inx
        cpx #16
        bne ss_gr
        lda tmpA
        beq ss_nogroove         ; no groove in this song
        lda #16
        sta seq_len
        lda #3
        sta seq_dirty
ss_nogroove
        lda #<[song_buf+4+SONG_HDR]
        sta song_base_lo
        lda #>[song_buf+4+SONG_HDR]
        sta song_base_hi
        rts

; ----------------------------------------------------------------------------
;  Player (after seq_tick). The song runs while the clock runs and a song is
;  selected; it waits through a count-in and starts with step 0.
; ----------------------------------------------------------------------------
song_tick
        lda seq_play
        beq st_stop
        lda song_base_hi
        beq st_stop
        lda song_prevplay       ; just started: from the top
        bne st_run
        lda #1
        sta song_prevplay
        jsr song_restart
st_run
        lda seq_cnt             ; count-in, or step 0 not played yet: hold, and
        ora seq_first           ; count the first tick from the phase wrap that
        beq st_go               ; plays step 0
        lda #3
        sta song_q
        rts
st_go
        lda tempo_hi            ; quarter of a step = the top two bits
        rol
        rol
        rol
        and #3
        tax
        sec
        sbc song_q
        and #3                  ; ticks since the last frame (0..2)
        stx song_q
        beq st_done
        sta song_n
st_loop
        dec song_wait
        bne st_next
        jsr song_events
st_next
        dec song_n
        bne st_loop
st_done
        rts
st_stop
        lda song_prevplay
        beq st_done
        lda #0
        sta song_prevplay
        sta bass_gate
        rts

song_restart
        lda #0                  ; dynamics start at full level (the stream
        sta song_att            ; sets its own at its first note)
        lda song_base_lo
        sta song_rd+1
        lda song_base_hi
        sta song_rd+2
        lda #1
        sta song_wait
        lda #3
        sta song_q
        rts

; next stream byte -> A (self-modifying pointer: no zero page needed)
song_next
song_rd
        lda $FFFF
        inc song_rd+1
        bne sn_done
        inc song_rd+2
sn_done
        rts

; play every event up to the next wait
song_events
        lda #SONG_EVMAX
        sta song_ev
se_loop
        dec song_ev
        beq se_guard
        jsr song_next
        cmp #$50
        bcs se_nlead
        jmp se_lead             ; $00-$40 C2..E7, $41-$4F A0..B1 (16-BIT range)
se_nlead
        cmp #$60
        bcc se_dyn              ; $50-$5F: the melody plays n levels below VOLUME
        cmp #$80
        bcc se_loop             ; reserved
        cmp #$C1
        bcc se_bass
        beq se_loff
        cmp #$C2
        beq se_boff
        cmp #$C3
        beq se_tempo
        cmp #$D3
        bcc se_blow             ; $C4-$D2: bass A0..B1
        cmp #$E0
        bcc se_loop             ; reserved
        cmp #$FE
        bcc se_wshort
        beq se_wlong
        jsr song_restart        ; $FF: loop (one tick of rest at the seam)
        rts
se_guard
        lda #1
        sta song_wait
        rts
se_wshort
        sec                     ; (C is clear after the bcc that got here)
        sbc #$DF
        sta song_wait
        rts
se_wlong
        jsr song_next
        cmp #1
        bcs se_wl
        lda #1
se_wl
        sta song_wait
        rts
se_tempo
        jsr song_next
        cmp #16
        bcs se_loop
        sta tempo
        jmp se_loop
se_loff
        lda #$FF
        sta seq_voice
        jmp se_loop
se_boff
        lda #0
        sta bass_gate
        jmp se_loop
se_dyn
        and #$0F
        sta song_att
        jmp se_loop
se_blow
        sec
        sbc #$C4-65             ; A0..B1 -> notes 65..79 (note16 / note_audf8)
        bcs se_bset
se_bass
        sec
        sbc #$80
se_bset
        sta bass_note
        lda bass_vol
        sta bass_lvl
        lda #1
        sta bass_gate
        lda #BASS_DECAY
        sta bass_cnt
        jmp se_loop
se_lead                         ; A = note index 0..64
        jsr lead_on
        jmp se_loop

; lead note A on the sequencer's gate, moved by OCTAVE (relative to +0) and
; folded back into 0..64 by octaves
lead_on
        cmp #$41                ; -> a linear pitch L: A0 = 0 .. E7 = 79
        bcc lo_norm
        sbc #$41                ; $41-$4F: A0..B1 = 0..14
        bcs lo_lin
lo_norm
        adc #15                 ; $00-$40: C2..E7 = 15..79
lo_lin
        ldy octave              ; + OCTAVE (relative to +0, folded into A0..E7)
        clc
        adc octave_base,y       ; 0..127
lo_lo
        cmp #24
        bcs lo_hi
        adc #12
        bcc lo_lo
lo_hi
        sec
        sbc #24
lo_hi2
        cmp #80
        bcc lo_ok
        sbc #12
        bcs lo_hi2
lo_ok                           ; back to a voice note: C2..E7 = 0..64, A0..B1 = 65..79
        ldy #0
        cmp #15
        bcs lo_n
        adc #65                 ; (C=0) a low note: trigger_note lets it through
        iny                     ; while song_low is set
        bne lo_t
lo_n
        sbc #15
lo_t
        sty song_low
        ldy song_att            ; the score's dynamics (0 = at VOLUME)
        sty seq_att
        jsr trig_seq            ; (avoids the live key's voice)
        stx seq_voice
        lda #0
        sta song_low
        rts

; 16-bit divider of note Y -> nlo/nhi: 0..64 = C2..E7 (chrom16), 65..79 =
; A0..B1 (chrom16x, a song's low notes). Preserves X.
note16
        cpy #65
        bcs n16_low
        lda chrom16_lo,y
        sta nlo
        lda chrom16_hi,y
        sta nhi
        rts
n16_low
        lda chrom16x_lo-65,y
        sta nlo
        lda chrom16x_hi-65,y
        sta nhi
        rts

; A0..B1 dividers, n = round(clock / (2 f) - 7) like chrom16 (PAL 1773447 Hz);
; song_init swaps in the NTSC set (1789772.5 Hz) on an NTSC machine
chrom16x_lo
        .byte $ED,$DC,$30,$E3,$F1,$55,$09,$0A,$52,$DE,$AA,$B2,$F3,$6A,$14
chrom16x_hi
        .byte $7D,$76,$70,$69,$63,$5E,$59,$54,$4F,$4A,$46,$42,$3E,$3B,$38
chrom16xn_lo
        .byte $16,$F4,$38,$DD,$DD,$33,$DB,$D0,$0D,$8E,$50,$4F,$88,$F6,$99
chrom16xn_hi
        .byte $7F,$77,$71,$6A,$64,$5F,$59,$54,$50,$4B,$47,$43,$3F,$3B,$38

; ----------------------------------------------------------------------------
;  Bass channel. Called from mode_sync with X = the allocator limit (alim)
;  just derived; gives the bass a channel and returns X reduced to match.
; ----------------------------------------------------------------------------
bass_sync
        lda song_base_hi
        beq bs_none
        lda bass_vol
        beq bs_none
        lda clock15
        cmp #2
        beq bs_16
        bcs bs_none             ; MIXED: no bass (an 8-bit bass can't be in tune)
        lda hpf_cut
        beq bs_plain
        lda drum_dec
        bne bs_none             ; HP FILTER + DRUM: no channel left
        ldx #1                  ; HP FILTER: the bass takes ch4, the lead keeps ch1
        lda #3
        bne bs_set
bs_plain
        dex                     ; the last free channel: ch4, or ch3 with DRUM
        txa
        bpl bs_set
bs_16
        ldx #1                  ; 16-BIT: the second pair
        txa
bs_set
        sta bass_ch
        stx tmpA
        tax
        jsr ce_one              ; a voice still sounding there gives it up
        ldx tmpA
        rts
bs_none
        lda #$FF
        sta bass_ch
        rts

; envelope + output (after drum_tick): the one writer of the bass channel
bass_tick
        ldx bass_ch
        bmi bt_done
        lda bass_gate
        beq bt_rel
        dec bass_cnt            ; held: decay slowly to half of BASS
        bne bt_out
        lda #BASS_DECAY
        sta bass_cnt
        lda bass_vol
        lsr
        cmp bass_lvl
        bcs bt_out
        dec bass_lvl
        bcc bt_out
bt_rel
        lda bass_lvl            ; released: one level a frame
        beq bt_out
        dec bass_lvl
bt_out
        lda clock15
        cmp #2
        beq bt_16
        ldy bass_note
        jsr note_audf8
        pha
        txa
        asl
        tay
        pla
        sta AUDF1,y
        lda bass_lvl
        ora #$A0                ; SQUARE
        sta AUDC1,y
bt_done
        rts
bt_16
        ldy bass_note
        jsr note16
        lda nlo
        sta AUDF1+4
        lda nhi
        sta AUDF1+6
        lda #0
        sta AUDC1+4
        lda bass_lvl
        ora #$A0
        sta AUDC1+6
        rts

;  Disk: the directory (D:*.SNG) and loading one song into song_buf.
;  A song file = "SNG1" + the 44-byte header + the stream.
; ----------------------------------------------------------------------------
SONG_NMAX = 12                  ; songs in the menu at most

; read the directory into the menu: song_files (8-char names for loading) and
; song_names (6-char screen-code names for the panel; entry 0 = OFF / status)
song_dir
        lda #1
        sta song_dirok
        jsr song_off
        lda #0
        sta song_sel
        sta song_prevsel
        sta song_cnt
        jsr song_io_begin
        lda #<song_dspec
        ldy #>song_dspec
        ldx #6                  ; OPEN directory
        jsr song_open
        bmi sdr_nodisk
sdr_line
        ldx #$10
        lda #5                  ; GET RECORD: one directory line
        sta ICCOM,x
        lda #<song_dline
        sta ICBAL,x
        lda #>song_dline
        sta ICBAH,x
        lda #20
        sta ICBLL,x
        lda #0
        sta ICBLH,x
        jsr CIOV
        bmi sdr_end             ; EOF (or error): the list is complete
        ldx #2                  ; "  NAME    SNG 012": the extension at 10..12
sdr_ext
        lda song_dline+10,x
        cmp song_ext,x
        bne sdr_line            ; not a song line (e.g. "123 FREE SECTORS")
        dex
        bpl sdr_ext
        lda song_cnt
        cmp #SONG_NMAX
        bcs sdr_line            ; menu full: skip the rest
        asl                     ; song_files + cnt*8 <- the 8-char name
        asl
        asl
        tay
        ldx #0
sdr_fn
        lda song_dline+2,x
        sta song_files,y
        iny
        inx
        cpx #8
        bne sdr_fn
        inc song_cnt
        lda song_cnt            ; song_names + cnt*6 <- the first 6, as screen codes
        jsr mul6
        tay
        ldx #0
sdr_dn
        lda song_dline+2,x
        jsr song_scr
        sta song_names,y
        iny
        inx
        cpx #6
        bne sdr_dn
        jmp sdr_line
sdr_end
        ldx #0                  ; entry 0: OFF, or NONE when the disk has no songs
        lda song_cnt
        bne sdr_e0
        ldx #txt_none-txt_off
        bne sdr_e0
sdr_nodisk
        ldx #txt_nodisk-txt_off
sdr_e0
        ldy #0
sdr_e1
        lda txt_off,x
        sta song_names,y
        inx
        iny
        cpy #6
        bne sdr_e1
        lda song_cnt            ; the knob's range follows the menu
        sta param_max+SONG_IDX
        clc
        adc #1
        sta param_maxp1+SONG_IDX
        jmp song_io_end

; load menu entry song_sel: D:<name>.SNG -> song_buf; song_new on success
song_load
        lda song_sel
        sta song_ld
        sec                     ; song_fname = "D:" + name (spaces dropped) + ".SNG" EOL
        sbc #1
        asl
        asl
        asl
        tax
        ldy #2
sl_nm
        lda song_files,x
        cmp #' '
        beq sl_sk
        sta song_fname,y
        iny
sl_sk
        inx
        txa
        and #7
        bne sl_nm
        ldx #0
sl_ext
        lda song_dotext,x
        sta song_fname,y
        iny
        inx
        cpx #5
        bne sl_ext
        jsr song_io_begin
        lda #<song_fname
        ldy #>song_fname
        ldx #4                  ; OPEN for read
        jsr song_open
        bmi sl_err
        ldx #$10
        lda #7                  ; GET BYTES
        sta ICCOM,x
        lda #<song_buf
        sta ICBAL,x
        lda #>song_buf
        sta ICBAH,x
        lda #<SONG_MAX
        sta ICBLL,x
        lda #>SONG_MAX
        sta ICBLH,x
        jsr CIOV
        bpl sl_rok
        cpy #136                ; EOF: the file is shorter than the buffer
        bne sl_err
sl_rok
        lda ICBLL,x             ; the file's length, for song_save
        sta song_flen
        lda ICBLH,x
        sta song_flen+1
        clc                     ; terminate the stream after what was read
        lda ICBLL,x
        adc #<song_buf
        sta sgd_end+1
        lda ICBLH,x
        tay
        adc #>song_buf
        sta sgd_end+2
        lda #$FF
sgd_end
        sta $FFFF
        tya                     ; at least the magic + header + one byte
        bne sl_len
        lda ICBLL,x
        cmp #4+SONG_HDR+1
        bcc sl_err
sl_len
        ldx #3
sl_mg
        lda song_buf,x
        cmp song_magic,x
        bne sl_err
        dex
        bpl sl_mg
        lda #1
        sta song_new            ; song_sel_tick applies it
        jmp song_io_end
sl_err
        jsr song_off            ; the menu entry shows ERROR
        lda song_sel
        jsr mul6
        tay
        ldx #0
sl_e
        lda txt_serr,x
        sta song_names,y
        iny
        inx
        cpx #6
        bne sl_e
        jmp song_io_end

; Shift+S on SONG: store the current sound in the loaded song's file -- its
; header gets the patch (the 21 preset values), BASS and, if there is a pattern,
; its drum lane as the groove -- and write the whole file back (it is all in
; song_buf: the player only reads it).
song_save
        lda song_ld
        bne ssv_go
        rts                     ; no song loaded
ssv_go
        ldx #0
        ldy #4+6                ; song_buf: "SNG1" + name(6) + patch
ssv_p
        cpx #PRESET_IDX
        beq ssv_ps
        lda param_lo,x
        sta ssv_rd+1
        lda param_hi,x
        sta ssv_rd+2
ssv_rd
        lda $FFFF               ; (operand patched above)
        sta song_buf,y
        iny
ssv_ps
        inx
        cpx #NSAVE+1
        bne ssv_p
        lda bass_vol            ; Y = 4+27: the BASS byte
        sta song_buf,y
        lda seq_len             ; a pattern: its drum lane becomes the groove
        beq ssv_w
        ldx #15
ssv_g
        lda seq_drum,x
        sta song_buf+4+28,x
        dex
        bpl ssv_g
ssv_w
        jsr song_io_begin
        lda #<song_fname        ; the loaded song's own file name
        ldy #>song_fname
        ldx #8                  ; OPEN for write
        jsr song_open
        bmi ssv_err
        ldx #$10
        lda #11                 ; PUT BYTES: the whole file
        sta ICCOM,x
        lda #<song_buf
        sta ICBAL,x
        lda #>song_buf
        sta ICBAH,x
        lda song_flen
        sta ICBLL,x
        lda song_flen+1
        sta ICBLH,x
        jsr CIOV
        bmi ssv_err
        ldx #txt_ssaved-txt_serr
        bne ssv_fl
ssv_err
        ldx #0                  ; "ERROR "
ssv_fl
        lda song_ld             ; flash it on the loaded song's menu entry
        jsr mul6
        tay
        lda #6
        sta tmp2
ssv_f
        lda txt_serr,x
        sta song_names,y
        inx
        iny
        dec tmp2
        bne ssv_f
        lda #75                 ; ~1.5 s, then song_sel_tick puts the name back
        sta song_flash
        jmp song_io_end

; menu entry song_ld shows its file name again (the first 6 characters)
song_nm_restore
        lda song_ld
        jsr mul6
        tay
        lda song_ld
        sec
        sbc #1
        asl
        asl
        asl
        tax
        lda #6
        sta tmp2
snr_l
        lda song_files,x
        jsr song_scr
        sta song_names,y
        inx
        iny
        dec tmp2
        bne snr_l
        lda #$FF
        sta prev_disp+SONG_IDX
        rts

; open IOCB #1: A/Y = name, X = ICAX1 (4 read, 6 directory); N set on error
song_open
        pha
        txa
        ldx #$10
        sta ICAX1,x
        lda #0
        sta ICAX2,x
        tya
        sta ICBAH,x
        pla
        sta ICBAL,x
        lda #3
        sta ICCOM,x
        jmp CIOV

song_io_begin
        jsr disk_pre            ; silence the voices for the blocking I/O
        jmp disk_close
song_io_end
        jsr disk_close          ; always leave IOCB #1 closed
        lda #$FF                ; redraw the SONG cell (name / range changed)
        sta prev_disp+SONG_IDX
    .if EMU_KBD_IRQ             ; SIO borrowed the IRQ enables: put them back
        lda #$40
    .else
        lda #$00
    .endif
        sta POKMSK
        sta IRQEN
        rts

; ASCII / ATASCII character -> screen code (blank for anything unprintable)
song_scr
        and #$7F
        sec
        sbc #$20
        bcc ssc_sp
        cmp #$40
        bcc ssc_ok
ssc_sp
        lda #0
ssc_ok
        rts

song_dspec .byte 'D:*.SNG',$9B
song_ext   .byte 'SNG'
song_dotext .byte '.SNG',$9B
song_magic .byte 'SNG1'
txt_serr   .byte "ERROR "
txt_ssaved .byte "SAVED "
txt_off    .byte "OFF   "
txt_none   .byte "NONE  "
txt_nodisk .byte "NODISK"

txt_song   .byte "SONG",$FF
txt_bass   .byte "BASS",$FF
hint_d5    .byte "START=PLAY RETURN=LOAD SHIFT+S=SAVE",$FF

; ---- runtime-only RAM (not part of the file) ----
song_fname = *                  ; "D:" + 8 + ".SNG" + EOL (16)
song_dline = song_fname+16      ; one directory line (20)
song_files = song_dline+20      ; SONG_NMAX x 8-char file names
song_names = song_files+8*SONG_NMAX     ; (1+SONG_NMAX) x 6 screen codes
song_buf   = song_names+6*(1+SONG_NMAX)
SONG_MAX = $9BFF - song_buf     ; leaves one byte for the $FF terminator
