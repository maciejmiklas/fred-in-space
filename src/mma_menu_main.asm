/*
  Copyright (c) 2027 Maciej Miklas
  Licensed under the Apache License, Version 2.0. See the LICENSE file for details.
*/
;----------------------------------------------------------;
;                       Main Menu                          ;
;----------------------------------------------------------;
    MODULE mma

GAME_VERSION_OFFSET     = 40*30                 ; Version is in the last line.

EL_DIST                 = 40*3
EL_SDIST                = 40*1
TOP_OFS                 = 40*5
LOF                     = 7                     ; Menu entry offset from the left.
EL_DIF_GAP              = 40*1                  ; DIFFICULTY has its value on a second line, SETUP is one row lower.

    STRUCT MENU
TILE_OFFSET             DW                      ; Tile offset.
TEXT_POINT              DW                      ; Text pointer.
TEXT_SIZE               DB                      ; Length of menu text.
JET_X                   DB                      ; X postion of Fred pointing to active element.
JET_Y                   DB                      ; Y postion of Fred pointing to active element.
    ENDS

menuPos                 DB MENU_EL_MIN
MENU_EL_START           = 1                     ; START GAME
MENU_EL_LEVEL           = 2                     ; LEVEL SELECT
MENU_EL_SCORE           = 3                     ; HIGH SCORE
MENU_EL_KEYS            = 4                     ; IN GAME KEYS
MENU_EL_GAMEPLAY        = 5                     ; GAMEPLAY
MENU_EL_DIFFICULTY      = 6                     ; DIFFICULTY
MENU_EL_SETUP           = 7                     ; SETUP
MENU_EL_ABOUT           = 8                     ; ABOUT

MENU_EL_MIN             = MENU_EL_START
MENU_EL_MAX             = MENU_EL_ABOUT

;----------------------------------------------------------;
;                      LoadMainMenu                        ;
;----------------------------------------------------------;
LoadMainMenu

    _LoadSong aml.MUSIC_MAIN_MENU_D0

    LD A, MENU_EL_MIN
    LD (menuPos), A

    CALL SwitchToMainMenu

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                    SwitchToMainMenu                      ;
;----------------------------------------------------------;
SwitchToMainMenu

    CALL mc.Stop

    dbs.SetupCodeMusicBank
    CALL aml.MusicOff
    
    CALL js.HideFredSprite
    CALL ar.LoadMenuSprites
    CALL js.InitFredSprite
    CALL ti.CleanAllTiles
    CALL ar.LoadMenuTilemapSprites
    
    ; ##########################################
    ; Update menu state
    LD A, ms.MS_MENU_MAIN_D11
    CALL ms.SetMainState

    ; ##########################################
    ; Setup joystick
    CALL ki.ResetKeyboard

    LD DE, _JoyFire
    LD (ki.callbackFire), DE

    LD DE, _JoyDown
    LD (ki.callbackDown), DE

    LD DE, _JoyUp
    LD (ki.callbackUp), DE

    LD DE, _JoyLeft
    LD (ki.callbackLeft), DE

    LD DE, _JoyRight
    LD (ki.callbackRight), DE

    ; ##########################################
    LD A, (jt.difLevel)
    CP jt.DIF_EASY_D1
    CALL Z, _LoadMenuEasy

    CP jt.DIF_NORMAL_D2
    CALL Z, _LoadMenuNormal

    CP jt.DIF_HARD_D3
    CALL Z, _LoadMenuHard

    ; ##########################################
    ; Load game version
    LD BC, GAME_VERSION_OFFSET
    LD DE, gameVersion
    LD A, GAME_VERSION_SIZE
    CALL ti.PrintText

    ; ##########################################
    ; Setup Fred sprite
    CALL jt.SetFredStateInactive

    ; Fred is facing left
    XOR A
    SET gid.MOVE_LEFT_BIT_D0, A
    LD (gid.jetDirection), A

    LD A, js.SDB_HOVER
    CALL js.ChangeFredSpritePattern

    ; ##########################################
    CALL _LoadStaticMenuText
    CALL _SetIXToActiveMenu
    CALL _UpdateFredPostion
    CALL js.UpdateFredSpritePositionRotation
    CALL js.ShowFredSprite

    ; ##########################################
    ; Rainbow on the menu text.
    CALL mc.Start

    ; ##########################################
    ; Music on
    dbs.SetupCodeMusicBank
    CALL aml.MusicOn

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;----------------------------------------------------------;
;                   PRIVATE FUNCTIONS                      ;
;----------------------------------------------------------;
;----------------------------------------------------------;

;----------------------------------------------------------;
;                      _LoadMenuEasy                       ;
;----------------------------------------------------------;
_LoadMenuEasy
 
    dbs.SetupCodeMusicBank
    CALL aml.MusicOff

    ; ##########################################
    ; Hide current image.
    CALL bm.HideImageFade
    ; ##########################################
    ; Load palette.
    CALL ar.LoadEasyPalFile
    CALL bp.LoadDefaultPalette

    ; ##########################################
    ; Load background image.
    CALL ar.LoadMenuEasyImageFile
    CALL bm.CopyImageData

    ; ##########################################
    LD A, jt.DIF_EASY_D1
    LD (jt.difLevel), A

    ; ##########################################
    dbs.SetupArrays2Bank
    LD IX, db2.menuDifEasy
    CALL _PrintMenu

    ; ##########################################
    ; Music on
    dbs.SetupCodeMusicBank
    CALL aml.MusicOn

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                      _LoadMenuNormal                     ;
;----------------------------------------------------------;
_LoadMenuNormal

    ; Music off
    dbs.SetupCodeMusicBank
    CALL aml.MusicOff

    ; Hide current image
    CALL bm.HideImageFade

    ; ##########################################
    ; Load palette
    LD D, "m"
    LD E, "a"
    PUSH DE

    CALL ar.LoadBgPaletteFile
    CALL bp.LoadDefaultPalette

    POP DE

    ; ##########################################
    ; Load background image
    CALL ar.LoadBgImageFile
    CALL bm.CopyImageData

    ; ##########################################
    LD A, jt.DIF_NORMAL_D2
    LD (jt.difLevel), A

    ; ##########################################
    dbs.SetupArrays2Bank
    LD IX, db2.menuDifNorm
    CALL _PrintMenu

    ; ##########################################
    ; Music on
    dbs.SetupCodeMusicBank
    CALL aml.MusicOn

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                      _LoadMenuHard                       ;
;----------------------------------------------------------;
_LoadMenuHard
 
    ; Music off
    dbs.SetupCodeMusicBank
    CALL aml.MusicOff

    ; Hide current image
    CALL bm.HideImageFade

    ; ##########################################
    ; Load palette
    CALL ar.LoadHardPalFile
    CALL bp.LoadDefaultPalette

    ; ##########################################
    ; Load background image
    CALL ar.LoadMenuHardImageFile
    CALL bm.CopyImageData

    ; ##########################################
    LD A, jt.DIF_HARD_D3
    LD (jt.difLevel), A

    ; ##########################################
    dbs.SetupArrays2Bank
    LD IX, db2.menuDifHard
    CALL _PrintMenu

    ; ##########################################
    ; Music on
    dbs.SetupCodeMusicBank
    CALL aml.MusicOn

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                       _PrintMenu                         ;
;----------------------------------------------------------;
; Input:
;  - IX: Pointer to #MENU
_PrintMenu

    LD BC, (IX + MENU.TILE_OFFSET)
    LD DE, (IX + MENU.TEXT_POINT)
    LD A, (IX + MENU.TEXT_SIZE)
    CALL ti.PrintText

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                   _SetIXToActiveMenu                     ;
;----------------------------------------------------------;
_SetIXToActiveMenu
    dbs.SetupArrays2Bank

    ; Load into DE "current position" * "menu size"
    LD A, (menuPos)
    DEC A
    LD D, A
    LD E, MENU
    MUL D, E
    
    LD IX, db2.mainMenuEl
    ADD IX, DE                                  ; Move IX to current menu position (IX + #menuPos * #MENU)

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                   _UpdateSelection                       ;
;----------------------------------------------------------;
_UpdateSelection

    CALL _SetIXToActiveMenu
    CALL _UpdateFredPostion

    LD A, js.SDB_T_KO
    CALL js.ChangeFredSpritePattern

    _AFX af.FX_MENU_MOVE

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                  _UpdateFredPostion                       ;
;----------------------------------------------------------;
; Input:
;  - IX: Pointer to currently selected #MENU
_UpdateFredPostion

    ; Set X Fred position.
    LD D, 0
    LD E, (IX + MENU.JET_X)
    LD (jpo.jetX), DE
 
    ; Set Y Fred position.
    LD A, (IX + MENU.JET_Y)
    LD (jpo.jetY), A

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                 _LoadStaticMenuText                      ;
;----------------------------------------------------------;
_LoadStaticMenuText

    dbs.SetupArrays2Bank

    LD B, db2.MAIN_MENU_EL_SIZE
    LD IX, db2.mainMenuEl
.elementLoop
    PUSH BC

    CALL _PrintMenu

    ; Move IX to next #MENU
    LD DE, IX
    ADD DE, MENU
    LD IX, DE

    POP BC
    DJNZ .elementLoop

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                       _JoyRight                          ;
;----------------------------------------------------------;
_JoyRight

    LD A, (menuPos)
    CP MENU_EL_DIFFICULTY
    CALL Z, _DifficultyUp

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                       _JoyLeft                           ;
;----------------------------------------------------------;
_JoyLeft

    LD A, (menuPos)
    CP MENU_EL_DIFFICULTY
    CALL Z, _DifficultyDown

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                         _JoyUp                           ;
;----------------------------------------------------------;
_JoyUp

    ; Decrement #menuPos
    LD A, (menuPos)
    DEC A
    CP MENU_EL_MIN-1
    JR NZ, .afterActiveReset
    LD A, MENU_EL_MAX
.afterActiveReset
    LD (menuPos), A

    ; ##########################################
    CALL _UpdateSelection

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                        _JoyDown                          ;
;----------------------------------------------------------;
_JoyDown

    ; Increment #menuPos
    LD A, (menuPos)
    INC A
    CP MENU_EL_MAX+1
    JR NZ, .afterActiveReset
    LD A, MENU_EL_MIN
.afterActiveReset
    LD (menuPos), A

    ; ##########################################
    CALL _UpdateSelection

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                        _JoyFire                          ;
;----------------------------------------------------------;
_JoyFire

    ; Each action below either leaves the main menu or reloads palettes, so the Copper has to stop first.
    CALL mc.Stop

    LD A, (menuPos)

    ; ##########################################
    ; Start game
    CP MENU_EL_START
    JR NZ, .notStartGame
    CALL gc.StartGameWithIntro
    RET
.notStartGame

    ; ##########################################
    ; Start game
    CP MENU_EL_LEVEL
    JR NZ, .notLevelSelect
    CALL mml.LoadMenuLevelSelect
    RET
.notLevelSelect

    ; ##########################################
    ; Show high score
    CP MENU_EL_SCORE
    JR NZ, .notScore
    CALL mms.LoadMenuScore
    RET
.notScore

    ; ##########################################
    ; Show game keys
    CP MENU_EL_KEYS
    JR NZ, .notKeys
    CALL mmn.LoadMenuKeys
    RET
.notKeys

    ; ##########################################
    ; Show gameplay
    CP MENU_EL_GAMEPLAY
    JR NZ, .notGameplay
    CALL mmn.LoadMenuGameplay
    RET
.notGameplay

    ; ##########################################
    ; Difficulty up
    CP MENU_EL_DIFFICULTY
    JR NZ, .notDifficulty
    CALL _DifficultyUp
    RET
.notDifficulty

    ; ##########################################
    ; Show setup
    CP MENU_EL_SETUP
    JR NZ, .notSetup
    CALL mmo.LoadMenuSetup
    RET
.notSetup

    ; ##########################################
    ; Show about
    CP MENU_EL_ABOUT
    JR NZ, .notAbout
    CALL mmb.LoadMenuAbout
    RET
.notAbout

    ; ##########################################
    ; Wrong key hit, play sound
    CALL mc.Start
    _AFX af.FX_JET_KILL

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                     _DifficultyUp                        ;
;----------------------------------------------------------;
_DifficultyUp

    LD A, (jt.difLevel)
    CP jt.DIF_HARD_D3
    JR Z, .overflow
    INC A
    LD (jt.difLevel), A
    CALL _SetupDifficulty
    RET
.overflow
    LD A, jt.DIF_EASY_D1
    LD (jt.difLevel), A
    CALL _SetupDifficulty

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                    _DifficultyDown                       ;
;----------------------------------------------------------;
_DifficultyDown

    LD A, (jt.difLevel)
    CP jt.DIF_EASY_D1
    JR Z, .overflow
    DEC A
    LD (jt.difLevel), A
    CALL _SetupDifficulty
    RET
.overflow
    LD A, jt.DIF_HARD_D3
    LD (jt.difLevel), A
    CALL _SetupDifficulty

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                   _SetupDifficulty                       ;
;----------------------------------------------------------;
_SetupDifficulty

    ; Loading the new background reloads palettes, the Copper must not touch palette registers meanwhile.
    CALL mc.Stop
    CALL _LoadDifficultyMenu
    CALL mc.Start

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                  _LoadDifficultyMenu                     ;
;----------------------------------------------------------;
_LoadDifficultyMenu
    CALL gc.DifficultyChange

    LD A, js.SDB_T_KO
    CALL js.ChangeFredSpritePattern

    LD A, (jt.difLevel)
    CP jt.DIF_EASY_D1
    JR NZ, .notEasy
    CALL _LoadMenuEasy
    RET
.notEasy

    LD A, (jt.difLevel)
    CP jt.DIF_NORMAL_D2
    JR NZ, .notNormal
    CALL _LoadMenuNormal
    RET
.notNormal

    LD A, (jt.difLevel)
    CP jt.DIF_HARD_D3
    JR NZ, .notHard
    CALL _LoadMenuHard
    RET
.notHard

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                       ENDMODULE                          ;
;----------------------------------------------------------;
    ENDMODULE