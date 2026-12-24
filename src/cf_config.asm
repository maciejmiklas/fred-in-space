/*
  Copyright (c) 2027 Maciej Miklas
  Licensed under the Apache License, Version 2.0. See the LICENSE file for details.
*/
;----------------------------------------------------------;
;                      Configuration                       ;
;----------------------------------------------------------;
; Options from the SETUP menu (#mmo), stored in fred.cfg next to the game. Everything but the laser sound and classic flight
; is ON by default, and when the file does not exist, #ReadConfig creates it with the defaults. The flags are in main memory,
; so code in any bank can read them.
; New options go to the end: an older, shorter file still loads, and the new options keep their defaults.
    MODULE cf

CF_OFF_D0               = 0
CF_ON_D1                = 1

configStart
parallax                DB CF_ON_D1             ; The background moves up and down with Fred.
water                   DB CF_ON_D1             ; Water reflection on levels with water (#cr).
stars                   DB CF_ON_D1             ; The stars move up and down with Fred.
wave                    DB CF_ON_D1             ; Shock wave when Fred dies, or a grenade or the rocket tank explodes (#cw).
laser                   DB CF_OFF_D0            ; Laser sound at the start of a game, F switches it during the game (#jw.fireFxOn).
tiles                   DB CF_ON_D1             ; Tilemap animation in levels (#ta).
background              DB CF_ON_D1             ; Background image in levels, black when off (#bm.ClearImageData).
flight                  DB CF_OFF_D0            ; Classic flight: Fred falls unless up is pressed, down hovers (#gi._Gravity).
CONFIG_BYTES            = $ - configStart

fileName                DB "fred.cfg",0

;----------------------------------------------------------;
;----------------------------------------------------------;
;                   PUBLIC FUNCTIONS                       ;
;----------------------------------------------------------;
;----------------------------------------------------------;

;----------------------------------------------------------;
;                       ReadConfig                         ;
;----------------------------------------------------------;
; Reads fred.cfg, or creates it with the defaults if it does not exist.
ReadConfig

    LD HL, fileName
    CALL fi.CopyFileName

    CALL fi.FileOpenReadNoCheck
    JP C, WriteConfig                           ; The file does not exist yet.

    LD IX, configStart
    LD BC, CONFIG_BYTES
    CALL fi.FileRead

    ; Anything but OFF counts as ON, so a damaged file cannot put an option into an unknown state.
    LD HL, configStart
    LD B, CONFIG_BYTES
.optionLoop
    LD A, (HL)
    OR A
    JR Z, .optionOk
    LD (HL), CF_ON_D1
.optionOk
    INC HL
    DJNZ .optionLoop

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                       WriteConfig                        ;
;----------------------------------------------------------;
; Writes fred.cfg, creates it if it does not exist.
WriteConfig

    LD HL, fileName
    CALL fi.CopyFileName

    CALL fi.FileOpenWrite

    LD IX, configStart
    LD BC, CONFIG_BYTES
    CALL fi.FileWrite

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                       ENDMODULE                          ;
;----------------------------------------------------------;
    ENDMODULE
