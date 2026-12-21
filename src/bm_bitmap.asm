/*
  Copyright (c) 2027 Maciej Miklas
  Licensed under the Apache License, Version 2.0. See the LICENSE file for details.
*/
;----------------------------------------------------------;
;              Bitmap on Layer 2 at 320x256                ;
;----------------------------------------------------------;
; The image on Layer 2 has a resolution of 320x256 and occupies 81920 bytes (80 KiB) across 10 banks.
; The pixel orientation is top-to-bottom, left-to-right (the image is rotated 90 degrees). In a single 8 KiB bank, each column is 256 
; bytes tall. There are 32 such columns per bank (8192 / 256 = 32). 10 banks × 32 columns = 320 columns total.
; Each bank is 256 pixels tall and has 32 columns. 10 banks give us: 256x320, because the image is rotated by 90 degrees. 

; Inside any given bank, pixels are arranged top-to-bottom, then left-to-right within that bank's 64-pixel vertical slice:
; - Byte 0: Top-left pixel of the bank slice ($X = 0, Y = 0$)
; - Byte 1: Pixel directly below it ($X = 0, Y = 1$)
; - Byte 255: Bottom pixel of that same first column ($X = 0, Y = 255$)
; - Byte 256: Top pixel of the second column in that bank ($X = 1, Y = 0$)

    MODULE bm

imageBank               DB 0                    ; Bank containing the image.

BM_16KBANK_D9           = 9                     ; 16K bank 9 = 8k bank 18.

;----------------------------------------------------------;
;                     CopyImageData                        ;
;----------------------------------------------------------;
; Copies image data from temp RAM into screen memory. Copies data from slot 6 to 7. Slot 6 points to the bank containing the source of the 
; image, and slot 7 points to the bank that contains display data (NEXTREG _DC_REG_L2_BANK_H12).
CopyImageData

    ; We will copy 10x full bank, from slot 6 to slot 7
    LD DE, _BANK_BYTES_D8192    : LD (ut.dmaTransferSize), DE
    LD DE, _RAM_SLOT6_STA_HC000 : LD (ut.dmaPortAAddress), DE
    LD DE, _RAM_SLOT7_STA_HE000 : LD (ut.dmaPortBAddress), DE

    LD D, dbs.BMA_ST_BANK_S6_D73                ; Start bank containing background image source.
    LD E, dbs.BMB_ST_BANK_S7_D18                ; Destination bank where layer 2 image is expected. See "NEXTREG _DC_REG_L2_BANK_H12 ....".

    NEXTREG _DC_REG_L2_BANK_H12, BM_16KBANK_D9 ; Layer 2 image (background) starts at 16k-bank 9 (default).

    LD B, dbs.BM_BANKS_D10                      ; Amount of banks occupied by the image. 320x256 has 10, 256x192 has 6, 256x128 has 4.
.bankLoop                                       ; Each loop copies single bank, there are 10 iterations.
    PUSH BC

    ; ##########################################
    ; Assign banks to slots
    LD A, D
    NEXTREG _MMU_REG_SLOT6_H56, A               ; Read from

    LD A, E
    NEXTREG _MMU_REG_SLOT7_H57, A               ; Write to

    ; ##########################################
    ; Copy using DMA
    CALL ut.CopyRam

    ; ##########################################
    ; Next iteration
    INC D                                       ; Next source bank.
    INC E                                       ; Next destination bank.
    POP BC
    DJNZ .bankLoop

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                   CreateEmptyImageBank                   ;
;----------------------------------------------------------;
; Copies a bank with black color.
CreateEmptyImageBank

    dbs.SetupEmptyImageBank

    ; Fill this bank with 0 black color
    LD HL, _RAM_SLOT6_STA_HC000                 ; Start of the RAM area to fill (adjust as needed).
    LD BC, _BANK_BYTES_D8192

.loop
    XOR A                                       ; _COL_BLACK_D0 is 0 and XOR is faster.
    LD (HL), A                                  ; Store 0 at the current address.
    INC HL                                      ; Move to the next address.

    DEC BC
    LD A, B
    OR C
    JR NZ, .loop

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                      HideImageFadeSlow                   ;
;----------------------------------------------------------;
HideImageFadeSlow

    LD B, 6
.loop
    PUSH BC
    CALL bp.CurrentPalBrightnessDown
    CALL ut.Pause65K
    CALL ut.Pause65K
    POP BC
    DJNZ .loop

    CALL HideImage

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                        HideImageFade                     ;
;----------------------------------------------------------;
HideImageFade

    LD B, 6
.loop
    PUSH BC
    CALL bp.CurrentPalBrightnessDown
    CALL ut.Pause65K
    POP BC
    DJNZ .loop

    CALL HideImage

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                      ClearImageData                      ;
;----------------------------------------------------------;
; Fills the image in temp RAM (the source for #CopyImageData and #ReplaceImageLine) with black. Used when the background is
; switched off in SETUP.
ClearImageData

    LD E, dbs.BMA_ST_BANK_S6_D73
    JR _FillImageBlack

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                         HideImage                        ;
;----------------------------------------------------------;
; Copies 10x bank with black color over displayed image.
HideImage

    LD E, dbs.BMB_ST_BANK_S7_D18                ; Destination bank where layer 2 image is expected. See "NEXTREG _DC_REG_L2_BANK_H12 ....".
    JR _FillImageBlack

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;----------------------------------------------------------;
;                   PRIVATE FUNCTIONS                      ;
;----------------------------------------------------------;
;----------------------------------------------------------;

;----------------------------------------------------------;
;                     _FillImageBlack                      ;
;----------------------------------------------------------;
; Copies 10x bank with black color over an image.
; Input:
;  - E: First bank of the image.
_FillImageBlack

    dbs.SetupEmptyImageBank

    ; ##########################################
    ; Reset image offset
    XOR A
    NEXTREG _DC_REG_L2_OFFSET_Y_H17, A

    ; ##########################################
    ; We will copy 10x full bank, from slot 6 to slot 7. HL, because E holds the destination bank.
    LD HL, _BANK_BYTES_D8192 : LD (ut.dmaTransferSize), HL
    LD HL, _RAM_SLOT6_STA_HC000 : LD (ut.dmaPortAAddress), HL
    LD HL, _RAM_SLOT7_STA_HE000 : LD (ut.dmaPortBAddress), HL

    LD D, dbs.EMPTY_IMG_S6_D85                  ; Bank containing just black color.

    NEXTREG _DC_REG_L2_BANK_H12, BM_16KBANK_D9 ; Layer 2 image (background) starts at 16k-bank 9 (default).
   
    LD B, dbs.BM_BANKS_D10                      ; Amount of banks occupied by the image. 320x256 has 10, 256x192 has 6, 256x128 has 4.
.bankLoop                                       ; Each loop copies single bank, there are 10 iterations.
    PUSH BC
  
    ; ##########################################
    ; Assign banks to slots
    LD A, D
    NEXTREG _MMU_REG_SLOT6_H56, A               ; Read from

    LD A, E
    NEXTREG _MMU_REG_SLOT7_H57, A               ; Write to

    ; ##########################################
    ; Copy using DMA
    CALL ut.CopyRam

    ; ##########################################
    ; Next iteration
    INC E                                       ; Next destination bank.
    POP BC
    DJNZ .bankLoop

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                      HideImageLine                       ;
;----------------------------------------------------------;
; Replaces horizontal line of the image with transparent color.
; Input:
;  - A: line number.
HideImageLine
    LD E, A
    LD D, 0                                     ; We will use DE for the 16-bit ADD, D must be 0.
    LD B, dbs.BM_BANKS_D10

.bankLoop                                       ; Loop from 10 (dbs.BM_BANKS_D10) to 0

    ; We will iterate over 10 banks ascending from dbs.BMB_ST_BANK_S7_D18 to dbs.BMB_END_BANK_S7_D27.
    ; However, the loop starts at 10 (inclusive) and goes to 0 (exclusive).
    LD A, dbs.BMB_END_BANK_S7_D27 + 1           ; 27 + 1 - 10 = 18 -> dbs.BMB_END_BANK_S7_D27 + 1 - dbs.BM_BANKS_D10 = dbs.BMB_ST_BANK_S7_D18.
    SUB B
    NEXTREG _MMU_REG_SLOT7_H57, A               ; Use slot 7 to modify displayed image.

    ; Each bank contains columns, each having 256 bytes/pixels. To draw the horizontal line at pixel 12 (y position from the top of the 
    ; picture), we have to start at byte 12, then 12+256, 12+(256*2), 12+(256*3), and so on.
    LD HL, _RAM_SLOT7_STA_HE000
    ADD HL, DE                                  ; HL points at line that will be replaced.

    ; ##########################################
    ; Iterate over each picture line in the current bank. Each bank has 8*1024/256=32 lines.

    ; Unrolled for speed, this runs whenever the background moves.
    LD C, _COL_BLACK_D0
    REPT _BANK_BYTES_D8192/_BM_YRES_D256        ; 8*1024/256=32
    LD (HL), C
    INC H                                       ; Move HL to the next pixel to the right by adding 256 pixels.
    ENDR

    DJNZ .bankLoop

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                    ReplaceImageLine                      ;
;----------------------------------------------------------;
; Replaces the line of the displayed layer 2 image with the corresponding line of the given image. The source image is stored in bank 6,
; destination image in bank 7.
; Input:
;  - A: line number
ReplaceImageLine

    LD E, A
    LD D, 0                                     ; We will use DE for the 16-bit ADD, D must be 0

    LD B, 0
.bankLoop                                       ; Loop from 0 to dbs.BM_BANKS_D10 - 1

    ; ##########################################
    ; Setup banks. The source image will be stored in bank 6, destination image in bank 7. We will copy line from 6 to 7.

    ; Setup slot 6 with source
    LD A, dbs.BMA_ST_BANK_S6_D73
    ADD B                                       ; A points to current bank from the source image.
    NEXTREG _MMU_REG_SLOT6_H56, A               ; Slot 6 contains source of the image.

    ; Setup slot 7 with destination
    LD A, dbs.BMB_ST_BANK_S7_D18
    ADD B                                       ; A points to current bank of the source image.
    NEXTREG _MMU_REG_SLOT7_H57, A               ; Use slot 7 to modify displayed image.

    ; ##########################################
    ; Copy line from source to destination image.  Iterate over each picture line's pixel in current bank. Each bank has 8*1024/256=32 lines.

    LD HL, _RAM_SLOT6_STA_HC000
    ADD HL, DE                                  ; Move DE from the beginning of the bank to the current pixel.

    ; HL will point to sourdce pixel in slot 6 and DE to destination pixel in slot 7.
    LD IY, _RAM_SLOT7_STA_HE000
    ADD IY, DE
    LD DE, IY

    ; Unrolled for speed, this runs whenever the background moves.
    REPT _BANK_BYTES_D8192/_BM_YRES_D256        ; 8*1024/256=32
    LD A, (HL)                                  ; Copy a pixel from the source image into A.
    LD (DE), A                                  ; Copy pixel value from A into the destination image.
    INC H                                       ; Move HL and DE to the next pixel to the right by adding 256 pixels.
    INC D
    ENDR

    ; ##########################################
    ; Loop from 0 to dbs.BM_BANKS_D10 - 1
    INC B
    LD A, B
    CP dbs.BM_BANKS_D10
    JP NZ, .bankLoop

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                       ENDMODULE                          ;
;----------------------------------------------------------;
    ENDMODULE
