/*
  Copyright (c) 2027 Maciej Miklas
  Licensed under the Apache License, Version 2.0. See the LICENSE file for details.
*/
;----------------------------------------------------------;
;                       Main Loop                          ;
;----------------------------------------------------------;
    MODULE ml 

;----------------------------------------------------------;
;----------------------------------------------------------;
;                        MACROS                            ;
;----------------------------------------------------------;
;----------------------------------------------------------;


;----------------------------------------------------------;
;                       _Loop000                           ;
;----------------------------------------------------------;
    MACRO _Loop000
    
    ; 1 -> 0 and 0 -> 1
    LD A, (mld.counter000FliFLop)
    XOR 1
    LD (mld.counter000FliFLop), A

    ; ##########################################
    ; CALL functions that need to be updated every loop.

        IFDEF DEBUG_BAR
    CALL gb.PrintDebug
        ENDIF

    dbs.SetupAyFxsBank
    CALL af.AfxFrame                            ; Keep AYFX sound effect playing.

    _Loop000PlayMusic
    _Loop000OnActiveGame
    _Loop000OnMainMenu
    _Loop000OnNotInGame
    _Loop000OnGameIntro
    _Loop000GameInPause
    _Loop000OnFlyRocket

/*
    ; ##########################################
    ; Key Fire (Z) pressed ?
    LD A, _KB_T_TO_Q_HFB
    IN A, (_KB_REG_HFE)                         ; Read keyboard input into A.
    BIT 4, A                                    ; Bit 1 reset -> Z pressed.
    JR Z, .btn2
    JR .nbtn2
.btn2
    ; restore border to black (color 0)
    LD A, 2
    OUT (0xFE), A
.nbtn2


    ; ##########################################
    ; Key Fire (Z) pressed ?
    LD A, _KB_T_TO_Q_HFB
    IN A, (_KB_REG_HFE)                         ; Read keyboard input into A.
    BIT 3, A                                    ; Bit 1 reset -> Z pressed.
    JR Z, .btn2a
    JR .nbtn2a
.btn2a
    ; restore border to black (color 0)
    LD A, 0
    OUT (0xFE), A
.nbtn2a
*/

    ENDM                                         ; ## END of the macro ##

;----------------------------------------------------------;
;                  _Loop000PlayMusic                       ;
;----------------------------------------------------------;
    MACRO _Loop000PlayMusic

    LD A, (ms.mainState)

    CP ms.MS_PAUSE_D30
    JP Z, .inGame

    CP ms.MS_GAME_ACTIVE_D1
    JP Z, .inGame

    CALL dbs.SetupMusicCommonBank
    JR .play

.inGame
    CALL dbs.SetupInGameMusicBank

.play
    CALL am.MusicLoop

    ENDM                                         ; ## END of the macro ##

;----------------------------------------------------------;
;                 _Loop000OnActiveGame                     ;
;----------------------------------------------------------;
    MACRO _Loop000OnActiveGame

    LD A, (ms.mainState)
    CP ms.MS_GAME_ACTIVE_D1
    JP NZ, .end

    ; ##########################################
    ; Process the joystick direction movement to control Fred in the game. Easy moves 1px, normal 1.5px, hard 2px.

    ; Do not speed up animations, like falling from the platform.
    LD A, (gid.joyOffCnt)
    OR A                                        ; Same as CP 0, but faster.
    JR NZ, .moveOnePixel

    ; Hard?
    LD A, (jt.difLevel)
    CP jt.DIF_HARD_D3
    JR NZ, .notHard
    LD A, gid.MOVE_2PX                          ; Move on hard 2px/frame.
    JR .calltMovementInput
.notHard

    ; A bit faster movement speed for Fred on normal/easy (every second frame).
    LD A, (mld.counter000FliFLop)
    CP _GC_FLIP_ON_D1
    JR Z, .moveOnePixel
    LD A, gid.MOVE_2PX
    JR .calltMovementInput
.moveOnePixel
    LD A, gid.MOVE_1PX
.calltMovementInput

    CALL gi.FredMovementInput

    ; ##########################################
    CALL gi.GameOptionsInput

    CALL jco.FredRip
    CALL jw.MoveShots
    CALL jw.FireDelayCounter
    gc.FredEnemiesCollision
    CALL js.UpdateFredSpritePositionRotation
    CALL js.AnimateFredSprite

    dbs.SetupArrays2Bank
    CALL pi.CheckFredPickupCollision

    dbs.SetupRocketBank
    CALL roa.CheckHitTank
    CALL roa.RocketElementFallsForPickup

    CALL dbs.SetupEnemyDataBank
    CALL enu.MoveFuelThief
    CALL enu.ThiefWeaponHit

    CALL dbs.SetupFollowingEnemyBank
    CALL fe.UpdateFollowingFred

    CALL enc.CheckEnemyWeaponHit

    dbs.SetupArrays2Bank
    CALL pi.AnimateFallingPickup
    CALL enc.MoveEnemies

    ; ##########################################
    ; Moving Jemtan on platform.
    LD A, (gid.joyOffCnt)
    CP pl.PL_BUMP_JOY_DEC_D1+1
    JR C, .endJoyOn                             ; Return on the last off loop - this one is used to reset status and not to animate

    CALL pl.MoveFredOnPlatform
.endJoyOn

.end
    ENDM                                        ; ## END of the macro ##

;----------------------------------------------------------;
;                  _Loop000OnMainMenu                      ;
;----------------------------------------------------------;
    MACRO _Loop000OnMainMenu

    LD A, (ms.mainState)

    ; Fred points at the entries in the main menu, level select, and setup.
    CP ms.MS_MENU_MAIN_D11
    JR NZ, .notMainMenu
    CALL mc.UpdateFrame                         ; Copper rainbow on the main menu text.
    JR .executeMainMenu
.notMainMenu

    CP ms.MS_MENU_LEVEL_D14
    JR Z, .executeMainMenu

    CP ms.MS_MENU_SETUP_D15
    JR Z, .executeMainMenu

    JR .end

.executeMainMenu
    CALL js.UpdateFredSpritePositionRotation
    CALL js.AnimateFredSprite

.end
    ENDM                                        ; ## END of the macro ##

;----------------------------------------------------------;
;                  _Loop000OnNotInGame                     ;
;----------------------------------------------------------;
    MACRO _Loop000OnNotInGame

    LD A, (ms.mainState)
    CP ms.MS_LEVEL_INTRO_D10
    JR C, .end

    CALL ki.KeyboardInput

.end
    ENDM                                        ; ## END of the macro ##

;----------------------------------------------------------;
;                  _Loop000OnGameIntro                     ;
;----------------------------------------------------------;
    MACRO _Loop000OnGameIntro

    LD A, (ms.mainState)
    CP ms.MS_LEVEL_INTRO_D10
    JR NZ, .end

    CALL li.AnimateLevelIntroTextScroll

.end
    ENDM                                        ; ## END of the macro ##

;----------------------------------------------------------;
;                  _Loop000GameInPause                     ;
;----------------------------------------------------------;
    MACRO _Loop000GameInPause

    LD A, (ms.mainState)
    CP ms.MS_PAUSE_D30
    JR NZ, .end

    CALL gi.GameOptionsInput

.end

    ENDM                                        ; ## END of the macro ##

;----------------------------------------------------------;
;                  _Loop000OnFlyRocket                     ;
;----------------------------------------------------------;
    MACRO _Loop000OnFlyRocket

    dbs.SetupRocketBank

    ; Return if rocket is not flying. #ms.mainState has also similar state: #MS_FLY_ROCKET_D3, but its not the same!
    ; Rocket is also exploding, in this case #ms.mainState == #Fms.LY_ROCKET but 
    ; #ro.rocketState == #ro.ROST_EXPLODE_D102 and not #ro.ROST_FLY_D101.
    LD A, (ro.rocketState)
    CP ro.ROST_FLY_D101
    JR NZ, .end

    ; ##########################################
    CALL rof.FlyRocket

    ; ##########################################
    ; Phase 4
    LD A, (ro.rocketFlyPhase)
    CP ro.PHASE_4
    JR NZ, .notPhase4

    CALL rot.MoveMeteors
    CALL st.MoveStarsDown
.notPhase4

.end
    ENDM                                        ; ## END of the macro ##

;----------------------------------------------------------;
;                      _Loop002                            ;
;----------------------------------------------------------;
; Tick rate: 1/25s
    MACRO _Loop002

    ; Increment the counter.
    DECA mld.counter002
    JR NZ, .end

    ; Reset the counter.
    LD A, mld.COUNTER002_MAX
    LD (mld.counter002), A

    ; ##########################################
    ; 1 -> 0 and 0 -> 1
    LD A, (mld.counter002FliFLop)
    XOR 1
    LD (mld.counter002FliFLop), A

    ; ##########################################
    ; CALL functions that need to be updated every xx-th loop.
    _Loop002OnActiveGame

.end
    ENDM                                        ; ## END of the macro ##

;----------------------------------------------------------;
;                 _Loop002OnActiveGame                     ;
;----------------------------------------------------------;
    MACRO _Loop002OnActiveGame

    LD A, (ms.mainState)
    CP ms.MS_GAME_ACTIVE_D1
    JR NZ, .end

    ; ##########################################
    CALL jco.FredInvincible

.end
    ENDM                                        ; ## END of the macro ##

;----------------------------------------------------------;
;                        _Loop005                          ;
;----------------------------------------------------------;
; Tick rate: 1/10s
    MACRO _Loop005

    ; Increment the counter.
    DECA mld.counter005
    JR NZ, .end

    ; Reset the counter.
    LD A, mld.COUNTER005_MAX
    LD (mld.counter005), A

    ; ##########################################
    ; 1 -> 0 and 0 -> 1
    LD A, (mld.counter005FliFLop)
    XOR 1
    LD (mld.counter005FliFLop), A

    ; ##########################################
    ; CALL functions that need to be updated every xx-th loop.
    _Loop005OnActiveGame

.end
    ENDM                                        ; ## END of the macro ##

;----------------------------------------------------------;
;                   _Loop005OnActiveGame                   ;
;----------------------------------------------------------;
    MACRO _Loop005OnActiveGame

    ; Return if game is not active.
    LD A, (ms.mainState)
    CP ms.MS_GAME_ACTIVE_D1
    JR NZ, .end

    ; ##########################################
    CALL jo.UpdateFredpackOverheating

    dbs.SetupRocketBank
    CALL roa.RocketElementFallsForAssembly

.end
    ENDM                                        ; ## END of the macro ##

;----------------------------------------------------------;
;                        _Loop008                          ;
;----------------------------------------------------------;
; Tick rate: ±1/6s
    MACRO _Loop008

    ; Increment the counter.
    DECA mld.counter008
    JP NZ, .end

    ; Reset the counter.
    LD A, mld.COUNTER008_MAX
    LD (mld.counter008), A

    ; ##########################################
    ; 1 -> 0 and 0 -> 1
    LD A, (mld.counter008FliFLop)
    XOR 1
    LD (mld.counter008FliFLop), A

    ; ##########################################
    ; CALL functions that need to be updated every xx-th loop.
    _Loop008OnActiveGame
    _Loop008OnActiveScoreMenu
    _Loop008OnFlayingRocket
    _Loop008OnRocketExplosion

.end
    ENDM                                        ; ## END of the macro ##

;----------------------------------------------------------;
;                _Loop008OnRocketExplosion                 ;
;----------------------------------------------------------;
    MACRO _Loop008OnRocketExplosion

    dbs.SetupRocketBank

    ; Is rocket exploding ?
    LD A, (ro.rocketState)
    CP ro.ROST_EXPLODE_D102
    JR NZ, .end

    ; ##########################################
    CALL st.BlinkStars

    dbs.SetupRocketBank
    CALL rot.AnimateMeteors
    CALL rof.AnimateRocketExplosion

.end
    ENDM                                        ; ## END of the macro ##

;----------------------------------------------------------;
;               _Loop008OnActiveScoreMenu                  ;
;----------------------------------------------------------;
    MACRO _Loop008OnActiveScoreMenu

    LD A, (ms.mainState)
    CP ms.MS_MENU_SCORE_D13
    JR NZ, .end

    ; ##########################################
    CALL mms.AnimateCursor

.end
    ENDM                                        ; ## END of the macro ##

;----------------------------------------------------------;
;                 _Loop008OnFlayingRocket                  ;
;----------------------------------------------------------;
    MACRO _Loop008OnFlayingRocket

    ; Return if rocket is not flying.
    dbs.SetupRocketBank
    LD A, (ro.rocketState)
    CP ro.ROST_FLY_D101
    JR NZ, .end

    ; ##########################################
    CALL st.BlinkStars

    dbs.SetupRocketBank
    CALL rof.AnimateRocketExhaust
    CALL rof.BlinkFlyingRocket

    CALL enc.AnimateEnemies

    ; ##########################################
    ; Phase 4
    dbs.SetupRocketBank

    LD A, (ro.rocketFlyPhase)
    CP ro.PHASE_4
    JR NZ, .end

    CALL rot.AnimateMeteors

.end
    ENDM                                        ; ## END of the macro ##

;----------------------------------------------------------;
;                   _Loop008OnActiveGame                   ;
;----------------------------------------------------------;
    MACRO _Loop008OnActiveGame

    ; Return if game is inactive.
    LD A, (ms.mainState)
    CP ms.MS_GAME_ACTIVE_D1
    JR NZ, .end

    ; ##########################################
    CALL jw.AnimateShots

    dbs.SetupRocketBank
    CALL roa.BlinkRocketReadyForTakeoff
    CALL roa.AnimateTankExplode
    CALL roa.BlinkRocketElementForPickup

    CALL jo.AnimateFredpackOverheat

    dbs.SetupTileAnimationBank
    CALL ta.NextTileAnimationFrame 

    CALL dbs.SetupEnemyDataBank
    CALL enu.AnimateFuelThief

    CALL enc.AnimateEnemies

    dbs.SetupCode1Bank
    CALL nv.ChangeVisibility

.end
    ENDM                                        ; ## END of the macro ##

;----------------------------------------------------------;
;                        _Loop010                          ;
;----------------------------------------------------------;
; Tick rate: 1/5s
    MACRO _Loop010

    ; Increment the counter
    DECA mld.counter010
    JR NZ, .end

    ; Reset the counter
    LD A, mld.COUNTER010_MAX
    LD (mld.counter010), A


    ; ##########################################
    ; CALL functions that need to be updated every xx-th loop.
    _Loop010OnActiveGame

.end
    ENDM                                        ; ## END of the macro ##

;----------------------------------------------------------;
;                   _Loop010OnActiveGame                   ;
;----------------------------------------------------------;
    MACRO _Loop010OnActiveGame

    ; Return if game is inactive.
    LD A, (ms.mainState)
    CP ms.MS_GAME_ACTIVE_D1
    JR NZ, .end

    ; ##########################################
    CALL dbs.SetupEnemyDataBank
    CALL enf.RespawnFormation
    CALL enc.RespawnEnemy
    CALL st.BlinkStars

.end
    ENDM                                        ; ## END of the macro ##

;----------------------------------------------------------;
;                         _Loop025                         ;
;----------------------------------------------------------;
; Tick rate: 0.5s
    MACRO _Loop025

    ; Increment the counter.
    DECA mld.counter025
    JR NZ, .end

    ; ##########################################
    ; Reset the counter.
    LD A, mld.COUNTER025_MAX
    LD (mld.counter025), A

    ; ##########################################
    ; CALL functions that need to be updated every xx-th loop.
    _Loop025nFlyingRocket

.end
    ENDM                                        ; ## END of the macro ##

;----------------------------------------------------------;
;                  _Loop020nFlyingRocket                   ;
;----------------------------------------------------------;
    MACRO _Loop025nFlyingRocket

    ; Return if rocket is not flying.
    LD A, (ms.mainState)
    CP ms.MS_FLY_ROCKET_D3
    JR NZ, .end

    ; ##########################################
    CALL enc.KillOneEnemy

.end
    ENDM                                        ; ## END of the macro ##

;----------------------------------------------------------;
;                         _Loop040                         ;
;----------------------------------------------------------;
; Tick rate: 4/5s
    MACRO _Loop040

    ; Increment the counter.
    DECA mld.counter040
    JR NZ, .end

    ; ##########################################
    ; Reset the counter.
    LD A, mld.COUNTER040_MAX
    LD (mld.counter040), A

    ; ##########################################
    ; CALL functions that need to be updated every xx-th loop.
    _Loop040OnActiveGame

.end
    ENDM                                        ; ## END of the macro ##

;----------------------------------------------------------;
;                   _Loop040OnActiveGame                   ;
;----------------------------------------------------------;
    MACRO _Loop040OnActiveGame

    ; Return if game is inactive.
    LD A, (ms.mainState)
    CP ms.MS_GAME_ACTIVE_D1
    JR NZ, .end

    ; ##########################################

    LD A, (st.starsMode)
    OR A
    CALL NZ, td.NextTimeOfDayPhase

    CALL ti.ResetTilemapOffset                  ; When intro ends quickly tilemap is sometimes off, this helps

.end
    ENDM                                        ; ## END of the macro ##

;----------------------------------------------------------;
;                         _Loop050                         ;
;----------------------------------------------------------;
; Tick rate: 1s
    MACRO _Loop050

    ; Increment the counter.
    DECA mld.counter050
    JR NZ, .end

    ; ##########################################
    ; Reset the counter.
    LD A, mld.COUNTER050_MAX
    LD (mld.counter050), A

    ; ##########################################
    ; CALL functions that need to be updated every xx-th loop.
    _Loop050OnActiveGame
    _Loop050OnFlayingRocket

.end
    ENDM                                        ; ## END of the macro ##

;----------------------------------------------------------;
;                  _Loop050OnActiveGame                    ;
;----------------------------------------------------------;
    MACRO _Loop050OnActiveGame

    ; Return if game is inactive.
    LD A, (ms.mainState)
    CP ms.MS_GAME_ACTIVE_D1
    JR NZ, .end

    CALL dbs.SetupFollowingEnemyBank
    CALL fe.NextFollowingAngle

    dbs.SetupCodeMusicBank
    CALL aml.MusicTimerTick

    dbs.SetupArrays2Bank
    CALL pi.PickupDropCounter

    CALL dbs.SetupEnemyDataBank
    CALL enu.RespawnFuelThief

    dbs.SetupRocketBank
    CALL roa.DropNextRocketElement

.end
    ENDM                                        ; ## END of the macro ##

;----------------------------------------------------------;
;                 _Loop050OnFlayingRocket                  ;
;----------------------------------------------------------;
    MACRO _Loop050OnFlayingRocket

    ; Return if rocket is not flying.
    dbs.SetupRocketBank
    LD A, (ro.rocketState)
    CP ro.ROST_FLY_D101
    JR NZ, .end

    ; ##########################################
    ; Phase 4

    LD A, (ro.rocketFlyPhase)
    CP ro.PHASE_4
    JR NZ, .end

    CALL rot.DeployNextMeteor
    CALL sc.RocketFly

.end
    ENDM                                        ; ## END of the macro ##

;----------------------------------------------------------;
;                         _Loop075                         ;
;----------------------------------------------------------;
; Tick rate: 1,5s
    MACRO _Loop075

    ; Increment the counter.
    DECA mld.counter075
    JR NZ, .end

    ; ##########################################
    ; Reset the counter.
    LD A, mld.COUNTER075_MAX
    LD (mld.counter075), A

    ; ##########################################
    ; CALL functions that need to be updated every xx-th loop.
    _Loop075OnActiveGame
    _Loop075OnActiveGameOver

.end
    ENDM                                        ; ## END of the macro ##

;----------------------------------------------------------;
;                  _Loop075OnActiveGame                    ;
;----------------------------------------------------------;
    MACRO _Loop075OnActiveGame

    ; Return if game is inactive.
    LD A, (ms.mainState)
    CP ms.MS_GAME_ACTIVE_D1
    JR NZ, .end

    ; ##########################################
    CALL jo.FredpackOverheatFx
    CALL gc.PlayFuelThiefFx

    LD A, (jt.jetState)
    CP jt.FREDST_RIP_D103
    CALL NZ, js.ShowFredSprite

    ; ##########################################
    dbs.SetupRocketBank
    CALL ro.IsReadyForTakeoff
    CALL Z, gc.RocketReady

.end
    ENDM                                        ; ## END of the macro ##

;----------------------------------------------------------;
;              _Loop075OnActiveGameOver                    ;
;----------------------------------------------------------;
    MACRO _Loop075OnActiveGameOver

    ; Return if game is inactive.
    LD A, (ms.mainState)
    CP ms.MS_GAME_OVER_D20
    JR NZ, .end

    ; ##########################################
    CALL go.GameOverLoop

.end
    ENDM                                        ; ## END of the macro ##

;----------------------------------------------------------;
;                         _Loop150                         ;
;----------------------------------------------------------;
; Tick rate: 5s
    MACRO _Loop150

    ; Increment the counter.
    DECA mld.counter150
    JR NZ, .end

    ; ##########################################
    ; Reset the counter.
    LD A, mld.COUNTER150_MAX
    LD (mld.counter150), A

    ; ##########################################
    ; CALL functions that need to be updated every xx-th loop.
    _Loop150OnRocketPhase4

.end
    ENDM                                        ; ## END of the macro ##

;----------------------------------------------------------;
;               _Loop150OnRocketPhase4                     ;
;----------------------------------------------------------;
    MACRO _Loop150OnRocketPhase4

    dbs.SetupRocketBank
    LD A, (ro.rocketFlyPhase)
    CP ro.PHASE_4
    JR NZ, .end

    ; ##########################################
    CALL rot.ChangeMeteorSpeed

    ; When flying a rocket and avoiding meteors, the score increases with meteor speed change.
    CALL sc.HitEnemy2

.end
    ENDM                                        ; ## END of the macro ##

;----------------------------------------------------------;
;                         _LastLoop                        ;
;----------------------------------------------------------;
    MACRO _LastLoop

    CALL ki.KeyboardInputLastLoop
    _LastLoopOnRocketPhase2_3

.end
    ENDM                                        ; ## END of the macro ##

;----------------------------------------------------------;
;              _LastLoopOnRocketPhase2_3                   ;
;----------------------------------------------------------;
    MACRO _LastLoopOnRocketPhase2_3

    dbs.SetupRocketBank

    LD A, (ro.rocketFlyPhase)
    AND ro.PHASE_2_3
    JR Z, .end

    CALL bg.HideBackgroundBars

.end
    ENDM                                        ; ## END of the macro ##

;----------------------------------------------------------;
;----------------------------------------------------------;
;                   PUBLIC FUNCTIONS                       ;
;----------------------------------------------------------;
;----------------------------------------------------------;

;----------------------------------------------------------;
;                      #MainLoop                           ;
;----------------------------------------------------------;
MainLoop

    _Loop000
    _Loop002
    _Loop005
    _Loop008
    _Loop010
    _Loop025
    _Loop040
    _Loop050
    _Loop075
    _Loop150
    _LastLoop

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;----------------------------------------------------------;
;                   PRIVATE FUNCTIONS                      ;
;----------------------------------------------------------;
;----------------------------------------------------------;


;----------------------------------------------------------;
;                       ENDMODULE                          ;
;----------------------------------------------------------;
    ENDMODULE