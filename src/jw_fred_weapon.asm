/*
  Copyright (c) 2027 Maciej Miklas
  Licensed under the Apache License, Version 2.0. See the LICENSE file for details.
*/
;----------------------------------------------------------;
;                      Fred Weapon                       ;
;----------------------------------------------------------;
    MODULE jw


; Adjustment to place the first laser beam next to Fred so that it looks like it has been fired from the laser gun.
FIRE_ADJUST_X_D7        = 4
FIRE_ADJUST_Y_D4        = 4
FIRE_THICKNESS_D10      = 10

; The counter is incremented with each animation frame and reset when the fire is pressed. Fire can only be pressed when the counter .
; reaches #JM_FIRE_DELAY
JM_FIRE_DELAY_MAX_D15   = 16
JM_FIRE_DELAY_MIN_D5    = 5
JM_FIRE_SPEED_UP_D3     = 5
fireDelayCnt            DB 0
fireDelay               DB JM_FIRE_DELAY_MAX_D15

STATE_SHOT_DIR_BIT      = 5                     ; Bit for #SPR.STATE, 1 - shot moves right, 0 - shot moves left.

fireFxDelayCnt          DB 0
fireFxDelay             DB FIRE_FX_DELAY_INIT_D2
FIRE_FX_DELAY_INIT_D2   = 2
FIRE_FX_DELAY_SND2_D5   = 5                     ; When delay reaches this value play #af.FX_FIRE2.

fireFxOn                DB 0
FIRE_FX_ON_D1            = 1
FIRE_FX_OFF_D0           = 0

RANGE_D25               = 25                    ; Each shoot moves 6 pixels per loop, distance 10 = 60 pixels.
RANGE_HARD_D20          = 20

;----------------------------------------------------------;
;----------------------------------------------------------;
;                        MACROS                            ;
;----------------------------------------------------------;
;----------------------------------------------------------;

;----------------------------------------------------------;
;                     _FireDelayDown                       ;
;----------------------------------------------------------;
    MACRO _FireDelayDown

    LD A, (fireDelay)
    CP JM_FIRE_DELAY_MIN_D5
    JR Z, .end

    DEC A
    LD (fireDelay), A

.end
    ENDM                                        ; ## END of the macro ##

;----------------------------------------------------------;
;                        _WeaponFx                         ;
;----------------------------------------------------------;
    MACRO _WeaponFx

    ; Do to play FX it it's off.
    LD A, (fireFxOn)
    OR A                                        ; Same as: CP FIRE_FX_OFF_D0
    JR Z, .end

    ; Play FX every few game loops.
    LD A, (fireFxDelayCnt)
    OR A                                        ; Same as CP 0, but faster.
    JR NZ, .decFireFxCnt

    ; The delay counter is done, reset it, and play FX.
    LD A, (fireFxDelay)
    LD (fireFxDelayCnt), A

    ; Start playing different FX when the weapon fires at max speed.
    CP FIRE_FX_DELAY_SND2_D5
    JR NC, .newSound
    LD A, af.FX_FIRE1
    JR .afterNewSound
.newSound
    LD A, af.FX_FIRE2
.afterNewSound

    dbs.SetupAyFxsBank
    CALL af.AfxPlay

    JR .afterFireFx
.decFireFxCnt
    DEC A
    LD (fireFxDelayCnt), A
.afterFireFx

.end
    ENDM                                        ; ## END of the macro ##

;----------------------------------------------------------;
;----------------------------------------------------------;
;                   PUBLIC FUNCTIONS                       ;
;----------------------------------------------------------;
;----------------------------------------------------------;

;----------------------------------------------------------;
;                       FlipFireFx                         ;
;----------------------------------------------------------;
FlipFireFx

    LD A, (fireFxOn)
    XOR 1
    LD (fireFxOn), A

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                       ResetWeapon                        ;
;----------------------------------------------------------;
ResetWeapon

    XOR A
    LD (fireFxDelayCnt), A
    LD (fireDelayCnt), A

    LD A, JM_FIRE_DELAY_MAX_D15
    LD (fireDelay), A

    LD A, FIRE_FX_DELAY_INIT_D2
    LD (fireFxDelay), A

    LD A, (jt.difLevel)
    CP jt.DIF_EASY_D1
    CALL Z, FireSpeedUp
    
    LD A, (jt.difLevel)
    CP jt.DIF_EASY_D1
    CALL Z, FireSpeedUp

    LD A, (jt.difLevel)
    CP jt.DIF_HARD_D3
    CALL Z, FireSpeedUp

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                      FireSpeedUp                         ;
;----------------------------------------------------------;
FireSpeedUp

    ; Do not speed up the fire (by decreasing the delay) if it's already at max firing speed.
    LD A, (fireDelay)
    CP JM_FIRE_DELAY_MIN_D5
    RET Z

    LD A, JM_FIRE_SPEED_UP_D3
    LD B, A
.loop
    _FireDelayDown
    DJNZ .loop

    XOR A
    LD (fireDelayCnt), A

    ; ##########################################
    ; Slow down FX, yes slow down! Fire speed increases quickly, buy sound should not be that fast (it's anoying).
    LD A, (fireFxDelay)
    INC A
    LD (fireFxDelay), A

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                      AnyShotAlive                        ;
;----------------------------------------------------------;
; Checks whether at least one shot is flying (visible and active), so the collision checks can be skipped when Fred does not shoot.
; Return:
;  - YES: Z is reset (JP Z), at least one shot is alive.
;  - NO:  Z is set (JP NZ), no shot is alive.
; Modifies: A, B, DE, HL
AnyShotAlive

    dbs.SetupArrays2Bank

    LD HL, db2.shots + SPR.STATE
    LD DE, SPR
    LD B, db2.SHOTS_SIZE
.loop
    LD A, (HL)
    AND sp.SPRITE_ST_ALIVE
    CP sp.SPRITE_ST_ALIVE
    RET Z                                       ; Return YES, this shot is alive.
    ADD HL, DE
    DJNZ .loop

    _NO

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                     CheckHitEnemies                      ;
;----------------------------------------------------------;
; Checks all active enemies given by IX for collision with leaser beam
; Input
;  - IX: pointer to #SPR, the enemies
;  - A:  number of enemies in IX
; Modifies: ALL
CheckHitEnemies

    OR A                                        ; Same as CP 0, but faster.
    RET Z

    LD B, A
.loop                                           ; Loop over every enemy.
    PUSH BC                                     ; Preserve B for loop counter.

    sp.CheckSpriteHiddenOrDaying 
    JR Z, .continue                             ; Jump if enemy is hidden or exploding.

    ; Enemy is visible, check collision with leaser beam.
    LD DE, (IX + SPR.X)                      ; X of the enemy.
    LD C, (IX + SPR.Y)                       ; Y of the enemy.

    PUSH IX
    CALL ShotsCollision
    POP IX
    JR NZ, .continue                            ; Jump if there is no hit.

    ; We have hit!
    CALL gc.EnemyHit

.continue
    ; Move HL to the beginning of the next enemy.
    LD DE, SPR
    ADD IX, DE

    POP BC
    DJNZ .loop                                  ; Jump if B > 0.

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                        HideShots                         ;
;----------------------------------------------------------;
HideShots
    dbs.SetupArrays2Bank

    XOR A
    LD (fireDelayCnt), A
    dbs.SetupArrays2Bank

    ; Loop ever all #shots skipping hidden shots.
    LD IX, db2.shots                            ; IX points to the shot.
    LD B, db2.SHOTS_SIZE 
.shotsLoop

    sp.SetSpriteId
    sp.HideSpriteReg
    CALL sp.ResetSprite

    ; ##########################################
    ; Move IX to the beginning of the next #shotsXX.
    LD DE, SPR
    ADD IX, DE
    DJNZ .shotsLoop                             ; Jump if B > 0 (loop starts with B = #SPR).

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                       ShotsCollision                     ;
;----------------------------------------------------------;
; The method checks whether any active laser beam has hit the sprite given by X/Y.
; Input:
; - DE: X of the sprite.
; - C:  Y of the sprite.
; Return:
;  - YES (hit): Z is reset (JP Z).
;  - NO (miss):  Z is set (JP NZ).
ShotsCollision

    ; Loop ever all #shots skipping hidden shots
    dbs.SetupArrays2Bank

    LD IX, db2.shots                            ; IX points to the shot
    LD B, db2.SHOTS_SIZE
.shotsLoop
    PUSH BC, DE
    LD A, (IX + SPR.STATE)

    ; Skip hidden laser shoots for collision detection.
    BIT sp.SPRITE_ST_VISIBLE_BIT, A
    JR Z, .continueShotsLoop

    ; Skip inactive laser shoots for collision detection.
    BIT sp.SPRITE_ST_ACTIVE_BIT, A
    JR Z, .continueShotsLoop

    ; Compare X coordinate of the sprite and the shot, HL holds X of the sprite.
    LD HL, (IX + SPR.X)                         ; X of the shot.
    
    ; Subtracts DE from HL and check whether the result is less than or equal to A.
    SBC DE, HL
    CALL ut.AbsDE

    ; We will compare E with FIRE_THICKNESS_D10 but first ensure that D is 0. Otherwise, the following can happen: DE = 300, HL = 30.
    ; The distance is 270. However, 270 occupies two bytes: D=1, E=14. If we compare only E and ignore that D is 1, we will have a hit!
    XOR A                                       ; Set A to 0
    CP D
    JR NZ, .continueShotsLoop

    LD A, FIRE_THICKNESS_D10
    CP E                                        ; SUB result is < 256, we can ignore H.
    JR C, .continueShotsLoop                    ; Jump if A(#FIRE_THICKNESS_D10) < L.
    
    ; We are here because the shot is horizontal with the enemy, now check the vertical match.
    LD A, (IX + SPR.Y)                          ; A holds Y from the shot.

    ; Subtracts C from A and check whether the result is less than or equal to #FIRE_THICKNESS_D10.
    SUB C
    CALL ut.AbsA
    LD D, A
    LD A, FIRE_THICKNESS_D10
    CP D
    JR C, .continueShotsLoop                    ; Jump if A(#FIRE_THICKNESS_D10) < D

    ; We have hit! Hide shot and return.
    CALL sp.HideSprite

    _YES
    POP DE, BC
    RET

.continueShotsLoop
    ; Move IX to the beginning of the next #shotsXX.
    LD DE, SPR
    ADD IX, DE

    POP DE, BC
    DJNZ .shotsLoop                             ; Jump if B > 0 (loop starts with B = #SPR)

    ; There was no hit.
    _NO

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                       MoveShots                          ;
;----------------------------------------------------------;
MoveShots

    ; Loop ever all shots# skipping hidden sprites.
    dbs.SetupArrays2Bank

    LD IX, db2.shots
    LD B, db2.SHOTS_SIZE

.shootsLoop
    PUSH BC                                     ; Preserve B for loop counter.

    ; Skip hidden shoots.
    BIT sp.SPRITE_ST_VISIBLE_BIT, (IX + SPR.STATE)
    JR Z, .continue 

    ; Skip shot that is not active - it has hit something already, and it's exploding.
    BIT sp.SPRITE_ST_ACTIVE_BIT, (IX + SPR.STATE)
    JR Z, .continue

    ; The shot is visible, but has it reached its range?
    LD A, (IX + SPR.EXT_DATA_POINTER)
    DEC A

    CP 0
    JR NZ, .afterRangeCheck
    CALL sp.HideSprite
    JR .continue
.afterRangeCheck
    LD (IX + SPR.EXT_DATA_POINTER), A

    ; Shot is visible, move it and update postion.
    sp.SetSpriteId
    
    LD A, sp.MVX_IN_D_6PX_ROL

    ; Setup move direction for shot.
    BIT STATE_SHOT_DIR_BIT, (IX + SPR.STATE)
    JR Z, .shotDirLeft

    ; Shot moves right.
    SET sp.MVX_IN_D_TOD_DIR_BIT, A
    JR .afterShotDir
.shotDirLeft
    ; Shot moves left.
    RES sp.MVX_IN_D_TOD_DIR_BIT, A
.afterShotDir

    CALL sp.MoveX
    CALL sp.UpdateSpritePosition

    ; Check the collision with the platform.
    CALL pl.CheckPlatformWeaponHit
    JR NZ, .afterPlatformHit
    PUSH IX
    CALL sp.HideSprite

    ; Do to play FX it it's off.
    LD A, (fireFxOn)
    OR A                                        ; Same as: CP FIRE_FX_OFF_D0
    JR Z, .afterPlatformWeaponHit
    CALL gc.PlatformWeaponHit
.afterPlatformWeaponHit
    POP IX
.afterPlatformHit

.continue
    ; Move IX to the beginning of the next #shotsXX.
    LD DE, SPR
    ADD IX, DE
    POP BC
    DJNZ .shootsLoop                            ; Jump if B > 0 (loop starts with B = #SPR).

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                     FireDelayCounter                     ;
;----------------------------------------------------------;
FireDelayCounter

    ; Increment shot counter
    LD A, (fireDelay)
    LD B, A
    LD A, (fireDelayCnt)
    CP B
    RET Z                                       ; Do increment the delay counter when it has reached the required value.

    INC A
    LD (fireDelayCnt), A
     
    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                       AnimateShots                       ;
;----------------------------------------------------------;
AnimateShots

    dbs.SetupArrays2Bank

    LD IX, db2.shots
    LD A, db2.SHOTS_SIZE
    CALL sp.AnimateSprites

    RET                                         ; ## END of the function ##


;----------------------------------------------------------;
;                       FireReleased                       ;
;----------------------------------------------------------;
FireReleased

    ; Reset Fire-Fx delay, so that FX plays immediately after the fire has been pressed again.
    XOR A
    LD (fireFxDelayCnt), A

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                       FirePress                          ;
;----------------------------------------------------------;
FirePress

    dbs.SetupArrays2Bank
    
    ; Check delay to limit fire speed
    LD A, (fireDelay)
    LD B, A
    LD A, (fireDelayCnt)
    CP B
    RET NZ                                      ; Return if the delay counter did not reach the defined value.

    ; We can fire, reset counter
    XOR A                                       ; Set A to 0.
    LD (fireDelayCnt), A

    ; Find the first inactive (sprite hidden) shot
    dbs.SetupArrays2Bank

    LD IX, db2.shots
    LD DE, SPR
    LD B, db2.SHOTS_SIZE
.findLoop

    ; Check whether the current #shotsX is not visible and can be reused.
    BIT sp.SPRITE_ST_VISIBLE_BIT, (IX + SPR.STATE)
    JR Z, .afterFound                           ; Jump if visibility is not set -> hidden, can be reused.

    ; Move HL to the beginning of the next #shotsX (see "LD DE, SPR" above).
    ADD IX, DE
    DJNZ .findLoop                              ; Jump if B > 0 (starts with B = #SPR).
    RET                                         ; Loop has ended without finding free #shotsX.

.afterFound
    ; We are here because free #shotsX has been found, and IX points to it.

    ; Set range counter.
    LD A, (jt.difLevel)
    CP jt.DIF_HARD_D3
    JR NZ, .notHard
    LD (IX + SPR.EXT_DATA_POINTER), RANGE_HARD_D20
    JR .afterNorm
.notHard
    LD (IX + SPR.EXT_DATA_POINTER), RANGE_D25
.afterNorm

    ; Is Fred moving left or right?
    LD A, (gid.jetDirection)
    BIT gid.MOVE_LEFT_BIT_D0, A
    JR NZ, .movingLeft                          ; Jump if Fred is moving left.

    XOR A                                       ; A will hold SPR.STATE.

    ; Fred is moving right, shot will move right also.
    SET STATE_SHOT_DIR_BIT, A                   ; Store shot direction in state.

    ; Set X coordinate for laser beam
    LD HL, (jpo.jetX)
    ADD HL, FIRE_ADJUST_X_D7
    LD (IX + SPR.X), HL
    JR .afterMoving
.movingLeft

    XOR A                                       ; A will hold SPR.STATE.
    ; Fred is moving left
    RES STATE_SHOT_DIR_BIT, A                   ; Store shot direction in state.

    ; Set X coordinate for laser beam
    LD HL, (jpo.jetX)
    ADD HL, -FIRE_ADJUST_X_D7

    PUSH AF                                     ; Keep A for #SetStateVisible below.

    ; When Fred is close to the left screen edge, subtracting FIRE_ADJUST_X_D7 causes overflow, because X is close to 0.
    LD A, H
    CP $FF
    JR NZ, .hlNotNegative
    LD HL, 0
.hlNotNegative
    POP AF
    LD (IX + SPR.X), HL

.afterMoving

    CALL sp.SetStateVisible                     ; It will show sprite and store state from A.

    ; Set Y coordinate for laser beam
    LD A, (jpo.jetY)
    ADD A, FIRE_ADJUST_Y_D4
    LD (IX + SPR.Y), A

    ; Setup laser beam pattern, IX already points to the right memory address.
    sp.SetSpriteId
    CALL sp.ShowSprite

    ; Call callback
    _WeaponFx

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                       ENDMODULE                          ;
;----------------------------------------------------------;
    ENDMODULE