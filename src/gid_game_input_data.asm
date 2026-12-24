/*
  Copyright (c) 2027 Maciej Miklas
  Licensed under the Apache License, Version 2.0. See the LICENSE file for details.
*/
;----------------------------------------------------------;
;                      Fred Data                         ;
;----------------------------------------------------------;
    MODULE gid

; The counter turns off the joystick for a few iterations. Each call #FredMovementInput decrements it by one
; It's used for effects like bumping from the platform's edge or falling.
joyOffCnt           DB 0

; Possible move directions##
MOVE_INACTIVE_D0        = 0                     ; No movement.

MOVE_LEFT_BIT_D0        = 0                     ; Bit 0 - Fred moving left, facing left.
MOVE_LEFT_MASK          = %0000'0001

MOVE_RIGHT_BIT_D1       = 1                     ; Bit 1 - Fred moving right, facing right.
MOVE_RIGHT_MASK         = %0000'0010

MOVE_UP_BIT_D2          = 2                     ; Bit 2 - Fred moving up, facing up.
MOVE_UP_MASK            = %0000'0100

MOVE_DOWN_BIT_D3        = 3                     ; Bit 3 - Fred moving down, facing up.
MOVE_DOWN_MASK          = %0000'1000

MOVE_HOVER_BIT_D4       = 4                     ; Bit 4 - down pressed with classic flight on (#cf.flight): Fred hovers.
MOVE_HOVER_MASK         = %0001'0000

MOVE_MSK_LR             = %0000'0011            ; Left + Right

; This byte holds the direction in which Fred is facing(#MOVE_XXX_MASK). It takes movement bits as arguments but gets updated only when 
; the opposite direction changes. Pressing left will reset the right bit and set left; pressing up will reset the down bit and set up. 
; However, only opposite directions are reset, so for example, when Fred is facing right, and the right button is released, 
; it still looks right; now, when up is pressed, it will look upright, and the right will be reset only when left is pressed. 
; Prolonged inactivity resets #jetDirection to #MOVE_INACTIVE_D0.
jetDirection            DB MOVE_INACTIVE_D0  ; Fred initially hovers, no movement.

; Holds currently pressed direction button. State will be updated right at the beginning of each joystick loop.
joyDirection            DB MOVE_INACTIVE_D0

; Holds #joyDirection from previous loop
joyPrevDirection        DB MOVE_INACTIVE_D0

joyOverheatDelayCnt     DB 0                    ; The delay counter for joystick input and Fred movement speed when jetpack overheats.

breakCnt                DB 0
BREAK_CNT_D3            = 3

; Classic flight (#cf.flight, #gi._Gravity): vertical speed, negative up. Up sets -max, gravity adds #FALL_VEL_ACC_D8 each loop.
fallVel                 DB 0
fallAcc                 DB 0                    ; Fraction of a step, each overflow moves Fred one step.
FALL_VEL_MAX_D63        = 63
FALL_VEL_ACC_D8         = 8

moveDistance            DB 1
MOVE_1PX                = 1
MOVE_2PX                = 2

;----------------------------------------------------------;
;                     ResetKeysState                       ;
;----------------------------------------------------------;
ResetKeysState

    XOR A
    LD (joyOffCnt), A
    LD (jetDirection), A
    LD (joyDirection), A
    LD (joyPrevDirection), A
    LD (joyOverheatDelayCnt), A
    LD (breakCnt), A
    LD (fallVel), A

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                       ENDMODULE                          ;
;----------------------------------------------------------;
    ENDMODULE
