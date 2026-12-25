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

; Soft transition between in-game songs: #MusicTimerTick starts a fade-out, #FadeTick lowers the volume step by step,
; switches to the next song when it is silent, and fades the new song in. #ApplyFade takes #fadeAtt off the AY volumes.
FADE_NONE_D0            = 0
FADE_OUT_D1             = 1
FADE_IN_D2              = 2
FADE_ATT_MAX_D15        = 15                    ; AY volume is 0-15, one step is about 3 dB.
FADE_ENV_MUTE_D8        = 8                     ; Channels on the hardware envelope have no volume, mute them from here on.
FADE_OUT_FRAMES_D6      = 6                     ; Frames per step: 15 * 6 = 1.8 s at 50 Hz.
FADE_IN_FRAMES_D3       = 3                     ; 15 * 3 = 0.9 s.

fadeState               DB FADE_NONE_D0
fadeAtt                 DB 0                    ; Attenuation, 0 = full volume.
fadeFrameCnt            DB 0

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
    ; Fade out, #FadeTick switches the song when it is silent.
    LD A, NEXT_MUSIC_SEC
    LD (nextMusicTimeCnt), A

    LD A, FADE_OUT_D1
    LD (fadeState), A
    XOR A
    LD (fadeFrameCnt), A

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                       ResetFade                          ;
;----------------------------------------------------------;
ResetFade

    XOR A                                       ; A = FADE_NONE_D0
    LD (fadeState), A
    LD (fadeAtt), A
    LD (fadeFrameCnt), A

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                        FadeTick                          ;
;----------------------------------------------------------;
; Called every frame from #am.MusicLoop while the music is on, so a pause or M stops the fade until the music is on again.
FadeTick

    LD A, (fadeState)
    OR A                                        ; Same as CP FADE_NONE_D0, but faster.
    RET Z

    ; ##########################################
    ; One step every few frames.
    LD B, FADE_OUT_FRAMES_D6
    CP FADE_OUT_D1
    JR Z, .afterFrames
    LD B, FADE_IN_FRAMES_D3
.afterFrames

    LD HL, fadeFrameCnt
    INC (HL)
    LD A, (HL)
    CP B
    RET C
    LD (HL), 0

    ; ##########################################
    LD A, (fadeState)
    CP FADE_OUT_D1
    LD A, (fadeAtt)
    JR NZ, .fadeIn

    ; Fade out.
    INC A
    LD (fadeAtt), A
    CP FADE_ATT_MAX_D15
    RET C

    ; Silent. The game may have left the level during the fade, then a new song has not been loaded: just play on.
    LD A, (ms.mainState)
    CP ms.MS_GAME_ACTIVE_D1
    JR NZ, ResetFade

    CALL NextGameSong                           ; Resets the fade through #am.InitMusic.

    LD A, FADE_ATT_MAX_D15
    LD (fadeAtt), A
    LD A, FADE_IN_D2
    LD (fadeState), A
    RET

.fadeIn
    DEC A
    LD (fadeAtt), A
    RET NZ

    CALL ResetFade                              ; Full volume again.

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                       ApplyFade                          ;
;----------------------------------------------------------;
; Called from #am.PLAY before the AY registers are written.
ApplyFade

    LD A, (fadeAtt)
    OR A
    RET Z

    LD C, A
    LD HL, am.AYREGS + am.AmplA
    LD B, 3                                     ; Channels A, B, C.
.channelLoop
    LD A, (HL)
    BIT 4, A
    JR Z, .volume

    ; The channel plays the hardware envelope, which has no volume to lower.
    LD A, C
    CP FADE_ENV_MUTE_D8
    JR C, .next
    LD (HL), 0
    JR .next

.volume
    SUB C
    JR NC, .store
    XOR A
.store
    LD (HL), A
.next
    INC HL
    DJNZ .channelLoop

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