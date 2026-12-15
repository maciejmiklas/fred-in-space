/*
  Copyright (c) 2027 Maciej Miklas
  Licensed under the Apache License, Version 2.0. See the LICENSE file for details.
*/
;----------------------------------------------------------;
;                      Game Command                        ;
;----------------------------------------------------------;
    MODULE gc

FUEL_THIEF_ACTIVE_LEV   = 4

; Shock wave epicenter, relative to the top of the sprite.
FRED_CENTER_Y_D16       = 16                    ; Fred's sprite is 16x32.
TANK_CENTER_Y_D8        = 8
FRED_CENTER_X_D8        = 8
TANK_CENTER_X_D8        = 8

;----------------------------------------------------------;
;----------------------------------------------------------;
;                   PRIVATE MACROS                         ;
;----------------------------------------------------------;
;----------------------------------------------------------;

;----------------------------------------------------------;
;                   _LoadGameEndStory                      ;
;----------------------------------------------------------;
    MACRO _LoadGameEndStory
 
    LD D, "1"
    LD E, "0"
    LD HL, 6608                                 ; Size of intro_1.map.
    LD A, 185                                   ; Total number of lines in intro_0.map and intro_1.map.
    CALL li.LoadLevelIntro

    _LoadSong aml.MUSIC_INTRO_D1

    ENDM                                        ; ## END of the macro ##

;----------------------------------------------------------;
;                    _LoadLevel1Intro                      ;
;----------------------------------------------------------;
    MACRO _LoadLevel1Intro

    LD D, "0"
    LD E, "1"
    LD HL, 4048                                 ; Size of intro_1.map.
    LD A, 8192/80 + 4048/80                     ; Total number of lines in intro_0.map and intro_1.map.
    CALL li.LoadLevelIntro

    _LoadSong aml.MUSIC_INTRO_D1

    ENDM                                        ; ## END of the macro ##

;----------------------------------------------------------;
;                      _StartLevel                         ;
;----------------------------------------------------------;
    MACRO _StartLevel

    CALL ki.SetupKeyboardForGame

    LD A, ms.MS_GAME_ACTIVE_D1
    CALL ms.SetMainState

    CALL gb.ShowGameBar
    CALL sc.PrintScore

    dbs.SetupRocketBank
    CALL roa.StartRocketAssembly

    CALL ti.ResetTilemapOffset
    CALL jo.ResetFredpackOverheating
    CALL jl.SetupLives
    CALL gr.UpdateGranedeGamebar

    LD A, ms.MS_GAME_ACTIVE_D1
    CALL ms.SetMainState

    ; Music on
    dbs.SetupCodeMusicBank
    CALL aml.NextGameSong

    ; Respawn Fred as the last step, this will set the status to active, all procedures will run afterward and need correct data.
    CALL RespawnFred

    ENDM                                        ; ## END of the macro ##

;----------------------------------------------------------;
;                    _InitLevelLoad                        ;
;----------------------------------------------------------;
    MACRO _InitLevelLoad

    CALL bm.HideImageFade
    CALL _HideGame
    CALL gid.ResetKeysState
    CALL td.ResetTimeOfDay

    dbs.SetupRocketBank
    CALL ros.ResetRocketStars

    CALL dbs.SetupEnemyDataBank
    CALL enu.EnableFuelThief

    dbs.SetupTileAnimationBank
    CALL ta.DisableTileAnimation

    CALL enc.InitEnemies

    CALL NightLimitVisibilityOffNow

.end
    ENDM                                        ; ## END of the macro ##

;----------------------------------------------------------;
;----------------------------------------------------------;
;                   PUBLIC FUNCTIONS                       ;
;----------------------------------------------------------;
;----------------------------------------------------------;

;----------------------------------------------------------;
;                  StartGameWithIntro                      ;
;----------------------------------------------------------;
StartGameWithIntro

    CALL sc.ResetScore
    CALL jl.ResetLives

    ; Laser sound as set in SETUP, F switches it during the game.
    LD A, (cf.laser)
    LD (jw.fireFxOn), A

    ; Music
    dbs.SetupCode1Bank
    LD A, (so.gameMusicCnt)

    PUSH AF
    dbs.SetupCodeMusicBank
    POP AF
    LD (aml.gameMusicCnt), A

    CALL aml.MusicOff
    CALL aml.PreloadIngameMusic

    ; Show intro only for the first level.
    LD A, (ll.currentLevel)
    CP _LEVEL_MIN_D1
    JR Z, .intro
    CALL LoadCurrentLevel
    RET

.intro
    CALL js.HideFredSprite
    CALL jt.SetFredStateInactive
    CALL bm.HideImageFade
    CALL _HideGame
    _LoadLevel1Intro

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                       SetupSystem                        ;
;----------------------------------------------------------;
SetupSystem

    CALL bm.CreateEmptyImageBank
    CALL bm.HideImage
    CALL sc.SetupScreen
    CALL ti.SetupTiles
    CALL ar.LoadMenuSprites
    CALL ar.LoadTilemapMenuPalette

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                      DemoOver                            ;
;----------------------------------------------------------;
    IFDEF DEMO_MODE
DemoOver

    dbs.SetupCodeMusicBank
    CALL aml.MusicOff

    CALL bm.HideImageFadeSlow
    CALL _HideGame

    CALL dr.ShowDemoOver
    CALL jl.ResetLives

    RET                                         ; ## END of the function ##
    ENDIF

;----------------------------------------------------------;
;                     ExitToMainMenu                       ;
;----------------------------------------------------------;
ExitToMainMenu

    dbs.SetupCodeMusicBank
    CALL aml.MusicOff

    dbs.SetupAyFxsBank
    CALL af.AfxOff

    CALL HideScreenFade
    CALL StoreGameData
    CALL LoadMainMenu

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                       HideScreenFade                     ;
;----------------------------------------------------------;
HideScreenFade

    LD B, 6
.loop
    PUSH BC
    CALL bp.CurrentPalBrightnessDown
    CALL ti.TilemapPaletteBrightnessDown
    CALL ut.Pause65K
    POP BC
    DJNZ .loop

    CALL bm.HideImage

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                      LoadMainMenu                        ;
;----------------------------------------------------------;
LoadMainMenu

    CALL ki.SetupKeyboardForMenu

    LD A, ms.MS_MENU_MAIN_D11
    CALL ms.SetMainState

    CALL _HideGame
    CALL sc.ResetScore
    CALL mma.LoadMainMenu
    CALL ar.LoadTilemapMenuPalette
    CALL NightLimitVisibilityOffNow

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;               BackgroundPaletteLoaded                    ;
;----------------------------------------------------------;
BackgroundPaletteLoaded

    CALL st.LoadStarsPalette                    ; Call it after the level palette because the stars' colors are right after it.

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                     StoreGameData                        ;
;----------------------------------------------------------;
StoreGameData

    dbs.SetupCodeMusicBank
    LD A, (aml.gameMusicCnt)
    
    dbs.SetupCode1Bank
    LD (so.gameMusicCnt), A
    CALL so.WriteToSd

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                      LoadNextLevel                       ;
;----------------------------------------------------------;
LoadNextLevel

    dbs.SetupAyFxsBank
    CALL af.AfxOff

    CALL bm.HideImage
    CALL ti.CleanAllTiles

    LD A, (ll.currentLevel)

    ; Demo over?
    IFDEF DEMO_MODE
    CP DEMO_LEVELS_D3
    JR NZ, .notDemoOver
    CALL DemoOver
    JR .end
.notDemoOver
    ENDIF

    ; Last level done?
    CP _LEVEL_MAX_D10
    JR NZ, .notLastLevel

    ; Last level finished, load end of the game and continue on the first.
    CALL _HideGame

    LD A, _LEVEL_MIN_D1
    LD (ll.currentLevel), A

    _LoadGameEndStory
    JR .end

.notLastLevel
    CALL ll.UnlockNextLevel
    CALL LoadCurrentLevel
    CALL StoreGameData

.end
    dbs.SetupRocketBank                         ; Call has to return to ritht bank.

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                   LoadCurrentLevel                       ;
;----------------------------------------------------------;
LoadCurrentLevel

    dbs.SetupCodeMusicBank
    CALL aml.MusicOff

    _InitLevelLoad
    CALL ll.LoadCurrentLevel
    _StartLevel
    CALL _StartWater                            ; After the level palette has been loaded.

    LD A, (ll.currentLevel)
    CP FUEL_THIEF_ACTIVE_LEV
    RET NC

    CALL dbs.SetupEnemyDataBank
    CALL enu.DisableFuelThief

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                     FuelThiefHit                         ;
;----------------------------------------------------------;
FuelThiefHit

    _AFX af.FX_EXPLODE_ENEMY_3

    CALL sc.HitEnemy3

    CALL dbs.SetupCurrentEnemyBank              ; Function was called from this bank and must return there.

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                    DifficultyChange                      ;
;----------------------------------------------------------;
; Read curent dificluty from #jt.difLevel
DifficultyChange

    CALL ll.ResetLevelPlaying

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                  RocketFLyStartPhase1                    ;
;----------------------------------------------------------;
; See #ro.rocketFlyPhase
RocketFLyStartPhase1
    ; The dbs.SetupRocketBank is already set

    CALL rof.RocketFLyStartPhase1

    LD A, ms.MS_FLY_ROCKET_D3
    CALL ms.SetMainState

    CALL dbs.SetupInGameMusicBank
    CALL aml.MusicOff

    CALL sc.BoardRocket
    CALL jt.SetFredStateInactive
    CALL js.HideFredSprite
    CALL gb.HideGameBar
    CALL ki.ResetKeyboard
    CALL jw.HideShots
    CALL NightLimitVisibilityOffNow

    dbs.SetupArrays2Bank
    CALL pi.ResetPickups

    CALL dbs.SetupEnemyDataBank
    CALL enu.DisableFuelThief

    dbs.SetupRocketBank                    ; Function was called from this bank and must return there.
 
    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                   RocketFLyStartPhase2                   ;
;----------------------------------------------------------;
; See #ro.rocketFlyPhase
RocketFLyStartPhase2

    ; The dbs.SetupRocketBank is already set
    CALL sc.SetClipTilesHorizontal
    CALL ti.ClearBottomTileLine

    dbs.SetupRocketBank                    ; Code must return to rof_rocket_fly.asm

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                  RocketFLyStartPhase4                    ;
;----------------------------------------------------------;
; See #ro.rocketFlyPhase
RocketFLyStartPhase4

    ; The dbs.SetupRocketBank is already set
    
    CALL ros.ResetRocketStars

    CALL ti.CleanAllTiles

    LD DE, (jt.levelNumber)
    PUSH DE
    CALL ar.LoadTileStarsSprFile
    POP DE

    CALL ar.LoadMeteorsFile
    CALL sp.LoadSpritesFPGA

    ; Load tilemap palette
    dbs.SetupArrays1Bank
    LD HL, (ll.tilePaletteStarsAddr)
    LD B, db1.STARS_PAL_BYTES
    CALL ti.LoadTilemapPalette

    CALL sc.SetClipTop50

    dbs.SetupRocketBank                    ; Function was called from this bank and must return there.

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                   RocketFLyPhase2and3                    ;
;----------------------------------------------------------;
RocketFLyPhase2and3

    ; The dbs.SetupRocketBank is already set

    CALL ros.ScrollStarsOnFlyRocket
    CALL bg.UpdateBackgroundOnRocketMove
    CALL bg.HideBackgroundBehindHorizon

    dbs.SetupRocketBank                    ; Function was called from this bank and must return there.

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                    RocketFLyPhase4                       ;
;----------------------------------------------------------;
RocketFLyPhase4

    ; The dbs.SetupRocketBank is already set

    CALL ros.ScrollStarsOnFlyRocket
    CALL rot.CheckRocketCollision

    CALL st.MoveStarsDownFast

    dbs.SetupRocketBank                    ; Function was called from this bank and must return there.

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                     RocketTankHit                        ;
;----------------------------------------------------------;
RocketTankHit

    ; Shock wave from the tank, the rocket bank is active, so #ro.rocY can be read.
    LD A, (ro.rocY)
    ADD A, TANK_CENTER_Y_D8
    LD B, A
    LD HL, (ro.rocX)
    ADD HL, TANK_CENTER_X_D8
    LD A, cw.SW_TANK_D0
    CALL StartShockWave

    CALL enc.KillFewEnemies

    CALL sc.HitRocketTank
    _AFX af.FX_EXPLODE_TANK

    dbs.SetupRocketBank                    ; Function was called from this bank and must return there.

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                   RocketElementPickup                    ;
;----------------------------------------------------------;
RocketElementPickup

    CALL sc.PickupRocketElement

    ; ##########################################
    ; Play different FX depending on whether Fred picks up the fuel tank or the rocket element.
    dbs.SetupRocketBank
    CALL roa.IsFuelDeployed
    JR NZ, .notFuelTank

    _AFX af.FX_PICKUP_FUEL
    JR .afterFuelFx
.notFuelTank

    _AFX af.FX_PICKUP_ROCKET_EL
.afterFuelFx

    dbs.SetupRocketBank                         ; Function was called from this bank and must return there.

    RET                                         ; ## END of the function ## 

;----------------------------------------------------------;
;                RocketElementPickupInAir                  ;
;----------------------------------------------------------;
RocketElementPickupInAir

    CALL sc.PickupRocketElementInAir

    dbs.SetupRocketBank                         ; Function was called from this bank and must return there.

    RET                                         ; ## END of the function ## 

;----------------------------------------------------------;
;                    RocketExpolodes                       ;
;----------------------------------------------------------;
RocketExpolodes

    _AFX af.FX_EXPLODE_ENEMY_2

    dbs.SetupRocketBank                         ; Function was called from this bank and must return there.

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                    PlayRocketSound                       ;
;----------------------------------------------------------;
PlayRocketSound

    LD A, (rof.joyDown)
    OR A
    JR Z, .fastFly
    _AFX af.FX_ROCKET_FLY_SLOW
    JR .afterFly

.fastFly
    _AFX af.FX_ROCKET_FLY

.afterFly
    dbs.SetupRocketBank                         ; Function was called from this bank and must return there.

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                   RocketElementDrop                      ;
;----------------------------------------------------------;
RocketElementDrop

    CALL sc.DropRocketElement

   _AFX af.FX_ROCKET_EL_DROP

    dbs.SetupRocketBank                         ; Function was called from this bank and must return there.

    RET                                         ; ## END of the function ## 

;----------------------------------------------------------;
;                    FredPlatformTakesOff                  ;
;----------------------------------------------------------;
FredPlatformTakesOff

    ; Transition from walking to flaying.
    LD A, (jt.jetGnd)
    OR A                                        ; Same as: CP jt.JT_STATE_INACTIVE_D0. Check if Fred is on the ground/platform.
    RET Z

    ; Fred is taking off.
    LD A, jt.AIR_FLY_D10
    CALL jt.SetFredStateAir

    ; Play takeoff animation.
    LD A, js.SDB_T_WF
    CALL js.ChangeFredSpritePattern

    ; Not walking on platform anymore.
    LD A, pl.PLATFORM_WALK_INACTIVE
    LD (pl.platformWalkNumber), A

    ; Play FX
    _AFX af.FX_JET_TAKE_OFF

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                   PlatformWeaponHit                      ;
;----------------------------------------------------------;
PlatformWeaponHit

    _AFX af.FX_FIRE_PLATFORM_HIT

    RET                                         ; ## END of the function ## 

;----------------------------------------------------------;
;                   PlayFuelThiefFx                        ;
;----------------------------------------------------------;
PlayFuelThiefFx

    CALL dbs.SetupEnemyDataBank
    LD A, (enu.thiefState)

    CP enu.TS_DEPLOYING_D2
    JR Z, .play
    CP enu.TS_RUNS_EMPTY_D30
    RET NZ
.play

    ; Play FX
    _AFX af.FX_THIEF

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;               gc.FredEnemiesCollision                  ;
;----------------------------------------------------------;
    MACRO gc.FredEnemiesCollision

    dbs.SetupArrays2Bank

    ; ##########################################
    CALL dbs.SetupEnemyDataBank
    LD A, (ens.singleEnemySize)
    LD IX, ena.singleEnemySprites
    CALL jco.EnemiesCollision

    ; ##########################################
    LD A, (enf.formationSize)
    LD IX, ena.formationEnemySprites
    CALL jco.EnemiesCollision

    ; ##########################################
    CALL dbs.SetupFollowingEnemyBank
    LD A, (fed.fEnemySize)
    LD IX, fed.fEnemySprites
    CALL jco.EnemiesCollision

.end
    ENDM                                        ; ## END of the macro ##

;----------------------------------------------------------;
;                      EnemyHit                            ;
;----------------------------------------------------------;
; Input
;    A:  Sprite ID of the enemy.
;  - IX: Pointer to enemy's #SPR.
EnemyHit
    dbs.SetupArrays2Bank
    CALL sp.SpriteHit

    ; Checkt what enemy has been hit.
    ; ##########################################
    ; Enemy 1?
    LD A, (IX + SPR.SDB_INIT)
    CP sp.SDB_ENEMY1
    JR NZ, .afterHitEnemy1

    ; Yes, enemy 1 hot git.
    _AFX af.FX_EXPLODE_ENEMY_1

    CALL sc.HitEnemy1

    RET
.afterHitEnemy1

     ; ##########################################
    ; Enemy 2?
    LD A, (IX + SPR.SDB_INIT)
    CP sp.SDB_ENEMY2
    JR NZ, .afterHitEnemy2

    ; Yes, enemy 2 hot git.
    _AFX af.FX_EXPLODE_ENEMY_2

    CALL sc.HitEnemy2
    RET

.afterHitEnemy2

    ; ##########################################
    ; Enemy 3/1A?
    LD A, (IX + SPR.SDB_INIT)
    CP sp.SDB_ENEMY3
    JR Z, .hit3

    CP sp.SDB_ENEMY1A
    RET NZ

.hit3
    ; Yes, enemy 3 hot git.
    _AFX af.FX_EXPLODE_ENEMY_3

    CALL sc.HitEnemy3

    CALL dbs.SetupCurrentEnemyBank

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                       EnemyHitsFred                       ;
;----------------------------------------------------------;
; Input
;  - IX:    Pointer enemy's #SPR
EnemyHitsFred

    ; Destroy the enemy.
    CALL sp.SpriteHit

    ; ##########################################
    ; Is Fred already dying? If so, do not start the RiP sequence again, just kill the enemy.
    LD A, (jt.jetState)                         
    CP jt.FREDST_RIP_D103
    RET Z                                       ; Exit if RIP.

    ; ##########################################
    ; Is Fred invincible? If so, just kill the enemy.
    CP jt.FREDST_INV_D102
    RET Z                                       ; Exit if invincible.

    ; ##########################################
    ; Is the night flashlight on? Fred is invincible then (without blinking), just kill the enemy.
    LD A, (jt.nightInvincible)
    OR A
    RET NZ                                      ; Exit if night invincible.

    ; ##########################################
    ; This is the first enemy hit.
    CALL jt.SetFredStateRip
    CALL jw.ResetWeapon
    
    ; Change animation.
    LD A, js.SDB_RIP
    CALL js.ChangeFredSpritePattern

    ; Play FX.
    _AFX af.FX_JET_KILL

    ; Shock wave from Fred.
    LD A, (jpo.jetY)
    ADD A, FRED_CENTER_Y_D16
    LD B, A
    LD A, cw.SW_RIP_D2
    CALL StartShockWave

    ; Remove one life.
    CALL jl.LifeDown

    CALL dbs.SetupCurrentEnemyBank

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                       RespawnFred                        ;
;----------------------------------------------------------;
RespawnFred

    LD A, (jl.lives)
    OR A
    JR NZ, .keepPlaying
    CALL _GameOver
    RET
.keepPlaying

    CALL js.InitFredSprite
    CALL jpo.SetFredRespawnPosition
    CALL jt.SetFredStateRespawn
    CALL jco.MakeFredInvincible

    CALL bm.CopyImageData
    CALL bg.UpdateBackgroundOnFredMove

    dbs.SetupRocketBank
    CALL roa.ResetCarryingRocketElement

    CALL jw.HideShots
    CALL jo.ResetFredpackOverheating

    ; Show stars after loading the background image.
    CALL st.ShowStars

    ; Switch to flaying animation.
    LD A, js.SDB_STAND
    CALL js.ChangeFredSpritePattern

    CALL js.ShowFredSprite

    CALL FredMoves

    RET                                         ; ## END of the function ## 

;----------------------------------------------------------;
;                    FredpackOverheat                       ;
;----------------------------------------------------------;
FredpackOverheat

    _AFX af.FX_JET_OVERHEAT

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                   FredpackTempNormal                     ;
;----------------------------------------------------------;
FredpackTempNormal

    _AFX af.FX_JET_NORMAL

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                      FredPicksInAir                      ;
;----------------------------------------------------------;
FredPicksInAir

    CALL sc.PickupInAir

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                       FredPicksGun                       ;
;----------------------------------------------------------;
FredPicksGun

    CALL sc.PickupRegular
    CALL jw.FireSpeedUp

    _AFX af.FX_PICKUP_GUN

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                      FredExtraLife                       ;
;----------------------------------------------------------;
FredExtraLife

    CALL sc.PickupRegular

    _AFX af.FX_PICKUP_LIVE

    CALL jl.LifeUp

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                     FredPicksGrenade                     ;
;----------------------------------------------------------;
FredPicksGrenade

    CALL sc.PickupRegular
    CALL gr.GrenadePickup

    _AFX af.FX_PICKUP_GUN

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                   FredPicksStrawberry                    ;
;----------------------------------------------------------;
FredPicksStrawberry

    CALL sc.PickupRegular

    _AFX af.FX_PICKUP_STRAWBERRY

    CALL jco.MakeFredInvincible

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                    FredPicksDiamond                      ;
;----------------------------------------------------------;
FredPicksDiamond

    CALL sc.PickupDiamond

    _AFX af.FX_PICKUP_DIAMOND

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                       FredPicksJar                       ;
;----------------------------------------------------------;
FredPicksJar

    CALL sc.PickupRegular
    CALL jo.ResetFredpackOverheating

    _AFX af.FX_PICKUP_JAR

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                       FredLanding                        ;
;----------------------------------------------------------;
FredLanding

    _AFX af.FX_JET_LAND

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                         FredMoves                        ;
;----------------------------------------------------------;
; Called on any Fred movement, always before the method indicating concrete movement (#FredMovesUp,#FredMovesDown).
FredMoves

    dbs.SetupRocketBank
    CALL roa.UpdateRocketOnFredMove

    CALL jl.UpdateLifeFaceOnFredMove

    dbs.SetupCode1Bank
    CALL nv.UpdateVisibilityOnFredMove 

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                        FredMovesUp                       ;
;----------------------------------------------------------;
FredMovesUp

    ; Parallax switched off in SETUP: the background stays as with Fred on the ground.
    LD A, (cf.parallax)
    OR A
    JR Z, .noParallax

    ; The #UpdateBackgroundOnFredMove calculates #bgOffset, which is used to hide the background line behind the horizon.
    ; To avoid glitches, like not hidden lines, we always have to first hide the line and then calculate the #bgOffset. This will introduce 
    ; a one pixel delay, but at the same time, it ensures that the previously hidden line will get repainted by direction change.

    LD A, (st.starsMode)
    OR A
    CALL NZ, bg.HideBackgroundBehindHorizon
    CALL bg.UpdateBackgroundOnFredMove
.noParallax

    LD A, (cf.stars)
    OR A
    CALL NZ, st.MoveStarsDown

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                      FredMovesDown                       ;
;----------------------------------------------------------;
FredMovesDown

    LD A, (cf.parallax)
    OR A
    JR Z, .noParallax

    CALL bg.ShowBackgroundAboveHorizon
    CALL bg.UpdateBackgroundOnFredMove
.noParallax

    LD A, (cf.stars)
    OR A
    CALL NZ, st.MoveStarsUp

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                       RocketReady                        ;
;----------------------------------------------------------;
RocketReady

    _AFX af.FX_ROCKET_READY

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                   FredBumpsIntoPlatform                  ;
;----------------------------------------------------------;
FredBumpsIntoPlatform

    _AFX af.FX_BUMP_PLATFORM

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                      JoyWillEnable                       ;
;----------------------------------------------------------;
JoyWillEnable

    CALL jt.UpdateStateOnJoyWillEnable

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                    NightBrightens1                       ;
;----------------------------------------------------------;
; The darkest night is over: the flashlight goes off (Fred can be killed again), but the tiles keep the night colors. Mirrors
; #NightDarkens1, the flashlight is on only in the darkest phase, see #NightLimitVisibility2.
NightBrightens1

    dbs.SetupCode1Bank
    CALL nv.LimitFredVisibilityOff

    XOR A
    LD (jt.nightInvincible), A                  ; Flashlight off: Fred can be killed again.

    CALL ti.LoadTilemapPaletteForNight1

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                    NightDarkens1                         ;
;----------------------------------------------------------;
; First dark phase: night colors for the tiles, the flashlight starts only in the next (darker) phase, see #NightLimitVisibility2.
NightDarkens1

    CALL ti.LoadTilemapPaletteForNight1

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                NightLimitVisibility2                     ;
;----------------------------------------------------------;
NightLimitVisibility2

    dbs.SetupCode1Bank
    LD A, nv.VISIBILITY_LIMIT
    CALL nv.LimitFredVisibility

    LD A, 1
    LD (jt.nightInvincible), A                  ; Flashlight on: Fred is invincible.

    CALL ti.LoadTilemapPaletteForNight2

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;             NightLimitVisibilityOffNow                   ;
;----------------------------------------------------------;
NightLimitVisibilityOffNow

    dbs.SetupCode1Bank
    CALL nv.LimitFredVisibilityOffNow
    XOR A
    LD (jt.nightInvincible), A                  ; Flashlight off: Fred can be killed again.
    CALL cl.Stop                                ; Leaving the game: no wave may run into the menu or the next level.

    CALL ti.LoadTilemapPaletteForDay

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;              NightLimitVisibilityOff                     ;
;----------------------------------------------------------;
NightLimitVisibilityOff

    dbs.SetupCode1Bank
    CALL nv.LimitFredVisibilityOff
    XOR A
    LD (jt.nightInvincible), A                  ; Flashlight off: Fred can be killed again.

    CALL ti.LoadTilemapPaletteForDay

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                     StartShockWave                       ;
;----------------------------------------------------------;
; Input:
;  - A: Preset, cw.SW_xxx.
;  - B: Epicenter, Layer 2 line (0-255).
;  - HL: Epicenter, column, not used for SW_RIP_D2.
StartShockWave

    LD D, A

    ; Shock wave switched off in SETUP.
    LD A, (cf.wave)
    OR A
    RET Z

    LD E, B

    ; Keep slot 6 as it was, callers run with different banks.
    LD BC, _GL_REG_SELECT_H243B
    LD A, _MMU_REG_SLOT6_H56
    OUT (C), A
    INC B                                       ; BC = $253B.
    IN A, (C)
    PUSH AF

    dbs.SetupCode1Bank
    PUSH HL
    PUSH DE
    LD A, D
    LD B, E
    CALL cw.Start
    POP DE
    POP HL

    ; Tank and grenade: a ring of sparks grows from the explosion.
    LD A, D
    CP cw.SW_RIP_D2
    JR Z, .noRing
    LD B, E
    CALL sr.Start
.noRing

    POP AF
    NEXTREG _MMU_REG_SLOT6_H56, A

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                 NightVisibilityFrameEnd                  ;
;----------------------------------------------------------;
; Called by the main loop after line 255, while the Copper idles. Uploads the night visibility Copper list if Fred has moved,
; or the shock wave and water list built by #CopperBuild.
NightVisibilityFrameEnd

    ; Keep slot 6 as it was.
    LD BC, _GL_REG_SELECT_H243B
    LD A, _MMU_REG_SLOT6_H56
    OUT (C), A
    INC B                                       ; BC = $253B.
    IN A, (C)
    PUSH AF

    dbs.SetupCode1Bank
    CALL cl.FrameEnd
    CALL nv.UploadPending
    CALL cl.LoopStart                           ; The main loop starts its next pass now.

    POP AF
    NEXTREG _MMU_REG_SLOT6_H56, A

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                       CopperBuild                        ;
;----------------------------------------------------------;
; Called by the main loop after the game logic. Builds the shock wave and water Copper list, #NightVisibilityFrameEnd
; uploads it below the screen.
CopperBuild

    ; Keep slot 6 as it was.
    LD BC, _GL_REG_SELECT_H243B
    LD A, _MMU_REG_SLOT6_H56
    OUT (C), A
    INC B                                       ; BC = $253B.
    IN A, (C)
    PUSH AF

    dbs.SetupCode1Bank
    CALL cl.Build
    CALL sr.Update

    POP AF
    NEXTREG _MMU_REG_SLOT6_H56, A

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                         NightEnds                        ;
;----------------------------------------------------------;
NightEnds

    ; #NextTodPalette moves the palette address to the next chunk after loading colors into the hardware. Now, we are after the last 
    ; transition step from day to night (night to day will start), and the palette address points to the memory containing the next step, 
    ; but there is no palette on that address. We have to move the back palette addresses by one palette so that it points to the last 
    ; palette containing colors for the darkest night.
    CALL btd.PrevTodPaletteAddr

    CALL NightBrightens1

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                     NextDayToNight                       ;
;----------------------------------------------------------;
; The function will be called when a night shifts to a day.
; Call sequence:
; A) NextDayToNight -> NextDayToNight -> .... -> NextDayToNight -> GOTO B).
; B) NextNightToDay -> NextNightToDay -> .... -> NextNightToDay -> ChangeToFullDay -> GOTO A).
NextDayToNight

    CALL btd.NextTodPalette

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                   NextNightToDay                         ;
;----------------------------------------------------------;
; The function will be called when a day shifts to a night.
NextNightToDay

    CALL btd.PrevTodPalette

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                    ChangeToFullDay                       ;
;----------------------------------------------------------;
; Called when the lighting condition has changed to a full day.
ChangeToFullDay

    CALL btd.ResetPaletteArrd
    CALL btd.LoadCurrentTodPalette

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                  HighScoreChanged                        ;
;----------------------------------------------------------;
HighScoreChanged

    CALL StoreGameData

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;----------------------------------------------------------;
;                   PRIVATE FUNCTIONS                      ;
;----------------------------------------------------------;
;----------------------------------------------------------;

;----------------------------------------------------------;
;                       _StartWater                        ;
;----------------------------------------------------------;
; Water reflection on levels with water in the background image, see #cr. Called for every level, #cr.Start decides: it looks
; up the level in #cr.waterLevels (src/crd_copper_reflection_data.asm), and does nothing when the entry is 0. That file is
; generated by tools/water_remap.py from its LEVELS (currently 04, 07, 08), which also gives the water in the level's image
; its own palette indices. To add or remove a level, change LEVELS and run the tool, do not edit the generated file.
_StartWater

    ; Water effect switched off in SETUP.
    LD A, (cf.water)
    OR A
    RET Z

    ; Keep slot 6 as it was.
    LD BC, _GL_REG_SELECT_H243B
    LD A, _MMU_REG_SLOT6_H56
    OUT (C), A
    INC B                                       ; BC = $253B.
    IN A, (C)
    PUSH AF

    dbs.SetupCode1Bank
    LD A, (ll.currentLevel)
    CALL cr.Start

    POP AF
    NEXTREG _MMU_REG_SLOT6_H56, A

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                      _GameOver                           ;
;----------------------------------------------------------;
_GameOver

    dbs.SetupCodeMusicBank
    CALL aml.MusicOff

    ; Save the song counter (and the rest) also when the score does not make it to the score board.
    CALL StoreGameData
    dbs.SetupCodeMusicBank                      ; #StoreGameData leaves slot 6 at Code1, restore it as before.

    CALL bm.HideImage
    CALL _HideGame

    CALL go.ShowGameOver
    CALL jl.ResetLives

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                        _HideGame                         ;
;----------------------------------------------------------;
_HideGame

    CALL ki.SetupKeyboardForMenu
    CALL sc.ResetClippings
    CALL NightLimitVisibilityOffNow
    CALL js.HideFredSprite
    CALL st.HideStars
    CALL jw.HideShots
    CALL jt.SetFredStateInactive
    CALL ti.ResetTilemapOffset
    CALL ki.ResetKeyboard
    CALL enc.HideEnemies
    CALL sp.ResetAllSprites

    dbs.SetupCodeMusicBank
    CALL aml.MusicOff

    CALL dbs.SetupAyFxsBank
    CALL af.AfxOff

    dbs.SetupRocketBank
    CALL roa.ResetAndDisableRocket
    CALL rof.ResetAndDisableFlyRocket

    dbs.SetupArrays2Bank
    CALL pi.ResetPickups

    CALL dbs.SetupEnemyDataBank
    CALL enu.DisableFuelThief

    CALL dbs.SetupFollowingEnemyBank
    CALL fe.DisableFollowingEnemies

    CALL ti.CleanAllTiles

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                       ENDMODULE                          ;
;----------------------------------------------------------;
    ENDMODULE