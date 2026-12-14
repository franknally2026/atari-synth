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
        lda help_on             ; the help page is "page 3": no params, no labels
        beq ud_nohelp
        lda #3
        sta page
ud_nohelp
        ; page change -> clear panel, redraw labels, force value + marker redraw
        lda page
        cmp prev_page
        beq ud_pgsame
        sta prev_page
        lda #8                  ; PROGRESSIVE redraw (ud_progress): the panel
        sta rd_clr              ; is cleared in chunks, then the labels, then
        lda page
        cmp #3
        bne ud_pgnorm
        lda pg_end              ; help: nothing to label; text from line 0
        sta rd_lbl
        lda #0
        sta help_ln
        sta help_ch
        beq ud_pgsame
ud_pgnorm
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
        lda #0                  ; the cleared panel shows no TRANSPOSE badge
        sta prev_sx
        lda #3                  ; (both grid rows: notes + drum lane)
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
ud_busy                         ; (meters/grid wait: the clear would wipe them)
        jsr note_changed        ; ONE extra job on top of a clear/label chunk: a
        bne ud_donote0          ; note change takes the slot, else the hint line.
        jmp hint_update         ; Clear chunk + new hint + note name + key bar in
                                ; one pass was ~27k cycles: more than a frame
ud_ready
        lda page
        cmp #3
        bne ud_panel
        jmp help_tick           ; help page: one text line a frame, nothing else
ud_panel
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
        jsr note_changed        ; a note change (name + key indicator) takes this
        bne ud_donote0          ; frame's slot; the meters catch up next frame
        jmp env_or_meters       ; envelope picture if stale, else the VU bars
ud_donote0
        jmp note_redraw         ; NOTE name + active-key indicator

; ----------------------------------------------------------------------------
;  Sequencer page (page 2) display: 16 step cells (block = note, '.' = rest),
;  a play-head marker above the active step, and PLAY/STOP + REC status.
; ----------------------------------------------------------------------------
seq_draw
        lda #0
        sta bc_inv
        sta bc_mode
        lda seq_dirty           ; full step grid redraw when the pattern changed
        beq sd_nogrid           ; ONE row a frame: bit0 = note row, bit1 = drum lane
        lsr
        bcs sd_noterow
        lda #0
        sta seq_dirty
        jsr seq_drumrow
        jmp sd_nogrid
sd_noterow
        asl                     ; note row now; the drum row (bit1) stays pending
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
        beq sd_xp               ; (no transport text this frame)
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
        jmp sd_phead            ; the TRANSPOSE badge waits a frame: text for both
sd_xp                           ; in one pass overran the frame
        jsr xpose_draw          ; TRANSPOSE badge (on change)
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
        lda clock15             ; 16-BIT / MIXED disable some FX -> strike them through
        cmp #2
        bcc dpgl_next
        ldx s_kc
        lda p_inert16,x
        beq dpgl_next
        ldy clock15
        cpy #3
        bne dpgl_strike         ; 16-BIT: every flagged param
        and #2                  ; MIXED: only those flagged inert there too
        beq dpgl_next
dpgl_strike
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
        lda p_kind,x
        cmp #K_BPM              ; TEMPO -> knob + BPM
        bne dp_n3
        jmp draw_bpm
dp_n3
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
        lda help_on
        beq hu_n0
        lda #4
        jmp hu_have
hu_n0
        lda cur_param
        cmp #PRESET_IDX         ; PRESET param selected?
        bne hu_n1
        lda #2
        jmp hu_have
hu_n1
        cmp #SONG_IDX           ; SONG -> play / disk-load tip
        bne hu_n1b
        lda #5
        jmp hu_have
hu_n1b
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
        stx dct_p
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
        jsr name_ptr            ; srcptr -> this param's 6-char value name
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
