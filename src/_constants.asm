/*
  Copyright (c) 2027 Maciej Miklas
  Licensed under the Apache License, Version 2.0. See the LICENSE file for details.
*/
;----------------------------------------------------------;
;                     Global Constants                     ;
;----------------------------------------------------------;
; Some documentation copied from https://wiki.specnext.dev

    ;DEFINE DEMO_MODE  1                          ; Demo release, level 1 -3.

    IFDEF DEMO_MODE
gameVersion             DB "V2.00 - DEMO"
GAME_VERSION_SIZE       = 12
    ELSE
gameVersion             DB "V2.00"
GAME_VERSION_SIZE       = 5
    ENDIF 

DEMO_LEVELS_D3          = 3

;----------------------------------------------------------;
;                  General Registers                       ;
;----------------------------------------------------------;
; Bits:
;  - 7: Enable turbo mode (0 = disabled, 1 = enabled) (0 after a PoR or Hard-reset)
;  - 6: DMA mode (0 = zxn dma, 1 = z80 dma) (Only ZX Next board, 0 after a PoR or Hard-reset)
;  - 5: Enable Lightpen (1 = enabled)(0 after a PoR or Hard-reset)
;  - 4: DivMMC automatic paging (1 = enabled)(0 after a PoR or Hard-reset)
;  - 3: Enable Multiface (1 = enabled)(0 after a PoR or Hard-reset)
;  - 2: PS/2 mode (0 = keyboard, 1 = mouse) (exchanges the keyboard/mouse pins on the PS/2 connector) (0 after a PoR or Hard-reset)
;  -1-0: Audio chip mode (00 = YM, 01 = AY, 1X = Disabled)
_GL_REG_PERIPHERAL2_H06 = $6 
_GL_REG_PERIPHERAL3_H08 = $8                ; Bit 3 = enable the 8-bit DACs (#lz).

_GL_REG_TURBO_H07       = $7                ; Bit 1-0 = Turbo (00 = 3.5MHz, 01 = 7MHz, 10 = 14MHz, 11 = 28Mhz)

_GL_REG_TRANP_COL_H14   = $14               ; Global transparency color.
_GL_REG_SELECT_H243B    = $243B             ; This Port is used to set the register number.
_GL_REG_VL_MSB_H1E      = $1E               ; Active video line, bit 0 = bit 8 of the line.
_GL_REG_VL_H1F          = $1F               ; Active video line (LSB).

; Turbo Sound Next Control Register.
; Bits:
;  - 7: 
;  - 6: 1 to enable left audio.
;  - 5: 1 to enable right audio.
;  - 4-2:
;  - 1-0: Selects active chip:
;     - 00: Unused.
;     - 01: AY3.
;     - 10: AY2.
;     - 11: AY1.
_GL_REG_SOUND_HFFFD     = $FFFD             ; AY reg

_GL_REG_SOUND_AY1       = %1'11'111'11 
_GL_REG_SOUND_AY2       = %1'11'111'10 
_GL_REG_SOUND_AY3       = %1'11'111'01 

;----------------------------------------------------------;
;                 Peripheral Control 1                     ;
;----------------------------------------------------------;

; (R/W) 0x05 (05) => Peripheral 1 setting:
; Bits:
;  - 7-6: joystick 1 mode (LSB)
;  - 5-4: joystick 2 mode (LSB)
;  - 3:   joystick 1 mode (MSB)
;  - 2:   50/60 Hz mode (0 = 50Hz, 1 = 60Hz)(0 after a PoR or Hard-reset)
;  - 1:  joystick 2 mode (MSB)
;  - 0:  enable Scandoubler (1 = enabled)(1 after a PoR or Hard-reset)
; Joystick modes:
; 000 = Sinclair 2 (67890)
; 001 = Kempston 1 (port 0x1F)
; 010 = Cursor (56780)
; 011 = Sinclair 1 (12345)
; 100 = Kempston 2 (port 0x37)
; 101 = MD 1 (3 or 6 button joystick port 0x1F)
; 110 = MD 2 (3 or 6 button joystick port 0x37)
_PERIPHERAL_01_H05      = $05

;----------------------------------------------------------;
;                 Peripheral Control                       ;
;----------------------------------------------------------;

;(R/W) 0x09 (09) => Peripheral 4 setting:
; Bits:
;  - 7: mono setting for AY 2 (1 = mono, 0 default).
;  - 6: mono setting for AY 1 (1 = mono, 0 default).
;  - 5: mono setting for AY 0 (1 = mono, 0 default).
;  - 4: sprite id lockstep (1 = Nextreg 0x34 and IO Port 0x303B are in lockstep, 0 default).
;  - 3: disables Kempston port ($DF) if set.
;  - 2: disables divMMC ports ($E3, $E7, $EB) if set.
; - bits 1-0 = scanlines (0 after a PoR or Hard-reset).
; - 00 = scanlines off.
; - 01 = scanlines 75%.
; - 10 = scanlines 50%.
; - 11 = scanlines 25%.
_PERIPHERAL_04_H09      = $09

;----------------------------------------------------------;
;                     Clip Window                          ;
;----------------------------------------------------------;
; All clippings have the samne settings:
; Bits 7-0 = coordinates of the clip window
; 1st write – X1 position
; 2nd write – X2 position
; 3rd write – Y1 position
; 4rd write – Y2 position

_CLIP_FULL_X1_D0           = 0
_CLIP_FULL_X2_D159         = 159                ; For 320x256 the the X coords are internally doubled.
_CLIP_FULL_Y1_D0           = 0
_CLIP_FULL_FULLY2_D255     = 255

; Clip window layer 2.
_DC_REG_CLIP_L2_H18     = $18

; Clip window sprites.
_GL_REG_CLIP_SPR_H19    = $19

; Clip window tilemap.
_GL_REG_CLIP_TI_H1      = $1B

; Clip window control.
; bits 7-4 = Reserved, must be 0
; Bits:
;  - 3: reset the tilemap clip index
;  - 2: reset the ULA/LoRes clip index.
;  - 1: reset the sprite clip index.
;  - 0: reset the Layer 2 clip index.
_GL_REG_CLIP_CTR_H1C    = $1C
_GL_REG_CLIP_ALL        = %0000'1111 

;----------------------------------------------------------;
;                   Display Control                        ;
;----------------------------------------------------------;

; Layer 2 RAM bank.
_DC_REG_L2_BANK_H12     = $12

; Layer 2 Offset X (0-255) (0 after a reset).
_DC_REG_L2_OFFSET_X_H16 = $16

; Layer 2 Offset Y. (0-191) (0 after a reset).
_DC_REG_L2_OFFSET_Y_H17 = $17

; Tilemap Offset X MSB.
; Bits:
;  - 7-2 = Reserved, must be 0,
;  - 1-0 = MSB X Offset.
_DC_REG_TI_X_MSB_H2F    = $2F

; Tilemap Offset X LSB.
; Bits:
;  - 7-0 = LSB X Offset.
_DC_REG_TI_X_LSB_H30    = $30

; Tilemap Offset Y.
_DC_REG_TI_Y_H31        = $31

; ULA / LoRes Offset X.
_DC_REG_ULA_X_H32       = $32

; ULA / LoRes Offset Y.
_DC_REG_ULA_Y_H33       = $33

; Bits:
;  - 7: 1 to enable Layer 2 (alias for bit 1 in Layer 2 Access Port $123B),
;  - 6: 1 to enable ULA shadow display (alias for bit 3 in Memory Paging Control $7FFD),
;  - 5-0: Alias for bits 5-0 in Timex Sinclair Video Mode Control $xxFF.
;
; The 256x192x8bpp mode is simple 256 color mode, one pixel is one byte (index into Layer 2 palette), pixels are stored from left to right, 
; from top to bottom.
; The 320x256x8bpp mode is similar, but pixels are stored from top to bottom, then from left to right.
; 
; Don't forget to set up the clip window (_DC_REG_CLIP_L2_H18) for 320x256 mode, to make whole area visible, use 0,159,0,255 settings.
_DC_REG_CONTROL1_H69    = $69

; Bits:
;  - 7-6: reserved, must be 0.
;  - 5-4: layer 2 resolution (0 after soft reset).
;  - '00': 256x192, 8BPP.
;  - '01': 320x256, 8BPP.
;  - '10': 640x256, 4BPP.
;  - 3-0: palette offset (0 after soft reset).
_DC_REG_LA2_H70         = $70

; Selects color index that will be read or written (_DC_REG_LA2_PAL_VAL_H44).
_DC_REG_LA2_PAL_IDX_H40 = $40

; Palette Value (8 bit color).
; bits 7-0 = Color for the palette index selected by the register 0x40.
; (Format is RRRGGGBB - the lower blue bit of the 9-bit color will be a logical or of blue bits 1 and 0 of this 8-bit value.)
; After the write, the palette index is auto-incremented to the next index if the auto-increment is enabled at reg 0x43.
_DC_REG_LA2_PAL_VAL_H41 = $41

; Palette Control
; Bits:
;  - 7: '1' to disable palette write auto-increment (for _DC_REG_LA2_PAL_VAL_H44),
;  - 6-4: Select palette for reading or writing:
;     000 = ULA first palette.
;     100 = ULA second palette.
;     001 = Layer 2 first palette.
;     101 = Layer 2 second palette.
;     010 = Sprites first palette.
;     110 = Sprites second palette.
;     011 = Tilemap first palette.
;     111 = Tilemap second palette.
;  - 3: Select Sprites palette (0 = first palette, 1 = second palette).
;  - 2 Select Layer 2 palette (0 = first palette, 1 = second palette).
;  - 1: Select ULA palette (0 = first palette, 1 = second palette).
;  - 0: Enable ULANext mode if 1. (0 after a reset).
_DC_REG_LA2_PAL_CTR_H43 = $43

; Palette Value (9 bit color).
; Two consecutive writes are needed to write the 9 bit color.
; 1st write: bits 7-0 = RRRGGGBB
; 2nd write:
;    If writing a L2 palette:
;      Bits:
;       - 7: 1 for L2 priority color, 0 for normal.
;            Priority color will always be on top even on an SLU priority arrangement. If you need the exact same color on priority and non 
;            priority locations you will need to program the same color twice changing bit 7 to 0 for the second color.
;       - 6-1: Reserved, must be 0.
;       - 0: LSB B.
;   If writing another palette:
;     Bits:
;      - 7-1: Reserved, must be 0.
;      - 0:  LSB B.
; After the two consecutive writes the palette index is auto-incremented if the auto-increment is enabled by reg 0x43.
_DC_REG_LA2_PAL_VAL_H44 = $44

; Transparency index for the Tilemap.
; Bits:
;  - 7-4 = Reserved, must be 0.
;  - 3-0 = Set the index value (0xF after reset).
_DC_REG_TI_TRANSP_H4C = $4C

; Bits:
;  -  7-1: 7-1 Reserved, must be 0
;  -  0: MSB for X pixel offset.
_DC_REG_LA2_OFFS_H71    = $71

;----------------------------------------------------------;
;                     ROM routines                         ;
;----------------------------------------------------------;
_ROM_PRINT_H10          = $10                   ; ROM address for "Print Character from A" routine.

; ROM address for "Print Text" routine.
; Input:
;    - DE: RAM location containing the text.
;    - BC: Size of the text.
_ROM_PRINT_TEXT_H203C   = $203C

;----------------------------------------------------------;
;                  PRINT Control Codes                     ;
;----------------------------------------------------------;
_PR_INK_H10             = $10
_PR_PAPER_H11           = $11
_PR_FLASH_H12           = $12
_PR_BRIGHT_H13          = $13
_INVERSE_H14            = $14
_PR_OVER_H15            = $15
_PR_AT_H16              = $16
_PR_TAB_H17             = $17
_PR_CR_H0C              = $0C
_PR_ENTER_H0D           = $0D

;----------------------------------------------------------;
;                     RAM 8K Slots                         ;
;----------------------------------------------------------;
_RAM_SLOT0_STA_H0000    = $0000
_RAM_SLOT0_END_H1FFF    = $1FFF

_RAM_SLOT1_STA_H2000    = $2000
_RAM_SLOT1_END_H3FFF    = $3FFF

_RAM_SLOT2_STA_H4000    = $4000
_RAM_SLOT2_END_H5FFF    = $5FFF

_RAM_SLOT3_STA_H6000    = $6000
_RAM_SLOT3_END_H7FFF    = $7FFF

_RAM_SLOT4_STA_H8000    = $8000
_RAM_SLOT4_END_H9FFF    = $9FFF

_RAM_SLOT5_STA_HA000    = $A000
_RAM_SLOT5_END_HBFFF    = $BFFF

_RAM_SLOT6_STA_HC000    = $C000
_RAM_SLOT6_END_HDFFF    = $DFFF

_RAM_SLOT7_STA_HE000    = $E000
_RAM_SLOT7_END_HFFFF    = $FFFF

_RAM_SLOT0              = 0
_RAM_SLOT1              = 1
_RAM_SLOT2              = 2
_RAM_SLOT3              = 3
_RAM_SLOT4              = 4
_RAM_SLOT5              = 5
_RAM_SLOT6              = 6
_RAM_SLOT7              = 7

;----------------------------------------------------------;
;                          MMU                             ;
;----------------------------------------------------------;
_MMU_REG_SLOT0_H50      = $50                   ; $0000 - $1FFF
_MMU_REG_SLOT1_H51      = $51                   ; $2000 - $3FFF
_MMU_REG_SLOT2_H52      = $52                   ; $4000 - $5FFF
_MMU_REG_SLOT3_H53      = $53                   ; $6000 - $7FFF
_MMU_REG_SLOT4_H54      = $54                   ; $8000 - $9FFF
_MMU_REG_SLOT5_H55      = $55                   ; $A000 - $BFFF
_MMU_REG_SLOT6_H56      = $56                   ; $C000 - $DFFF
_MMU_REG_SLOT7_H57      = $57                   ; $E000 = $FFFF
_MMU_ROM_HFF             = $FF                   ; Slot 0 or 1 value for the ROM.

;----------------------------------------------------------;
;                        Sprites                           ;
;----------------------------------------------------------;
_SPR_REG_NR_H34         = $34                   ; Sprite Number/ID
_SPR_REG_X_H35          = $35                   ; Sprite X coordinate
_SPR_REG_Y_H36          = $36                   ; Sprite Y coordinate

; Bits:
;  - 7-4: Palette offset added to top 4 bits of sprite color index.
;  - 3: X mirror.
;  - 2: Y mirror.
;  - 1: Rotate.
;  - 0: MSB of X coordinate (palette offset indicator for relative sprites).
_SPR_REG_ATR2_H37       = $37
_SPR_REG_ATR2_MIRX_BIT  = 3
_SPR_REG_ATR2_MIRY_BIT  = 2
_SPR_REG_ATR2_ROT_BIT   = 1
_SPR_REG_ATR2_OVER_BIT  = 0
_SPR_REG_ATR2_RES_PAL   = %00001111             ; Mask to reset palette bits.
_SPR_REG_ATR2_OVERFLOW  = %00000001
_SPR_REG_ATR2_EMPTY     = %00000000             ; No rotation, no mirror, no overflow.

; Bits:
;  - 7: Visible flag (1 = displayed).
;  - 6: Extended attribute (1 = Sprite Attribute 4 is active).
;  - 5-0: Pattern used by sprite (0-63).
_SPR_REG_ATR3_H38       = $38

_SPR_ATTR3_SHOW         = %10000000
_SPR_ATTR3_HIDE         = %00000000

_SPR_ATTR3_SHOW_EXT     = %11000000
_SPR_ATTR3_HIDE_EXT     = %01000000
_SPR_ATTR3_EX_BIT_6     = 6

; Bits:
;  - 7: H (1 = sprite uses 4-bit patterns).
;  - 6: N6 (0 = use the first 128 bytes of the pattern else use the last 128 bytes).
;  - 5: 1 if relative sprites are composite, 0 if relative sprites are unified scaling.
;  - 4-3: X scaling (00 = 1x, 01 = 2x, 10 = 4x, 11 = 8x).
;  - 2-1: Y scaling (00 = 1x, 01 = 2x, 10 = 4x, 11 = 8x).
;  - 0: MSB of Y coordinate.
_SPR_REG_ATR4_H39       = $39
_SPR_REG_ATR4_INC_H79   = $79                   ; Sprite Attribute 4 with automatic post increment of sprite number.

_SPR_ATR4_ANCHOR        = %00100000             ; Anchor with unified relatives.
_SPR_ATR4_RELATIVE      = %01000000             ; Relative sprite.

; Sprite and Layers system.
; Bits:
;  - 7: LoRes mode, 128 x 96 x 256 colors (1 = enabled).
;  - 6: Sprite priority (1 = sprite 0 on top, 0 = sprite 127 on top).
;  - 5: Enable sprite clipping in over border mode (1 = enabled).
;  - 4-2: set layers priorities:
;   Reset default is 000, sprites over the Layer 2, over the ULA graphics:
;    S - Sprites, L - Layer 2, U - ULA
;    - 000: S L U
;    - 001: L S U
;    - 010: S U L - (Top - Sprites, Enhanced_ULA, Layer 2)
;    - 011: L U S
;    - 100: U S L
;    - 101: U L S
;    - 110: S(U+L) ULA and Layer 2 combined, colors clamped to 7.
;    - 111: S(U+L-5) ULA and Layer 2 combined, colors clamped to [0,7].
;  - 1: Over border (1 = yes)(Back to 0 after a reset).
;  - 0: Sprites visible (1 = visible)(Back to 0 after a reset).
_SPR_REG_SETUP_H15      = $15

_SPR_PORT_H303B         = $303B

; Sprite transparency index (8-bit sprites: palette index, 4-bit sprites: lower 4 bits). Default $E3.
_SPR_REG_TRANSP_H4B     = $4B
_SPR_TRANSP_DEF_HE3     = $E3

;----------------------------------------------------------;
;                        Tiles                             ;
;----------------------------------------------------------;

; 320/8*2 = 80 bytes pro row -> single tile has 8x8 pixels. 320/8 = 40 tiles pro line, each tile takes 2 bytes.
_TI_PIXELS_D8           = 8                     ; Size of a single tile in pixels.
_TI_H_D40               = 40
_TI_V_D32               = 32
_TI_H_BYTES_D80         = _TI_H_D40 *2 

; Tilemap Offset X MSB.
; bits 7-2 = Reserved, must be 0
; bits 1-0 = MSB X Offset.
; Meaningful Range is 0-319 in 40 char mode, 0-639 in 80 char mode.
_TI_OFFSET_X_MSB_H2F    = $2F
_TI_OFFSET_X_MAX        = 319

; Tilemap Offset X LSB.
; Meaningful range is 0-319 in 40 char mode, 0-639 in 80 char mode.
_TI_OFFSET_X_LSB_H30    = $30

; Tilemap Offset Y
_TI_OFFSET_Y_H31        = $31

; Tilemap Control
; Bits:
;  - 7: 1 to enable the tilemap.
;  - 6: 0 for 40x32, 1 for 80x32.
;  - 5: 1 to eliminate the attribute entry in the tilemap.
;  - 4: palette select.
;  - 3-2: Reserved set to 0.
;  - 1: 1 to activate 512 tile mode.
;  - 0: 1 to force tilemap on top of ULA.
_TI_MAP_CONTROL_H6B     = $6B

; Tilemap Attribute.
; Bits:
;  - bits 7-4: Palette Offset.
;  - bit 3: X mirror.
;  - bit 2: Y mirror.
;  - bit 1: Rotate.
;  - bit 0: ULA over tilemap. (bit 8 of the tile number if 512 tile mode is enabled). Active tile attribute if bit 5 of NEXTREG 0x6B is set.
_TI_ATTRIBUTE_H6C       = $6C

; Tilemap Base Address.
; The value written is an offset into Bank 5 allowing the tilemap to be placed at any multiple of 256 bytes.
; Writing a physical MSB address in 0x40-0x7F or 0xC0-0xFF range is permitted.
; The value read back should be treated as having a fully significant 8-bit value.
;
; bits 7-6: Read back as zero, write values ignored.
; bits 5-0: MSB of the address of the tilemap in Bank 5 ($A000 - $BFFF).
_TI_MAP_ADR_H6E         = $6E

; Tile Definitions Base Address.
; The value written is an offset into Bank 5 allowing tile definitions to be placed at any multiple of 256 bytes.
; Writing a physical MSB address in 0x40-0x7F or 0xC0-0xFF range is permitted. 
; The value read back should be treated as having a fully significant 8-bit value.
; Bits:
;  - 7-6: Read back as zero, write values ignored.
;  - 5-0: MSB of the address of tile definitions in Bank 5.
_TI_DEF_ADR_H6F         = $6F

;----------------------------------------------------------;
;                         DMA                              ;
;----------------------------------------------------------;
_DMA_PORT_H6B           = $6B                   ; DMA Port in zxnDMA mode, https://wiki.specnext.dev/DMA

;----------------------------------------------------------;
;                        Copper                            ;
;----------------------------------------------------------;
; https://wiki.specnext.dev/Copper
_GL_REG_VALUE_H253B     = $253B                 ; Port to read/write the register selected via _GL_REG_SELECT_H243B.
_COP_DATA_H60           = $60                   ; Copper data, 8-bit write, write index auto-increments.
_COP_CTR_LO_H61         = $61                   ; Copper write index, bits 7-0.

; Copper control high. Bits:
;  - 7-6: Mode, see _COP_MODE_xxx. Writing the same mode again does not restart the Copper.
;  - 5-3: Reserved, write 0.
;  - 2-0: Copper write index, bits 10-8.
_COP_CTR_HI_H62         = $62
_COP_MODE_STOP          = %00'000'000           ; Stop the Copper, the CPC is kept.
_COP_MODE_FRAME         = %11'000'000           ; Start, and restart from index 0 at the start of every frame.

;----------------------------------------------------------;
;                        Colors                            ;
;----------------------------------------------------------;
_BORDER_IO_HFE          = $FE
_COL_BLACK_D0           = 0
_COL_BLUE_D1            = 1
_COL_RED_D2             = 2
_COL_MAGENTA_D3         = 3
_COL_GREEN_D4           = 4
_COL_CYAN_D5            = 5
_COL_YELLOW_D6          = 6
_COL_WHITE_D7           = 7

;----------------------------------------------------------;
;                     Input processing                     ;
;----------------------------------------------------------;

;            Bit:    4   3   2   1   0
; %11111110 ($FE)    V   C   X   Z   SHIFT
; %11111101 ($FD)    G   F   D   S   A
; %11111011 ($FB)    T   R   E   W   Q
; %11110111 ($F7)    5   4   3   2   1
; %11101111 ($EF)    6   7   8   9   0
; %11011111 ($DF)    Y   U   I   O   P
; %10111111 ($BF)    H   J   K   L   ENTER
; %01111111 ($7F)    B   N   M   DEL SPC

_KB_V_TO_SH_HFE         = $FE                   ; Mask for row: V, C, X, Z, SHIFT
_KB_G_TO_A_HFD          = $FD                   ; Mask for row: G, F, D, S, T, A
_KB_T_TO_Q_HFB          = $FB                   ; Mask for row: T, R, E, W, Q
_KB_5_TO_1_HF7          = $F7                   ; Mask for row: 1, 2, 3, 4, 5, read left arrow key
_KB_6_TO_0_HEF          = $EF                   ; Mask for row: 6, 7, 8, 9, 0, arrow keys: up/down/right
_KB_P_TO_Y_HDF          = $DF                   ; Mask for row: P, O, I, U, Y
_KB_H_TO_ENT_HBF        = $BF                   ; Mask for row: H, J, K, L, ENTER
_KB_B_TO_SPC_H7F        = $7F                   ; Mask for row: B, M, M, FULL-STOP, SPACE

_KB_REG_HFE             = $FE                   ; Activate keyboard input.

_JOY_REG_H1F            = $1F                   ; Activate kempston input.
_JOY_MASK_H20           = $20                   ; Mask to read Kempston input.

;----------------------------------------------------------;
;                         ULA                              ;
;----------------------------------------------------------;
_ULA_COLOR_START_H5800  = $5800                 ; Start of Display Color RAM.
_ULA_COLOR_END_H5AFF    = $5AFF                 ; End of Display Color RAM.
_ULA_COL_SIZE           = 768                   ; Size of color RAM: $5AFF - $5800.

;----------------------------------------------------------;
;                    Common Values                         ;
;----------------------------------------------------------;

; ##############################################
; Common return types
_BANK_BYTES_D8192       = 8*1024
_SPR_SIZE_D16           = 16
_GC_FLIP_ON_D1          = 1
_GC_FLIP_OFF_D0         = 0
_OVERFLOW_BIT           =  %00000001

; ##############################################
; Screen
_SC_SHAKE_BY_D2         = 2                     ; Number of pixels to move the screen by shaking.

_SC_RESX_D320           = 320
_SC_RESX1_D319          = _SC_RESX_D320 - 1

_SC_RESY_D256           = 256
_SC_RESY1_D255          = _SC_RESY_D256 -1

_SC_L2_MAX_OFFSET_D191  = 191                   ; Max value for _DC_REG_L2_OFFSET_Y_H17.

; Ground level from Fred's sprite perspective
_GSC_X_MIN_D0           = 0
_GSC_X_MAX_D315         = 315
_GSC_Y_MIN_D15          = 15
_GSC_Y_MAX_D232         = 232
_GSC_Y_MAX2_D238        = _GSC_Y_MAX_D232 + 4

_BM_XRES_D320           = 320
_BM_YRES_D256           = 256
_BM_YRES_D255           = 255

_GND_THICK_D8           = 8                     ; The thickness of the ground (tilemap).
_GSC_JET_GND_D217       = _GSC_Y_MAX_D232 - _GND_THICK_D8 +1

; ##############################################
; Game bar
_BAR_TILES_D6           = 6
_BAR_FULL_SPR_D176      = 176
_BAR_EMPTY_SPR_D182     = 182

_BAR_RED_A1_SPR_D180    = 180
_BAR_RED_A2_SPR_D181    = 181

_BAR_RED_B1_SPR_D188    = 188
_BAR_RED_B2_SPR_D189     = 189

; ##############################################
; Game Levels
_LEVEL_MIN_D1           = 1
_LEVEL_MAX_D10          = 10

;----------------------------------------------------------;
;       Single Enemy and Formation (Pattern Enemy)         ;
;----------------------------------------------------------;

; Extends #SPR by additional params.
    STRUCT ENP
; Setup bits:
;  - 0: #ENP_BIT_ALONG_D0
;  - 1: #ENP_BIT_DEPLOY_D1
;  - 2: #ENP_BIT_BOUNCE_D2
;  - 3: #ENP_BIT_BOUNCE_AN_D3
;  - 7: #ENP_BIT_REVERSE_Y_D7
SETUP                   DB
MOVE_DELAY              DB                      ; Number of frames to skipp.
MOVE_DELAY_CNT          DB                      ; Counts from MOVE_DELAY to 0.
MOVE_PX                 DB                      ; Number of pixels to move.
RESPAWN_DELAY           DB                      ; Number of game loops delaying respawn.
RESPAWN_DELAY_CNT       DB                      ; Respawn delay counter.
RESPAWN_Y               DB                      ; Respawn Y position.
MOVE_PAT_ADDR           DW                      ; Pointer to the movement pattern (#movePatternXX).
MOVE_PAT_POS            DB                      ; Position in #MOVE_PAT_ADDR. Counts from #MOVE_PAT_STEP_OFFSET_D1 to #movePatternXX.
MOVE_PAT_STEP           DB                      ; Counters X,Y from current move pattern.
MOVE_PAT_STEP_RCNT      DB                      ; Counter for repetition of single move pattern st Counts towards 0.
    ENDS

; Setup values loaded for each level for #SPR
    STRUCT ENPS
RESPAWN_Y               DB                      ; Value for: ENP.RESPAWN_Y
RESPAWN_DELAY           DB                      ; Value for: ENP.RESPAWN_DELAY
MOVE_PAT_ADDR           DW                      ; Value for: ENP.MOVE_PAT_ADDR
SDB_INIT                DB                      ; Value for: SPR.SDB_INIT
SETUP                   DB                      ; Value for: ENP.SETUP
    ENDS

;----------------------------------------------------------;
;           Memory Structure for Single Sprite             ;
;----------------------------------------------------------;
    STRUCT SPR
ID                      DB                      ; Sprite ID for #_SPR_REG_ATR3_H38.
SDB_INIT                DB                      ; Initial ID of Sprite from #srSpriteDB.
SDB_POINTER             DW                      ; Pointer to #srSpriteDB record.
X                       DW                      ; X position of the sprite.
Y                       DB                      ; Y position of the sprite.

; Bits:
;   - 0:    #SPRITE_ST_VISIBLE_BIT
;   - 1:    #SPRITE_ST_ACTIVE_BIT
;   - 2:    Not used, but reserved for simple sprite (sr).
;   - 3:    #SPRITE_ST_MIRROR_X_BIT
;   - 4-8:  Not used by simple sprite (sr), can be used by others, for example: jw.STATE_SHOT_TOD_DIR_BIT.
STATE                   DB
NEXT                    DB                      ; ID in #ssSpriteDB for next animation record/state.
REMAINING               DB                      ; Amount of animation frames (bytes) that still need to be processed within current #srSpriteDB record.
COLLISION_CNT           DB                      ; Counts towards 0, once 0 is reached, the enemy can hit Fred.
EXT_DATA_POINTER        DW                      ; Pointer to additional data structure for this sprite.
    ENDS

;----------------------------------------------------------;
;         Memory Structure for Following Enemy             ;
;----------------------------------------------------------;

    STRUCT FE
STATE                   DB                      ; See: #fe.STATE_XXX.
RESPAWN_Y               DB                      ; Respawn Y position.
RESPAWN_DELAY           DB                      ; Number of game loops delaying respawn.
MOVE_DELAY              DB

; Values changed during runtime
MOVE_DELAY_CNT          DB                      ; Counts down from #FE.MOVE_DELAY to 0.
RESPAWN_DELAY_CNT       DB                      ; Respawn delay counter, counts up from 0 to #FE.RESPAWN_DELAY.
FOLLOW_OFF_CNT          DB                      ; Disables following (direction change towards Fred) for a few loops.
SKIP_XY_CNT             DB                      ; Holds skip counters for x/y, same bits as on #FE.STATE (1-2 for x and 5-6 for y).
ANGLES_IDX              DB                      ; Current offset to #angles, set after direction change.
ANGLES_IDX_END          DB                      ; End offset to #angles, inclusive.
    ENDS

; Definition for each level
    STRUCT FES
STATE                   DB                      ; Value for FE.STATE
RESPAWN_Y               DB                      ; Value for FE.RESPAWN_Y
RESPAWN_DELAY           DB                      ; Value for FE.RESPAWN_DELAY
MOVE_DELAY              DB                      ; Value for FE.MOVE_DELAY
    ENDS

STATE_DEPLOY_RIGHT      = %000'0'0000           ; Deploy on the right side of the screen and move left.
STATE_DEPLOY_LEFT       = %000'1'0000           ; Deploy on the left side of the screen and move right.


;----------------------------------------------------------;
;         Memory Structure for Tile Animation              ;
;----------------------------------------------------------;

; Single tile frame
    STRUCT TF
POS                     DW                      ; Tile offset as byte starting from #ti.TI_MAP_RAM_H5B00.
TID                     DB                      ; Tile ID from "tile.spr".
PAL                     DB                      ; Palette offset.
    ENDS

;----------------------------------------------------------;
;                        In Game Stars                     ;
;----------------------------------------------------------;
    STRUCT SC                                   ; Stars column.
BANK                    DB                      ; Image bank number from 0 to 9.
X_OFFSET                DB                      ; X offset (column) from the beginning of the bank, max 32 (32=8192/256).
SIZE                    DB                      ; Amount of stars.
    ENDS

;----------------------------------------------------------;
;                          Rocket                          ;
;----------------------------------------------------------;
_EXHAUST_SPRID_D83      = 83                    ; Sprite ID for exhaust.