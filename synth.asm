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
;  Target: Atari XL/XE, PAL or NTSC (detected at start-up).  Assemble with MADS.
; ============================================================================

; Source layout (assembled in this order):
;   src/equates.asm     hardware/OS equates, work variables, constants
;   synth.asm           start-up, main loop, mode_sync (this file)
;   src/engine.asm      input, sequencer, voices, sound output
;   src/gfx.asm         GR.8 setup, drawing primitives, text, knob, static layout
;   src/display.asm     per-frame display
;   src/tables.asm      parameter and layout tables
;   src/dlist_data.asm  display list, glyphs, text, pitch tables ($3C00)
;   src/high.asm        high segment ($6200)
;   src/features.asm    feature segment ($7000): tempo clock, sequencer, drums,
;                       LFO, pitch envelope, paddle, NOTE field, widgets

        icl 'src/equates.asm'

; ----------------------------------------------------------------------------
        org $2000

main
        lda #0                  ; page 6 = all work variables: start from zero like a
        tax                     ; cold boot (a DOS menu / warm start can leave junk,
zp6_clr                         ; e.g. a stale saved_flash or nav_prev)
        sta $0600,x
        sta V2,x                ; ... and the second variable page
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
        jsr feat_init           ; paddle start position, latches (feature segment)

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
        lda #0                   ; empty pattern: no recorded length yet (plays as
        sta seq_len              ; 16 rests). It used to boot as 16 = "a full loop",
                                 ; so step entry on a fresh boot never grew the loop
                                 ; (3 notes looped with 13 rests) and Backspace on
                                 ; the empty pattern cut it to 15. CLEAR sets 0 too.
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
        jsr colour_tick         ; beat pulse + piano key light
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
        jsr paddle_tick         ; paddle 0 = a knob for the selected param
        jsr preset_tick         ; PRESET knob -> load; fire on PRESET -> save
        jsr song_sel_tick       ; SONG knob -> select; fire on SONG -> disk song
        jsr saved_flash_tick    ; tick the "SAVED" flash on the PRESET cell
        jsr mode_sync           ; AGAIN: update_input / preset_tick may have just
                                ; changed CLOCK/DRUM/HPF/DETUNE. Everything below
                                ; (arp/seq allocation, update_sound's voice loop)
                                ; must see THIS frame's limits -- a stale vlimit=4
                                ; on the frame CLOCK became 16-BIT ran the 16-bit
                                ; output for voices 2/3 at Y=8/12, i.e. it wrote
                                ; AUDCTL/STIMER/SKRES/POTGO and SKCTL=0 / IRQEN=nhi
                                ; (POKEY reset + stray IRQ enables)
        jsr ntsc_skip           ; NTSC: every 6th frame takes no time step, so
        bcs lp_draw             ; frame-counted time runs at 50 a second
        jsr lfo_tick
        jsr tempo_tick          ; tempo clock (tk) for the sequencer and RHYTHM
        jsr arp_tick
        jsr seq_tick
        jsr song_tick           ; MIDI song: lead + bass events on the tempo clock
        jsr drum_beat_tick      ; DRUMBEAT -> auto drum-machine pulse (tempo-synced)
        jsr update_sound
        jsr drum_tick           ; drum overrides channel 4 while a hit rings
        jsr bass_tick           ; song bass: the one writer of its channel
lp_draw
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
        bcs ms_octok            ; 16-BIT and MIXED: the lead is a 16-bit pair
        lda octave
        cmp #OCT8MAX+1
        bcc ms_octok
        lda #OCT8MAX
        sta octave
ms_octok
        ; voice count: 8-bit modes 4 voices; 16-BIT 2 (channel pairs); MIXED 1 (the
        ; 16-bit pair ch1+2 -- channel 3 is idle and channel 4 the drum's)
        ldx #4
        lda clock15
        cmp #2
        bcc ms_vl
        ldx #2
        cmp #3
        bne ms_vl
        ldx #1
ms_vl
        stx vlimit
        ; allocator limit: which voices a NEW note may take. Channels 3/4 double as
        ; the HP-filter clocks and channel 4 as the drum, so a melody note there
        ; would be silenced or stomped. (16-bit: both pairs are voices; FX inert.)
        cpx #3
        bcc ms_alim             ; 16-BIT -> alim = 2, MIXED -> 1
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
        jsr bass_sync           ; a song's bass takes a channel (X = alim)
        stx alim
        ldy #0                  ; DETUNE -> unison pairs (needs >= 2 voices)
        lda detune
        beq ms_uni
        cpx #2
        bcc ms_uni
        iny
ms_uni
        sty unison
        jsr ch_evict            ; notes off the channels HPF / DRUM have just taken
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

        icl 'src/engine.asm'
        icl 'src/gfx.asm'
        icl 'src/display.asm'
        icl 'src/tables.asm'
        icl 'src/dlist_data.asm'
        icl 'src/high.asm'
        icl 'src/features.asm'
        icl 'src/song.asm'

        run main
