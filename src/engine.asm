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
        ldx #2                  ; not a pitched key: 1 / 4 / 8 = the drum keys
rk_dsearch
        cmp drum_scan,x
        beq rk_drum
        dex
        bpl rk_dsearch
rk_none
        lda #$FF
        sta note_idx
        rts
rk_drum
        stx tmpA                ; $FD snare (1), $FC kick (4), $FB hat (8): flows
        lda #$FD                ; through the live hit and sequencer record
        sec
        sbc tmpA
        sta note_idx
        rts
drum_scan
        .byte $1F,$18,$35       ; KBCODE of 1, 4, 8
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
        lda seq_rec             ; ... but while record is armed it marks an ACCENT
        bne rc_noopt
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
        jsr help_key            ; HELP / ? opens the help page, any key leaves it
        bcc rn_nohelp
        jmp rn_seen
rn_nohelp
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
        beq nsp_pre
        jmp song_return         ; Return on SONG -> load the disk song
nsp_pre
        jsr preset_save
        lda preset_slot
        sta prev_preset
nsp_done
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
        cmp #DRUM_LO            ; drum keys / $FF are not pitched notes -> no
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
        jsr xpose_key           ; TRANSPOSE mode: the key re-roots the pattern
        bcs tv_done             ; instead of sounding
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
        cmp #65                 ; clamp to chromatic table (0..64) -- except a
        bcc tn_ok               ; song's A0..B1 note (65..79, lead_on sets
        ldy song_low            ; song_low; live keys and the arp never can)
        bne tn_ok
        lda #64
tn_ok
        sta tmpA
        lda porta_rate          ; GLIDE on (8-bit only: inert in 16-bit, where the
        beq tn_alloc            ; pairs are joined) -> MONOPHONIC glide on voice 0
        lda clock15
        cmp #2
        bcs tn_alloc            ; (16-BIT / MIXED: glide is inert)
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
        lda voice_phase,x       ; a voice still sounding (releasing) keeps its
        bne tn_keep             ; level and the attack rises from there: no drop
        lda #0                  ; to 0, which clicked when a fast line re-used a
        sta voice_level,x       ; voice before its release had died away
tn_keep
        lda #PH_ATTACK
        sta voice_phase,x
        lda #1                  ; first envelope step next frame (ATTACK 0 = instant)
        sta voice_count,x
        jmp pe_start            ; + arm the pitch envelope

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
        cmp #DRUM_LO            ; pitched key held? (the drum keys, which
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
;  Presets: 4 slots of the 21 sound params (everything except PRESET itself).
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

; bank offset of the current slot (slot * NSAVE = slot*21) -> tmp2
preset_offset
        lda preset_slot
        asl
        asl
        sta tmp2                ; *4
        asl
        asl                     ; *16
        clc
        adc tmp2                ; *20
        adc preset_slot         ; *21 = NSAVE (no carry: max 63)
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
        cpx #NSAVE+1            ; (params past RHYTHM are not part of a patch)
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
        cpx #NSAVE+1
        bne pl_loop
        rts
; factory patches: NSAVE(21) bytes each, in the saved-param order (all params in
; index order EXCEPT PRESET, which the save/load loop skips):
;   wave vol oct clk lfor lfod atk dec sus rel arp arpm det hpf glide
;   lfodest lfoshape pitchenv tempo drum rhythm
preset_factory
        .byte 0,10,2,0,8,0, 0,2,8,3,0,0, 0,0,0, 0,0,0, 8,0,0      ; 0 INIT (== boot defaults)
        .byte 0,12,2,0,4,5, 6,4,14,8,0,0, 6,0,0, 0,0,0, 8,0,0     ; 1 PAD
        .byte 0,13,2,0,9,8, 0,2,10,3,0,0, 0,4,6, 0,0,0, 8,0,0     ; 2 LEAD (glide+HP)
        .byte 0,12,2,0,8,0, 0,0,8,2,9,0, 8,0,0, 0,0,0, 10,0,0     ; 3 ARP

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
        cpx bass_ch             ; the song's bass owns this channel (bass_tick
        bne us_notbass          ; writes it) -> leave it alone
        jmp us_next
us_notbass
        lda clock15
        cmp #2
        bcc us_out8
        jmp us_out16            ; 16-bit (joined-pair) path: 16-BIT and MIXED
us_out8
        ; ---- 8-bit output (4 voices, one channel each) ----
        cpx #2                  ; channels 3/4 can belong to the HP-filter clock or
        bcc us_o8own            ; a ringing drum hit, which write them later in this
        jsr ch_owned            ; frame: a second writer here made the register flip
        bcc us_o8own            ; twice a frame (a 50 Hz dropout in the drum, a
        jmp us_next             ; disturbed filter clock)
us_o8own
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
        jsr pe_apply8           ; pitch envelope (a new note starts sharp)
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
        jsr mk_vctl             ; distortion | level (less the tremolo)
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
        ldy voice_note,x        ; N = the 16-bit divider of the note
        jsr note16              ; (chrom16, or chrom16x for a song's A0..B1)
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
        jsr pe_apply16          ; pitch envelope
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
        jsr mk_vctl             ; AUDC for the audible (high) channel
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
        cpx #2                  ; not available in 16-BIT / MIXED (channel 1 is
        bcs us_nohp             ; half of a joined pair)
        ora #$04                ; AUDCTL bit2: high-pass ch1 via ch3
        ldy drum_dec            ; DRUM off -> ch4 is free: also high-pass ch2 via
        bne us_hp1              ; ch4 (bit1), so voices 0 AND 1 are both filtered
        ldy bass_ch             ; (unless a song's bass has taken ch4)
        cpy #3
        beq us_hp1
        ora #$02                ; (the allocator limits notes to them: alim)
us_hp1
        sta AUDCTL
        jsr hpf_cutoff          ; AUDF3 = (16 - HPF) * 4 (+ LFO)  (cutoff clock)
        sta AUDF1+4             ; channel 3 frequency = cutoff
        ldy #$A0                ; pure tone, volume 0 -> runs as clock, silent
        sty AUDC1+4             ; channel 3 control
        ldy drum_dec
        bne us_hp_done
        ldy bass_ch
        cpy #3
        beq us_hp_done
        sta AUDF1+6             ; channel 4 = the same cutoff clock for ch2
        lda #$A0
        sta AUDC1+6
us_hp_done
        rts
us_nohp
        sta AUDCTL
        cpx #3                  ; MIXED: no voice writes channels 3/4 --
        bne us_nm               ; silence channel 3 (unused) and channel 4
        lda #0                  ; unless a drum hit rings there (drum_tick
        sta AUDC1+4             ; writes it later this frame: one writer)
        ldy drum_level
        bne us_nm
        sta AUDC1+6
us_nm
        rts
audctl_tab                      ; NORMAL / 15kHz / 16-BIT (join + 1.79 MHz, both pairs) /
        .byte $00,$01,$78,$50   ; MIXED (join + 1.79 MHz ch1+2 only; ch3/4 8-bit 64 kHz)

us_jmp_lo
        .byte <us_attack, <us_decay, <us_sustain, <us_release
us_jmp_hi
        .byte >us_attack, >us_decay, >us_sustain, >us_release

; Wait for the next frame tick. The tick is compared with the one the PREVIOUS
; pass started on (not with "now"): after a pass that overran the frame the
; next one starts at once instead of idling to the following VBI, so an overrun
; costs a few ms of jitter, not a whole lost tick of tempo/envelope time.
wait_vbl
        lda RTCLOK+2            ; spin until the OS VBI ticks the frame counter, so the
        cmp frame_tick          ; frame's drawing starts at the top of the display
        beq wait_vbl            ; (tear-free panel updates)
        sta frame_tick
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
