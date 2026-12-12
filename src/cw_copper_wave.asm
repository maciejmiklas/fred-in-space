/*
  Copyright (c) 2027 Maciej Miklas
  Licensed under the Apache License, Version 2.0. See the LICENSE file for details.
*/
;----------------------------------------------------------;
;                    Copper Shock Wave                     ;
;----------------------------------------------------------;
; A ripple runs through the screen when the rocket tank explodes, a grenade explodes, or Fred gets killed. It starts at the
; epicenter line and spreads up and down: on a line with vertical distance d from the epicenter, the offset is
; sin(d * 8 - phase) * amplitude, but only once the wave front (#radius) has reached that line. Each frame the phase moves
; the ripple outwards, the front grows, and the amplitude fades to 0. The Copper list (#cl) writes the offset into the X
; offset of Layer 2 (NR $16 + NR $71) and the tilemap (NR $30 + NR $2F) every second scanline.
;
; #cl owns the Copper and calls this module once per frame (#EndIfFaded, #PrepareFrame, #LineOffset per line, #Advance).
    MODULE cw
   ; TO USE THIS MODULE: dbs.SetupCode1Bank

; Presets for #Start, index into #presets.
SW_TANK_D0              = 0
SW_GRENADE_D1           = 1
SW_RIP_D2               = 2

; Per preset: start amplitude, frames per amplitude step. The max offset in pixels is about amplitude / 2.
presets
    DB 16, 2                                    ; SW_TANK_D0:    8px, 32 frames.
    DB 20, 2                                    ; SW_GRENADE_D1: 10px, 40 frames.
    DB 24, 3                                    ; SW_RIP_D2:     12px, 72 frames.

RADIUS_SPEED_D6         = 6                     ; Wave front, pixels per frame.
PHASE_SPEED_D12         = 12                    ; Ripple speed, sine table steps per frame.

active                  DB 0                    ; 1 = shock wave runs.
centerLine              DB 0                    ; Epicenter, Layer 2 line (0-255).
radius                  DB 0                    ; Wave front, distance from the epicenter in lines.
phase                   DB 0
amplitude               DB 0
decayFrames             DB 0                    ; Frames per amplitude step.
decayCnt                DB 0

;----------------------------------------------------------;
;----------------------------------------------------------;
;                   PUBLIC FUNCTIONS                       ;
;----------------------------------------------------------;
;----------------------------------------------------------;

;----------------------------------------------------------;
;                         Start                            ;
;----------------------------------------------------------;
; Starts a new shock wave, or restarts the running one. The first list is built by #cl.Build and uploaded by #cl.FrameEnd.
; Input:
;  - A: Preset, SW_xxx.
;  - B: Epicenter, Layer 2 line (0-255).
Start

    LD C, A

    ; The flashlight owns the Copper at night.
    LD A, (nv.visibilityLimit)
    CP nv.VISIBILITY_LIMIT_OFF
    RET NZ

    LD A, B
    LD (centerLine), A

    ; HL = presets + preset * 2.
    LD A, C
    ADD A, A
    LD HL, presets
    ADD HL, A
    LD A, (HL)
    LD (amplitude), A
    INC HL
    LD A, (HL)
    LD (decayFrames), A
    LD (decayCnt), A

    XOR A
    LD (radius), A
    LD (phase), A

    LD A, 1
    LD (active), A

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                          Stop                            ;
;----------------------------------------------------------;
; Ends the shock wave. To stop the Copper as well, call #cl.Stop.
Stop

    XOR A
    LD (active), A

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                       EndIfFaded                         ;
;----------------------------------------------------------;
EndIfFaded

    LD A, (active)
    OR A
    RET Z
    LD A, (amplitude)
    OR A
    RET NZ
    LD (active), A                              ; A is 0.

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                      PrepareFrame                        ;
;----------------------------------------------------------;
; Sets up #LineOffset for the lines of this frame.
; Output:
;  - IXL: Epicenter line.
;  - IXH: Wave front, 0 when the wave does not run, so it covers no line.
PrepareFrame

    LD A, (centerLine)
    LD IXL, A
    LD A, (active)
    OR A
    JR Z, .noWave
    LD A, (radius)
.noWave
    LD IXH, A

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                       LineOffset                         ;
;----------------------------------------------------------;
; Input:
;  - C:   Layer 2 line.
;  - IXL: Epicenter line, set by #PrepareFrame.
;  - IXH: Wave front, set by #PrepareFrame.
; Output:
;  - A: Signed X offset in pixels.
; Uses: DE.
LineOffset

    ; d = |line - center|.
    LD A, C
    SUB IXL
    JR NC, .distOk
    NEG
.distOk

    ; The front has not reached this line yet.
    CP IXH
    JR C, .reached
    XOR A
    RET
.reached

    ; Sine index = d * 8 - phase, wraps at 256.
    ADD A, A
    ADD A, A
    ADD A, A
    LD D, A
    LD A, (phase)
    LD E, A
    LD A, D
    SUB E

    LD DE, cl.sinTable
    ADD DE, A
    LD A, (DE)

    ; Offset = sin * amplitude / 256, the sign is kept separately because MUL is unsigned.
    OR A
    JP M, .negative

    LD D, A
    LD A, (amplitude)
    LD E, A
    MUL D, E
    LD A, D
    RET

.negative
    NEG
    LD D, A
    LD A, (amplitude)
    LD E, A
    MUL D, E
    LD A, D
    NEG

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                         Advance                          ;
;----------------------------------------------------------;
; Moves the wave on by one frame.
Advance

    LD A, (active)
    OR A
    RET Z

    ; Move the ripple outwards.
    LD A, (phase)
    ADD A, PHASE_SPEED_D12
    LD (phase), A

    ; Grow the front, max 255.
    LD A, (radius)
    ADD A, RADIUS_SPEED_D6
    JR NC, .radiusOk
    LD A, 255
.radiusOk
    LD (radius), A

    ; Fade out.
    LD HL, decayCnt
    DEC (HL)
    RET NZ
    LD A, (decayFrames)
    LD (HL), A
    LD HL, amplitude
    DEC (HL)

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                       ENDMODULE                          ;
;----------------------------------------------------------;
    ENDMODULE
