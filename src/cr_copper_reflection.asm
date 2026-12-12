/*
  Copyright (c) 2027 Maciej Miklas
  Licensed under the Apache License, Version 2.0. See the LICENSE file for details.
*/
;----------------------------------------------------------;
;                Copper Water Reflection                   ;
;----------------------------------------------------------;
; On levels with water in the background image (#waterLevels), bands of light roll down the water, like the Copper color
; tricks on the Amiga. tools/water_remap.py gave the water its own palette indices (up to 16, sorted dark to bright), so the
; Copper list (#cl) can rewrite them on the water lines without touching anything else. On each water line pair the water
; is drawn in one of three shades: one step darker, as is, or one step brighter, where a step moves each color to its
; neighbour within its hue ramp (#crd). The shade comes from two sine waves moving down at different speeds, see
; #LineState. A palette entry costs 34 Copper instructions (16 9-bit colors), so #cl writes one only on lines where the
; shade changes.
;
; The background moves vertically with Fred (#bg.bgOffset, NR $17), so the rows are mapped to screen lines every frame:
; Layer 2 line L shows image row L + (bg.GB_OFFSET_D6 - bg.bgOffset).
;
; The colors of each shade come from the hardware palette (#LoadColors), read whenever #cl starts the Copper, so they follow
; the time of day and the fade out after a death.
;
; #cl owns the Copper and calls this module once per frame (#PrepareFrame, #LineState per line, #EmitPalette, #Advance).
    MODULE cr
   ; TO USE THIS MODULE: dbs.SetupCode1Bank

; Water shades, #LineState.
WS_DARK_D0              = 0                     ; One step darker.
WS_BASE_D1              = 1                     ; Colors as loaded.
WS_BRIGHT_D2            = 2                     ; One step brighter.
WS_DRY_HFF              = $FF                   ; The line shows no water.

; Water waves: sum = sin1 / 2 + sin2 * 5 / 16, sin1 with 21 rows per wave, sin2 with 9 rows per wave and twice as fast.
WATER_SPEED1_D3         = 3                     ; Sine table steps per frame, one long wave passes in 85 frames.
WATER_SPEED2_D6         = 6
WATER_BRIGHT_D7         = 7                     ; Brighter when sum >= 7.
WATER_DARK_D59          = 59                    ; Darker when sum < -59.

WATER_COLORS_MAX_D16    = 16
PAL_CTR_L2              = %0'001'000'1          ; NR $43 as #bp.SetupPaletteLoad: write Layer 2 first palette, auto-increment, ULANext.
PAL_MOVES_MAX_D66       = 2 + WATER_COLORS_MAX_D16 * 4  ; MOVE $40, 2x MOVE $44 per color.

; Set by #Start from #waterLevels.
waterOn                 DB 0                    ; 1 = the current level has water.
waterTop                DB 0                    ; First image row.
waterRows               DB 0                    ; Number of rows.
waterFirst              DB 0                    ; First water palette index.
waterCount              DB 0                    ; Number of water colors.
waterDown               DW 0                    ; Pointer to the darker neighbour of each color.
waterUp                 DW 0                    ; Pointer to the brighter neighbour of each color.
waterMovesLen           DW 0                    ; Bytes of a palette block in #waterMoves.
waterPhase1             DB 0
waterPhase2             DB 0
rowShift                DB 0                    ; Image row = Layer 2 line + rowShift, set by #PrepareFrame.
palCtrDone              DB 0                    ; 1 = MOVE $43 is in this frame's list already.

; Water colors as the hardware has them, 2 bytes each (RRRGGGBB, 0000000B), read by #LoadColors.
waterBase               DS WATER_COLORS_MAX_D16 * 2

; Ready to copy Copper MOVEs for each shade (WS_xxx): MOVE $40 = first index, then 2x MOVE $44 per color.
waterMoves              DS PAL_MOVES_MAX_D66 * 3

    INCLUDE "crd_copper_reflection_data.asm"

;----------------------------------------------------------;
;----------------------------------------------------------;
;                   PUBLIC FUNCTIONS                       ;
;----------------------------------------------------------;
;----------------------------------------------------------;

;----------------------------------------------------------;
;                          Start                           ;
;----------------------------------------------------------;
; Enables the water reflection if the level has water. Call it after the level palette has been loaded. The first list is
; built by #cl.Build, which also reads the water colors, and uploaded by #cl.FrameEnd.
; Input:
;  - A: Level, 1-10.
Start

    PUSH AF
    CALL cl.Stop
    POP AF

    ; HL = #waterLevels[level - 1].
    DEC A
    ADD A, A
    LD HL, waterLevels
    ADD HL, A
    LD E, (HL)
    INC HL
    LD D, (HL)
    EX DE, HL

    ; 0 = no water.
    LD A, H
    OR L
    RET Z

    LD A, (HL)
    LD (waterTop), A
    INC HL
    LD A, (HL)
    LD (waterRows), A
    INC HL
    LD A, (HL)
    LD (waterFirst), A
    INC HL
    LD A, (HL)
    LD (waterCount), A
    INC HL
    LD (waterDown), HL
    ADD HL, A
    LD (waterUp), HL

    ; A palette block: MOVE $40, then 2x MOVE $44 per color.
    ADD A, A
    ADD A, A
    ADD A, 2
    LD L, A
    LD H, 0
    LD (waterMovesLen), HL

    XOR A
    LD (waterPhase1), A
    LD (waterPhase2), A

    LD A, 1
    LD (waterOn), A

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                          Stop                            ;
;----------------------------------------------------------;
; Ends the water reflection. To stop the Copper and put back the colors, call #cl.Stop.
Stop

    XOR A
    LD (waterOn), A

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                       LoadColors                         ;
;----------------------------------------------------------;
; Reads the water colors from the Layer 2 palette into #waterBase, and prepares #waterMoves for each shade. The Copper must
; not run.
LoadColors

    NEXTREG _DC_REG_LA2_PAL_CTR_H43, PAL_CTR_L2

    LD A, (waterFirst)
    LD E, A                                     ; E = palette index.
    LD A, (waterCount)
    LD D, A                                     ; D = counter.
    LD HL, waterBase
.colorLoop
    LD A, E
    NEXTREG _DC_REG_LA2_PAL_IDX_H40, A

    ; NR $41 gives RRRGGGBB, bit 0 of NR $44 the lowest blue bit. Reading does not move the index.
    LD BC, _GL_REG_SELECT_H243B
    LD A, _DC_REG_LA2_PAL_VAL_H41
    OUT (C), A
    INC B                                       ; BC = $253B.
    IN A, (C)
    LD (HL), A
    INC HL

    DEC B                                       ; BC = $243B.
    LD A, _DC_REG_LA2_PAL_VAL_H44
    OUT (C), A
    INC B
    IN A, (C)
    AND %0000'0001
    LD (HL), A
    INC HL

    INC E
    DEC D
    JR NZ, .colorLoop

    ; ##########################################
    ; One block per shade, in the order of WS_xxx.
    LD DE, waterMoves
    LD HL, (waterDown)
    CALL _BuildMoves                            ; WS_DARK_D0
    LD HL, 0
    CALL _BuildMoves                            ; WS_BASE_D1
    LD HL, (waterUp)
    CALL _BuildMoves                            ; WS_BRIGHT_D2

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                      RestoreColors                       ;
;----------------------------------------------------------;
; Writes the water colors as loaded back into the palette, for when the Copper stopped on a darker or brighter band.
RestoreColors

    NEXTREG _DC_REG_LA2_PAL_CTR_H43, PAL_CTR_L2
    LD A, (waterFirst)
    NEXTREG _DC_REG_LA2_PAL_IDX_H40, A

    LD HL, waterBase
    LD A, (waterCount)
    ADD A, A
    LD B, A                                     ; Two writes per color.
.colorLoop
    LD A, (HL)
    NEXTREG _DC_REG_LA2_PAL_VAL_H44, A
    INC HL
    DJNZ .colorLoop

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                      PrepareFrame                        ;
;----------------------------------------------------------;
; Sets up #LineState and #EmitPalette for the lines of this frame.
PrepareFrame

    ; Image row = Layer 2 line + (GB_OFFSET_D6 - bgOffset), the same as NR $17 in #bg._MoveBackground.
    LD A, (bg.bgOffset)
    LD B, A
    LD A, bg.GB_OFFSET_D6
    SUB B
    LD (rowShift), A

    XOR A
    LD (palCtrDone), A

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                        LineState                         ;
;----------------------------------------------------------;
; Input:
;  - C: Layer 2 line.
; Output:
;  - A: Water shade, WS_xxx, or WS_DRY_HFF when the line shows no water.
; Uses: DE.
LineState

    LD A, (waterOn)
    OR A
    JR Z, .dry

    ; E = image row.
    LD A, (rowShift)
    ADD A, C
    LD E, A

    ; Depth = row - waterTop, must be < waterRows.
    LD A, (waterTop)
    LD D, A
    LD A, E
    SUB D
    LD D, A
    LD A, (waterRows)
    CP D
    JR C, .dry
    JR Z, .dry

    PUSH HL

    ; ##########################################
    ; Long wave: sin1 index = row * 12 - phase1, about 21 rows per wave. Products wrap at 256, as the sine does.
    LD A, E
    ADD A, A
    ADD A, A
    LD D, A                                     ; D = row * 4
    ADD A, A
    ADD A, D                                    ; A = row * 12
    LD HL, waterPhase1
    SUB (HL)
    LD HL, cl.sinTable
    ADD HL, A
    LD A, (HL)
    SRA A
    LD E, A                                     ; E = sin1 / 2

    ; ##########################################
    ; Short wave: sin2 index = row * 28 - phase2, about 9 rows per wave.
    LD A, D
    ADD A, A
    ADD A, A
    ADD A, A                                    ; A = row * 32
    SUB D                                       ; A = row * 28
    LD HL, waterPhase2
    SUB (HL)
    LD HL, cl.sinTable
    ADD HL, A
    LD A, (HL)
    SRA A
    SRA A
    LD D, A                                     ; D = sin2 / 4
    SRA A
    SRA A                                       ; A = sin2 / 16

    ; Sum = sin1 / 2 + sin2 * 5 / 16, -103..103.
    ADD A, D
    ADD A, E

    POP HL

    ; ##########################################
    ; Signed compare: move the sum into 25..231.
    ADD A, 128
    CP 128 + WATER_BRIGHT_D7
    JR NC, .bright
    CP 128 - WATER_DARK_D59
    JR C, .dark

    LD A, WS_BASE_D1
    RET
.bright
    LD A, WS_BRIGHT_D2
    RET
.dark
    LD A, WS_DARK_D0
    RET
.dry
    LD A, WS_DRY_HFF

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                       EmitPalette                        ;
;----------------------------------------------------------;
; Input:
;  - A:  Water shade, WS_xxx (not WS_DRY_HFF).
;  - HL: Copper list write position.
; Output:
;  - HL: Next write position.
; Uses: DE.
EmitPalette

    PUSH BC
    LD E, A

    ; Once per list: select the Layer 2 palette, the CPU might have left the tilemap palette selected.
    LD A, (palCtrDone)
    OR A
    JR NZ, .ctrDone
    LD (HL), _DC_REG_LA2_PAL_CTR_H43 : INC HL
    LD (HL), PAL_CTR_L2 : INC HL
    LD A, 1
    LD (palCtrDone), A
.ctrDone

    ; Copy the block of the shade. It runs below the screen, where time is short, so it jumps into a chain of LDI
    ; (16 T-states per byte instead of 21 for LDIR), skipping the LDIs for the colors this level does not have.
    LD D, PAL_MOVES_MAX_D66
    MUL D, E
    PUSH HL
    LD HL, waterMoves
    ADD HL, DE
    POP DE                                      ; DE = list.

    PUSH HL
    LD A, (waterMovesLen)
    LD B, A
    LD A, PAL_MOVES_MAX_D66
    SUB B                                       ; A = bytes to skip.
    ADD A, A                                    ; LDI takes 2 bytes.
    LD HL, .ldiChain
    ADD HL, A
    EX (SP), HL                                 ; Stack = entry into the chain, HL = block.
    RET
.ldiChain
    DUP PAL_MOVES_MAX_D66
    LDI
    EDUP
    EX DE, HL                                   ; HL = list.

    POP BC

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                         Advance                          ;
;----------------------------------------------------------;
; Moves the water on by one frame.
Advance

    LD A, (waterPhase1)
    ADD A, WATER_SPEED1_D3
    LD (waterPhase1), A
    LD A, (waterPhase2)
    ADD A, WATER_SPEED2_D6
    LD (waterPhase2), A

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;----------------------------------------------------------;
;                   PRIVATE FUNCTIONS                      ;
;----------------------------------------------------------;
;----------------------------------------------------------;

;----------------------------------------------------------;
;                       _BuildMoves                        ;
;----------------------------------------------------------;
; Input:
;  - HL: Neighbour of each color (#waterDown or #waterUp), 0 = the color itself.
;  - DE: Block in #waterMoves.
; Output:
;  - DE: Next block.
_BuildMoves

    PUSH DE

    LD A, _DC_REG_LA2_PAL_IDX_H40
    LD (DE), A
    INC DE
    LD A, (waterFirst)
    LD (DE), A
    INC DE

    LD A, (waterCount)
    LD B, A
    LD C, 0                                     ; C = color.
.colorLoop

    ; A = the color shown in place of color C.
    LD A, H
    OR L
    LD A, C
    JR Z, .self
    PUSH HL
    ADD HL, A
    LD A, (HL)
    POP HL
.self

    ; MOVE $44 = RRRGGGBB, MOVE $44 = 0000000B.
    PUSH HL
    LD HL, waterBase
    ADD A, A
    ADD HL, A

    LD A, _DC_REG_LA2_PAL_VAL_H44
    LD (DE), A
    INC DE
    LD A, (HL)
    LD (DE), A
    INC DE
    INC HL

    LD A, _DC_REG_LA2_PAL_VAL_H44
    LD (DE), A
    INC DE
    LD A, (HL)
    LD (DE), A
    INC DE
    POP HL

    INC C
    DJNZ .colorLoop

    POP DE
    ADD DE, PAL_MOVES_MAX_D66

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                       ENDMODULE                          ;
;----------------------------------------------------------;
    ENDMODULE
