/*
  Copyright (c) 2027 Maciej Miklas
  Licensed under the Apache License, Version 2.0. See the LICENSE file for details.
*/
;----------------------------------------------------------;
;                   In-Game Copper List                    ;
;----------------------------------------------------------;
; Owns the Copper during the game for two effects, the shock wave (#cw) and the water reflection (#cr). Both go into one
; list, built every frame, because they share the scanlines: on a line, one WAIT can carry the shock wave offsets and a
; water palette entry. Each effect tells per line what it needs, this module builds, budgets, and uploads the list, and
; starts and stops the Copper. Sprites are not affected by either effect.
;
; Time: #Build runs in the main loop after the game logic and builds the list in RAM. #FrameEnd uploads it below the screen,
; after the last list entry, with the Copper stopped: the upload takes 1-2 lines, so the game can start its next pass right
; after it, while the bottom border is drawn. Only lines with water are looked at when no shock wave runs. While a shock wave runs, the water
; keeps its colors: the wave needs an entry on every line, and building both would take too long. #_UploadTime skips the
; upload when it is too late, then the Copper keeps the last list for one more frame.
;
; Space: the Copper RAM holds 1024 instructions. Shock wave entries always fit. A water palette entry is added only when it
; leaves room for all shock wave entries that may follow, and for the restore at the end, see #_PaletteFits.
;
; Palette registers: on levels with water, the list writes NR $43, $40, $44. The CPU writes them too when it loads a palette
; (time of day, fade out after a death, tilemap night colors), and both would write into each other's palette index. So
; #bp.StopCopperPalette stops our Copper before any palette load (#StopForPalette), and puts the water colors back. #Build
; reads the water colors from the hardware palette (#cr.LoadColors) before the next list, so it picks up whatever the CPU
; has loaded, and #FrameEnd starts the Copper again.
;
; Layer 2 is 320x256, at 50Hz its top 32 lines are raster lines 280-311 and the rest are 0-223 (same as #nv). The list covers
; lines 32-255 (raster 0-223), and at raster 224 it puts the offsets and the water colors back, so the game bar (top 3 tile
; rows) never moves.
;
; The Copper is shared with the night visibility (#nv), and so is the list buffer (#nv.copperList). While the flashlight is
; on, the shock wave does not start and the water pauses (the screen is black anyway), it resumes when the flashlight
; switches off.
;
; The list is uploaded by #FrameEnd, after the main loop has waited for line 255, with the Copper stopped (see #FrameEnd).
    MODULE cl
   ; TO USE THIS MODULE: dbs.SetupCode1Bank

L2_TOP_LINES_D32        = 32
RESTORE_RASTER_D224     = 224                   ; First raster line below Layer 2.
UPLOAD_LAST_D296        = 296                   ; Last line to start the upload, the next frame starts at 312 (50Hz).
NEG_LSB_D64             = 64                    ; 320 - m = $100 + (64 - m).

COP_WAIT_LO_H80         = $80                   ; WAIT, horizontal position 0, raster line bit 8 = 0.
COP_HALT_HFF            = $FF                   ; $FFFF: wait for line 511, Copper idles until the vertical blank restarts it.

; Copper list budget, see #_PaletteFits.
copperList              = nv.copperList         ; Shared, see #nv.COPPER_RAM_D2048.
LIST_MAX                = nv.COPPER_RAM_D2048
WAVE_ENTRY_D10          = 2 + 4*2               ; WAIT, MOVE $16, MOVE $71, MOVE $30, MOVE $2F.
PAL_ENTRY_D80           = 2 + 4*2 + 2 + cr.PAL_MOVES_MAX_D66 + 2 ; WAIT, offsets, MOVE $43, palette, room for the HALT.
END_D80                 = 2 + 4*2 + 2 + cr.PAL_MOVES_MAX_D66 + 2 ; WAIT, offsets, MOVE $43, palette, HALT.
PALETTE_LIMIT           = LIST_MAX - END_D80 - PAL_ENTRY_D80 + 1
    ASSERT (256 - L2_TOP_LINES_D32) / 2 * WAVE_ENTRY_D10 + END_D80 <= LIST_MAX

copperOn                DB 0                    ; 1 = Copper runs our list.
listReady               DB 0                    ; 1 = #Build has built a list for #FrameEnd to upload.
loopStartLine           DW 0                    ; Raster line when the main loop started its pass, see #LoopStart.

; The Copper list is uploaded in parts: the list in #copperList, with the water palette blocks taken straight from
; #cr.waterMoves in between, see #AddBlock. Each part is one DMA transfer, the Copper write index just continues.
PARTS_MAX_D64           = 64                    ; A palette entry adds 2 parts (list, block), at most 29 entries fit, plus the end.
partCount               DB 0
partStart               DW 0                    ; Start of the list part being written.
blockBytes              DW 0                    ; Bytes of all blocks so far, they count for the Copper RAM budget.
parts                   DS PARTS_MAX_D64 * 4    ; Per part: address, length.

; #_BuildList.
waveOffset              DB 0
lastState               DB 0                    ; Water shade written last, cr.WS_xxx.
newState                DB 0
palChange               DB 0                    ; 1 = this line gets a palette entry.

; sin(i * 2 * PI / 256) * 127, used by #cw and #cr.
sinTable
    DB 0, 3, 6, 9, 12, 16, 19, 22, 25, 28, 31, 34, 37, 40, 43, 46
    DB 49, 51, 54, 57, 60, 63, 65, 68, 71, 73, 76, 78, 81, 83, 85, 88
    DB 90, 92, 94, 96, 98, 100, 102, 104, 106, 107, 109, 111, 112, 113, 115, 116
    DB 117, 118, 120, 121, 122, 122, 123, 124, 125, 125, 126, 126, 126, 127, 127, 127
    DB 127, 127, 127, 127, 126, 126, 126, 125, 125, 124, 123, 122, 122, 121, 120, 118
    DB 117, 116, 115, 113, 112, 111, 109, 107, 106, 104, 102, 100, 98, 96, 94, 92
    DB 90, 88, 85, 83, 81, 78, 76, 73, 71, 68, 65, 63, 60, 57, 54, 51
    DB 49, 46, 43, 40, 37, 34, 31, 28, 25, 22, 19, 16, 12, 9, 6, 3
    DB 0, -3, -6, -9, -12, -16, -19, -22, -25, -28, -31, -34, -37, -40, -43, -46
    DB -49, -51, -54, -57, -60, -63, -65, -68, -71, -73, -76, -78, -81, -83, -85, -88
    DB -90, -92, -94, -96, -98, -100, -102, -104, -106, -107, -109, -111, -112, -113, -115, -116
    DB -117, -118, -120, -121, -122, -122, -123, -124, -125, -125, -126, -126, -126, -127, -127, -127
    DB -127, -127, -127, -127, -126, -126, -126, -125, -125, -124, -123, -122, -122, -121, -120, -118
    DB -117, -116, -115, -113, -112, -111, -109, -107, -106, -104, -102, -100, -98, -96, -94, -92
    DB -90, -88, -85, -83, -81, -78, -76, -73, -71, -68, -65, -63, -60, -57, -54, -51
    DB -49, -46, -43, -40, -37, -34, -31, -28, -25, -22, -19, -16, -12, -9, -6, -3
    ASSERT $ - sinTable == 256

; DMA program: copy one part of the list (memory, incrementing) into I/O port $253B (fixed), currently selected NR is $60.
dmaCopper
    DB %1'00000'11                              ; WR6 - disable DMA.
    DB %0'11'11'1'01                            ; WR0 - append length + port A address, A->B.
dmaSource
    DW 0                                        ; WR0 par 1&2 - port A start address, set per part by #_UploadList.
dmaLength
    DW 0                                        ; WR0 par 3&4 - transfer length, set per part by #_UploadList.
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
;                          Stop                            ;
;----------------------------------------------------------;
; Stops the shock wave and the water, and puts back the X offsets and the water colors. Safe to call at any time.
Stop

    CALL _StopCopper                            ; First, it needs the water settings to put back the water colors.
    CALL cw.Stop
    CALL cr.Stop

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                     StopForPalette                       ;
;----------------------------------------------------------;
; Called by #bp.StopCopperPalette before the CPU loads a palette. Stops the Copper and puts back the water colors, the
; effects keep running: #Build reads the new water colors and #FrameEnd starts the Copper again.
StopForPalette

    CALL _StopCopper

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                          Build                           ;
;----------------------------------------------------------;
; Advances the effects and builds the Copper list in RAM, #FrameEnd uploads it. The main loop calls it after the game logic,
; so the list uses this frame's background position. Building does not touch the Copper, so it may run at any line.
Build

    ; Anything to do?
    LD A, (cw.active)
    LD B, A
    LD A, (cr.waterOn)
    OR B
    RET Z

    ; The flashlight is on, it owns the Copper. The shock wave ends, the water resumes when the flashlight switches off.
    LD A, (nv.visibilityLimit)
    CP nv.VISIBILITY_LIMIT_OFF
    JR Z, .lightOff
    CALL cw.Stop
    JP _StopCopper
.lightOff

    ; Freeze the effects while the game is paused, the Copper keeps running the last list.
    LD A, (ms.mainState)
    CP ms.MS_GAME_ACTIVE_D1
    RET NZ

    CALL cw.EndIfFaded

    LD A, (cw.active)
    LD B, A
    LD A, (cr.waterOn)
    OR B
    JP Z, _StopCopper

    ; ##########################################
    ; The Copper does not run (first frame, or stopped for a palette load): the water colors might have changed. Reading
    ; them is safe, because only our Copper list writes the palette registers.
    LD A, (copperOn)
    OR A
    JR NZ, .colorsOk
    LD A, (cr.waterOn)
    OR A
    CALL NZ, cr.LoadColors
.colorsOk

    CALL _BuildList
    LD A, 1
    LD (listReady), A

    ; The water moves by frames, not by passes of the main loop: when this pass takes two frames (it has already passed
    ; line 255 again), it moves twice, so it keeps its speed when the game is slow, for example while Fred flies down.
    CALL _FramesElapsed
    CP 2
    CALL Z, cr.Advance
    CALL cr.Advance
    CALL cw.Advance

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                        LoopStart                         ;
;----------------------------------------------------------;
; Called by the main loop when it starts a pass, after the uploads below the screen. See #_FramesElapsed.
LoopStart

    CALL _ReadLine
    LD (loopStartLine), HL

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                         AddBlock                         ;
;----------------------------------------------------------;
; Puts a block of Copper instructions into the list without copying it: the list part written so far ends here, the block
; follows as its own part, and the list continues after it. Called by #cr.EmitPalette.
; Input:
;  - HL: Copper list write position.
;  - DE: Block.
;  - BC: Block length in bytes.
; Uses: A, DE, BC.
AddBlock

    PUSH HL
    PUSH BC
    PUSH DE

    ; The list part from #partStart to HL.
    LD DE, (partStart)
    OR A
    SBC HL, DE
    JR Z, .noList
    LD B, H
    LD C, L
    CALL _AddPart
.noList

    ; The block.
    POP DE
    POP BC
    CALL _AddPart
    LD HL, (blockBytes)
    ADD HL, BC
    LD (blockBytes), HL

    POP HL
    LD (partStart), HL                          ; The next list part starts here.

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                        FrameEnd                          ;
;----------------------------------------------------------;
; Uploads the list built by #Build, and (re)starts the Copper. Call it only after raster line 224, when the last list entry
; has run. The main loop calls it after line 255.
;
; The Copper is stopped during every upload. In mode %11 it restarts its list at the vertical blank, which comes before line
; 255, so at upload time it already waits on the first WAIT of the old list. Uploading under it, it would go on with the
; new list from the middle of an entry, for example with NR $44 colors without their NR $40 index, which lands them in
; palette index 0. Starting with mode %11 resets it to index 0 of the complete new list.
FrameEnd

    LD A, (listReady)
    OR A
    RET Z
    XOR A
    LD (listReady), A

    ; Too late to upload? This call must not run into the next frame. Keep the last list, the effects stand still for
    ; this frame.
    CALL _UploadTime
    RET NC

    NEXTREG _COP_CTR_HI_H62, _COP_MODE_STOP
    LD A, _COP_MODE_STOP
    CALL _UploadList
    NEXTREG _COP_CTR_HI_H62, _COP_MODE_FRAME    ; Start from index 0, and again at every vertical blank.
    LD A, 1
    LD (copperOn), A

    ; The list writes the palette registers when the level has water.
    LD A, (cr.waterOn)
    LD (bp.copperPalette), A

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;----------------------------------------------------------;
;                   PRIVATE FUNCTIONS                      ;
;----------------------------------------------------------;
;----------------------------------------------------------;

;----------------------------------------------------------;
;                      _StopCopper                         ;
;----------------------------------------------------------;
_StopCopper

    ; A list built for the running Copper must not start it again (stop, flashlight) or carry old water colors (palette load).
    XOR A
    LD (listReady), A

    ; Only stop the Copper when we own it, the main menu (#mc) and the night visibility (#nv) use it too.
    LD A, (copperOn)
    OR A
    RET Z

    XOR A
    LD (copperOn), A
    NEXTREG _COP_CTR_HI_H62, _COP_MODE_STOP

    ; The Copper might have stopped in the middle of the frame.
    NEXTREG _DC_REG_L2_OFFSET_X_H16, 0
    NEXTREG _DC_REG_LA2_OFFS_H71, 0
    NEXTREG _DC_REG_TI_X_LSB_H30, 0
    NEXTREG _DC_REG_TI_X_MSB_H2F, 0

    ; The water colors as well, the Copper might have stopped on a darker or brighter band.
    LD A, (bp.copperPalette)
    OR A
    RET Z
    XOR A
    LD (bp.copperPalette), A
    CALL cr.RestoreColors

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                      _UploadTime                         ;
;----------------------------------------------------------;
; Output:
;  - CF: Set when the raster line is in RESTORE_RASTER_D224..UPLOAD_LAST_D296: the last list entry has run, and the upload
;        (a few lines) ends before the next frame starts at line 312 (50Hz).
_UploadTime

    CALL _ReadLine

    LD DE, RESTORE_RASTER_D224
    OR A
    SBC HL, DE
    JR C, .no                                   ; Line < 224, the Copper runs the list.

    LD DE, UPLOAD_LAST_D296 - RESTORE_RASTER_D224 + 1
    OR A
    SBC HL, DE                                  ; CF = line <= UPLOAD_LAST_D296.
    RET
.no
    OR A                                        ; CF reset.

    RET                                         ; ## END of the function ##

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

    ; One DMA transfer per part.
    LD HL, parts
    LD A, (partCount)
.partLoop
    PUSH AF
    LD E, (HL) : INC HL
    LD D, (HL) : INC HL
    LD (dmaSource), DE
    LD E, (HL) : INC HL
    LD D, (HL) : INC HL
    LD (dmaLength), DE

    PUSH HL
    LD HL, dmaCopper
    LD B, DMA_COPPER_SIZE
    LD C, _DMA_PORT_H6B
    OTIR
    POP HL

    POP AF
    DEC A
    JR NZ, .partLoop

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                        _AddPart                          ;
;----------------------------------------------------------;
; Input:
;  - DE: Address.
;  - BC: Length in bytes.
; Uses: A, HL.
_AddPart

    LD A, (partCount)
    LD L, A
    LD H, 0
    ADD HL, HL
    ADD HL, HL                                  ; HL = part * 4.
    PUSH DE
    LD DE, parts
    ADD HL, DE
    POP DE

    LD (HL), E : INC HL
    LD (HL), D : INC HL
    LD (HL), C : INC HL
    LD (HL), B

    LD HL, partCount
    INC (HL)

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                         _ReadLine                        ;
;----------------------------------------------------------;
; Output:
;  - HL: Raster line, 0-311.
; Uses: A, BC.
_ReadLine

    ; NR $1E bit 0 is bit 8 of the line.
    LD BC, _GL_REG_SELECT_H243B
    LD A, _GL_REG_VL_MSB_H1E
    OUT (C), A
    INC B
    IN A, (C)
    AND %0000'0001
    LD H, A
    DEC B
    LD A, _GL_REG_VL_H1F
    OUT (C), A
    INC B
    IN L, (C)

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                     _FramesElapsed                       ;
;----------------------------------------------------------;
; How many frames this pass of the main loop takes. The pass started below the screen (#loopStartLine, after line 255), and
; the main loop waits for line 255 after #Build. When the line is now below #loopStartLine, the pass went over the frame
; start: below 255 it waits for line 255 of this frame (1 frame), from 255 on it missed it and waits a whole frame more
; (2 frames). When the line is not below #loopStartLine, the pass is still in its first frame (1 frame).
; Output:
;  - A: 1 or 2.
; Uses: BC, DE, HL.
_FramesElapsed

    CALL _ReadLine
    EX DE, HL                                   ; DE = line.

    ; Line < loopStartLine?
    LD HL, (loopStartLine)
    SCF
    SBC HL, DE                                  ; HL = loopStartLine - line - 1, CF set when line > loopStartLine - 1.
    JR C, .one                                  ; line >= loopStartLine: still the first frame.

    ; Line >= 255?
    LD HL, _SC_RESY1_D255 - 1
    OR A
    SBC HL, DE                                  ; CF set when line > 254.
    JR NC, .one

    LD A, 2
    RET
.one
    LD A, 1

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                       _BuildList                         ;
;----------------------------------------------------------;
_BuildList

    PUSH IY

    CALL cw.PrepareFrame
    CALL cr.PrepareFrame

    ; The previous frame ended with the water colors as loaded.
    LD A, cr.WS_BASE_D1
    LD (lastState), A

    ; Fast path for lines without water: IYL = 1 when the shock wave runs (every line may need an entry), IYH = the value
    ; that turns a line into its water depth: depth = line + rowShift - waterTop, see #cr.LineState.
    LD A, (cw.active)
    LD IYL, A
    LD A, (cr.waterTop)
    LD E, A
    LD A, (cr.rowShift)
    SUB E
    LD IYH, A

    ; ##########################################
    XOR A
    LD (partCount), A
    LD H, A
    LD L, A
    LD (blockBytes), HL
    LD HL, copperList
    LD (partStart), HL
    LD B, 0                                     ; Offset of the last entry, offsets are 0 at the top of the frame.
    LD C, L2_TOP_LINES_D32                      ; C = Layer 2 line.

.lineLoop
    ; Without a shock wave, only water lines can get an entry: skip the others quickly.
    LD A, IYL
    OR A
    JR NZ, .fullLine
    LD A, C
    ADD A, IYH
    LD E, A                                     ; E = depth.
    LD A, (cr.waterRows)
    CP E
    JR C, .nextLine
    JR Z, .nextLine
.fullLine

    CALL cw.LineOffset
    LD (waveOffset), A

    ; While a shock wave runs, the water keeps its colors: building both does not fit below the screen.
    LD A, IYL
    OR A
    JR NZ, .samePalette

    ; ##########################################
    ; Does the water shade change on this line, and is there room for a palette entry?
    CALL cr.LineState
    CP cr.WS_DRY_HFF
    JR Z, .samePalette
    LD E, A
    LD A, (lastState)
    CP E
    JR Z, .samePalette
    LD A, E
    LD (newState), A
    CALL _PaletteFits
    JR NC, .samePalette
    LD A, 1
    JR .paletteSet
.samePalette
    XOR A
.paletteSet
    LD (palChange), A

    ; ##########################################
    ; Skip the entry if nothing changes.
    LD A, (waveOffset)
    CP B
    JR NZ, .entry
    LD A, (palChange)
    OR A
    JR Z, .nextLine
.entry

    ; WAIT raster line = line - 32.
    LD (HL), COP_WAIT_LO_H80 : INC HL
    LD A, C
    SUB L2_TOP_LINES_D32
    LD (HL), A : INC HL

    LD A, (waveOffset)
    CP B
    JR Z, .offsetsDone
    LD B, A
    CALL _EmitL2Offset
    LD A, B
    CALL _EmitTilemapOffset
.offsetsDone

    LD A, (palChange)
    OR A
    JR Z, .nextLine
    LD A, (newState)
    LD (lastState), A
    CALL cr.EmitPalette

.nextLine
    INC C
    INC C
    JR NZ, .lineLoop                            ; Last line is 254, then C wraps to 0.

    ; ##########################################
    ; Raster 224: offsets and water colors back, for the game bar at the top of the next frame.
    LD (HL), COP_WAIT_LO_H80 : INC HL
    LD (HL), RESTORE_RASTER_D224 : INC HL
    XOR A
    CALL _EmitL2Offset
    XOR A
    CALL _EmitTilemapOffset

    LD A, (lastState)
    CP cr.WS_BASE_D1
    LD A, cr.WS_BASE_D1
    CALL NZ, cr.EmitPalette

    ; HALT - wait for line 511, never reached.
    LD (HL), COP_HALT_HFF : INC HL
    LD (HL), COP_HALT_HFF : INC HL

    ; The last list part.
    LD DE, (partStart)
    OR A
    SBC HL, DE
    LD B, H
    LD C, L
    CALL _AddPart

    POP IY

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                      _PaletteFits                        ;
;----------------------------------------------------------;
; A palette entry fits when it leaves room for a shock wave entry on each of the remaining lines, and for the end of the list.
; Input:
;  - C:  Layer 2 line.
;  - HL: Copper list write position.
; Output:
;  - CF: Set when the entry fits.
; Uses: DE.
_PaletteFits

    PUSH HL

    ; DE = room for the remaining shock wave entries: (254 - line) / 2 * WAVE_ENTRY_D10.
    LD DE, 0
    LD A, (cw.active)
    OR A
    JR Z, .noWave
    LD A, 254
    SUB C
    LD D, A
    LD E, WAVE_ENTRY_D10 / 2
    MUL D, E
.noWave

    ; DE = last position at which the entry may start, the blocks so far are in the Copper RAM but not in #copperList.
    LD HL, copperList + PALETTE_LIMIT
    OR A
    SBC HL, DE
    LD DE, (blockBytes)
    SBC HL, DE                                  ; CF is reset, the result stays positive.
    EX DE, HL

    POP HL

    ; CF = HL < DE.
    PUSH HL
    OR A
    SBC HL, DE
    POP HL

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                     _EmitL2Offset                        ;
;----------------------------------------------------------;
; Input:
;  - A:  Signed X offset in pixels, -63..63.
;  - HL: Copper list write position.
; Output:
;  - HL: Next write position.
; Uses: DE.
_EmitL2Offset

    CALL _OffsetToReg

    LD (HL), _DC_REG_L2_OFFSET_X_H16 : INC HL
    LD (HL), D : INC HL
    LD (HL), _DC_REG_LA2_OFFS_H71 : INC HL
    LD (HL), E : INC HL

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                   _EmitTilemapOffset                     ;
;----------------------------------------------------------;
; Input:
;  - A:  Signed X offset in pixels, -63..63.
;  - HL: Copper list write position.
; Output:
;  - HL: Next write position.
; Uses: DE.
_EmitTilemapOffset

    CALL _OffsetToReg

    LD (HL), _DC_REG_TI_X_LSB_H30 : INC HL
    LD (HL), D : INC HL
    LD (HL), _DC_REG_TI_X_MSB_H2F : INC HL
    LD (HL), E : INC HL

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                      _OffsetToReg                        ;
;----------------------------------------------------------;
; Input:
;  - A: Signed X offset in pixels, -63..63.
; Output:
;  - D: LSB, E: MSB. Positive m: LSB = m, MSB = 0. Negative -m: 320 - m, so LSB = 64 - m, MSB = 1.
_OffsetToReg

    LD E, 0
    OR A
    JP P, .positive
    ADD A, NEG_LSB_D64
    LD E, 1
.positive
    LD D, A

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                       ENDMODULE                          ;
;----------------------------------------------------------;
    ENDMODULE
