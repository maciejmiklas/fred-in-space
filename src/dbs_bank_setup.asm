/*
  Copyright (c) 2027 Maciej Miklas
  Licensed under the Apache License, Version 2.0. See the LICENSE file for details.
*/
;----------------------------------------------------------;
;                      Bank Setup                          ;
;----------------------------------------------------------;
    MODULE dbs

; We hold two background images in RAM: Image A and Image B. Image A is the original image read from the file. Image B is the image being 
; displayed. It was set using: "NEXTREG _DC_REG_L2_BANK_H12, BM_16KBANK_D9" (16K bank 9 = 8k bank 18).
; This is necessary because Image B moves with Fred and hides behind the horizon. We replace image lines with black. Once Fred moves in 
; the opposite direction, we have to copy the original image line from A to B.

; Bank organization:
;  - 18-27: Game background image
;  - 28:    Arrays 1
;  - 29:    Arrays 2
;  - 30:    Following enemies
;  - 31:    Pattern enemies
;  - 32:    FX sound
;  - 33:    AY music code
;  - 34:    Tile animation
;  - 35:    Game data storage
;  - 70:    Layer 2 brightness palettes
;  - 71-72: Game sprites. Load sprites (16KB) into 2 banks mapping it to slot 6,7
;  - 73-82: Game background
;  - 83-84: 16KiB tilemap
;  - 85:    Empty image
;  - 86:    Layer 2 pallettes
;  - 87:    Tilemap pallettes
;  - 88:    music binary
;  - 80-129 preloaded music

BMB_ST_BANK_S7_D18      = 18                    ; Slot 7. Start of displayed Layer 2 image.
BMB_END_BANK_S7_D27     = 27                    ; Last background bank (inclusive).

; ################## Game Code #################
ARR1_BANK_S7_D28        = 28                    ; Slot 7, bank for arrays, slot 6.
ARR2_BANK_S7_D29        = 29                    ; Slot 7, bank for arrays, slot 6.
F_ENEMY_BANK_S6_B30     = 30                    ; Slot 6, following Enemies.
ENEMY_BANK_S6_B31       = 31                    ; Slot 6, pattern/single/thief enemy.
AY_FX_S6_D32            = 32                    ; Slot 6, FX sound.
AY_MCODE_S6_D33         = 33                    ; Slot 6, music code, music binary is in AY_MCODE_S6_D33.
TILE_ANIMATION_D34      = 34                    ; Slot 6, tile animation.
CODE1_S6_D35            = 35                    ; Slot 6, game data storage.
ROCKET_S6_D36           = 36                    ; Slot 6, rocket.

; ################ Dynamic Data #################
PAL2_BR_BANK_S7_D70     = 70                    ; Slot 7. Layer 2 brightness change for pallettes from PAL2_BANK_S6_D86.
SPR_BANK1_S6_D71        = 71
SPR_BANK2_S7_D72        = 72

; Original background image (all values inclusive), Slot 6, background image has 80KiB (320x256), taking 10 banks.
BM_BANKS_D10            = 10                    ; Background image occupies 10 8K banks from 72 to 82 (starts on 16K bank 9, uses 5 16K banks).
BMA_ST_BANK_S6_D73      = 73
BMA_EN_BANK_S6_D82  = BMA_ST_BANK_S6_D73+BM_BANKS_D10-1; -1 because inclusive.
    ASSERT BMA_EN_BANK_S6_D82 == 82

LONG_TI_BANK1_S6_D82    = 83                    ; Slot 6, tilemap up to 16KiB.
LONG_TI_BANK2_S7_D84    = 84                    ; Slot 7.
EMPTY_IMG_S6_D85        = 85                    ; Slot 6, empty image.
PAL2_BANK_S6_D86        = 86                    ; Slot 6. Layer 2 pallettes.
PAL_TI_BANK_S6_D87      = 87                    ; Slot 6. Tilemap pallettes.
AY_MBIN_S7_D88          = 88                    ; Slot 7, music binary, code is in AY_MCODE_S6_D33.

; Music preloads 40 titles into 40 banks, for fast switching during the game.
AY_MIBIN_S7_ST_D89      = 89                   ; Slot 7, music binary, code is in AY_MCODE_S6_D33.
AY_MIBIN_S7_EN_D129     = 129
AY_MI_BANKS_40          = AY_MIBIN_S7_EN_D129 - AY_MIBIN_S7_ST_D89
    ASSERT AY_MI_BANKS_40 = 40
ingameMusicBank         DB AY_MIBIN_S7_ST_D89

currentEnemyBank        DB ENEMY_BANK_S6_B31

;----------------------------------------------------------;
;                  ResetInGameMusicBank                    ;
;----------------------------------------------------------;
; Return:
;  - A: current game music bank for pt3 -1.
ResetInGameMusicBank

    LD A, AY_MIBIN_S7_ST_D89-1
    LD (ingameMusicBank), A

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                  NextInGameMusicBank                     ;
;----------------------------------------------------------;
; Return:
;  - A: current game music bank for pt3.
NextInGameMusicBank

    LD A, (ingameMusicBank)
    INC A
    CP AY_MIBIN_S7_EN_D129                     ; Only 40 banks are preloaded: 89-128.
    JR NZ, .afterBankInc
    LD A, AY_MIBIN_S7_ST_D89
.afterBankInc
    LD (ingameMusicBank), A

    RET                                         ; ## END of the function ## 

;----------------------------------------------------------;
;                 dbs.SetupCodeMusicBank                   ;
;----------------------------------------------------------;
    MACRO dbs.SetupCodeMusicBank

    NEXTREG _MMU_REG_SLOT6_H56, dbs.AY_MCODE_S6_D33 ; music ode

    ENDM                                        ; ## END of the macro ##

;----------------------------------------------------------;
;                  SetupInGameMusicBank                    ;
;----------------------------------------------------------;
; Return:
;  - A: current game music bank for pt3.
SetupInGameMusicBank

   dbs.SetupCodeMusicBank

    LD A, (ingameMusicBank)
    NEXTREG _MMU_REG_SLOT7_H57, A               ; Binary loaded from file

    RET                                         ; ## END of the function ## 

;----------------------------------------------------------;
;                   SetupMusicCommonBank                   ;
;----------------------------------------------------------;
SetupMusicCommonBank

    dbs.SetupCodeMusicBank
    NEXTREG _MMU_REG_SLOT7_H57, AY_MBIN_S7_D88  ; Binary loaded from file

    RET                                         ; ## END of the function ## 

;----------------------------------------------------------;
;                    SetupRocketBank                       ;
;----------------------------------------------------------;
    MACRO dbs.SetupRocketBank

    NEXTREG _MMU_REG_SLOT6_H56, dbs.ROCKET_S6_D36

    ENDM                                        ; ## END of the macro ##

;----------------------------------------------------------;
;                    SetupCode1Bank                        ;
;----------------------------------------------------------;
    MACRO dbs.SetupCode1Bank

    NEXTREG _MMU_REG_SLOT6_H56, dbs.CODE1_S6_D35

    ENDM                                        ; ## END of the macro ##

;----------------------------------------------------------;
;                    SetupCode1Bank                        ;
;----------------------------------------------------------;
SetupCode1Bank

    dbs.SetupCode1Bank

    RET                                         ; ## END of the function ## 

;----------------------------------------------------------;
;                  SetupCurrentEnemyBank                   ;
;----------------------------------------------------------;
SetupCurrentEnemyBank

    LD A, (currentEnemyBank)
    NEXTREG _MMU_REG_SLOT6_H56, A

    RET                                         ; ## END of the function ## 

;----------------------------------------------------------;
;                SetupFollowingEnemyBank                   ;
;----------------------------------------------------------;
SetupFollowingEnemyBank

    LD A, F_ENEMY_BANK_S6_B30
    NEXTREG _MMU_REG_SLOT6_H56, A
    LD (currentEnemyBank), A

    RET                                         ; ## END of the function ## 

;----------------------------------------------------------;
;                  SetupEnemyDataBank                      ;
;----------------------------------------------------------;
SetupEnemyDataBank

    LD A, ENEMY_BANK_S6_B31
    NEXTREG _MMU_REG_SLOT6_H56, A
    LD (currentEnemyBank), A

    RET                                         ; ## END of the function ## 

;----------------------------------------------------------;
;                  SetupEmptyImageBank                     ;
;----------------------------------------------------------;
    MACRO dbs.SetupEmptyImageBank

    NEXTREG _MMU_REG_SLOT6_H56, dbs.EMPTY_IMG_S6_D85

    ENDM                                        ; ## END of the macro ##

;----------------------------------------------------------;
;                  SetupTileAnimationBank                  ;
;----------------------------------------------------------;
    MACRO dbs.SetupTileAnimationBank

    NEXTREG _MMU_REG_SLOT6_H56, dbs.TILE_ANIMATION_D34

    ENDM                                        ; ## END of the macro ## 

;----------------------------------------------------------;
;                     SetupAyFxsBank                       ;
;----------------------------------------------------------;
    MACRO dbs.SetupAyFxsBank

    NEXTREG _MMU_REG_SLOT6_H56, dbs.AY_FX_S6_D32 ; Code and effects.afb

    ENDM                                        ; ## END of the macro ## 

;----------------------------------------------------------;
;                     SetupAyFxsBank                       ;
;----------------------------------------------------------;
SetupAyFxsBank

    dbs.SetupAyFxsBank

    RET                                         ; ## END of the function ## 

;----------------------------------------------------------;
;                 Setup16KTilemapBank                      ;
;----------------------------------------------------------;
Setup16KTilemapBank

    NEXTREG _MMU_REG_SLOT6_H56, LONG_TI_BANK1_S6_D82
    NEXTREG _MMU_REG_SLOT7_H57, LONG_TI_BANK2_S7_D84

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                  Setup8KTilemapBank                      ;
;----------------------------------------------------------;
    MACRO dbs.Setup8KTilemapBank

    NEXTREG _MMU_REG_SLOT7_H57, dbs.LONG_TI_BANK2_S7_D84

    ENDM                                        ; ## END of the macro ## 

;----------------------------------------------------------;
;                   SetupSpritesBank                       ;
;----------------------------------------------------------;
SetupSpritesBank

    NEXTREG _MMU_REG_SLOT6_H56, SPR_BANK1_S6_D71
    NEXTREG _MMU_REG_SLOT7_H57, SPR_BANK2_S7_D72

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                     SetupArrays1Bank                     ;
;----------------------------------------------------------;
    MACRO dbs.SetupArrays1Bank

    NEXTREG _MMU_REG_SLOT7_H57, dbs.ARR1_BANK_S7_D28

    ENDM                                        ; ## END of the macro ## 

;----------------------------------------------------------;
;                   SetupArrays2Bank                       ;
;----------------------------------------------------------;
    MACRO dbs.SetupArrays2Bank

    NEXTREG _MMU_REG_SLOT7_H57, dbs.ARR2_BANK_S7_D29

    ENDM                                        ; ## END of the macro ## 

;----------------------------------------------------------;
;                  SetupBgPaletteBank                      ;
;----------------------------------------------------------;
SetupBgPaletteBank

    ; Memory bank (8KiB) containing layer 2 palette data
    NEXTREG _MMU_REG_SLOT6_H56, PAL2_BANK_S6_D86

    ; Memory bank (8KiB) containing layer 2 palettes with brightness for times of the day
    NEXTREG _MMU_REG_SLOT7_H57, PAL2_BR_BANK_S7_D70
    
    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                  SetupTiPaletteBank                      ;
;----------------------------------------------------------;
    MACRO dbs.SetupTiPaletteBank

    NEXTREG _MMU_REG_SLOT6_H56, dbs.PAL_TI_BANK_S6_D87

    ENDM                                        ; ## END of the macro ## 

;----------------------------------------------------------;
;                       ENDMODULE                          ;
;----------------------------------------------------------;
    ENDMODULE
