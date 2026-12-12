/*
  Copyright (c) 2027 Maciej Miklas
  Licensed under the Apache License, Version 2.0. See the LICENSE file for details.
*/
;----------------------------------------------------------;
;                           Tiles                          ;
;----------------------------------------------------------;
    MODULE ti

; Tiles must be stored in 16K ULA-bank 5 ($4000 and $7FFF) or 8K slot 2-3.
; ULA also uses this bank and occupies $4000 - $5AFF. So tiles start at $5AFF + 1 = $5B00.
TI_MAP_RAM_H5B00        = _ULA_COLOR_END_H5AFF + 1  ; Start of tilemap.
    ASSERT TI_MAP_RAM_H5B00 <= $5B00

; Hardware expects tiles in Bank 5. Therefore, we only have to provide offsets starting from $4000.
TI_MAP_BANK_OFFSET      = (TI_MAP_RAM_H5B00 - _RAM_SLOT2_STA_H4000) >> 8
    ASSERT TI_MAP_BANK_OFFSET =  $1B

TI_MAP_TILES            = _TI_H_D40*_TI_V_D32
TI_MAP_BYTES_D2560      = TI_MAP_TILES*2        ; 2560 bytes. 320x256 = 40x32 tiles (each 8x8 pixels), each tile takes 2 bytes.

; Each tile sprite has 8x8 pixels = 64 and 32 bytes due to a 4-bit color. Sprites are combined into a 4x4 structure,
; each taking 4x32 bytes = 128bytes. We can assign to the whole tile sprites file 6910 bytes, 6910/128 = 53.
; The editor stores 4 sprites (4x4) in a single row. 53/4 = 13 rows. The editor can contain at most 4x13 large sprites.
;   6910                 =           $7FFF      -    $5B00     -     2560
TI_DEF_MAX_D6910         = _RAM_SLOT3_END_H7FFF - TI_MAP_RAM_H5B00 - TI_MAP_BYTES_D2560

TX_ASCII_OFFSET_D34     = 34                    ; Tiles containing characters beginning with '!' - this is 33 in the ASCII table.
TX_PALETTE_D0           = 0                     ; Palette byte for tile characters.
TI_EMPTY_D198           = 198                   ; Empty tile with palette 0, color 0.
TI_ENTER                = 191

; TX - Text, ASCII codes
TX_IDX_EMPTY            = TX_ASCII_OFFSET_D34 + TI_EMPTY_D198
TX_IDX_ARROWS           = TX_ASCII_OFFSET_D34 + 190
TX_IDX_ENTER            = TX_ASCII_OFFSET_D34 + TI_ENTER
TX_IDX_MINUS            = TX_ASCII_OFFSET_D34 + 11

_TI_PIXELS_D8            = 8                     ; Size of a single tile in pixels.
TI_VTILES_D32           = 256/8                 ; 256/8 = 32 rows (256 - vertical screen size).
    ASSERT TI_VTILES_D32 =  32

; Tilemap settings: 8px, 40x32 (2 bytes pre pixel), disable "include header" when downloading, file is then usable as is.
;
; Time map for single screen at 320x200 requires 2650 bytes:
; - 320 = 8*40 - 40 horizontal tiles.
; - 256 = 8*32 - 32 vertical tiles.
; Each tile occupies 2 bytes (tile offset and palette offset): 40*32*2 = 2560 bytes.
;
; Size of a single tile definition (tile sprite): 8x8 pixels, but each has 4 bit palate: 8*8/2 = 32 bytes.
;
; Memory organization:
; - $4000 - $5AFF - ULA.
; - $5B00 - $6500 - Tilemap, 2560 bytes.
; - $6501 - $7FFF - Tile definitions/sprites. We can store up to 215 sprites: $7FFF - $6501 = 6910. 6910/32 = 215.

; Tile definition (sprite file)
TI_DEF_RAM_H6500        = TI_MAP_RAM_H5B00 + TI_MAP_BYTES_D2560 ; Tile definitions (sprite file) is right after time map.
    ASSERT TI_DEF_RAM_H6500 >= _RAM_SLOT2_STA_H4000
    ASSERT TI_DEF_RAM_H6500 <= _RAM_SLOT3_END_H7FFF

; Hardware expects tiles in Bank 5. Therefore, we only have to provide offsets starting from $4000 as multiple of 256 bytes.
TI_DEF_BANK_OFFSET      = (TI_DEF_RAM_H6500 - _RAM_SLOT2_STA_H4000) >> 8
    ASSERT TI_DEF_BANK_OFFSET = $25

TI_PAL_DARK1_HC000      = _RAM_SLOT6_STA_HC000 ; RAM start tile map palette for dark-1
TI_PAL_DARK2_HC200      = TI_PAL_DARK1_HC000+512 ; RAM start tile map palette for dark-2

paletteBytes            DB 0
paletteDayAddress       DW 0

;----------------------------------------------------------;
;                         SetupTiles                       ;
;----------------------------------------------------------;
SetupTiles

    ; Enable tilemap mode.
    NEXTREG _TI_MAP_CONTROL_H6B, %10000001      ; 40x32, 8-pixel tiles = 320x256.
    NEXTREG _TI_ATTRIBUTE_H6C, %00000000        ; Palette offset, visuals.

    ; Tell hardware where to find tiles. Bits 5-0 = MSB of address of the tilemap in Bank 5.
    NEXTREG _TI_MAP_ADR_H6E, TI_MAP_BANK_OFFSET ; MSB of tilemap in bank 5.
    NEXTREG _TI_DEF_ADR_H6F, TI_DEF_BANK_OFFSET ; MSB of tilemap definitions (sprites).

    ; Black for tilemap transparency.
    NEXTREG _DC_REG_TI_TRANSP_H4C, _COL_BLACK_D0

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;              TilemapPaletteBrightnessDown                ;
;----------------------------------------------------------;
; We will reuse TI_PAL_DARK1_HC000, so it won't be usable for times of day afterward.
TilemapPaletteBrightnessDown

    CALL LoadTilemapPaletteForNight1

    LD A, B
    LD (paletteBytes), A
    LD (paletteDayAddress), HL

    LD IX, TI_PAL_DARK1_HC000
    PUSH BC, HL
.loop
    PUSH BC

    LD DE, (HL)
    CALL bp.BrightnessDown
    LD (IX), DE

    INC HL
    INC HL
    INC IX
    INC IX

    POP BC
    DJNZ .loop                                  ; Repeat until B=0.
    POP HL, BC

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                 LoadTilemapPaletteForDay                 ;
;----------------------------------------------------------;
LoadTilemapPaletteForDay

    dbs.SetupArrays1Bank
    LD A, (paletteBytes)
    CP 0
    RET Z
    LD B, A
    LD HL, (paletteDayAddress)
    CALL LoadTilemapPalette

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;               LoadTilemapPaletteForNight1                ;
;----------------------------------------------------------;
LoadTilemapPaletteForNight1

    dbs.SetupTiPaletteBank
    LD A, (paletteBytes)
    LD B, A
    LD HL, TI_PAL_DARK1_HC000
    CALL LoadTilemapPalette

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;               LoadTilemapPaletteForNight2                ;
;----------------------------------------------------------;
LoadTilemapPaletteForNight2

    dbs.SetupTiPaletteBank
    LD A, (paletteBytes)
    LD B, A
    LD HL, TI_PAL_DARK2_HC200
    CALL LoadTilemapPalette

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;             LoadTilemapPaletteWithTimesOfDay             ;
;----------------------------------------------------------;
; Input:
; - B:  number bytes to copy (each color takes two bytes).
; - HL: address of layer 2 palette data.
LoadTilemapPaletteWithTimesOfDay

    LD A, B
    LD (paletteBytes), A
    LD (paletteDayAddress), HL

    dbs.SetupTiPaletteBank
    LD IX, TI_PAL_DARK1_HC000
    LD IY, TI_PAL_DARK2_HC200
    PUSH BC, HL
.loop
    PUSH BC

    LD DE, (HL)
    CALL bp.BrightnessDown
    LD (IX), DE

    CALL bp.BrightnessDown
    CALL bp.BrightnessDown
    LD (IY), DE

    INC HL
    INC HL
    INC IX
    INC IX
    INC IY
    INC IY
    POP BC
    DJNZ .loop                                  ; Repeat until B=0.
    POP HL, BC

    CALL LoadTilemapPalette

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                     LoadTilemapPalette                   ;
;----------------------------------------------------------;
; Copy 9 bit palette.
; Input:
; - B:  number bytes to copy (each color takes two bytes).
; - HL: address of layer 2 palette data.
LoadTilemapPalette

    CALL bp.StopCopperPalette                   ; The water reflection writes the palette registers too.

    ; Bits
    ;  - 0:   1 = Enable ULANext mode.
    ;  - 1-3: 0 = First palette.
    ;  - 6-4: 011 = Tilemap first palette.
    ;  - 7:   0 = enable auto increment on write.
    NEXTREG _DC_REG_LA2_PAL_CTR_H43, %0'011'000'1 
    NEXTREG _DC_REG_LA2_PAL_IDX_H40, 0          ; Start with color index 0.

.loop
    LD DE, (HL)
    INC HL
    INC HL

    LD A, E                                     ; Load RRRGGGBB into A.
    NEXTREG _DC_REG_LA2_PAL_VAL_H44, A          ; First byte of palette.

    LD A, D                                     ; Load 0000000B into A.
    NEXTREG _DC_REG_LA2_PAL_VAL_H44, A          ; Second byte of palette.
    DJNZ .loop                                  ; Repeat until B=0.

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                      ShakeTilemap                        ;
;----------------------------------------------------------;
ShakeTilemap

    LD A, (mld.counter000FliFLop)               ; Oscillates between 1 and 0
    LD D, A
    LD E, _SC_SHAKE_BY_D2
    MUL D, E
    LD A, E
    NEXTREG _DC_REG_TI_X_LSB_H30, A             ; X tile offset.
    NEXTREG _DC_REG_TI_Y_H31, A                 ; Y tile offset.
    
    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                  ResetTilemapOffset                      ;
;----------------------------------------------------------;
ResetTilemapOffset

    XOR A

    NEXTREG _DC_REG_TI_X_LSB_H30, A
    NEXTREG _DC_REG_TI_X_MSB_H2F, A
    NEXTREG _DC_REG_TI_Y_H31, A

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                       PrintText                          ;
;----------------------------------------------------------;
; Print given text using tiles.
; Input:
;  - DE: pointer to the text.
;  - A:  amount of characters in DE.
;  - BC: character offset from the top left corner. Each character takes 8 pixels, screen can contain 40x23 characters.
;        For B=5 -> First characters starts at 40px (5*8) in first line, for B=41 first character starts in second line.
PrintText

    LD HL, TI_MAP_RAM_H5B00                      ; HL points to screen memory containing tilemap
    DEC HL

    ; HL will point to the memory location containing the data of the first character (tile).
    ADD HL, BC                                  ; *2 because each tile has 2 bytes.
    ADD HL, BC

    LD B, A
.loop
    LD A, (DE)                                  ; Load current char.
    INC DE                                      ; Move to the next char.
    ADD A, -TX_ASCII_OFFSET_D34                 ; Remove ASCII offset as tiles begin with 0.

    LD (HL), TX_PALETTE_D0                      ; Set palette for tile.
    INC HL
    LD (HL), A                                  ; Set character for tile.
    INC HL

    DJNZ .loop                                  ; Loop until B == 0

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                   ClearBottomTileLine                    ;
;----------------------------------------------------------;
ClearBottomTileLine

    LD A, TI_VTILES_D32-1
    CALL ClearTileLine
    
    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                     ClearTileLine                        ;
;----------------------------------------------------------;
; Input:
;  - A: tile line to be cleaned, from 0 (top of the screen) to 31 (bottom).
ClearTileLine

    ; DE will contain the tile memory offset to the tile line given by A.
    LD E, A
    LD D, _TI_H_BYTES_D80
    MUL D, E

    LD HL, TI_MAP_RAM_H5B00                     ; HL points to screen memory containing tilemap.
    DEC HL
    ADD HL, DE                                  ; Move HL to tile line given by A.

    LD A, TI_EMPTY_D198
    LD B, _TI_H_D40

.loopV
    LD (HL), TX_PALETTE_D0                      ; Set palette for tile.
    INC HL

    LD (HL), A                                  ; Set tile id.
    INC HL
    DJNZ .loopV

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                     CleanAllTiles                        ;
;----------------------------------------------------------;
CleanAllTiles

    LD HL, TI_MAP_RAM_H5B00                     ; HL points to screen memory containing tilemap
    DEC HL

    ; ##########################################
    LD A, TI_EMPTY_D198
    LD B, _TI_H_D40

    ; Number of loops: 40*32
.loopH
    PUSH BC
    LD B, _TI_V_D32

.loopV
    LD (HL), TX_PALETTE_D0                      ; Set palette for tile.
    INC HL
    
    LD (HL), A                                  ; Set tile id.
    INC HL  
    DJNZ .loopV

    POP BC
    DJNZ .loopH

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                        CleanTiles                        ;
;----------------------------------------------------------;
;  - B: amount of tiles to clean.
CleanTiles
    LD HL, TI_MAP_RAM_H5B00                     ; HL points to screen memory containing tilemap.
    DEC HL

    ; ##########################################
    LD A, TI_EMPTY_D198
.loop

    LD (HL), TX_PALETTE_D0                      ; Set palette for tile.
    INC HL
    
    LD (HL), A                                  ; Set tile id.
    INC HL  

    DJNZ .loop                                  ; Loop until B == 0.

    RET                                         ; ## END of the function ##

;----------------------------------------------------------;
;                       ENDMODULE                          ;
;----------------------------------------------------------;
    ENDMODULE