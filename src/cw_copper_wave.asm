/*
  Copyright (c) 2027 Maciej Miklas
  Licensed under the Apache License, Version 2.0. See the LICENSE file for details.
*/
;----------------------------------------------------------;
;                    Copper Shock Wave                     ;
;----------------------------------------------------------;
; Two effects, only one runs at a time, and both fade out with #amplitude:
;
; Bands, when Fred gets killed: a ripple starts at the epicenter line and spreads up and down. On a line with vertical
; distance d from the epicenter, the offset is sin(d * 8 - phase) * amplitude, but only once the wave front (#radius) has
; reached that line. Each frame the phase moves the ripple outwards, the front grows, and the amplitude fades to 0. The Copper
; list (#cl) writes the offset into the X offset of Layer 2 (NR $16 + NR $71) and the tilemap (NR $30 + NR $2F) every second
; scanline.
;
; Ring, when the rocket tank or a grenade explodes: a circle grows from the epicenter, like from a stone thrown into water.
; Between the inner and the outer circle, #cl moves the Y offset of Layer 2 (NR $17) and, half as far, of the tilemap (NR $31)
; in the middle of the scanline, and back behind the ring. It is not visible where both are black. Sprites do not move.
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
    DB 32, 2                                    ; SW_TANK_D0:    ring, 16px, 64 frames.
    DB 32, 2                                    ; SW_GRENADE_D1: ring, 16px, 64 frames.
    DB 24, 3                                    ; SW_RIP_D2:     bands, 12px, 72 frames.

RADIUS_SPEED_D6         = 6                     ; Wave front, pixels per frame.
PHASE_SPEED_D12         = 12                    ; Ripple speed, sine table steps per frame.

active                  DB 0                    ; 1 = shock wave runs.
centerLine              DB 0                    ; Epicenter, Layer 2 line (0-255).
radius                  DB 0                    ; Wave front, distance from the epicenter in lines.
phase                   DB 0
amplitude               DB 0
decayFrames             DB 0                    ; Frames per amplitude step.
decayCnt                DB 0

; Ring. The scroll is back to normal at the end of each line, so each line needs its own entries. The Copper RAM has room for a
; ring on every line up to RING_SOLID_D54, a bigger one is drawn on every second line.
RING_START_D12          = 12
RING_SPEED_D2           = 2                     ; Pixels per frame.
RING_WIDTH_D24          = 24
RING_SOLID_D54          = 54
RING_MAX_D96            = 96

ringOn                  DB 0                    ; 1 = ring, 0 = bands.
ringOuter               DB 0                    ; Outer radius.
centerColumn            DW 0                    ; Epicenter, Layer 2 column, only for the ring.

; Circle with radius 256: half width = sqrt(256^2 - i^2), max 255, index i = vertical distance from the center.
circle
    DB 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255
    DB 255, 255, 255, 255, 254, 254, 254, 254, 254, 254, 254, 254, 253, 253, 253, 253, 253, 253, 253, 252, 252, 252, 252, 252
    DB 251, 251, 251, 251, 251, 250, 250, 250, 250, 250, 249, 249, 249, 249, 248, 248, 248, 248, 247, 247, 247, 247, 246, 246
    DB 246, 245, 245, 245, 244, 244, 244, 244, 243, 243, 243, 242, 242, 241, 241, 241, 240, 240, 240, 239, 239, 239, 238, 238
    DB 237, 237, 236, 236, 236, 235, 235, 234, 234, 233, 233, 233, 232, 232, 231, 231, 230, 230, 229, 229, 228, 228, 227, 227
    DB 226, 226, 225, 225, 224, 223, 223, 222, 222, 221, 221, 220, 219, 219, 218, 218, 217, 216, 216, 215, 214, 214, 213, 212
    DB 212, 211, 210, 210, 209, 208, 207, 207, 206, 205, 204, 204, 203, 202, 201, 201, 200, 199, 198, 197, 197, 196, 195, 194
    DB 193, 192, 191, 191, 190, 189, 188, 187, 186, 185, 184, 183, 182, 181, 180, 179, 178, 177, 176, 175, 174, 173, 172, 170
    DB 169, 168, 167, 166, 165, 163, 162, 161, 160, 159, 157, 156, 155, 153, 152, 151, 149, 148, 146, 145, 143, 142, 140, 139
    DB 137, 136, 134, 133, 131, 129, 127, 126, 124, 122, 120, 118, 116, 114, 112, 110, 108, 106, 104, 102, 99, 97, 94, 92
    DB 89, 86, 83, 81, 77, 74, 71, 67, 63, 59, 55, 50, 45, 39, 32, 23
    ASSERT $ - circle == 256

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
;  - HL: Epicenter, Layer 2 column, not used for SW_RIP_D2.
Start

    LD C, A

    ; The flashlight owns the Copper at night.
    LD A, (nv.visibilityLimit)
    CP nv.VISIBILITY_LIMIT_OFF
    RET NZ

    LD A, B
    LD (centerLine), A
    LD (centerColumn), HL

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
    LD (ringOn), A

    ; Tank and grenade: ring.
    LD A, C
    CP SW_RIP_D2
    JR Z, .noRing
    LD A, 1
    LD (ringOn), A
    LD A, RING_START_D12
    LD (ringOuter), A
.noRing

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

    LD A, (ringOuter)
    CP RING_MAX_D96
    JR NC, .ringMax
    ADD A, RING_SPEED_D2
    LD (ringOuter), A
.ringMax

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
