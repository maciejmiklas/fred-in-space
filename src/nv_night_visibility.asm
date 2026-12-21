/*
  Copyright (c) 2027 Maciej Miklas
  Licensed under the Apache License, Version 2.0. See the LICENSE file for details.
*/
;----------------------------------------------------------;
;                   Night Visibility                       ;
;----------------------------------------------------------;
; On hard, at night, the screen is black, and Fred sees only what his flashlight shows: a beam (a cone with a rounded end)
; in the direction he faces, and a small glow around himself.
;
; Clip windows are rectangles, so the Copper rewrites the clip window X range (Layer 2 NR $18, sprites NR $19, tilemap NR $1B)
; every second scanline, following the outline of glow and beam. Outside of the clip windows, all layers are transparent, and
; the black fallback color shows. The Y range is the top and bottom of the light, set once per frame by the Copper just below
; the screen (raster line 224), so it is valid from the top of the next frame. While the Copper runs, the CPU must not write
; clip windows itself, because the clip index is shared and writes would interleave.
;
; The light is the union of:
;  - the glow: a circle with radius GLOW_RADIUS_D24 around Fred,
;  - the beam: on the line with vertical distance dy from Fred, the beam covers horizontal distances dx with
;    dy <= dx * tan(BEAM_ANGLE) (cone) and dx*dx + dy*dy <= length*length (rounded end).
; Where both cover a line, the gap between them is filled, so each line is one span. Distances are precomputed in tables
; (#beamEnd, #beamStart, #glowWidth) in clip units (2 pixels).
;
; Layer 2 is 320x256, at 50Hz its top 32 lines are raster lines 280-311 and the rest are 0-223. The list covers lines 32-255
; (raster 0-223), followed by the frame setup at raster 224 and HALT. The top 32 lines (HUD) use the X range from the frame
; setup: the span at line 31 (or the light's top, if lower).
;
; Performance: Fred's movement only marks the list as outdated. #UploadPending, called after the main loop has waited for
; line 255, rebuilds and uploads it once per frame, in the bottom border. The
; per-line work is a lookup in #spanTableR or #spanTableL: the left and right edge of the light relative to Fred, precomputed
; for both directions when the beam length changes (only when the night step changes), so turning around costs nothing.
;
; No flicker: the Copper must never read a half-written list, because the clip index is shared, and a misaligned write lands
; in the wrong coordinate (for example Y2), showing everything for the rest of the frame. So the list is built in RAM when Fred
; moves, but uploaded by #UploadPending after the main loop has waited for line 255, after the last list entry. The Copper is
; stopped during the upload: in mode %11 it restarts its list at the vertical blank, before line 255, so it would otherwise
; already run the old list while the new one is written. The DMA upload takes only a few lines.
    MODULE nv
   ; TO USE THIS MODULE: dbs.SetupCode1Bank

VISIBILITY_LIMIT      = 60                      ; Darkest night (the only flashlight step), beam length = limit + BEAM_EXTRA_D40.
VISIBILITY_LIMIT_OFF    = 255

visibilityLimit         DW VISIBILITY_LIMIT_OFF ; Current visiblity level.
visibilityLimitDest     DW VISIBILITY_LIMIT_OFF ; Destination visibility level.

; Fred's sprite is 16x32, #jpo.jetX/#jpo.jetY is its top left corner.
FRED_CENTER_X_D8        = 8
FRED_CENTER_Y_D16       = 16

BEAM_EXTRA_D40          = 40                    ; Beam length = visibility limit + this.
BEAM_MAX_D200           = 200
GLOW_RADIUS_D24         = 24                    ; Glow around Fred, so that he and the ground under him are visible.

; Beam half angle: tan = 0.6 (31 degrees). The beam starts at dx = dy / 0.6 pixels, that is dy * 5/6 clip units, computed
; as (dy * 213) >> 8.
BEAM_START_MUL_D213     = 213

; Max vertical extent of the light from Fred's center. Limits the Copper list to (2 * 110 / 2 + 1) entries.
EXTENT_MAX_D110         = 110

LINE_STEP_D2            = 2                     ; The X range changes every second line.
CLIP_RESET_ALL          = %0000'1011            ; NR $1C: reset Layer 2 (bit 0), sprite (bit 1) and tilemap (bit 3) clip index.

L2_TOP_LINES_D32        = 32
L2_LAST_LINE_D255       = 255
SETUP_RASTER_D224       = 224                   ; First raster line below Layer 2.

COP_WAIT_LO_H80         = $80                   ; WAIT, horizontal position 0, raster line bit 8 = 0.
COP_HALT_HFF            = $FF                   ; $FFFF: wait for line 511, Copper idles until the vertical blank restarts it.

copperOn                DB 0
needBuild               DB 0                    ; 1 = Fred has moved, #UploadPending rebuilds and uploads the list.
builtFacing             DB $FF                  ; Direction of the current list, 1 = left, $FF = none.
spanBase                DW spanTableR           ; Span table for the current direction.
tablesReady             DB 0                    ; 1 = #beamStart and #glowWidth are computed.
beamLength              DB 0                    ; Beam length in pixels, #beamEnd is computed for it, 0 = not computed.
beamLines               DB 0                    ; The beam covers lines with dy <= beamLines.
extent                  DB 0                    ; The light covers lines with dy <= extent.
centerX                 DB 0                    ; Light center X in clip units (2 pixels).
centerY                 DB 0                    ; Light center Y.
clipY1                  DB 0                    ; Light top line.
clipY2                  DB 0                    ; Light bottom line.
lastX1                  DB 0                    ; X range of the last Copper entry, to skip entries that change nothing.
lastX2                  DB 0

; Tables in clip units (2 pixels), index dy = vertical distance from Fred's center.
beamEnd                 DS 256                  ; Rounded end: sqrt(length^2 - dy^2) / 2.
beamStart               DS 256                  ; Cone: (dy / tan) / 2.
glowWidth               DS GLOW_RADIUS_D24 + 1  ; Glow: sqrt(r^2 - dy^2) / 2.

; For dy = 0..extent: left and right edge of the light relative to Fred's center, signed, in clip units. One per direction.
SPAN_TABLE_BYTES        = (EXTENT_MAX_D110 + 1) * 2
spanTableR              DS SPAN_TABLE_BYTES
spanTableL              DS SPAN_TABLE_BYTES
    ASSERT EXTENT_MAX_D110 * 2 <= 255           ; dy * 2 fits into 8 bits, see #_LineSpan.

; Copper list, worst case: an entry for every second line of the light, the frame setup, HALT.
ENTRY_BYTES_D16         = 2 + 2 + 6*2           ; WAIT, MOVE $1C, 2x MOVE $18, 2x MOVE $19, 2x MOVE $1B.
SETUP_BYTES_D28         = 2 + 2 + 12*2          ; WAIT, MOVE $1C, 4x MOVE $18, 4x MOVE $19, 4x MOVE $1B.
COPPER_LIST_MAX         = ((2 * EXTENT_MAX_D110) / LINE_STEP_D2 + 1) * ENTRY_BYTES_D16 + SETUP_BYTES_D28 + 2
    ASSERT COPPER_LIST_MAX <= COPPER_RAM_D2048
; The buffer is shared with #cl: the Copper runs either the flashlight or the shock wave and water list, never both, and
; each list is built and uploaded in the same call. The flashlight rebuilds its list whenever it switches on.
COPPER_RAM_D2048        = 2048                  ; Copper RAM, 1024 instructions.
copperList              DS COPPER_RAM_D2048

; DMA program: copy #copperList (memory, incrementing) into I/O port $253B (fixed), currently selected NR is $60.
dmaCopper
    DB %1'00000'11                              ; WR6 - disable DMA.
    DB %1'10000'11                              ; WR6 - reset, clears the prescaler left by #lz.
    DB %0'11'11'1'01                            ; WR0 - append length + port A address, A->B.
    DW copperList                               ; WR0 par 1&2 - port A start address.
dmaLength
    DW 0                                        ; WR0 par 3&4 - transfer length, set by #_BuildList.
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
;                      ChangeVisibility                    ;
;----------------------------------------------------------;
; The flashlight switches on and off at once, so there is nothing to animate. Kept for the main loop.
ChangeVisibility

    LD A, (visibilityLimitDest)
    LD B, A

    LD A, (visibilityLimit)
    CP B
    RET Z

    LD A, B
    LD (visibilityLimit), A
    CALL UpdateVisibilityOnFredMove

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                UpdateVisibilityOnFredMove                 ;
;----------------------------------------------------------;
UpdateVisibilityOnFredMove

    LD A, (visibilityLimit)
    CP VISIBILITY_LIMIT_OFF
    JR NZ, .limited

    ; Flashlight off: show everything again.
    LD A, (copperOn)
    OR A
    RET Z
    CALL _StopCopper
    CALL sc.ResetClippings
    RET
.limited

    ; ##########################################
    ; Tables.
    LD A, (tablesReady)
    OR A
    CALL Z, _BuildFixedTables

    ; Beam length = limit + BEAM_EXTRA_D40, max BEAM_MAX_D200.
    LD A, (visibilityLimit)
    ADD A, BEAM_EXTRA_D40
    JR C, .lengthMax
    CP BEAM_MAX_D200 + 1
    JR C, .lengthOk
.lengthMax
    LD A, BEAM_MAX_D200
.lengthOk
    LD B, A
    LD A, (beamLength)
    CP B
    LD A, B
    CALL NZ, _BuildBeamTable

    ; ##########################################
    ; The list is rebuilt once per frame, below the screen, see #UploadPending.
    LD A, 1
    LD (needBuild), A

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                      UploadPending                       ;
;----------------------------------------------------------;
; Rebuilds and uploads the Copper list if Fred has moved or turned. Call it only after raster line 224, when the last list
; entry has run. The main loop calls it after line 255, it takes about 25 lines.
UploadPending

    LD A, (visibilityLimit)
    CP VISIBILITY_LIMIT_OFF
    RET Z

    ; ##########################################
    ; Direction changed? Fred can turn around without moving (for example against a wall).
    CALL _GetFacingLeft
    LD B, A
    LD A, (builtFacing)
    CP B
    JR Z, .facingOk
    LD A, B
    LD (builtFacing), A
    LD HL, spanTableR
    OR A
    JR Z, .facingRight
    LD HL, spanTableL
.facingRight
    LD (spanBase), HL
    LD A, 1
    LD (needBuild), A
.facingOk

    ; ##########################################
    LD A, (needBuild)
    OR A
    RET Z

    XOR A
    LD (needBuild), A

    CALL _BuildList

    ; Stop the Copper for every upload. In mode %11 it restarts its list at the vertical blank, which comes before line 255,
    ; so here it already waits on the first WAIT of the old list. Uploading under it, it would go on with the new list from
    ; the middle of an entry. Starting with mode %11 resets it to index 0 of the complete new list.
    NEXTREG _COP_CTR_HI_H62, _COP_MODE_STOP
    LD A, _COP_MODE_STOP
    CALL _UploadList
    NEXTREG _COP_CTR_HI_H62, _COP_MODE_FRAME    ; Start from index 0, and again at every vertical blank.
    LD A, 1
    LD (copperOn), A

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                    LimitFredVisibility                    ;
;----------------------------------------------------------;
; Imput:
; - A: VISIBILITY_LIMIT_XXX
LimitFredVisibility

    ; Switch on at once, no transition.
    LD (visibilityLimitDest), A
    LD (visibilityLimit), A
    CALL UpdateVisibilityOnFredMove

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                LimitFredVisibilityOffNow                  ;
;----------------------------------------------------------;
LimitFredVisibilityOffNow

    LD A, VISIBILITY_LIMIT_OFF
    LD (visibilityLimitDest), A
    LD (visibilityLimit), A

    CALL _StopCopper                            ; Before resetting the clip windows, the Copper writes them too.
    CALL sc.ResetClippings

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                  LimitFredVisibilityOff                   ;
;----------------------------------------------------------;
LimitFredVisibilityOff

    ; Switch off at once, no transition.
    LD A, VISIBILITY_LIMIT_OFF
    LD (visibilityLimitDest), A
    LD (visibilityLimit), A
    CALL UpdateVisibilityOnFredMove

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

    ; Only stop the Copper when we own it, the main menu uses it too (#mc), and gc.LoadMainMenu calls
    ; #LimitFredVisibilityOffNow after the menu has started its effect.
    LD A, (copperOn)
    OR A
    RET Z

    XOR A
    LD (copperOn), A
    LD (needBuild), A
    NEXTREG _COP_CTR_HI_H62, _COP_MODE_STOP

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                     _GetFacingLeft                       ;
;----------------------------------------------------------;
; Output:
;  - A: 1 if Fred faces left, 0 otherwise.
_GetFacingLeft

    LD A, (gid.jetDirection)
    AND 1 << gid.MOVE_LEFT_BIT_D0
    RET Z
    LD A, 1

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                   _BuildFixedTables                      ;
;----------------------------------------------------------;
; #beamStart and #glowWidth do not depend on the visibility level.
_BuildFixedTables

    LD A, 1
    LD (tablesReady), A

    ; beamStart[dy] = (dy * 213) >> 8
    LD HL, beamStart
    LD C, 0
.startLoop
    LD D, C
    LD E, BEAM_START_MUL_D213
    MUL D, E
    LD (HL), D
    INC HL
    INC C
    JR NZ, .startLoop

    LD A, GLOW_RADIUS_D24
    LD IX, glowWidth
    CALL _BuildCircle

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                    _BuildBeamTable                       ;
;----------------------------------------------------------;
; Input:
;  - A: Beam length in pixels.
_BuildBeamTable

    LD (beamLength), A
    LD IX, beamEnd
    CALL _BuildCircle

    ; beamLines = the last dy where the cone starts before the rounded end: beamStart[dy] < beamEnd[dy].
    LD HL, beamStart
    LD DE, beamEnd
    LD C, 0
.linesLoop
    LD A, (beamLength)
    CP C
    JR C, .linesDone                            ; dy > length.
    LD A, (DE)
    LD B, A
    LD A, (HL)
    CP B
    JR NC, .linesDone                           ; Cone starts after the end.
    INC HL
    INC DE
    INC C
    JR .linesLoop
.linesDone
    LD A, C
    OR A
    JR Z, .linesZero
    DEC A
.linesZero
    LD (beamLines), A

    ; extent = min(EXTENT_MAX, max(beamLines, GLOW_RADIUS)).
    CP GLOW_RADIUS_D24
    JR NC, .extentBeam
    LD A, GLOW_RADIUS_D24
.extentBeam
    CP EXTENT_MAX_D110 + 1
    JR C, .extentOk
    LD A, EXTENT_MAX_D110
.extentOk
    LD (extent), A

    ; Span tables for both directions, the next list uses them.
    XOR A
    LD HL, spanTableR
    CALL _BuildSpans
    LD A, 1
    LD HL, spanTableL
    CALL _BuildSpans
    LD A, 1
    LD (needBuild), A

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                      _BuildCircle                        ;
;----------------------------------------------------------;
; Fills a table for dy = 0..r: the largest x with x*x + dy*dy <= r*r, divided by 2 (clip units).
; Incremental integer math: d = r*r - dy*dy, x2 = x*x, x shrinks while x2 > d.
; Input:
;  - A:  Radius r.
;  - IX: Table, r + 1 bytes.
_BuildCircle

    LD (.r), A

    LD D, A
    LD E, A
    MUL D, E                                    ; DE = r*r
    LD (.d), DE
    LD (.x2), DE                                ; x = r, so x*x = r*r.

    LD B, A                                     ; B = x
    LD C, 0                                     ; C = dy
.dyLoop

    ; While x*x > d: x*x -= 2x - 1 (that is (x-1)*(x-1)), x -= 1.
.shrink
    LD HL, (.x2)
    LD DE, (.d)
    OR A
    SBC HL, DE
    JR Z, .xOk
    JR C, .xOk

    LD HL, (.x2)
    LD E, B
    LD D, 0
    OR A
    SBC HL, DE
    SBC HL, DE
    INC HL
    LD (.x2), HL
    DEC B
    JR .shrink
.xOk

    ; Store x / 2.
    LD A, B
    SRL A
    LD (IX), A
    INC IX

    ; Done after dy == r.
    LD A, (.r)
    CP C
    RET Z

    ; Next dy: d -= 2*dy + 1.
    LD HL, (.d)
    LD E, C
    LD D, 0
    OR A
    SBC HL, DE
    SBC HL, DE
    DEC HL
    LD (.d), HL

    INC C
    JR .dyLoop

.r      DB 0
.d      DW 0
.x2     DW 0

;----------------------------------------------------------;
;                      _BuildSpans                         ;
;----------------------------------------------------------;
; Fills a span table for dy = 0..extent and the current beam length. Union of glow and beam, the gap between them is filled,
; so each line is one span.
; Input:
;  - A:  1 = facing left, 0 = right.
;  - HL: #spanTableR or #spanTableL.
_BuildSpans

    LD (.facing), A
    LD C, 0                                     ; C = dy
.loop
    ; ##########################################
    ; Glow on this line? E = glow half width, D = 1 if yes.
    LD D, 0
    LD A, C
    CP GLOW_RADIUS_D24 + 1
    JR NC, .noGlow
    PUSH HL
    LD HL, glowWidth
    ADD HL, A
    LD E, (HL)
    POP HL
    INC D
.noGlow

    ; ##########################################
    ; Beam on this line?
    LD A, (beamLines)
    CP C
    JR C, .glowOnly                             ; dy > beamLines.

    ; B = beam end, .start = beam start.
    PUSH HL
    LD HL, beamEnd
    LD A, C
    ADD HL, A
    LD B, (HL)
    LD HL, beamStart
    ADD HL, A
    LD A, (HL)
    LD (.start), A
    POP HL

    LD A, (.facing)
    OR A
    JR NZ, .left

    ; Facing right: left = -glow (or +start without glow), right = +end.
    LD A, D
    OR A
    JR Z, .rightNoGlow
    LD A, E
    NEG
    JR .rightStore
.rightNoGlow
    LD A, (.start)
.rightStore
    LD (HL), A
    INC HL
    LD (HL), B
    INC HL
    JR .next

.left
    ; Facing left: left = -end, right = +glow (or -start without glow).
    LD A, B
    NEG
    LD (HL), A
    INC HL
    LD A, D
    OR A
    JR Z, .leftNoGlow
    LD A, E
    JR .leftStore
.leftNoGlow
    LD A, (.start)
    NEG
.leftStore
    LD (HL), A
    INC HL
    JR .next

.glowOnly
    ; Only the glow (within extent, every line without beam has glow).
    LD A, E
    NEG
    LD (HL), A
    INC HL
    LD (HL), E
    INC HL

.next
    LD A, (extent)
    CP C
    RET Z
    INC C
    JR .loop

.start  DB 0
.facing DB 0

;----------------------------------------------------------;
;                       _AddClamp                          ;
;----------------------------------------------------------;
; A = clamp(IXH + A, 0, 159), A is a signed offset. No CALL - used per line.
    MACRO _AddClamp
    OR A
    JP M, .negative
    ADD A, IXH
    JR C, .max
    CP _CLIP_FULL_X2_D159 + 1
    JR C, .done
.max
    LD A, _CLIP_FULL_X2_D159
    JR .done
.negative
    ADD A, IXH                                  ; Carry: IXH + A >= 0.
    JR C, .done
    XOR A
.done
    ENDM

;----------------------------------------------------------;
;                       _LineSpan                          ;
;----------------------------------------------------------;
; D = x1, E = x2 for line C. IXH = center X, IXL = center Y. Destroys A.
    MACRO _LineSpan
    ; dy = |line - centerY|
    LD A, C
    SUB IXL
    JR NC, .dyOk
    NEG
.dyOk
    ; DE = span table + dy * 2
    ADD A, A
    LD DE, (spanBase)
    ADD DE, A

    LD A, (DE)
    INC DE
    PUSH AF                                     ; Left offset.
    LD A, (DE)
    _AddClamp
    LD E, A                                     ; E = x2
    POP AF
    _AddClamp
    LD D, A                                     ; D = x1
    ENDM

;----------------------------------------------------------;
;                       _BuildList                         ;
;----------------------------------------------------------;
_BuildList

    ; ##########################################
    ; Light center: X in clip units, Y in lines (max 255).
    LD HL, (jpo.jetX)
    ADD HL, FRED_CENTER_X_D8
    SRL H
    RR L
    LD A, L
    LD (centerX), A
    LD IXH, A

    LD A, (jpo.jetY)
    ADD A, FRED_CENTER_Y_D16
    JR NC, .centerYOk
    LD A, L2_LAST_LINE_D255
.centerYOk
    LD (centerY), A
    LD IXL, A

    ; ##########################################
    ; Light top (clipY1 = max(0, cy - extent)) and bottom (clipY2 = min(255, cy + extent)).
    LD B, A
    LD A, (extent)
    LD C, A
    LD A, B
    SUB C
    JR NC, .y1Ok
    XOR A
.y1Ok
    LD (clipY1), A

    LD A, B
    ADD A, C
    JR NC, .y2Ok
    LD A, L2_LAST_LINE_D255
.y2Ok
    LD (clipY2), A

    LD HL, copperList

    ; ##########################################
    ; Lines 32-255 (raster 0-223), from max(32, clipY1) to clipY2.
    LD A, (clipY2)
    CP L2_TOP_LINES_D32
    JR C, .afterLower                           ; Light ends above line 32.

    LD A, (clipY1)
    CP L2_TOP_LINES_D32
    JR NC, .lowerStartOk
    LD A, L2_TOP_LINES_D32
.lowerStartOk
    LD C, A                                     ; C = first line.
    LD A, (clipY2)
    LD B, A                                     ; B = last line.
    CALL _EmitLines
.afterLower

    ; ##########################################
    ; Frame setup at raster 224: Y range, and X range for lines 0-31 - the span at the line in 0-31 closest to Fred:
    ; min(centerY, 31), but not above the light's top.
    LD A, (centerY)
    CP L2_TOP_LINES_D32
    JR C, .topLineOk
    LD A, L2_TOP_LINES_D32 - 1
.topLineOk
    LD B, A
    LD A, (clipY1)
    CP B
    JR NC, .topLineCalc                         ; clipY1 >= line, use clipY1.
    LD A, B
.topLineCalc
    LD C, A
    PUSH HL
    _LineSpan
    POP HL

    LD (HL), COP_WAIT_LO_H80 : INC HL
    LD (HL), SETUP_RASTER_D224 : INC HL
    LD (HL), _GL_REG_CLIP_CTR_H1C : INC HL
    LD (HL), CLIP_RESET_ALL : INC HL

    LD C, _DC_REG_CLIP_L2_H18
    CALL _EmitFullClip
    LD C, _GL_REG_CLIP_SPR_H19
    CALL _EmitFullClip
    LD C, _GL_REG_CLIP_TI_H1
    CALL _EmitFullClip

    ; ##########################################
    ; HALT - wait for line 511, never reached.
    LD (HL), COP_HALT_HFF : INC HL
    LD (HL), COP_HALT_HFF : INC HL

    ; DMA length = end - start.
    LD DE, copperList
    OR A
    SBC HL, DE
    LD (dmaLength), HL

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                       _EmitLines                         ;
;----------------------------------------------------------;
; Emits a Copper entry every LINE_STEP_D2 lines (raster = line - 32) where the X range changes.
; Input:
;  - C:   First line, >= 32.
;  - B:   Last line (inclusive), B >= C.
;  - HL:  Copper list write position.
;  - IXH: Center X, IXL: center Y.
; Output:
;  - HL:  Next write position.
_EmitLines

    ; Force the first entry.
    LD A, $FF
    LD (lastX1), A

.loop
    _LineSpan                                   ; D = x1, E = x2

    ; Skip if the X range did not change.
    LD A, (lastX1)
    CP D
    JR NZ, .emit
    LD A, (lastX2)
    CP E
    JR Z, .next
.emit
    LD A, D
    LD (lastX1), A
    LD A, E
    LD (lastX2), A

    ; WAIT raster line = line - 32.
    LD (HL), COP_WAIT_LO_H80 : INC HL
    LD A, C
    SUB L2_TOP_LINES_D32
    LD (HL), A : INC HL

    ; MOVE $1C - reset all clip indexes, then X1 and X2 for Layer 2, sprites and tilemap.
    LD (HL), _GL_REG_CLIP_CTR_H1C : INC HL
    LD (HL), CLIP_RESET_ALL : INC HL
    LD (HL), _DC_REG_CLIP_L2_H18 : INC HL
    LD (HL), D : INC HL
    LD (HL), _DC_REG_CLIP_L2_H18 : INC HL
    LD (HL), E : INC HL
    LD (HL), _GL_REG_CLIP_SPR_H19 : INC HL
    LD (HL), D : INC HL
    LD (HL), _GL_REG_CLIP_SPR_H19 : INC HL
    LD (HL), E : INC HL
    LD (HL), _GL_REG_CLIP_TI_H1 : INC HL
    LD (HL), D : INC HL
    LD (HL), _GL_REG_CLIP_TI_H1 : INC HL
    LD (HL), E : INC HL

.next
    ; Next line: C += LINE_STEP, stop after B.
    LD A, B
    SUB C
    CP LINE_STEP_D2
    RET C                                       ; Fewer than LINE_STEP lines left.
    INC C
    INC C
    JP .loop                                    ; Too far for JR, the macros are expanded inline.

;----------------------------------------------------------;
;                     _EmitFullClip                        ;
;----------------------------------------------------------;
; Input:
;  - C:  Clip register (NR $18, $19 or $1B), its index was reset.
;  - D:  X1, E: X2.
;  - HL: Copper list write position.
;  - #clipY1, #clipY2
_EmitFullClip

    LD (HL), C : INC HL
    LD (HL), D : INC HL

    LD (HL), C : INC HL
    LD (HL), E : INC HL

    LD (HL), C : INC HL
    LD A, (clipY1)
    LD (HL), A : INC HL

    LD (HL), C : INC HL
    LD A, (clipY2)
    LD (HL), A : INC HL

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

    LD HL, dmaCopper
    LD B, DMA_COPPER_SIZE
    LD C, _DMA_PORT_H6B
    OTIR

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                       ENDMODULE                          ;
;----------------------------------------------------------;
    ENDMODULE
