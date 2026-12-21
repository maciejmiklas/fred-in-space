/*
  Copyright (c) 2027 Maciej Miklas
  Licensed under the Apache License, Version 2.0. See the LICENSE file for details.
*/
;----------------------------------------------------------;
;                   Vortex Tracker II                      ;
;----------------------------------------------------------;
    MODULE aml
    ; TO USE THIS MODULE: CALL dbs.SetupMusicCommonBank or SetupInGameMusicBank or dbs.SetupCodeMusicBank

; Counter for game music from assets\snd.
gameMusicCnt            DB MUSIC_GAME_FIRST_D4

MUSIC_MAIN_MENU_D0      = 0
MUSIC_INTRO_D1          = 1
MUSIC_GAME_OVER_D2      = 2
MUSIC_HIGH_SCORE_D3     = 3
MUSIC_GAME_FIRST_D4     = 4                     ; Songs below are not in-game songs.

NEXT_MUSIC_SEC          = 180
nextMusicTimeCnt        DB NEXT_MUSIC_SEC

;----------------------------------------------------------;
;                    MusicTimerTick                        ;
;----------------------------------------------------------;
MusicTimerTick

    LD A, (am.musicState)
    CP am.MUSIC_ST_OFF_D0
    RET Z

    LD A, (nextMusicTimeCnt)
    CP 0
    JR Z, .resetCnt
    DEC A
    LD (nextMusicTimeCnt), A
    RET
.resetCnt
    CALL NextGameSong

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                       FlipOnOff                          ;
;----------------------------------------------------------;
FlipOnOff

    LD A, (am.musicState)
    CP am.MUSIC_ST_ON_D1
    JR Z, .isOn
    CALL MusicOn
    RET
.isOn
    CALL MusicOff

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                         MusicOn                          ;
;----------------------------------------------------------;
MusicOn

    LD A, am.MUSIC_ST_ON_D1
    LD (am.musicState), A

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                         MusicOff                         ;
;----------------------------------------------------------;
MusicOff

    CALL am.MuteMusic

    XOR A
    LD BC, _GL_REG_SOUND_HFFFD
    OUT (C), A

    LD A, am.MUSIC_ST_OFF_D0
    LD (am.musicState), A

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                       LoadSong                           ;
;----------------------------------------------------------;
;  - A: song number from "assets/snd/xx.pt3", #GAME_MUSIC_MIN_D1 - #GAME_MUSIC_MAX_D25.
LoadSong

    PUSH AF
    CALL MusicOff
    POP AF

    CALL ar.LoadMusicFile
    CALL am.InitMusic

    CALL MusicOn

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                       NextGameSong                       ;
;----------------------------------------------------------;
NextGameSong

    CALL MusicOff

    LD A, NEXT_MUSIC_SEC
    LD (nextMusicTimeCnt), A

    LD A, (gameMusicCnt)
    CALL _IncGameSong
    LD (gameMusicCnt), A

    CALL dbs.NextInGameMusicBank
    CALL dbs.SetupInGameMusicBank
    CALL am.InitMusic

    CALL MusicOn

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                    PreloadIngameMusic                    ;
;----------------------------------------------------------;
PreloadIngameMusic

    CALL dbs.ResetInGameMusicBank

    LD A, (gameMusicCnt)
    LD C, A

    LD B, dbs.AY_MI_BANKS_40
.loop

    CALL ut.Loading

    PUSH BC

    CALL dbs.NextInGameMusicBank
    LD B, A
    LD A, C
    CALL ar.LoadMusicBankFile

    POP BC

    ; Increment song numnber for #LoadMusicBankFile
    LD A, C
    CALL _IncGameSong
    LD C, A
    DJNZ .loop

    CALL dbs.ResetInGameMusicBank

    CALL ut.LoadingEnd

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                      _IncGameSong                        ;
;----------------------------------------------------------;
; Input/Return:
;  - A: song number, incremented. After 255 it wraps to #MUSIC_GAME_FIRST_D4, skipping the menu songs 0-3.
_IncGameSong

    INC A
    CP MUSIC_GAME_FIRST_D4
    RET NC
    LD A, MUSIC_GAME_FIRST_D4

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                       ENDMODULE                          ;
;----------------------------------------------------------;
    ENDMODULE