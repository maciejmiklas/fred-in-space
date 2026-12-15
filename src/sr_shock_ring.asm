/*
  Copyright (c) 2027 Maciej Miklas
  Licensed under the Apache License, Version 2.0. See the LICENSE file for details.
*/
;----------------------------------------------------------;
;                        Shock Ring                        ;
;----------------------------------------------------------;
; A ring of sparks that starts in the center of an explosion (rocket tank, grenade) and grows until it fades out. It runs
; together with the shock wave (#cw), which shakes the picture. The sparks are hardware sprites with the patterns of the
; enemy explosion, they only decorate: no collision detection.
    MODULE sr
   ; TO USE THIS MODULE: dbs.SetupCode1Bank

SPARKS_D32              = 32
ANGLE_STEP_D8           = 256 / SPARKS_D32
SPRITE_ID1_D40          = 40                    ; First block of free sprite IDs: 40-59.
SPRITE_ID1_LAST_D59     = 59
SPRITE_ID2_D68          = 68                    ; Second block: 68-79.
    ASSERT (SPRITE_ID1_LAST_D59 - SPRITE_ID1_D40 + 1) + (79 - SPRITE_ID2_D68 + 1) == SPARKS_D32

RADIUS_START_D8         = 8
RADIUS_SPEED_D4         = 4                     ; Pixels per frame.
PATTERN_FIRST_D30       = 30                    ; Explosion patterns 30-33, from fireball to faint sparks.
TOP_LINE_D24            = 24                    ; No sparks over the game bar.
RIGHT_D320              = 320
HALF_SPRITE_D8          = 8

; Max radius per #cw preset: SW_TANK_D0, SW_GRENADE_D1.
maxRadius               DB 120, 180

active                  DB 0                    ; 1 = ring runs.
centerX                 DW 0                    ; Center minus half a sprite, so it can be added to the offset directly.
centerY                 DB 0
radius                  DB 0
radiusMax               DB 0
pattern                 DB 0
angle                   DB 0

;----------------------------------------------------------;
;----------------------------------------------------------;
;                   PUBLIC FUNCTIONS                       ;
;----------------------------------------------------------;
;----------------------------------------------------------;

;----------------------------------------------------------;
;                         Start                            ;
;----------------------------------------------------------;
; Starts a new ring, or restarts the running one.
; Input:
;  - A:  Preset, cw.SW_TANK_D0 or cw.SW_GRENADE_D1.
;  - B:  Center, line (8-255).
;  - HL: Center, column (8-327).
Start

    LD C, A

    ; No ring in the flashlight, same as the shock wave.
    LD A, (nv.visibilityLimit)
    CP nv.VISIBILITY_LIMIT_OFF
    RET NZ

    LD DE, HALF_SPRITE_D8
    OR A
    SBC HL, DE
    LD (centerX), HL
    LD A, B
    SUB HALF_SPRITE_D8
    LD (centerY), A

    LD HL, maxRadius
    LD A, C
    ADD HL, A
    LD A, (HL)
    LD (radiusMax), A
    LD A, RADIUS_START_D8
    LD (radius), A
    LD A, 1
    LD (active), A

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                         Update                           ;
;----------------------------------------------------------;
; Moves the ring on by one frame, called once per pass of the main loop.
Update

    LD A, (active)
    OR A
    RET Z

    ; Stand still while the game is paused, and stop when it leaves the level.
    LD A, (ms.mainState)
    CP ms.MS_PAUSE_D30
    RET Z
    CP ms.MS_GAME_PAUSE_D2
    RET Z
    CP ms.MS_GAME_ACTIVE_D1
    JP NZ, _Stop

    ; The flashlight has switched on.
    LD A, (nv.visibilityLimit)
    CP nv.VISIBILITY_LIMIT_OFF
    JP NZ, _Stop

    LD A, (radius)
    LD HL, radiusMax
    CP (HL)
    JP NC, _Stop

    ; Pattern = first + radius * 4 / radiusMax: the sparks fade while the ring grows.
    LD B, (HL)
    LD C, PATTERN_FIRST_D30
    LD L, A
    LD H, 0
    ADD HL, HL
    ADD HL, HL
    LD D, 0
    LD E, B
.patternLoop
    OR A
    SBC HL, DE
    JR C, .patternOk
    INC C
    JR .patternLoop
.patternOk
    LD A, C
    LD (pattern), A

    ; ##########################################
    XOR A
    LD (angle), A
    LD B, SPARKS_D32
    LD C, SPRITE_ID1_D40                        ; C = sprite ID.
.sparkLoop
    LD A, C
    NEXTREG _SPR_REG_NR_H34, A

    ; Y = center + radius * sin.
    LD A, (angle)
    CALL _Offset                                ; DE = signed offset.
    LD HL, (centerY)
    LD H, 0
    ADD HL, DE
    LD A, H
    OR A
    JR NZ, .hide                                ; Above or below the screen.
    LD A, L
    CP TOP_LINE_D24
    JR C, .hide
    NEXTREG _SPR_REG_Y_H36, A

    ; X = center + radius * cos.
    LD A, (angle)
    ADD A, 64
    CALL _Offset
    LD HL, (centerX)
    ADD HL, DE
    BIT 7, H
    JR NZ, .hide                                ; Left of the screen.
    LD DE, RIGHT_D320
    OR A
    SBC HL, DE
    JR NC, .hide                                ; Right of the screen.
    ADD HL, DE
    LD A, L
    NEXTREG _SPR_REG_X_H35, A
    LD A, H                                     ; Bit 8 of X, no mirror, no rotation, palette offset 0.
    NEXTREG _SPR_REG_ATR2_H37, A

    LD A, (pattern)
    sp.ShowSpriteReg
    JR .next
.hide
    sp.HideSpriteReg
.next
    LD A, (angle)
    ADD A, ANGLE_STEP_D8
    LD (angle), A
    CALL _NextSprite
    DJNZ .sparkLoop

    ; ##########################################
    LD A, (radius)
    ADD A, RADIUS_SPEED_D4
    LD (radius), A

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;----------------------------------------------------------;
;                   PRIVATE FUNCTIONS                      ;
;----------------------------------------------------------;
;----------------------------------------------------------;

;----------------------------------------------------------;
;                          _Stop                           ;
;----------------------------------------------------------;
_Stop

    XOR A
    LD (active), A

    LD B, SPARKS_D32
    LD C, SPRITE_ID1_D40
.loop
    LD A, C
    NEXTREG _SPR_REG_NR_H34, A
    sp.HideSpriteReg
    CALL _NextSprite
    DJNZ .loop

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                       _NextSprite                        ;
;----------------------------------------------------------;
; Input/Output:
;  - C: Sprite ID.
; Uses: A.
_NextSprite

    INC C
    LD A, C
    CP SPRITE_ID1_LAST_D59 + 1
    RET NZ
    LD C, SPRITE_ID2_D68

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                        _Offset                           ;
;----------------------------------------------------------;
; Input:
;  - A: Angle, 256 = full circle.
; Output:
;  - DE: radius * sin(angle), signed.
; Uses: A, HL.
_Offset

    LD HL, cl.sinTable
    ADD HL, A
    LD D, (HL)
    LD A, (radius)
    LD E, A
    BIT 7, D
    JR NZ, .negative

    ; DE * 2 / 256, sine 127 is 1.
    MUL D, E
    EX DE, HL
    ADD HL, HL
    LD E, H
    LD D, 0
    RET

.negative
    LD A, D
    NEG
    LD D, A
    MUL D, E
    EX DE, HL
    ADD HL, HL
    LD A, H
    OR A
    LD E, A
    LD D, A
    RET Z                                       ; -0.
    NEG
    LD E, A
    LD D, $FF

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                       ENDMODULE                          ;
;----------------------------------------------------------;
    ENDMODULE
