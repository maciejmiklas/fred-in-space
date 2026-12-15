/*
  Copyright (c) 2027 Maciej Miklas
  Licensed under the Apache License, Version 2.0. See the LICENSE file for details.
*/
;----------------------------------------------------------;
;                Background Image Effects                  ;
;----------------------------------------------------------;
    MODULE bg

bgOffset                DB 0                    ; Offset of the background image.
GB_OFFSET_D6            = _GND_THICK_D8-2

GB_MOVE_SLOW_D2         = 2                     ; Slows down background movement (when Fred moves).

;----------------------------------------------------------;
;              UpdateBackgroundOnFredMove                  ;
;----------------------------------------------------------;
; The background starts at the bottom of the screen with offset 8. That is the height of the ground. The background should begin where
; the ground ends (2 pixels overlap). From the bottom of the screen, there is ground, 8 pixels high, and the background follows after it.
; When Fred moves upwards, the background should move down and hide behind the ground. For that, we are decreasing the background offset.
; It starts with 8 (Fred stands on the ground), counts down to 0, then rolls over to 255, and counts towards 0.
UpdateBackgroundOnFredMove

    ; Parallax switched off in SETUP: the background stays as with Fred on the ground (offset 0), also after a respawn
    ; or a new level.
    LD A, (cf.parallax)
    OR A
    JP Z, _MoveBackground                       ; A = 0.

    ; Divide the Fred's position by GB_MOVE_SLOW_D2 to slow down the movement of the background.
    LD A, (jpo.jetY)
    LD C, A
    LD D, GB_MOVE_SLOW_D2
    CALL ut.CdivD
    LD B, C                                     ; B contains #jetY/GB_MOVE_SLOW_D2.

    ; Take Jemtan's ground position and subtract it from its current position (half of it). If Fred is on the ground, it should be 0.
    LD A, _GSC_JET_GND_D217/GB_MOVE_SLOW_D2
    SUB B                                       ; A contains _GSC_JET_GND_D217 - #jetY. It's 0 when Fred stands on the ground.
    LD B, A
    LD (bgOffset), A

    CALL _MoveBackground

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;             UpdateBackgroundOnRocketMove                 ;
;----------------------------------------------------------;
UpdateBackgroundOnRocketMove

    LD A, (bgOffset)
    CP _SC_RESY1_D255                           ; Keep increasing until we reach 255, the whole image is hidden afterward.
    RET Z

    INC A
    LD (bgOffset), A

    CALL _MoveBackground
    
    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                  HideBackgroundBars                      ;
;----------------------------------------------------------;
; Hide the bottom/top stripe of 8 pixels.
HideBackgroundBars

    CALL _GetGroundImageLine
    LD C, A
    LD B, 8

.loop
    INC C
    PUSH BC
    LD A, C
    CALL bm.HideImageLine
    POP BC
    DJNZ .loop

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;              HideBackgroundBehindHorizon                 ;
;----------------------------------------------------------;
; Hide picture line going behind the horizon
HideBackgroundBehindHorizon

    CALL _GetGroundImageLine

    ; Do not remove the line if the Fred is on the ground (offset is 255).
    CP _BM_YRES_D255
    RET Z

    INC A                                       ; Move image one pixel down (TODO why is that necessary?).
    CALL bm.HideImageLine

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;              ShowBackgroundAboveHorizon                  ;
;----------------------------------------------------------;
; Copy lower background image line from original picture.
ShowBackgroundAboveHorizon

    CALL _GetGroundImageLine

    ; Do not remove the line if the Fred is on the ground (offset is 255).
    CP _BM_YRES_D255
    RET Z

    INC A                                       ; Move image one pixel down (TODO why is that necessary?).
    CALL bm.ReplaceImageLine

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                  MoveBackgroundBack                      ;
;----------------------------------------------------------;
MoveBackgroundBack

    LD A, (bgOffset)
    OR A                                        ; Same as CP 0, but faster.
    RET Z

    CALL ShowBackgroundAboveHorizon

    DECA bgOffset

    CALL _MoveBackground

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;----------------------------------------------------------;
;                   PRIVATE FUNCTIONS                      ;
;----------------------------------------------------------;
;----------------------------------------------------------;

;----------------------------------------------------------;
;                    _MoveBackground                       ;
;----------------------------------------------------------;
_MoveBackground

    LD (bgOffset), A
    LD B, A
    LD A, GB_OFFSET_D6
    SUB B                                       ; B contains background offset (current #bgOffset).
    NEXTREG _DC_REG_L2_OFFSET_Y_H17, A

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                  _GetGroundImageLine                     ;
;----------------------------------------------------------;
; Return:
;  - A: returns the line number of the background image at ground level based on the horizontal image movement given by #bgOffset
_GetGroundImageLine

    ; Calculate the line number that needs to be replaced. It's the line going behind the horizon. It's always the bottom line of the image.
    LD A, (bgOffset)
    LD B, A
    LD A, _BM_YRES_D255
    SUB B                                       ; Move A by B (background offset).

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                       ENDMODULE                          ;
;----------------------------------------------------------;
    ENDMODULE   
