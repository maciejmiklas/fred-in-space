/*
  Copyright (c) 2027 Maciej Miklas
  Licensed under the Apache License, Version 2.0. See the LICENSE file for details.
*/
;----------------------------------------------------------;
;                     Common Sprite API                    ;
;----------------------------------------------------------;
    MODULE sp

;----------------------------------------------------------;
;                   Reserved Sprite IDs                    ;
;----------------------------------------------------------;
; Fred:                 00-09
; Fred's Weapon:        10-19
; Single Enemy:         20-39
; Free:                 40-59, 68-79
; Enemy Formation:      60-67
; Rocket:               80-89
; Pickups:              90
; Fred's Weapon:        91-95
; Fuel thief:           96-97
; Following Enemy:      98-113

SPR_BYT_D16384          = 16384
SP_ADDR_HC000           = _RAM_SLOT6_STA_HC000 ; RAM start address for sprites.

; When a weapon hits something, the sprite first gets status #SPRITE_ST_ACTIVE_BIT. After it stops exploding, it becomes status #SPRITE_ST_VISIBLE_BIT.

; Active flag, 1 - sprite is alive/active, 0 - sprite is dying (not active), disabled for collision detection, but could visible (exploding).
SPRITE_ST_ACTIVE_BIT    = 1
SPRITE_ST_ACTIVE        = %00000010

; Visible flag, 1 = visible (enabled for collision detection only if active bit is set), 0 = hidden (can be reused).
SPRITE_ST_VISIBLE_BIT   = 0
SPRITE_ST_VISIBLE       = %00000001

SPRITE_ST_ALIVE         = %00000011             ; Active and visible.

; 1 - X mirror sprite, 0 - do not mirror sprite. This bit corresponds to _SPR_REG_ATR2_H37.
SPRITE_ST_MIRROR_X_BIT  = 3

COLISION_DEL_D15        = 15

;----------------------------------------------------------;
;                         Sprite DB                        ;
;----------------------------------------------------------;
    STRUCT SPR_REC
ID                      DB                      ; Entry ID for lookup via CPIR.
OFF_NX                  DB                      ; ID of the following animation DB record. We subtract from this ID the 100 so that CPIR does not find OFF_NX but ID.
SIZE                    DB                      ; Amount of frames/sprite patterns in this record.
    ENDS

; DB IDs
SDB_EXPLODE             = 201                   ; Explosion
SDB_FIRE                = 202                   ; Fire
SDB_ENEMY1              = 203                   ; Enemy 1
SDB_ENEMY1A             = 204                   ; Enemy 1
SDB_ENEMY2              = 205                   ; Enemy 2
SDB_ENEMY3              = 206                   ; Enemy 3
SDB_FUEL_THIEF          = 207                   ; Fuel thief
SDB_BOUNCE_SIDE         = 208                   ; Play bounce animation by side hit and go back to #SDB_ENEMY1.
SDB_BOUNCE_TOP          = 209                   ; Play bounce animation by top/bottom hit and go back to #SDB_ENEMY1.
SDB_BOUNCE_SIDEA        = 210                   ; Play bounce animation by side hit and go back to #SDB_ENEMY1A.
SDB_BOUNCE_TOPA         = 211                   ; Play bounce animation by top/bottom hit and go back to #SDB_ENEMY1A.

SDB_HIDE                = 255                   ; Hides Sprite.
SDB_SUB                 = 100                   ; 100 for OFF_NX that CPIR finds ID and not OFF_NX (see record doc below, look for: OFF_NX).

SDB_SEARCH_LIMIT_D200   = 200

; The animation system is based on a state machine. Each state is represented by a single DB record (#SPR_REC). 
; A single record has an ID that can be used to find it. It has a sequence of sprite patterns that will be played, 
; and once this sequence is done, it contains the offset to the following command (#OFF_NX). It could be an ID for the following DB record 
; containing another animation or a command like #SDB_HIDE that will hide the sprite.
srSpriteDB
    SPR_REC {SDB_EXPLODE, SDB_HIDE-SDB_SUB, 04}
            DB 30, 31, 32, 33
    SPR_REC {SDB_FIRE,SDB_FIRE-SDB_SUB, 02}
            DB 54, 55
    SPR_REC {SDB_ENEMY1, SDB_ENEMY1-SDB_SUB, 24}
            DB 45,46, 45,46,   45,46,47, 45,46,47,   46,47, 46,47,   45,46,47, 45,46,47,   45,47, 45,47
    SPR_REC {SDB_ENEMY1A, SDB_ENEMY1A-SDB_SUB, 03}
            DB 45, 46, 47
    SPR_REC {SDB_ENEMY2, SDB_ENEMY2-SDB_SUB, 03}
            DB 48, 49, 50
    SPR_REC {SDB_ENEMY3, SDB_ENEMY3-SDB_SUB, 03}
            DB 34, 35, 36
    SPR_REC {SDB_FUEL_THIEF, SDB_FUEL_THIEF-SDB_SUB, 03}
            DB 58, 59, 63
    SPR_REC {SDB_BOUNCE_SIDE, SDB_ENEMY1-SDB_SUB, 7}
            DB 34, 35, 36, 35, 34, 35, 36
    SPR_REC {SDB_BOUNCE_TOP, SDB_ENEMY1-SDB_SUB, 7}
            DB 48, 49, 50, 49, 48, 49, 50
    SPR_REC {SDB_BOUNCE_SIDEA, SDB_ENEMY1A-SDB_SUB, 6}
            DB 34, 35, 36, 34, 35, 36
    SPR_REC {SDB_BOUNCE_TOPA, SDB_ENEMY1A-SDB_SUB, 6}
            DB 48, 49, 50, 48, 49, 50
            
;----------------------------------------------------------;
;             sp.CheckSpriteHiddenOrDaying                 ;
;----------------------------------------------------------;
; Input:
;  - IX: pointer to #SPR.
; Return:
;  - YES: Z is reset (JP Z).
;  - NO:  Z is set (JP NZ).
    MACRO sp.CheckSpriteHiddenOrDaying

    LD A, (IX + SPR.STATE)
    BIT sp.SPRITE_ST_VISIBLE_BIT, A
    JR Z, .end                                  ; Jump if sprite is hidden.

    ; Is sprite exploding right now?
    BIT sp.SPRITE_ST_ACTIVE_BIT, A

.end
    ENDM                                        ; ## END of the macro ##

;----------------------------------------------------------;
;                   sp.ShowSpriteReg                       ;
;----------------------------------------------------------;
; Input:
;  - A: sprite pattern number.
    MACRO sp.ShowSpriteReg

    OR _SPR_ATTR3_SHOW                          ; Store pattern number into Sprite Attribute.
    NEXTREG _SPR_REG_ATR3_H38, A

    ENDM                                        ; ## END of the macro ##

;----------------------------------------------------------;
;                   sp.HideSpriteReg                       ;
;----------------------------------------------------------;
    MACRO sp.HideSpriteReg

    NEXTREG _SPR_REG_ATR3_H38, _SPR_ATTR3_HIDE

    ENDM                                        ; ## END of the macro ##

;----------------------------------------------------------;
;                 sp.ResetCollicionCnt                     ;
;----------------------------------------------------------;
    MACRO sp.ResetCollicionCnt

    LD (IX + SPR.COLLISION_CNT), sp.COLISION_DEL_D15

    ENDM                                        ; ## END of the macro ##


;----------------------------------------------------------;
;                    sp.SetSpriteId                        ;
;----------------------------------------------------------;
; Set the ID of the sprite for the following commands.
; Input:
;  - IX: pointer to #SPR.
; Modifies: A
    MACRO sp.SetSpriteId

    LD A, (IX + SPR.ID)
    NEXTREG _SPR_REG_NR_H34, A                  ; Set the ID of the sprite for the following commands.

    ENDM                                        ; ## END of the macro ##

;----------------------------------------------------------;
;                  CheckAnySpriteVisible                   ;
;----------------------------------------------------------;
; Input:
;  - IX: pointer to #SPR.
;  - B:  number of sprites.
; Return:
;  - YES: Z is reset (JP Z).
;  - NO:  Z is set (JP NZ).
CheckAnySpriteVisible

.sprLoop
    LD A, (IX + SPR.STATE)
    BIT SPRITE_ST_VISIBLE_BIT, A
    JR Z, .continue                             ; Jump if visibility is not set (sprite is hidden).

    ; Sprite is visible!
    _YES
    RET

.continue
    LD DE, IX
    ADD DE, SPR
    LD IX, DE
    DJNZ .sprLoop

    ; All sprites are hidden, otherwise, we would have found one in the loop.
    _NO

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                        ResetSprite                       ;
;----------------------------------------------------------;
; Input:
;  - IX: Pointer to #SPR.
ResetSprite

    XOR A
    LD (IX + SPR.SDB_POINTER), A
    LD (IX + SPR.X), A
    LD (IX + SPR.Y), A
    LD (IX + SPR.STATE), A
    LD (IX + SPR.NEXT), A
    LD (IX + SPR.REMAINING), A

    sp.ResetCollicionCnt

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                      KillOneSprite                       ;
;----------------------------------------------------------;
; Input:
;  - IX: pointer to #SPR
;  - A:  sprites size
KillOneSprite

    OR A                                        ; Same as CP 0, but faster.
    RET Z

    LD B, A
    ; Loop ever all sprites skipping hidden.
.loop

    ; ##########################################
    ; Ignore this enemy if it's hidden/exploding
    LD A, (IX + SPR.STATE)
    AND SPRITE_ST_ALIVE                         ; Reset all bits but hidden/exploding.
    CP SPRITE_ST_ALIVE
    JR NZ, .continue                            ; Jump if this enemy is already dead or exploding.

    ; ##########################################
    CALL SpriteHit
    RET

.continue
    ; ##########################################
    ; Move IX to the beginning of the next #SPR.
    LD DE, SPR
    ADD IX, DE

    ; ##########################################
    DJNZ .loop

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                          SpriteHit                       ;
;----------------------------------------------------------;
; Input
;  - IX: pointer to #SPR.
SpriteHit

    sp.SetSpriteId
    RES SPRITE_ST_ACTIVE_BIT, (IX + SPR.STATE)  ; Sprite is dying; turn off collision detection.

    LD A, SDB_EXPLODE
    CALL LoadSpritePattern                      ; Enemy explodes.
    
    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                     sp.AnimateSprite                     ;
;----------------------------------------------------------;
; Input
;  - IX: pointer to #SPR.
    MACRO sp.AnimateSprite

    BIT sp.SPRITE_ST_VISIBLE_BIT, (IX + SPR.STATE)
    JR Z, .end                                  ; Jump if visibility is not set -> hidden, can be reused.

    ; Sprite is visible.
    sp.SetSpriteId
    CALL sp.UpdateSpritePattern

    ; Move #SPR.SDB_POINTER to the next sprite pattern.
    LD HL, (IX + SPR.SDB_POINTER)
    INC HL
    LD (IX + SPR.SDB_POINTER), HL

.end
    ENDM                                        ; ## END of the macro ##

;----------------------------------------------------------;
;                      AnimateSprites                      ;
;----------------------------------------------------------;
; Input
;  - IX: pointer to #SPR.
;  - A:  number of sprites.
; Modifies: A, BC, HL
AnimateSprites

    OR A                                        ; Same as CP 0, but faster.
    RET Z

    LD B, A
.loop
    PUSH BC                                     ; Preserve B for loop counter.

    sp.AnimateSprite

    ; Move HL to the beginning of the next #shotsX.
    LD DE, SPR
    ADD IX, DE
    POP BC
    DJNZ .loop                                  ; Jump if B > 0

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                  UpdateSpritePosition                    ;
;----------------------------------------------------------;
; Input:
;  - IX: pointer to #SPR
; Modifies: A, BC
UpdateSpritePosition

    ; Move the sprite to the X position, the 9-bit value requires a few tricks.
    LD BC, (IX + SPR.X)

    LD A, C                                     ; Set LSB from BC (X).
    NEXTREG _SPR_REG_X_H35, A

    ; Update the H37
    LD A, B                                     ; Set MSB from BC (X).
    AND _SPR_REG_ATR2_OVERFLOW                  ; Keep only an overflow bit.
    LD B, A                                     ; Backup A to B, as we need A.

    LD A, (IX + SPR.STATE)
    RES _SPR_REG_ATR2_OVER_BIT, A               ; Reset overflow and set it in next command.
    OR B                                        ; Apply B to set MSB from X.
    AND _SPR_REG_ATR2_RES_PAL                   ; Reset bits reserved for palette.

    RES _SPR_REG_ATR2_MIRY_BIT, A               ; Reset rotation bits, as we use those for different things and might be set.
    RES _SPR_REG_ATR2_ROT_BIT, A

    NEXTREG _SPR_REG_ATR2_H37, A

    ; Move the sprite to the Y position.
    LD A, (IX + SPR.Y)
    NEXTREG _SPR_REG_Y_H36, A                   ; Set Y position.

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                     HideAllSprites                       ;
;----------------------------------------------------------;
; Input:
;  - IX: pointer to #SPR.
;  - A:  sprites size.
HideAllSprites

    OR A                                        ; Same as CP 0, but faster.
    RET Z

    LD B, A
.spriteLoop
    PUSH BC
    CALL HideSprite

    ; Move IX to the beginning of the next #SPR.
    LD DE, SPR
    ADD IX, DE

    POP BC
    DJNZ .spriteLoop

    RET                                         ; ## END of the function ## 

;----------------------------------------------------------;
;                       HideSprite                         ;
;----------------------------------------------------------;
; Hide Sprite given by IX.
; Input
;  - IX: pointer to #SPR.
HideSprite

    sp.SetSpriteId

    LD A, (IX + SPR.STATE)
    RES SPRITE_ST_ACTIVE, A
    RES SPRITE_ST_VISIBLE_BIT, A
    LD (IX + SPR.STATE), A

    sp.HideSpriteReg

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                        ShowSprite                        ;
;----------------------------------------------------------;
; Input:
;  - IX: pointer to #SPR.
ShowSprite

    LD A, (IX + SPR.SDB_INIT)
    CALL LoadSpritePattern                      ; Reset pattern.

    CALL UpdateSpritePosition                   ; Set X, Y position for sprite.
    CALL UpdateSpritePattern                    ; Render sprite.

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                     SetStateVisible                      ;
;----------------------------------------------------------;
; Input:
;  - IX: pointer to #SPR.
;  - A:  prepared state.
; Modifies: A
SetStateVisible

    SET SPRITE_ST_VISIBLE_BIT, A
    SET SPRITE_ST_ACTIVE_BIT, A
    LD (IX + SPR.STATE), A

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                  UpdateSpritePattern                     ;
;----------------------------------------------------------;
; Show the current sprite pattern.
; Input:
;  - IX: pointer to #SPR.
; Modifies: A, BC, HL
UpdateSpritePattern

    ; Switch to the next DB record if all bytes from the current one have been used.
    LD A, (IX + SPR.REMAINING)
    OR A                                        ; Same as CP 0, but faster.
    JR NZ, .afterRecordChange                   ; Jump if there are still bytes to be processed.

    ; ##########################################
    ; Find new DB record.
    LD A, (IX + SPR.NEXT)
    CP SDB_HIDE                                 ; The next animation record can have value #SDB_HIDE which means: hide it.
    JR NZ, .afterHide
    CALL HideSprite
    RET
.afterHide

    ; Load new DB record.
    LD A, (IX + SPR.NEXT)
    CALL LoadSpritePattern

.afterRecordChange

    ; ##########################################
    ; #SPR has been fully updated to a current frame from #srSpriteDB.
    ; Update the remaining animation frames counter.
    DEC (IX + SPR.REMAINING)

    ; ##########################################
    ; Set sprite pattern
    LD HL, (IX + SPR.SDB_POINTER)               ; HL points to a memory location holding a pointer to the current DB position with the next sprite pattern.
    LD A, (HL)                                  ; A holds the next sprite pattern.
    sp.ShowSpriteReg

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                           MoveX                          ;
;----------------------------------------------------------;
; Move the sprite by 1-7 pixels to the right or left along the X-axis, depending on D.
; Input
;  - IX: pointer to #SPR
;  - A:  do not confuse this parameter with #SPR.STATE, they are different parameters.
;        Configuration, bits:
;         - 0-2: Number of pixels to move sprite
;         - 3:   #MVX_IN_D_HIDE_BIT
;         - 4:   #MVX_IN_D_TOD_DIR_BIT
MVX_IN_D_HIDE_BIT           = 3                 ; 1 - hide sprite when off-screen, 0 - roll over sprite when off-screen.
MVX_IN_D_TOD_DIR_BIT        = 4                 ; 1 - move from right side of the screen to the left, 0 - move left -> right.
MVX_IN_D_1PX_HIDE           = %000'01001        ; Move the sprite by 1 pixel and hide on the screen end. 
MVX_IN_D_6PX_HIDE           = %000'01110        ; Move the sprite by 6 pixels and hide on the screen end. 
MVX_IN_D_6PX_ROL            = %000'00110        ; Move the sprite by 6 pixels and roll over sprite when off-screen.
MVX_IN_D_1PX_ROL            = %000'00001        ; Move the sprite by 1 pixel and roll over sprite when off-screen.
MVX_IN_D_2PX_ROL            = %000'00010        ; Move the sprite by 2 pixels and roll over sprite when off-screen.
MVX_IN_D_3PX_ROL            = %000'00011        ; Move the sprite by 3 pixels and roll over sprite when off-screen.
MVX_IN_D_MASK_CNT           = %000'00111 
; Return:
;  - YES: sprite still moving, Z is reset (JP Z).
;  - NO:  sprite has reached the edge of the screen (roll over or hide), Z is set (JP NZ).

MoveX

    LD D, A

    ; Load counter for .moveLeftLoop/.moveRightLoop into B.
    AND MVX_IN_D_MASK_CNT
    LD B, A

    LD HL, (IX + SPR.X)                         ; Pointer to X

    BIT MVX_IN_D_TOD_DIR_BIT, D
    JR NZ, .moveRight

    ; ##########################################
    ; Move from left side of the screen to the right.
.moveLeftLoop

    ; ##########################################
    ; Is HL == 0 ? -> in this case do not decrement it ;)
    LD A, H
    OR A                                        ; Same as CP 0, but faster.
    JR NZ, .hlNot0
    LD A, L
    OR A                                        ; Same as CP 0, but faster.
    JR NZ, .hlNot0
  
    ; HL == 0
    JR .hideSpriteL
.hlNot0

    DEC HL                                      ; Move sprite 1px to the left.

    ; Check whether a sprite is outside the screen.
    LD A, H
    OR A                                        ; H holds MSB from X, if H > 0 than X > 256.
    JR NZ, .continueLeftLoop

    ; H is 0, check whether L has reached left side of the screen.
    LD A, L
    OR A                                        ; Same as: CP _GSC_X_MIN_D0
    JR NZ, .continueLeftLoop                    ; Jump if A !=0

    ; HL == #_GSC_X_MIN_D0+1
    BIT MVX_IN_D_HIDE_BIT, D                    ; Hide sprite or roll over?
    JR NZ, .hideSpriteL

    LD HL, _GSC_X_MAX_D315                      ; Roll over.
    JR .rollOver

.continueLeftLoop

    ; Break the loop and slow down the sprite if it's close to the left side of the screen. It is necessary for collision detection.
    ; Otherwise, this loop continues moving the spire until it reaches the left edge of the screen and disappears without eventually
    ; triggering collision detection.
    LD A, H
    OR A                                        ; Same as CP 0, but faster.
    JR NZ, .afterLeftSideCheck
    LD A, L
    CP 2
    JR C, .afterMoving
.afterLeftSideCheck

    DJNZ .moveLeftLoop                          ; Jump if B > 0
    JR .afterMoving

.hideSpriteL
    CALL HideSprite                             ; Hide sprite
    _NO
    RET

    ; ##########################################
    ; Move from right side of the screen to the left
.moveRight
    ; Moving right - increment X coordinate
    LD HL, (IX + SPR.X) 

.moveRightLoop
    INC HL

    ; If X >= 317 then hide sprite.
    ; X is 9-bit value: 317 = 256 + 61 = %00000001 + %00111101 -> MSB: 1, LSB: 61.
    LD A, H                                     ; Load MSB from X into A.
    CP 1                                        ; 9-th bit set means X > 256.
    JR NZ, .continueRightLoop
    LD A, L                                     ; Load MSB from X into A.
    CP 61                                       ; MSB > 61.
    JR C, .continueRightLoop
    
    ; Sprite is after 317.
    BIT MVX_IN_D_HIDE_BIT, D                    ; Hide sprite or roll over?
    JR NZ, .hideSpriteR

    ; Roll over.
    LD H, 0
    LD L, _GSC_X_MIN_D0
    JR .rollOver

.continueRightLoop
    DJNZ .moveRightLoop                         ; Jump if B > 0
    JR .afterMoving

.hideSpriteR
    CALL HideSprite                             ; Hide sprite.
    _NO
    RET

.rollOver
    _NO
    JR .updatePos
.afterMoving
    _YES
.updatePos
    LD (IX + SPR.X), HL                         ; Update new X position.

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                        MoveY                             ;
;----------------------------------------------------------;
; Move the sprite one pixel up or down, depending on the A.
; Input
;  - IX: pointer to #SPR
;  - A:  MOVE_Y_IN_XXX
;  - B:  number of pixels to move.
MOVE_Y_IN_UP_D1             = 1                 ; Move up
MOVE_Y_IN_DOWN_D0           = 0                 ; Move down
;  - YES (visible): Z is reset (JP Z).
;  - NO (hidden):  Z is set (JP NZ).

MoveY

    CP MOVE_Y_IN_UP_D1
    JR Z, .movingUp                             ; Jump if moving up.

    ; Moving down - increment Y coordinate
    LD A, (IX + SPR.Y)
    ADD B

    ; Check whether a sprite hits ground
    CP _GSC_Y_MAX2_D238
    JR C, .afterMoving                          ; Jump if the sprite is above ground (A < _GSC_Y_MAX2_D238).

    ; Sprite hits the ground
    CALL SpriteHit

    _NO
    RET
.movingUp

    ; Moving up - decrement X coordinate.
    LD A, (IX + SPR.Y)
    SUB B

    ; Check if sprite is above screen.
    CP _GSC_Y_MIN_D15
    JR NC, .afterMoving                         ; Jump if the enemy is below max screen postion (A >= _GSC_Y_MIN_D15).

    ; Sprite is above screen -> hide it.
    CALL HideSprite

    _NO
    RET
.afterMoving

    LD (IX + SPR.Y), A                          ; Update new X position.
    _YES

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                   LoadSpritePattern                      ;
;----------------------------------------------------------;
; Set given pointer IX to animation pattern from #srSpriteDB given by B.
; Input:
;  - IX: pointer to #SPR
;  - A:  ID in #srSpriteDB
LoadSpritePattern

    ; Find DB record.
    LD HL, srSpriteDB                           ; HL points to the beginning of the DB.
    LD BC, SDB_SEARCH_LIMIT_D200                ; Limit CPIR search.
    CPIR                                        ; CPIR will keep increasing HL until it finds a record ID from A.

    ; ##########################################
    ; Make sure that we've found a record.
    JR Z, .found
    LD B, A
    LD A, er.ERR_003
    CALL er.ReportError
    RET
.found

    ; ##########################################
    ;  Now, HL points to the next byte after the ID of the record, which contains data for the new animation pattern.
    LD A, (HL)
    ADD SDB_SUB                                 ; Add 100 because DB value had  -100, to avoid collision with ID.
    LD (IX + SPR.NEXT), A                       ; Update #SPR.NEXT

    INC HL                                      ; HL points to [SIZE] in DB.
    LD A, (HL)                                  
    LD (IX + SPR.REMAINING), A                  ; Update #SPR.REMAINING

    ; ##########################################
    ; Ensure that #REMAINING is not 0, because it's counting down.
    OR A                                        ; Same as CP 0, but faster.
    JR NZ, .remainingNot0
    LD (IX + SPR.REMAINING), 1                  ; Set it to something > 0
    LD A, er.ERR_001
    CALL er.ReportError
.remainingNot0

    ; ##########################################
    INC HL                                      ; HL points to [FRAME] in DB
    LD (IX + SPR.SDB_POINTER), HL               ; Update #SPR.SDB_POINTER

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                    ResetAllSprites                       ;
;----------------------------------------------------------;
ResetAllSprites

    LD B, 128
.asLoop

    LD A, B
    NEXTREG _SPR_REG_NR_H34, A                  ; Set the ID of the sprite for the following commands.

    NEXTREG _SPR_REG_X_H35, 0
    NEXTREG _SPR_REG_Y_H36, 0
    NEXTREG _SPR_REG_ATR2_H37, 0
    NEXTREG _SPR_REG_ATR3_H38, _SPR_ATTR3_HIDE_EXT
    NEXTREG _SPR_REG_ATR4_H39, _SPR_ATR4_ANCHOR

    DJNZ .asLoop

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                      LoadSpritesFPGA                     ;
;----------------------------------------------------------;
; Loads sprites from a file into hardware using DMA.
LoadSpritesFPGA

    CALL dbs.SetupSpritesBank

    ; Select pattern slot 0, DMA writes to port $5B start from the slot selected here. The value left there by
    ; the launcher (e.g. CalmCommander) is not guaranteed to be 0.
    LD BC, _SPR_PORT_H303B
    XOR A
    OUT (C), A

    LD HL, SP_ADDR_HC000            ; RAM address containing sprite binary data.
    LD BC, SPR_BYT_D16384               ; Copy 63 sprites, each 16x16 pixels.
    
    ; ##########################################
    ; Store dynamic values into DMA program
    LD (spSpriteDMAPortA), HL                   ; Copy sprite sheet address from HL.
    LD (spSpriteDMADataLength), BC              ; Copy sprite file length into WR0.

    ; Execute DMA program
    LD HL, spSpriteDMAProgram                   ; Setup source for OTIR.
    LD B, spSpriteDMAProgramLength              ; Setup length for OTIR.
    LD C, _DMA_PORT_H6B                         ; Setup DMA port.
    OTIR                                        ; Upload DMA program and execute.

; More Info: https://wiki.specnext.dev/DMA
spSpriteDMAProgram
    DB %1'00000'11                              ; WR6: Disable DMA (the last command will re-enable it).
    DB %1'10000'11                              ; WR6 - reset, clears the prescaler left by #lz.

    ; WR0 - Direction, Operation, Port A Configuration:
    ;  - D2 = 1 -> Port A is a source, port B destination.
    ;  - D4,D3 = 11 -> Port A address is a byte that directly follows DW0 byte.
    ;  - D6,D5 = 11 -> The number of bytes to be copied by DMA is 16-bit and directly follows the Port A address.
    ; DW0 consists of 4 bytes: DW0 -> A address -> data length (LSB) -> data length (MSB).
    DB %0'11111'01

spSpriteDMAPortA
    DW 0                                        ; WR0 parameter pointing to RAM containing sprite data.

spSpriteDMADataLength
    DW 0                                        ; WR0 parameter defining the amount of bytes for sprite data.

    ; WR1 - port A configuration:
    ;   - D3 = 0 -> Port A is memory.
    ;   - D5,D4 = 01 -> Port A address increments.
    DB %0'0010'100

    ; WR2 - port B configuration:
    ;   - D3 = 1 -> Port B is IO (FPGA Sprite Hardware).
    ;   - D5 = 0 -> Port B address is fixed.
    DB %0'0101'000                              ; WR2 - B fixed, B=I/O.

    ; WR4 - Port B, Timing, Interrupt Control.
    DB %1'01011'01                              ; WR4 - continuous mode, append port B address.
    DW $005B                                    ; 16-bit port B starting address.

    ; WR5 - ready and stop configuration:
    ;   - D4 = 0 -> CE only (the only option anyway).
    ;   - D5 = 0 -> Stop operation on end of block.
    DB %1'00000'10                          

    ; WR6 - command register:
    ;   - D6,D5,D4,D3,D2 = 10011 -> LOAD command, to start copy from A to B.
    DB %1'10011'11
    DB %1'00001'11                              ; Again WR6, now enable DMA and copy!

spSpriteDMAProgramLength = $ - spSpriteDMAProgram

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                sp.SetIdAndHideSprite                     ;
;----------------------------------------------------------;
; Input:
;  - A: Sprite ID.
    MACRO sp.SetIdAndHideSprite

    NEXTREG _SPR_REG_NR_H34, A                  ; Set the ID of the sprite for the following commands.

    sp.HideSpriteReg

    ENDM                                        ; ## END of the macro ##
;----------------------------------------------------------;
;                       ENDMODULE                          ;
;----------------------------------------------------------;
    ENDMODULE