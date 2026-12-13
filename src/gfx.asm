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
        lda RTCLOK+2            ; set the two-byte display-list shadow right after a
gi_sync                         ; VBI: one landing between the two writes would show
        cmp RTCLOK+2            ; a frame from a half-updated pointer
        beq gi_sync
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
