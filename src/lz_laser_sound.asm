/*
  Copyright (c) 2027 Maciej Miklas
  Licensed under the Apache License, Version 2.0. See the LICENSE file for details.
*/
;----------------------------------------------------------;
;                       Laser Sound                        ;
;----------------------------------------------------------;
; The laser shot is the beeper sound of the original 1983 game: a square wave falling from about 13 kHz to 2.4 kHz in 12 ms.
; The AY cannot play it (AYFX changes the registers once per frame), and the beeper would stop the CPU for those 12 ms. So
; #lzd holds it as a DAC sample (tools/laser_sound.py), and the zxnDMA streams it into the DAC in burst mode: the prescaler
; sets the sample rate, and between two bytes the CPU runs the game.
;
; Time: every shot sets #jw.laserPending. #FrameEnd starts the sample below the screen, after the Copper uploads, which
; use the DMA too. The sample ends about 190 lines later, long before the next upload.
;
; Memory: the DMA reads through the CPU memory map, and slots 6 and 7 change many times per frame. The sample is in bank 29
; (#db2), and #FrameEnd maps that bank into slot 1 ($2000, ROM otherwise) while the sample plays. The next #FrameEnd puts
; the ROM back, and so does #fi before every esxDOS call, which needs it.
;
; The prescaler stays in the DMA after the transfer, so every other DMA program starts with a reset (WR6 $C3). Otherwise a
; later continuous copy would run at the sample rate.

    MODULE lz

    ; TO USE THIS MODULE: dbs.SetupCode1Bank

SAMPLE_SLOT1_ADDR       = lzd.sample - _RAM_SLOT7_STA_HE000 + _RAM_SLOT1_STA_H2000
    ASSERT lzd.sample >= _RAM_SLOT7_STA_HE000
    ASSERT lzd.sample + lzd.LZ_SAMPLE_BYTES - 1 <= _RAM_SLOT7_END_HFFFF

SHOT_FRAMES_D4          = 4                     ; The original plays at most one shot every 4th frame.
cooldown                DB 0                    ; Frames until the next shot may play.

DAC_AD_PORT_HDF         = $DF                   ; Specdrum port: DACs A and D, left and right.
NR08_DACS_ON            = %0000'1000            ; NR $08 bit 3 enables the 8-bit DACs.

;----------------------------------------------------------;
;----------------------------------------------------------;
;                   PUBLIC FUNCTIONS                       ;
;----------------------------------------------------------;
;----------------------------------------------------------;

;----------------------------------------------------------;
;                        FrameEnd                          ;
;----------------------------------------------------------;
; Called by the main loop below the screen, after the Copper uploads. Starts the laser sample if a shot asked for it.
FrameEnd

    ; The sample started one frame ago has ended long ago.
    NEXTREG _MMU_REG_SLOT1_H51, _MMU_ROM_HFF

    ; Not faster than the original. A shot during the cooldown stays pending and plays when it ends.
    LD A, (cooldown)
    OR A
    JR Z, .ready
    DEC A
    LD (cooldown), A
    RET
.ready

    LD A, (jw.laserPending)
    OR A
    RET Z
    XOR A
    LD (jw.laserPending), A
    LD A, SHOT_FRAMES_D4 - 1
    LD (cooldown), A

    ; Enable the DACs, keep the other bits of NR $08.
    LD BC, _GL_REG_SELECT_H243B
    LD A, _GL_REG_PERIPHERAL3_H08
    OUT (C), A
    INC B                                       ; BC = $253B.
    IN A, (C)
    OR NR08_DACS_ON
    NEXTREG _GL_REG_PERIPHERAL3_H08, A

    NEXTREG _MMU_REG_SLOT1_H51, dbs.ARR2_BANK_S7_D29

    LD HL, dmaSample
    LD B, DMA_SAMPLE_SIZE
    LD C, _DMA_PORT_H6B
    OTIR

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;----------------------------------------------------------;
;                       DATA                               ;
;----------------------------------------------------------;
;----------------------------------------------------------;

; DMA program: the sample (memory, incrementing) into the DAC port (I/O, fixed), one byte every prescaler period, burst mode.
dmaSample
    DB %1'00000'11                              ; WR6 - disable DMA.
    DB %1'10000'11                              ; WR6 - reset, also clears the prescaler of an earlier program.
    DB %0'11'11'1'01                            ; WR0 - append length + port A address, A->B.
    DW SAMPLE_SLOT1_ADDR                        ; WR0 par 1&2 - port A start address.
    DW lzd.LZ_SAMPLE_BYTES                      ; WR0 par 3&4 - transfer length.
    DB %0'0'01'0'100                            ; WR1 - A incr., A=memory.
    DB %0'1'10'1'000                            ; WR2 - B fixed, B=I/O, timing byte follows.
    DB %0'0'1'000'01                            ; WR2 timing - prescaler follows, cycle length 3.
    DB lzd.LZ_PRESCALER                         ; WR2 prescaler - 875 kHz / prescaler bytes per second.
    DB %1'10'0'11'01                            ; WR4 - burst, append port B address.
    DW DAC_AD_PORT_HDF                          ; WR4 par 1&2 - port B address.
    DB %10'0'0'0010                             ; WR5 - stop on end of block, CE only.
    DB %1'10011'11                              ; WR6 - load addresses into DMA counters.
    DB %1'00001'11                              ; WR6 - enable DMA.
DMA_SAMPLE_SIZE         = $ - dmaSample

;----------------------------------------------------------;
;                       ENDMODULE                          ;
;----------------------------------------------------------;
    ENDMODULE
