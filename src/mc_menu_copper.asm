/*
  Copyright (c) 2027 Maciej Miklas
  Licensed under the Apache License, Version 2.0. See the LICENSE file for details.
*/
;----------------------------------------------------------;
;                 Main Menu Copper Effect                  ;
;----------------------------------------------------------;
; The selected main menu entry (the one Fred points to) pulses gold/white and bounces up and down, C64-intro style.
; All other entries keep their original colors and position.
;
; The font uses tilemap palette 0, indexes 7,6,5,4 as a top-to-bottom gradient, 2 as the outline and 10 as the shading.
; Each menu text line is 8 pixels high, and there are two empty tile lines between menu entries. The Copper list has
; two bands, both starting in the empty area above an entry:
;  - above the selected entry: rewrite those 7 palette entries with the pulse colors and set the tilemap Y offset
;    (NR $31), so the entry moves up,
;  - above the next entry: put back the original colors and Y offset.
; Each frame, the CPU rebuilds the Copper list, and the zxnDMA streams it into the Copper RAM (NR $60).
;
; Usage: #Start once the menu is fully drawn, #UpdateFrame on each main-loop pass, and #Stop before anything else touches
; palettes or leaves the main menu. #Stop restores the menu tilemap palette and Y offset.
    MODULE mc

COLORS_D7               = 7                     ; Colors per set: palette index 2,3,4,5,6,7 and 10.
PAL_FIRST_D2            = 2                     ; First palette index of the continuous block (2-7).
PAL_BLOCK_D6            = 6                     ; Number of colors in the continuous block (2-7).
PAL_ACCENT_D10          = 10                    ; Shading color in the font.
PAL_CTR_TILEMAP         = %0'011'000'1          ; NR $43: tilemap first palette, auto-increment, ULANext on (as #ti.LoadTilemapPalette).

COP_WAIT_H80            = $80                   ; WAIT instruction, horizontal position 0, line bit 8 = 0.
COP_HALT_HFF            = $FF                   ; $FFFF: wait for line 511, Copper idles until the frame restarts.

PULSE_STEPS_D8          = 8
PULSE_SHIFT_D2          = 2                     ; Pulse color advances every 2^PULSE_SHIFT frames.
BOUNCE_STEPS_D32        = 32                    ; Length of #bounceOffset, one step per frame.

; Raster line where the band for given tile row starts. Tilemap row 0 is 32 lines above raster line 0 (320x256 mode).
; The band starts 7 lines above the row, in the empty area between entries. The selected entry moves at most 5 pixels
; up (#bounceOffset), so it never crosses a band border, and Copper's horizontal timing does not matter.
BAND_ABOVE_D7           = 7
    MACRO _RowLine row
    DB (row) * 8 - 32 - BAND_ABOVE_D7
    ENDM

ROW_START_D5            = mma.TOP_OFS / 40
ROW_DIF_VALUE_D21       = (mma.TOP_OFS + 5*mma.EL_DIST + mma.EL_SDIST) / 40
ROW_SETUP_D24           = (mma.TOP_OFS + 6*mma.EL_DIST + mma.EL_DIF_GAP) / 40
ROW_ABOUT_D27           = (mma.TOP_OFS + 7*mma.EL_DIST + mma.EL_DIF_GAP) / 40
ROW_RESTORE_D29         = ROW_ABOUT_D27 + 2     ; End of the band for ABOUT, the version line stays untouched.

    ASSERT ROW_START_D5 == 5
    ASSERT ROW_DIF_VALUE_D21 == 21
    ASSERT ROW_SETUP_D24 == 24
    ASSERT ROW_ABOUT_D27 == 27

; Band start line for each menu entry, indexed by #mma.menuPos - 1. The entry after the selected one ends its band.
bandLine
    _RowLine ROW_START_D5 + 0*3                 ; START GAME
    _RowLine ROW_START_D5 + 1*3                 ; LEVEL SELECT
    _RowLine ROW_START_D5 + 2*3                 ; HIGH SCORES
    _RowLine ROW_START_D5 + 3*3                 ; CONTROLS
    _RowLine ROW_START_D5 + 4*3                 ; INSTRUCTIONS
    _RowLine ROW_START_D5 + 5*3                 ; DIFFICULTY + EASY/NORMAL/HARD (ROW_DIF_VALUE_D21), they move together.
    _RowLine ROW_SETUP_D24                      ; SETUP
    _RowLine ROW_ABOUT_D27                      ; ABOUT
    ASSERT $ - bandLine == mma.MENU_EL_MAX
    _RowLine ROW_RESTORE_D29                    ; End of ABOUT band.

copperOn                DB 0
frameCnt                DB 0
baseOffsetY             DB 0                    ; NR $31 when the effect started, restored on #Stop.
bandOffsetY             DB 0                    ; NR $31 for the band emitted by #_EmitBand.

; Tilemap Y offset, positive moves text up. |sin|, so the text jumps up and drops back like a ball.
bounceOffset
    DB 0, 0, 1, 1, 2, 2, 3, 3, 4, 4, 4, 4, 5, 5, 5, 5
    DB 5, 5, 5, 5, 5, 4, 4, 4, 4, 3, 3, 2, 2, 1, 1, 0
    ASSERT $ - bounceOffset == BOUNCE_STEPS_D32

; 8-bit RRRGGGBB colors for palette index: 2 (outline), 3, 4, 5, 6, 7 (top), 10 (shading).
; Original menu colors from #db1.tilePalette1Bin.
originalColors
    DB $03, $13, $17, $37, $5B, $9F, $0A

; Selected entry: pulses between white and gold.
pulseColors
    DB $92, $B6, $DA, $FF, $FF, $FF, $6D
    DB $91, $B6, $DA, $FE, $FF, $FF, $6D
    DB $91, $B5, $D9, $FA, $FE, $FE, $69
    DB $8C, $B0, $D5, $F9, $FA, $FE, $68
    DB $8C, $B0, $D4, $F9, $F9, $FE, $68
    DB $8C, $B0, $D5, $F9, $FA, $FE, $68
    DB $91, $B5, $D9, $FA, $FE, $FE, $69
    DB $91, $B6, $DA, $FE, $FF, $FF, $6D
    ASSERT $ - pulseColors == PULSE_STEPS_D8 * COLORS_D7

; Copper list, rebuilt each frame by #_BuildList:
;  - MOVE NR $43 (select tilemap palette),
;  - selected band: WAIT line, MOVE $31=Y offset, MOVE $40=2, 6x MOVE $41, MOVE $40=10, MOVE $41,
;  - restore band (same layout, original colors and Y offset),
;  - HALT.
BAND_BYTES_D22          = 2 + 2 + 2 + PAL_BLOCK_D6*2 + 2 + 2
COPPER_LIST_SIZE        = 2 + 2 * BAND_BYTES_D22 + 2
copperList              DS COPPER_LIST_SIZE

; DMA program: copy #copperList (memory, incrementing) into I/O port $253B (fixed), currently selected NR is $60.
dmaCopper
    DB %1'00000'11                              ; WR6 - disable DMA.
    DB %1'10000'11                              ; WR6 - reset, clears the prescaler left by #lz.
    DB %0'11'11'1'01                            ; WR0 - append length + port A address, A->B.
    DW copperList                               ; WR0 par 1&2 - port A start address.
    DW COPPER_LIST_SIZE                         ; WR0 par 3&4 - transfer length.
    DB %0'0'01'0'100                            ; WR1 - A incr., A=memory.
    DB %0'0'10'1'000                            ; WR2 - B fixed, B=I/O.
    DB %1'01'0'11'01                            ; WR4 - continuous, append port B address.
    DW _GL_REG_VALUE_H253B                      ; WR4 par 1&2 - port B address.
    DB %10'0'0'0010                             ; WR5 - stop on end of block, CE only.
    DB %1'10011'11                              ; WR6 - load addresses into DMA counters.
    DB %1'00001'11                              ; WR6 - enable DMA.
DMA_COPPER_SIZE         = $ - dmaCopper

;----------------------------------------------------------;
;----------------------------------------------------------;
;                   PUBLIC FUNCTIONS                       ;
;----------------------------------------------------------;
;----------------------------------------------------------;

;----------------------------------------------------------;
;                         Start                            ;
;----------------------------------------------------------;
Start

    NEXTREG _COP_CTR_HI_H62, _COP_MODE_STOP     ; Stop Copper, so it does not run a half-written list.

    ; Remember current tilemap Y offset, the selected entry moves relative to it.
    LD BC, _GL_REG_SELECT_H243B
    LD A, _DC_REG_TI_Y_H31
    OUT (C), A
    INC B                                       ; BC = $253B.
    IN A, (C)
    LD (baseOffsetY), A

    CALL _BuildList
    LD A, _COP_MODE_STOP
    CALL _UploadList

    ; Run the list from index 0 at the start of every frame.
    NEXTREG _COP_CTR_HI_H62, _COP_MODE_FRAME

    LD A, 1
    LD (copperOn), A

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                         Stop                             ;
;----------------------------------------------------------;
Stop

    LD A, (copperOn)
    OR A
    RET Z

    XOR A
    LD (copperOn), A

    NEXTREG _COP_CTR_HI_H62, _COP_MODE_STOP

    ; Copper might have stopped in the middle of the frame, put back the original Y offset and text colors.
    LD A, (baseOffsetY)
    NEXTREG _DC_REG_TI_Y_H31, A
    CALL ar.LoadTilemapMenuPalette

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                      UpdateFrame                         ;
;----------------------------------------------------------;
UpdateFrame

    LD A, (copperOn)
    OR A
    RET Z

    LD HL, frameCnt
    INC (HL)

    CALL _BuildList

    ; Writing the same mode does not restart the Copper, it only moves the write index to 0.
    LD A, _COP_MODE_FRAME
    CALL _UploadList

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;----------------------------------------------------------;
;                   PRIVATE FUNCTIONS                      ;
;----------------------------------------------------------;
;----------------------------------------------------------;

;----------------------------------------------------------;
;                      _UploadList                         ;
;----------------------------------------------------------;
; Input:
;  - A: Copper mode for NR $62 (_COP_MODE_xxx), write index is set to 0.
_UploadList

    NEXTREG _COP_CTR_LO_H61, 0
    NEXTREG _COP_CTR_HI_H62, A

    ; Select NR $60 (Copper data), DMA writes into $253B.
    LD BC, _GL_REG_SELECT_H243B
    LD A, _COP_DATA_H60
    OUT (C), A

    LD HL, dmaCopper
    LD B, DMA_COPPER_SIZE
    LD C, _DMA_PORT_H6B
    OTIR

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                       _BuildList                         ;
;----------------------------------------------------------;
_BuildList

    LD HL, copperList

    ; MOVE NR $43 - Copper writes go into the tilemap palette.
    LD (HL), _DC_REG_LA2_PAL_CTR_H43 : INC HL
    LD (HL), PAL_CTR_TILEMAP : INC HL

    ; IX points to the band start line of the selected entry: bandLine + menuPos - 1.
    LD A, (mma.menuPos)
    DEC A
    LD DE, bandLine
    ADD DE, A
    LD IX, DE

    ; ##########################################
    ; Selected band: Y offset = base + bounceOffset[frameCnt % 32].
    LD A, (frameCnt)
    AND BOUNCE_STEPS_D32 - 1
    LD DE, bounceOffset
    ADD DE, A
    LD A, (DE)
    LD B, A
    LD A, (baseOffsetY)
    ADD A, B                                    ; Wraps at 256, same as the tilemap (32 rows x 8 pixels).
    LD (bandOffsetY), A

    ; Selected band colors: DE = pulseColors + ((frameCnt >> PULSE_SHIFT) % 8) * 7.
    LD A, (frameCnt)
    SRL A
    SRL A
    AND PULSE_STEPS_D8 - 1
    LD D, A
    LD E, COLORS_D7
    MUL D, E
    ADD DE, pulseColors

    LD A, (IX)
    CALL _EmitBand

    ; ##########################################
    ; Restore band, starts above the next entry: original colors and Y offset.
    LD A, (baseOffsetY)
    LD (bandOffsetY), A
    LD DE, originalColors
    LD A, (IX + 1)
    CALL _EmitBand

    ; ##########################################
    ; HALT - wait for line 511, never reached.
    LD (HL), COP_HALT_HFF : INC HL
    LD (HL), COP_HALT_HFF

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                       _EmitBand                          ;
;----------------------------------------------------------;
; Input:
;  - A:  Raster line (0-255).
;  - DE: Pointer to 7 colors (index 2-7 and 10).
;  - HL: Copper list write position.
;  - #bandOffsetY: Tilemap Y offset (NR $31) for this band.
; Output:
;  - HL: Next write position.
_EmitBand

    ; WAIT line, horizontal position 0.
    LD (HL), COP_WAIT_H80 : INC HL
    LD (HL), A : INC HL

    ; MOVE $31, Y offset.
    LD (HL), _DC_REG_TI_Y_H31 : INC HL
    LD A, (bandOffsetY)
    LD (HL), A : INC HL

    ; MOVE $40, 2
    LD (HL), _DC_REG_LA2_PAL_IDX_H40 : INC HL
    LD (HL), PAL_FIRST_D2 : INC HL

    ; 6x MOVE $41, color - palette index auto-increments.
    LD B, PAL_BLOCK_D6
.colorLoop
    LD (HL), _DC_REG_LA2_PAL_VAL_H41 : INC HL
    LD A, (DE) : INC DE
    LD (HL), A : INC HL
    DJNZ .colorLoop

    ; MOVE $40, 10 and MOVE $41, color.
    LD (HL), _DC_REG_LA2_PAL_IDX_H40 : INC HL
    LD (HL), PAL_ACCENT_D10 : INC HL
    LD (HL), _DC_REG_LA2_PAL_VAL_H41 : INC HL
    LD A, (DE)
    LD (HL), A : INC HL

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                       ENDMODULE                          ;
;----------------------------------------------------------;
    ENDMODULE
