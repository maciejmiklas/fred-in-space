/*
  Copyright (c) 2027 Maciej Miklas
  Licensed under the Apache License, Version 2.0. See the LICENSE file for details.
*/
;----------------------------------------------------------;
;                         Main File                        ;
;----------------------------------------------------------;
STACK_SIZE              = 50

    DEVICE ZXSPECTRUMNEXT                       ; Allow the Next paging and instructions.
    ORG _RAM_SLOT4_STA_H8000 + STACK_SIZE       ; Stack starts at 8000.

    ;DEFINE PERFORMANCE  1                        ; Enable perofrmance info
    ;DEFINE DEBUG_BAR    1                        ; Enable debug bar
    ;DEFINE DEBUG         1

; When enabled, the #endLine will contain the scan line after the game has been rendered. Rendering always starts at line 0.
    IFDEF PERFORMANCE
UPDATE_REFRESH          = 10
UPDATE_REFRESH_MAX      = 18
endLine                 DB 0
endLineMax              DB 0
endLineCnt              DB UPDATE_REFRESH
endLineMaxCnt           DB UPDATE_REFRESH_MAX
    ENDIF

start
    DI                                          ; Disable Interrupts, use wait_for_scanline instead.
    NEXTREG _GL_REG_TURBO_H07, %00000011        ; Switch to 28MHz.

    IFNDEF DEBUG
    NEXTREG _GL_REG_PERIPHERAL2_H06, %10000000  ; Disable NMI menu
    ENDIF

    NEXTREG _PERIPHERAL_01_H05, %01'01'1'0'1'1  ; MD1 on port 1 and 2, 50 Hz, scandoubler on.

    CALL dbs.SetupAyFxsBank
    CALL af.SetupAyFx

    CALL gc.SetupSystem

    CALL dbs.SetupCode1Bank
    CALL so.ReadFromSd

    ; If the checksum fails, we display a STOP sign, and the game does not load. 
    JP Z, .checksumOk

    LD D, "s"
    LD E, "t"
    PUSH DE
    CALL ar.LoadBgPaletteFile
    CALL bp.LoadDefaultPalette
    POP DE

    CALL ar.LoadBgImageFile
    CALL bm.CopyImageData
.checksumDeadLoop
    JR .checksumDeadLoop
.checksumOk

    CALL dbs.SetupCode1Bank
    CALL so.WriteToSd

    CALL cf.ReadConfig                          ; fred.cfg, created with the defaults if missing.

    ; CALL dbs.SetupMusicCommonBank: CALL aml.MusicOff: CALL aml.PreloadIngameMusic ; set AY_MI_BANKS_40 to 3
    ; LD A, 3: LD (ll.currentLevel), A: CALL gc.LoadCurrentLevel

    CALL gc.LoadMainMenu
    JR mainLoop

;----------------------------------------------------------;
;                 _ReadPerformance                         ;
;----------------------------------------------------------;
    MACRO _ReadPerformance

    IFDEF PERFORMANCE

    ; Update #endLine every few loops
    DECA endLineCnt
    JR NZ, .endPer                              ; Jump if A != 0
    LD A, UPDATE_REFRESH
    LD (endLineCnt), A

    ; Reset #endLineMax to 0 every few loops
    DECA endLineMaxCnt
    JR NZ, .afterMaxReset                       ; Jump if A != 0
    LD A, UPDATE_REFRESH_MAX
    LD (endLineMaxCnt), A
    XOR A
    LD (endLineMax), A
.afterMaxReset

    ; Read end line.
    LD  A, $1F
    LD  BC, $243B
    OUT (C),A
    INC B
    IN A,(C)
    LD (endLine), A

    LD B, A
    LD A, (endLineMax)
    LD C, A
    LD A, B
    CP C
    JR C, .endPer
    LD (endLineMax), A
.endPer
    ENDIF

    ENDM                                        ; ## END of the macro ##

;----------------------------------------------------------;
;                      Main Loop                           ;
;----------------------------------------------------------;
; One pass per frame, synced only to line 255. The game starts right after the uploads below the screen, so it moves the
; background and the sprites while the bottom border is drawn, not while the picture is. Do not also wait for line 0: it
; would take 56 lines from the game and move its screen updates into the picture.
mainLoop

    CALL ml.MainLoop
    CALL gc.CopperBuild                         ; In-game Copper list, uploaded below the screen.
    _ReadPerformance

    CALL sc.WaitForBottomScanline
    CALL gc.NightVisibilityFrameEnd             ; Below the screen, after the last Copper entry: upload the new Copper lists.
    JR mainLoop

;----------------------------------------------------------;
;                       Includes                           ;
;----------------------------------------------------------;

    INCLUDE "_constants.asm"
    INCLUDE "_macros.asm"
    INCLUDE "dbs_bank_setup.asm"
    INCLUDE "gid_game_input_data.asm"
    INCLUDE "gi_game_input.asm"
    INCLUDE "tx_text.asm"
    INCLUDE "ti_tiles.asm"
    INCLUDE "ut_util.asm"
    INCLUDE "mld_main_loop_data.asm"
    INCLUDE "gc_game_cmd.asm"
    INCLUDE "er_error.asm"
    INCLUDE "fi_file_io.asm"
    INCLUDE "ar_asset_reader.asm"
    INCLUDE "ll_level_loader.asm"
    INCLUDE "st_stars.asm"
    INCLUDE "bm_bitmap.asm"
    INCLUDE "bp_bitmap_palette.asm"
    INCLUDE "btd_tod_palette.asm"
    INCLUDE "gb_game_bar.asm"
    INCLUDE "sc_screen.asm"
    INCLUDE "sp_sprite.asm"
    INCLUDE "jt_fred_state.asm"
    INCLUDE "jpo_fred_position.asm"
    INCLUDE "jco_fred_collision.asm"
    INCLUDE "js_fred_sprite.asm"
    INCLUDE "pl_platform.asm"
    INCLUDE "bg_background.asm"
    INCLUDE "jm_fred_move.asm"
    INCLUDE "jw_fred_weapon.asm"
    INCLUDE "td_times_of_day.asm"
    INCLUDE "jo_jetpack_overheat.asm"
    INCLUDE "li_level_intro.asm"
    INCLUDE "ki_keyboard_input.asm"
    INCLUDE "ms_main_state.asm"
    INCLUDE "mma_menu_main.asm"
    INCLUDE "mc_menu_copper.asm"
    INCLUDE "mmn_menu_manual.asm"
    INCLUDE "mml_menu_level.asm"
    INCLUDE "mms_menu_score.asm"
    INCLUDE "mmb_menu_about.asm"
    INCLUDE "mmo_menu_setup.asm"
    INCLUDE "cf_config.asm"
    INCLUDE "sc_score.asm"
    INCLUDE "pi_pickups.asm"
    INCLUDE "jl_fred_lives.asm"
    INCLUDE "go_game_over.asm"
    INCLUDE "dr_demo_over.asm"
    INCLUDE "gr_grenade.asm"
    INCLUDE "enur_enemy_fuel_thief_roc.asm"
    INCLUDE "enc_enemy_cmd.asm"
    INCLUDE "ml_main_loop.asm"
    ;INCLUDE "deb_debugger.asm"
    ASSERT $ <= _RAM_SLOT6_STA_HC000            ; Main code must stay in slots 4-5, slots 6-7 are swapped between banks.
    
    ; Imports below use ORG and dedicated memory bank!

    ; ################ BANK 28 ################
    ; Before using it call #dbs.SetupArrays1Bank
    MMU _RAM_SLOT7, dbs.ARR1_BANK_S7_D28
    ORG _RAM_SLOT7_STA_HE000
    INCLUDE "db1_data_arrays1.asm"
    ASSERT $$ == dbs.ARR1_BANK_S7_D28

    ; ################ BANK 29 ################
    ; Before using it call #dbs.SetupArrays2Bank
    MMU _RAM_SLOT7, dbs.ARR2_BANK_S7_D29
    ORG _RAM_SLOT7_STA_HE000
    INCLUDE "db2_data_arrays2.asm"
    INCLUDE "lzd_laser_sound_data.asm"
    ASSERT $$ == dbs.ARR2_BANK_S7_D29

    ; ################ BANK 30 ################
    ; TO USE THIS MODULE: CALL dbs.SetupFollowingEnemyBank
    MMU _RAM_SLOT6, dbs.F_ENEMY_BANK_S6_B30
    ORG _RAM_SLOT6_STA_HC000
    INCLUDE "fe_following_enemy.asm"
    INCLUDE "fed_following_enemy_data.asm"

    ; ################ BANK 31 ################
    ; TO USE THIS MODULE: CALL dbs.SetupEnemyDataBank
    MMU _RAM_SLOT6, dbs.ENEMY_BANK_S6_B31
    ORG _RAM_SLOT6_STA_HC000
    INCLUDE "ena_enemy_data.asm"
    INCLUDE "enf_enemy_formation.asm"
    INCLUDE "enp_enemy_pattern.asm"
    INCLUDE "ens_enemy_single.asm"
    INCLUDE "enu_enemy_fuel_thief.asm"
    ASSERT $$ == dbs.ENEMY_BANK_S6_B31

    ; ################ BANK 32 #################
    ; TO USE THIS MODULE: dbs.SetupAyFxsBank
    MMU _RAM_SLOT6, dbs.AY_FX_S6_D32
    ORG _RAM_SLOT6_STA_HC000
    INCLUDE "af_audio_fx1.asm"
    INCLUDE "af_audio_fx2.asm"
    INCLUDE "af_audio_fx.asm"
    ASSERT $$ == dbs.AY_FX_S6_D32

    ; ################ BANK  33 ################
    ; TO USE THIS MODULE: CALL dbs.SetupMusicCommonBank or SetupInGameMusicBank or dbs.SetupCodeMusicBank
    MMU _RAM_SLOT6, dbs.AY_MCODE_S6_D33
    ORG _RAM_SLOT6_STA_HC000
    INCLUDE "am_audio_music.asm"
    INCLUDE "aml_audio_music_loader.asm"
    ASSERT $$ == dbs.AY_MCODE_S6_D33

    ; ################ BANK  34 ################
    ; TO USE THIS MODULE: dbs.SetupTileAnimationBank
    MMU _RAM_SLOT6, dbs.TILE_ANIMATION_D34
    ORG _RAM_SLOT6_STA_HC000
    INCLUDE "ta_tile_animation.asm"
    INCLUDE "tad_tile_animation_data.asm"
    ASSERT $$ == dbs.TILE_ANIMATION_D34

    ; ################ BANK  35 ################
    ; TO USE THIS MODULE: dbs.SetupCode1Bank
    MMU _RAM_SLOT6, dbs.CODE1_S6_D35
    ORG _RAM_SLOT6_STA_HC000
    INCLUDE "so_storage.asm"
    INCLUDE "nv_night_visibility.asm"
    INCLUDE "cw_copper_wave.asm"
    INCLUDE "cr_copper_reflection.asm"
    INCLUDE "cl_copper_list.asm"
    INCLUDE "lz_laser_sound.asm"
    ASSERT $$ == dbs.CODE1_S6_D35

    ; ################ BANK  36 ################
    ; TO USE THIS MODULE: dbs.SetupRocketBank
    MMU _RAM_SLOT6, dbs.ROCKET_S6_D36
    ORG _RAM_SLOT6_STA_HC000
    INCLUDE "roa_rocket_assembly.asm"
    INCLUDE "ro_rocket.asm"
    INCLUDE "rod_rocket_data.asm"
    INCLUDE "rof_rocket_fly.asm"
    INCLUDE "ros_rocket_stars.asm"
    INCLUDE "rot_rocket_meteors.asm"
    INCLUDE "rotd_rocket_meteors_data.asm"
    ASSERT $$ == dbs.ROCKET_S6_D36

;----------------------------------------------------------;
;                      sjasmplus                           ;
;----------------------------------------------------------;
; https://z00m128.github.io/sjasmplus/documentation.html

    CSPECTMAP "FredInSpace.map"                      ; Generate a map file for use with Cspect.

    ; This sets the name of the project, the start address, and the initial stack pointer.
    SAVENEX OPEN "FredInSpace.nex", start, _RAM_SLOT4_STA_H8000

    ; This asserts the minimum core version.
    SAVENEX CORE 3,0,0

    ; SAVENEX CFG <border 0..7>[,<fileHandle 0/1/$4000+>[,<PreserveNextRegs 0/1>[,<2MbRamReq 0/1>]]].
    SAVENEX CFG 0,0,0,0

    ; Generate the Nex file automatically based on which pages you use.
    SAVENEX AUTO
    SAVENEX CLOSE