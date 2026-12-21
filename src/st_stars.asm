/*
  Copyright (c) 2027 Maciej Miklas
  Licensed under the Apache License, Version 2.0. See the LICENSE file for details.
*/
;----------------------------------------------------------;
;          Stars for Layer 2 bitmap at 320x256             ;
;----------------------------------------------------------;
    module st

; The starfield is grouped into columns (#SC). When Fred moves, the whole starfield and, respectively, all columns move in the
; opposite direction.
; The image on Layer 2 splits over 10 banks, each containing 32 columns, 256 pixels long. 
; Each star column (#SC) is assigned to a concrete bank and contains precisely one column with starts that will be injected into the picture.
; This column can be 256 pixels long and contains #SC.SIZE stars. Each star's vertical (Y) position is given as an offset from the top of
; the screen.
; #SC.X_OFFSET defines the placement of a star column within the memory bank -  this is the image column within this particular bank where
; stars will be injected.
; Because starfield moves together with Fred, a new position for each star in this row is calculated by adding an offset value to each
; start position with every move.
; Each column rolls from the bottom to the top when its position byte overflows. Each column also has a maximal horizontal position 
; (#SC.Y_MAX), after which the starts will not be painted to avoid overlapping with the background image.

ST_PAL_FIRST_D1         = 1                     ; Offset for the first color used to blink star.

ST_PAL_TRANSP_D0        = 0                     ; Index of transparent color.

ST_L1_SIZE_D27          = 27                    ; Number start columns on layer 1.
ST_L2_SIZE_D16          = 16                    ; Number start columns on layer 2.

SC_BLINK_OFF            = 0

ST_HIDDEN               = 0
ST_C_HIDDEN             = ST_HIDDEN+1           ; Value for RET C.
ST_SHOW                 = 1
ST_MOVE_UP              = 3
ST_MOVE_DOWN            = 4

starsState              DB ST_SHOW

ST_L1_MOVE_DEL_D8       = 8                     ; Stars move delay for layer 1.
ST_L2_MOVE_DEL_D2       = 3                     ; Stars move delay for layer 2.

starsMoveL1Delay        DB ST_L1_MOVE_DEL_D8    ; Delay counter for stars on layer 1 (there are 2 layers of stars).
starsMoveL2Delay        DB ST_L2_MOVE_DEL_D2    ; Delay counter for stars on layer 2.

randColor               DB 0                    ; Rand value from the previous call.

; Currently rendered palette
starsPalAddr            DW 0
starsPalSize            DB 0
starsPalOffset          DB 0

; Currently rendered stars
starsSCSize             DB 0                    ; Number of SC elements (star columns).
starsSCAddr             DW 0

; An array containing the maximum Y value to render the star column to avoid printing over the background image. 
; The size of this array is equal to the #starsSCSize
starsMaxY               DW 0
starsMaxYL1Addr         DW 0                    ; Address for layer 1.
starsMaxYL2Addr         DW 0                    ; Address for layer 2.

paletteNumber           DB 0                    ; Palette number, values from 0-3
PALETTE_CNT             = 4

ST_PAL_L1_SIZE_D32      = 32                    ; Number of colors for stars on layer 1 (each color takes 2 bytes).
ST_PAL_L2_SIZE_D8       = 8                     ; Number of colors for stars on layer 2 (each color takes 2 bytes).

ST_PAL_L1_BYTES_D64     = ST_PAL_L1_SIZE_D32*2
ST_PAL_L2_BYTES_D16     = ST_PAL_L2_SIZE_D8*2

starsPalL1Addr         DW 0
starsPalL2Addr         DW 0

STARSM_FULL             = 0                     ; Stars fill the screen, covering the background.
STARSM_HIDE             = 1                     ; Stars hide behind the background.
starsMode               DB STARSM_HIDE

;----------------------------------------------------------;
;----------------------------------------------------------;
;                        MACROS                            ;
;----------------------------------------------------------;
;----------------------------------------------------------;

;----------------------------------------------------------;
;                      _StarVisibleE                       ;
;----------------------------------------------------------;
; A star is painted unless it is behind the background image. It's visible when it's above the image (Y <= max Y of its column), or
; when it's below the image that rolled over to the top of the screen (Y > 255 - #bg.bgOffset).
; Input:
;  - E:   star y-position to check.
;  - C:   max y-position for the current column.
;  - IXH: 255 - #bg.bgOffset.
; Return: jumps to "hidden" when the star is behind the image, otherwise continues.
; Modifies: A
    MACRO _StarVisibleE hidden

    LD A, C
    CP E
    JR NC, .visible                             ; Jump if max Y >= star Y.

    LD A, IXH
    CP E
    JR NC, hidden                               ; Jump if 255 - #bg.bgOffset >= star Y.
.visible

    ENDM                                        ; ## END of the macro ##

;----------------------------------------------------------;
;                      _StarsMoveLoop                      ;
;----------------------------------------------------------;
; Moves each star in the column by one pixel (op: INC for down, DEC for up), hides it on the old position and paints it on the new one.
; When the old position is behind the image, the star is moved but neither hidden nor painted.
; Input:
;  - HL:  first star in the column, each star has two bytes: Y and color.
;  - B:   number of stars in the column.
;  - D:   high byte of the column address in slot 6, the low byte (E) is the star's Y.
;  - C:   max y-position for the column.
;  - IXH: 255 - #bg.bgOffset.
;  - IXL: color offset in the Layer 2 palette.
; Return:
;  - HL:  points after the last star of the column.
    MACRO _StarsMoveLoop op

.loop
    LD A, (HL)
    LD E, A                                     ; E contains the old star position.
    op A
    LD (HL), A                                  ; Store new star position.

    _StarVisibleE .next                         ; Skip this star if the old position is behind the image.

    XOR A                                       ; ST_PAL_TRANSP_D0
    LD (DE), A                                  ; Hide star on the old position.

    LD E, (HL)                                  ; E contains the new star position.
    _StarVisibleE .next

    INC HL                                      ; Color info.
    LD A, (HL)
    ADD A, IXL
    LD (DE), A                                  ; Paint star on the new position.
    INC HL                                      ; Next star.
    DJNZ .loop
    JR .end

.next
    INC HL
    INC HL
    DJNZ .loop
.end
    ENDM                                        ; ## END of the macro ##

;----------------------------------------------------------;
;                      _StarsShowLoop                      ;
;----------------------------------------------------------;
; Paints each star in the column without moving it. Input/return as #_StarsMoveLoop.
    MACRO _StarsShowLoop

.loop
    LD E, (HL)                                  ; E contains the star position.
    _StarVisibleE .next

    INC HL                                      ; Color info.
    LD A, (HL)
    ADD A, IXL
    LD (DE), A                                  ; Paint star.
    INC HL                                      ; Next star.
    DJNZ .loop
    JR .end

.next
    INC HL
    INC HL
    DJNZ .loop
.end
    ENDM                                        ; ## END of the macro ##

;----------------------------------------------------------;
;                     _MoveStarsL1Up                       ;
;----------------------------------------------------------;
    MACRO _MoveStarsL1Up

    ; Delay movement
    DECA starsMoveL1Delay
    OR A                                        ; Same as CP 0, but faster.
    JR NZ, .end                                 ; Do not move yet, wait for 0.

    ; Reset delay
    LD A, ST_L1_MOVE_DEL_D8
    LD (starsMoveL1Delay), A

    ;###########################################
    ; Render
    CALL _SetupLayer1
    CALL _MoveAndRenderStars

.end
    ENDM                                        ; ## END of the macro ##

;----------------------------------------------------------;
;                     _MoveStarsL2Up                       ;
;----------------------------------------------------------;
    MACRO _MoveStarsL2Up

    ; Delay movement
    DECA starsMoveL2Delay
    OR A                                        ; Same as CP 0, but faster.
    JR NZ, .end                                 ; Do not move yet, wait for 0.

    ; Reset delay
    LD A, ST_L2_MOVE_DEL_D2
    LD (starsMoveL2Delay), A

    ;###########################################
    ; Render
    CALL _SetupLayer2
    CALL _MoveAndRenderStars

.end
    ENDM                                        ; ## END of the macro ##

;----------------------------------------------------------;
;                    _MoveStarsL1Down                      ;
;----------------------------------------------------------;
    MACRO _MoveStarsL1Down

    ; Delay movement
    DECA starsMoveL1Delay
    OR A                                        ; Same as CP 0, but faster.
    JR NZ, .end                                 ; Do not move yet, wait for 0.

    ; Reset delay
    LD A, ST_L1_MOVE_DEL_D8
    LD (starsMoveL1Delay), A

    ;###########################################
    ; Render
    CALL _SetupLayer1
    CALL _MoveAndRenderStars

.end
    ENDM                                        ; ## END of the macro ##

;----------------------------------------------------------;
;                    _MoveStarsL2Down                      ;
;----------------------------------------------------------;
    MACRO _MoveStarsL2Down

    ; Delay movement
    DECA starsMoveL2Delay
    OR A                                        ; Same as CP 0, but faster.
    JR NZ, .end                                 ; Do not move yet, wait for 0.

    ; Reset delay
    LD A, ST_L2_MOVE_DEL_D2
    LD (starsMoveL2Delay), A

    ;###########################################
    ; Render
    CALL _SetupLayer2
    CALL _MoveAndRenderStars

.end
    ENDM                                        ; ## END of the macro ##

;----------------------------------------------------------;
;                   _PrepRenderStars                       ;
;----------------------------------------------------------;
    MACRO _PrepRenderStars

    ; Move stars only if enabled.
    LD A, (starsState)
    CP ST_C_HIDDEN
    RET C

    dbs.SetupArrays1Bank

    ENDM                                        ; ## END of the macro ##

;----------------------------------------------------------;
;----------------------------------------------------------;
;                   PUBLIC FUNCTIONS                       ;
;----------------------------------------------------------;
;----------------------------------------------------------;

;----------------------------------------------------------;
;                       SetupStars                         ;
;----------------------------------------------------------;
; Input:
;  - A: palette number, values from 0-3.
;  - DE: array containing max horizontal star position for each column (#SC) for Layer 1.
;  - HL: same as DE, but for Layer 2.
SetupStars

    LD (paletteNumber), A
    LD (starsMaxYL1Addr), DE
    LD (starsMaxYL2Addr), HL
    
    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                    LoadStarsPalette                      ;
;----------------------------------------------------------;
LoadStarsPalette

    dbs.SetupArrays1Bank

    ; Palettes for L1/L2 are stored as a continuous array. The pointer to the start of this array is given by #starsPalL1/L2.
    ; A gives the palette number. To load L1: #starsPalL1+A*32.

    ; Load colors for the stars on layer 1.
    LD A, (paletteNumber)
  
    PUSH AF
    LD D, A
    LD E, ST_PAL_L1_BYTES_D64
    MUL D, E                                    ; DE contains palette offset.
    LD HL, db1.starsPalL1
    ADD HL, DE                                  ; HL points to data with palette colors.
    LD (starsPalL1Addr), HL
    LD A, ST_PAL_L1_SIZE_D32
    LD B, A
    CALL bp.WritePalette

    ; ##########################################
    ; Load colors for the stars on layer 2.
    POP AF                                      ; A contains palette number.
    LD D, A
    LD E, ST_PAL_L2_BYTES_D16
    MUL D, E                                    ; DE contains palette offset.
    LD HL, db1.starsPalL2
    ADD HL, DE                                  ; HL points to data with palette colors.
    
    LD (starsPalL2Addr), HL
    LD A, ST_PAL_L2_SIZE_D8
    LD B, A
    CALL bp.WritePalette

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                        ShowStars                         ;
;----------------------------------------------------------;
ShowStars

    LD A, ST_SHOW
    LD (starsState), A

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                        HideStars                         ;
;----------------------------------------------------------;
HideStars

    LD A, ST_HIDDEN
    LD (starsState), A

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                       MoveStarsUp                        ;
;----------------------------------------------------------;
MoveStarsUp

    ; Move stars only if enabled.
    LD A, (starsState)
    CP ST_C_HIDDEN
    RET C

    dbs.SetupArrays1Bank

    ;###########################################
    ; Update state
    LD A, ST_MOVE_UP
    LD (starsState), A

    ;###########################################
    _MoveStarsL1Up
    _MoveStarsL2Up

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                      MoveStarsDown                       ;
;----------------------------------------------------------;
MoveStarsDown

    _PrepRenderStars

    ;###########################################
    ; Update state
    LD A, ST_MOVE_DOWN
    LD (starsState), A

    ;###########################################
    _MoveStarsL1Down
    _MoveStarsL2Down

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                  MoveStarsDownFast                       ;
;----------------------------------------------------------;
MoveStarsDownFast

    _PrepRenderStars

    CALL _SetupLayer2
    CALL _MoveAndRenderStars

    LD A, (mld.counter000FliFLop)
    CP _GC_FLIP_ON_D1
    RET NZ

    CALL _MoveAndRenderStars

    CALL _SetupLayer1
    CALL _MoveAndRenderStars

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                      BlinkStars                          ;
;----------------------------------------------------------;
BlinkStars

    _PrepRenderStars

    LD A, (starsState)
    CP ST_SHOW

    ; We would like to execute _MoveAndRenderStars only if there is no movement up/down. If previous state is ST_SHOW, it means that there
    ; is no movement. Otherwise state should be ST_MOVE_UP/ST_MOVE_DOWN (is cannot be ST_HIDDEN, see _PrepRenderStars).
    PUSH AF

    JR Z, .afterStateUpdate
    LD A, ST_SHOW
    LD (starsState), A
.afterStateUpdate

    ; Blink L1
    CALL _SetupLayer1
    CALL _NextStarsColor

    POP AF
    PUSH AF
    CALL Z, _MoveAndRenderStars                 ; Call only when #starsState == ST_SHOW

    ; Blink L2
    CALL _SetupLayer2
    CALL _NextStarsColor

    POP AF
    CALL Z, _MoveAndRenderStars                 ; Call only when #starsState == ST_SHOW

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;----------------------------------------------------------;
;                   PRIVATE FUNCTIONS                      ;
;----------------------------------------------------------;
;----------------------------------------------------------;

;----------------------------------------------------------;
;                      _SetupLayer1                        ;
;----------------------------------------------------------;
_SetupLayer1

    ; Palette
    LD DE, (starsPalL1Addr)
    LD (starsPalAddr), DE

    LD A, ST_PAL_L1_SIZE_D32
    LD (starsPalSize), A

    ; The colors for the first layer do not have offset; they are directly after the palette for the image.
    XOR A
    LD (starsPalOffset), A

    ; ##########################################
    ; Data
    LD DE, db1.starsData1
    LD (starsSCAddr), DE

    LD A, ST_L1_SIZE_D27
    LD (starsSCSize), A

    LD DE, (starsMaxYL1Addr)
    LD (starsMaxY), DE

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                      _SetupLayer2                        ;
;----------------------------------------------------------;
_SetupLayer2

    ; Palette
    LD DE, (starsPalL2Addr)
    LD (starsPalAddr), DE
    
    LD A, ST_PAL_L2_SIZE_D8
    LD (starsPalSize), A

    ; The colors for stars on layer 2 are stored after those for layer 1.
    LD A, ST_PAL_L1_SIZE_D32
    LD (starsPalOffset), A

    ; ##########################################
    ; Data
    LD DE, db1.starsData2
    LD (starsSCAddr), DE

    LD A, ST_L2_SIZE_D16
    LD (starsSCSize), A

    LD DE, (starsMaxYL2Addr)
    LD (starsMaxY), DE

    RET                                         ; ## END of the function ##


;----------------------------------------------------------;
;                     _NextStarsColor                      ;
;----------------------------------------------------------;
_NextStarsColor

    LD A, (starsPalSize)
    LD D, A                                     ; D contains the number of colors.
    LD A, (randColor)
    LD E, A                                     ; E contains the random value from the previous star.

    LD HL, (starsSCAddr)
    LD A, (starsSCSize)
    LD B, A

    ; Loop over stars data (SC elements).
.scLoop
    PUSH BC

    ; HL points to #SC, move it to the stars after it.
    INC HL
    INC HL
    LD B, (HL)                                  ; Number of stars in column (#SC.SIZE).
    INC HL
    ASSERT SC == 3 && SC.SIZE == 2

    ; Loop over all stars in column.
.starsLoop
    INC HL                                      ; Move HL after star position to color info.

    ; Do not change the color always, randomize it.
    LD A, R                                     ; Load the random number into A register.
    CP E
    LD E, A                                     ; Keep it for the next star, flags stay.
    JR C, .nextStarPixel

    ; Change the color.
    LD A, (HL)                                  ; A contains star color.
    INC A                                       ; Next color.
    CP D                                        ; Did we reach the max color and have to reset it?
    JR NZ, .storeColor
    LD A, ST_PAL_FIRST_D1                       ; Reset color.
.storeColor
    LD (HL), A
.nextStarPixel
    INC HL                                      ; Move HL to next star postion.
    DJNZ .starsLoop

    ; Move HL to the next stars column.
    POP BC
    DJNZ .scLoop

    LD A, E
    LD (randColor), A

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                  _MoveAndRenderStars                     ;
;----------------------------------------------------------;
_MoveAndRenderStars

    ; Values that do not change during the call, see #_StarsMoveLoop.
    LD A, (bg.bgOffset)
    LD C, A
    LD A, _SC_RESY1_D255
    SUB C
    LD IXH, A                                   ; IXH contains 255 - #bg.bgOffset.

    LD A, (btd.palColors)                       ; The star colors start right after the image colors.
    LD C, A
    LD A, (starsPalOffset)
    ADD A, C
    LD IXL, A                                   ; IXL contains the color offset in the Layer 2 palette.

    LD IY, (starsMaxY)
    LD HL, (starsSCAddr)
    LD A, (starsSCSize)
    LD B, A

    ; Loop over all star columns (#SC). HL points to the current #SC.
.columnsLoop
    PUSH BC

    ; Assign image bank that will be modified to slot 6.
    LD A, (HL)                                  ; #SC.BANK
    ADD A, dbs.BMB_ST_BANK_S7_D18               ; First image bank. See "NEXTREG _DC_REG_L2_BANK_H12, BM_16KBANK_D9".
    NEXTREG _MMU_REG_SLOT6_H56, A
    INC HL

    ; The picture is coded vertically, each column contains 256 pixels. The column address is $C000 + #SC.X_OFFSET * 256, and 
    ; the star's Y is the low byte.
    LD A, (HL)                                  ; #SC.X_OFFSET
    ADD A, _RAM_SLOT6_STA_HC000 >> 8
    LD D, A
    INC HL

    LD B, (HL)                                  ; #SC.SIZE, number of stars in this column.
    INC HL                                      ; HL points to the first star.
    ASSERT SC == 3 && SC.BANK == 0 && SC.X_OFFSET == 1 && SC.SIZE == 2

    LD C, (IY)                                  ; C contains max y-position for this column.

    ; Move stars up/down, or just show them.
    LD A, (starsState)
    CP ST_SHOW
    JR Z, .show
    CP ST_MOVE_UP
    JR Z, .moveUp

    _StarsMoveLoop INC
    JR .nextColumn
.moveUp
    _StarsMoveLoop DEC
    JR .nextColumn
.show
    _StarsShowLoop

.nextColumn
    INC IY                                      ; Move to the next max-y.

    POP BC
    DEC B
    JP NZ, .columnsLoop

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                       ENDMODULE                          ;
;----------------------------------------------------------;
    ENDMODULE