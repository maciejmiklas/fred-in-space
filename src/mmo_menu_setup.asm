/*
  Copyright (c) 2027 Maciej Miklas
  Licensed under the Apache License, Version 2.0. See the LICENSE file for details.
*/
;----------------------------------------------------------;
;                       Menu Setup                         ;
;----------------------------------------------------------;
; SETUP screen: switches the options in #cf on and off. Up/down move Fred to an entry, fire, left, or right switch the
; option. Fire on BACK stores the options in fred.cfg and returns to the main menu.
    MODULE mmo

EL_PARALLAX_D1          = 1
EL_BACKGROUND_D2        = 2
EL_WATER_D3             = 3
EL_STARS_D4             = 4
EL_WAVE_D5              = 5
EL_TILES_D6             = 6
EL_LASER_D7             = 7
EL_FLIGHT_D8            = 8
EL_BACK_D9              = 9
EL_MIN                  = EL_PARALLAX_D1
EL_MAX                  = EL_BACK_D9
OPTIONS_D8              = 8                     ; Entries with ON/OFF, before BACK.

ROW_TITLE_D5            = 5
ROW_PARALLAX_D8         = 8
ROW_BACKGROUND_D10      = 10
ROW_WATER_D12           = 12
ROW_STARS_D14           = 14
ROW_WAVE_D16            = 16
ROW_TILES_D18           = 18
ROW_LASER_D20           = 20
ROW_FLIGHT_D22          = 22
ROW_BACK_D25            = 25
COLS_D40                = 40                    ; Tiles per row.
COL_TITLE_D17           = 17
COL_LABEL_D8            = 8
COL_VALUE_D25           = 25
VALUE_LEN_D3            = 3

; Fred points at the entry from the right. Y = (row - 1) * 8, like in the main menu.
JET_X_VALUE_D232        = 232                   ; Behind the ON/OFF value.
JET_X_BACK_D120         = 120                   ; Behind "BACK".

menuPos                 DB EL_MIN

title
    mma.MENU {ROW_TITLE_D5*COLS_D40+COL_TITLE_D17, textTitle, 5, 0, 0}

entries
    mma.MENU {ROW_PARALLAX_D8*COLS_D40+COL_LABEL_D8, textParallax, 8, JET_X_VALUE_D232, (ROW_PARALLAX_D8-1)*8}
    mma.MENU {ROW_BACKGROUND_D10*COLS_D40+COL_LABEL_D8, textBackground, 10, JET_X_VALUE_D232, (ROW_BACKGROUND_D10-1)*8}
    mma.MENU {ROW_WATER_D12*COLS_D40+COL_LABEL_D8, textWater, 12, JET_X_VALUE_D232, (ROW_WATER_D12-1)*8}
    mma.MENU {ROW_STARS_D14*COLS_D40+COL_LABEL_D8, textStars, 12, JET_X_VALUE_D232, (ROW_STARS_D14-1)*8}
    mma.MENU {ROW_WAVE_D16*COLS_D40+COL_LABEL_D8, textWave, 10, JET_X_VALUE_D232, (ROW_WAVE_D16-1)*8}
    mma.MENU {ROW_TILES_D18*COLS_D40+COL_LABEL_D8, textTiles, 14, JET_X_VALUE_D232, (ROW_TILES_D18-1)*8}
    mma.MENU {ROW_LASER_D20*COLS_D40+COL_LABEL_D8, textLaser, 11, JET_X_VALUE_D232, (ROW_LASER_D20-1)*8}
    mma.MENU {ROW_FLIGHT_D22*COLS_D40+COL_LABEL_D8, textFlight, 14, JET_X_VALUE_D232, (ROW_FLIGHT_D22-1)*8}
    mma.MENU {ROW_BACK_D25*COLS_D40+COL_LABEL_D8, textBack, 6, JET_X_BACK_D120, (ROW_BACK_D25-1)*8}
    ASSERT ($ - entries) / mma.MENU == EL_MAX

; Per option: tile offset of its ON/OFF value, pointer to its flag in #cf.
values
    DW ROW_PARALLAX_D8*COLS_D40+COL_VALUE_D25, cf.parallax
    DW ROW_BACKGROUND_D10*COLS_D40+COL_VALUE_D25, cf.background
    DW ROW_WATER_D12*COLS_D40+COL_VALUE_D25, cf.water
    DW ROW_STARS_D14*COLS_D40+COL_VALUE_D25, cf.stars
    DW ROW_WAVE_D16*COLS_D40+COL_VALUE_D25, cf.wave
    DW ROW_TILES_D18*COLS_D40+COL_VALUE_D25, cf.tiles
    DW ROW_LASER_D20*COLS_D40+COL_VALUE_D25, cf.laser
    DW ROW_FLIGHT_D22*COLS_D40+COL_VALUE_D25, cf.flight
    ASSERT ($ - values) / 4 == OPTIONS_D8

textTitle               DB "SETUP"
textParallax            DB "PARALLAX"
textBackground          DB "BACKGROUND"
textWater               DB "WATER EFFECT"
textStars               DB "MOVING STARS"
textWave                DB "SHOCK WAVE"
textTiles               DB "TILE ANIMATION"
textLaser               DB "LASER SOUND"
textFlight              DB "CLASSIC FLIGHT"
textBack                DB "BACK ",ti.TX_IDX_ENTER
textOn                  DB "ON "
textOff                 DB "OFF"

;----------------------------------------------------------;
;----------------------------------------------------------;
;                   PUBLIC FUNCTIONS                       ;
;----------------------------------------------------------;
;----------------------------------------------------------;

;----------------------------------------------------------;
;                     LoadMenuSetup                        ;
;----------------------------------------------------------;
LoadMenuSetup

    dbs.SetupCodeMusicBank
    CALL aml.MusicOff

    LD A, ms.MS_MENU_SETUP_D15
    CALL ms.SetMainState

    CALL js.HideFredSprite
    CALL ti.CleanAllTiles
    CALL bm.HideImageFade

    ; ##########################################
    ; Background of the CONTROLS screen.
    LD D, "m"
    LD E, "k"
    PUSH DE
    CALL ar.LoadBgPaletteFile
    CALL bp.LoadDefaultPalette
    POP DE

    CALL ar.LoadBgImageFile
    CALL bm.CopyImageData

    ; ##########################################
    ; Text.
    LD IX, title
    CALL _PrintEntry

    LD IX, entries
    LD B, EL_MAX
.entryLoop
    PUSH BC
    CALL _PrintEntry
    LD DE, mma.MENU
    ADD IX, DE
    POP BC
    DJNZ .entryLoop

    CALL _PrintValues

    ; ##########################################
    ; Setup joystick.
    CALL ki.ResetKeyboard

    LD DE, _JoyFire
    LD (ki.callbackFire), DE

    LD DE, _JoyUp
    LD (ki.callbackUp), DE

    LD DE, _JoyDown
    LD (ki.callbackDown), DE

    LD DE, _Switch
    LD (ki.callbackLeft), DE
    LD (ki.callbackRight), DE

    ; ##########################################
    ; Fred points at the first entry, facing left.
    CALL jt.SetFredStateInactive

    XOR A
    SET gid.MOVE_LEFT_BIT_D0, A
    LD (gid.jetDirection), A

    LD A, js.SDB_HOVER
    CALL js.ChangeFredSpritePattern

    LD A, EL_MIN
    LD (menuPos), A
    CALL _UpdateFredPos
    CALL js.UpdateFredSpritePositionRotation
    CALL js.ShowFredSprite

    ; ##########################################
    ; Music on.
    dbs.SetupCodeMusicBank
    CALL aml.MusicOn

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;----------------------------------------------------------;
;                   PRIVATE FUNCTIONS                      ;
;----------------------------------------------------------;
;----------------------------------------------------------;

;----------------------------------------------------------;
;                       _PrintEntry                        ;
;----------------------------------------------------------;
; Input:
;  - IX: Pointer to #mma.MENU.
_PrintEntry

    LD BC, (IX + mma.MENU.TILE_OFFSET)
    LD DE, (IX + mma.MENU.TEXT_POINT)
    LD A, (IX + mma.MENU.TEXT_SIZE)
    CALL ti.PrintText

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                      _PrintValues                        ;
;----------------------------------------------------------;
_PrintValues

    LD IX, values
    LD B, OPTIONS_D8
.valueLoop
    PUSH BC

    ; DE = "ON " or "OFF".
    LD L, (IX + 2)
    LD H, (IX + 3)
    LD A, (HL)
    LD DE, textOff
    OR A
    JR Z, .off
    LD DE, textOn
.off

    LD C, (IX + 0)
    LD B, (IX + 1)
    LD A, VALUE_LEN_D3
    CALL ti.PrintText

    LD DE, 4
    ADD IX, DE

    POP BC
    DJNZ .valueLoop

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                     _UpdateFredPos                       ;
;----------------------------------------------------------;
_UpdateFredPos

    ; IX = entries + (menuPos - 1) * MENU.
    LD A, (menuPos)
    DEC A
    LD D, A
    LD E, mma.MENU
    MUL D, E
    LD IX, entries
    ADD IX, DE

    LD D, 0
    LD E, (IX + mma.MENU.JET_X)
    LD (jpo.jetX), DE

    LD A, (IX + mma.MENU.JET_Y)
    LD (jpo.jetY), A

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                    _SelectionMoved                       ;
;----------------------------------------------------------;
_SelectionMoved

    CALL _UpdateFredPos

    LD A, js.SDB_T_KO
    CALL js.ChangeFredSpritePattern

    _AFX af.FX_MENU_MOVE

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                         _JoyUp                           ;
;----------------------------------------------------------;
_JoyUp

    LD A, (menuPos)
    DEC A
    CP EL_MIN - 1
    JR NZ, .posOk
    LD A, EL_MAX
.posOk
    LD (menuPos), A

    CALL _SelectionMoved

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                        _JoyDown                          ;
;----------------------------------------------------------;
_JoyDown

    LD A, (menuPos)
    INC A
    CP EL_MAX + 1
    JR NZ, .posOk
    LD A, EL_MIN
.posOk
    LD (menuPos), A

    CALL _SelectionMoved

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                        _JoyFire                          ;
;----------------------------------------------------------;
_JoyFire

    LD A, (menuPos)
    CP EL_BACK_D9
    JR Z, .back

    CALL _Switch
    RET

.back
    CALL cf.WriteConfig
    CALL mma.SwitchToMainMenu

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                         _Switch                          ;
;----------------------------------------------------------;
; Switches the selected option on or off, does nothing on BACK.
_Switch

    LD A, (menuPos)
    CP EL_BACK_D9
    RET Z

    ; HL = flag of the option: values + (menuPos - 1) * 4 + 2.
    DEC A
    ADD A, A
    ADD A, A
    ADD A, 2
    LD HL, values
    ADD HL, A
    LD E, (HL)
    INC HL
    LD D, (HL)

    LD A, (DE)
    XOR cf.CF_ON_D1
    LD (DE), A

    ; Turning classic flight on also turns parallax off; the player can turn it on again afterwards.
    OR A
    JR Z, .afterFlight                          ; Jump if the option has been turned off.
    LD A, (menuPos)
    CP EL_FLIGHT_D8
    JR NZ, .afterFlight
    XOR A                                       ; A = cf.CF_OFF_D0
    LD (cf.parallax), A
.afterFlight

    CALL _PrintValues

    _AFX af.FX_MENU_MOVE

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                       ENDMODULE                          ;
;----------------------------------------------------------;
    ENDMODULE
