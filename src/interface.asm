; Apollo64 V1.1, 6510 interface for the Commodore 64
;
; Recovered from side 1. The unpacked BOOT supplies $b000-$b967 and
; $c000-$cffe. The separate SCREEN program fills $bd00-$bd89 in the gap.
; This is a disassembly. Names and comments are reconstructed, drawing on
; a64-interface.asm where the two versions agree. The calendar now uses
; part of the unused space below SCREEN. Keep the BASIC entry points fixed.
;
; Assemble with 64tass in its default text mode. The PRG header sets $b000.
; The interface accesses RAM at $b000-$bfff by banking BASIC out.
; The same addresses can denote BASIC ROM routines when BASIC is banked in.

; Zero page, KERNAL workspace and vectors
cpu_port           = $0001
line_length        = $0002
line_limit         = $0003
string_ptr         = $0022
txttab             = $002b
arytab             = $002f
strend             = $0031
varaddr            = $0049
move_src           = $004b
move_dst           = $004d
dump_ptr           = $005f
fac                = $0061
txtptr             = $007a
status             = $0090
output_device      = $009a
output_byte        = $009e
ti                 = $00a0
tape_index         = $00a6
rs232_input        = $00a7
tape_ptr           = $00b2
rs232_output       = $00b6
keycode            = $00c5
key_count          = $00c6
reverse_mode       = $00c7
screen_ptr         = $00d1
cursor_column      = $00d3
quote_mode         = $00d4
cursor_row         = $00d6
insert_mode        = $00d8
rx_ptr             = $00f7
tx_ptr             = $00f9
temp1              = $00fb
temp2              = $00fc
msg_ptr            = $00fe
stack              = $0100
key_buffer         = $0277
text_color         = $0286
shift_flags        = $028d
rx_end             = $029b
rx_start           = $029c
tx_start           = $029d
tx_end             = $029e
cia2_mask          = $02a1
irq_entry          = $02a7
status_name        = $02bc
status_baud        = $02c6
error_vec          = $0300
warm_vec           = $0302
irq_vec            = $0314
brk_vec            = $0316
chrout_vec         = $0326

; Apollo64 shared memory (also used by BASIC PEEK and POKE)
terminal_mode      = $033c
add_lf             = $033d
remote_only        = $033e
day                = $033f
month              = $0340
online             = $0341
input_key          = $0342
minutes_left       = $0343
message_id         = $0344
first_new          = $0346
drive              = $0348
carrier            = $034a
wrap_position      = $034d
abort_flag         = $034e
rainbow_mode       = $034f
idle_carrier       = $0351
daily_stats        = $0352
page_size          = $0359
page_lines         = $035a
auto_caps          = $035b
previous_char      = $035c
fast_mode          = $035d
year               = $035e     ; Years since 1900.
clock_state        = $035f     ; 0 normal, 1 setting time, 2 saw 11:59 PM.
parsed_month       = $0360     ; SYS 49209 results, zero month means invalid.
parsed_day         = $0361
parsed_year        = $0362     ; Years since 1900.
cursor_sprite      = $0380
baud_timer         = $03e8
result             = $03fc
option             = $03fd
screen             = $0400
status_width       = $07f8
sprite_ptr_1       = $07f9
next_message       = $0801
base_buffer        = $0c28
utl_buffer         = $0e00
keytable           = $a09e

; VIC-II, SID, color RAM and CIAs
sprite_x           = $d002
sprite_y           = $d003
sprite_x_msb       = $d010
sprite_enable      = $d015
vic_memory         = $d018
border             = $d020
background         = $d021
sprite_color       = $d028
voice1_control     = $d404
voice2_freq        = $d407
voice2_control     = $d40b
voice2_ad          = $d40c
voice2_sr          = $d40d
sid_volume         = $d418
color_ram          = $d800
idle_tenths        = $dc08
idle_seconds       = $dc09
idle_minutes       = $dc0a
user_port          = $dd01
timer_a            = $dd04
tenths             = $dd08
seconds            = $dd09
minutes            = $dd0a
hours              = $dd0b
timer_control      = $dd0e

; BASIC and KERNAL routines
chrget             = $0073
chrgot             = $0079
warm               = $a483
relink             = $a533
scan_next          = $a906
frmevl             = $ad9e
comma              = $aefd
lookup             = $b08b
intflt             = $b391
byte_to_fac        = $b3a2
strres             = $b475
discrd             = $b6a3
free_string        = $b6a6
qint               = $bc9b
fltasc             = $bddd
basic_error        = $e38b
kernal_irq         = $ea31
rs232_next_bit     = $ef06
rs232_irq_mask     = $ef3b
tape_check         = $f80d
tape_write         = $f864
restor             = $ff8a
readst             = $ffb7
setlfs             = $ffba
setnam             = $ffbd
open               = $ffc0
close              = $ffc3
chkin              = $ffc6
chkout             = $ffc9
clrchn             = $ffcc
chrin              = $ffcf
chrout             = $ffd2
load               = $ffd5
save               = $ffd8
getin              = $ffe4

* = $b000

; The IRQ stub at irq_entry banks out BASIC before calling this routine.
; Track the cursor with sprite 1 and cycle the status bar with F7.
irq:
        lda minutes_left
        sta status_bar+24
        lda text_color
        sta sprite_color
        lda cursor_column
        cmp #$28
        bcc position_cursor
        sbc #$28
position_cursor:
        cmp #$1d
        bcs cursor_right
        asl a
        asl a
        asl a
        clc
        adc #$18
        sta sprite_x
        lda #$00
        sta sprite_x_msb
        jmp position_row

cursor_right:
        sec
        sbc #$1d
        asl a
        asl a
        asl a
        sta sprite_x
        lda #$02
        sta sprite_x_msb
position_row:
        lda cursor_row
        asl a
        asl a
        asl a
        clc
        adc #$31
        sta sprite_y
        lda keycode
        cmp last_key
        beq clear_status
        sta last_key
        ldx shift_flags
        bne clear_status
        cmp #$03
        bne clear_status
        lda status_width
        bne second_row
        lda #$28
        sta status_width
        jmp clear_status

second_row:
        lda status_width
        cmp #$28
        bne hide_status
        lda #$50
        sta status_width
        jmp clear_status

hide_status:
        lda status_width
        cmp #$50
        bne clear_status
        lda #$00
        sta status_width
        ldy #$00
        lda #$20
erase_status:
        sta screen,y
        iny
        cpy #$50
        bne erase_status
clear_status:
        ldy #$00
clear_status_byte:
        lda #$20
        sta status_bar,y
        iny
        cpy #$50
        bne clear_status_byte
        lda last_char
        sta status_bar+19

; Reading hours latches the CIA 2 clock through the tenths read below.
; BASIC suspends the calendar while setting the time and date.
        lda hours
        ldx clock_state
        cpx #1
        beq copy_status_name
        jsr check_midnight

; Count each minute once at second 1. CIA 1 measures idle time.
        lda seconds
        cmp #$01
        bne check_second
        lda flag
        bne copy_status_name
        inc flag
        lda minutes_left
        beq copy_status_name
        dec minutes_left
        jmp copy_status_name

check_second:
        lda #$00
        sta flag
        jmp copy_status_name

        .fill $b0d4 - *, 0

; Build up to two rows of status information in status_bar.
copy_status_name:
        ldy #$00
copy_name_byte:
        lda status_name,y
        sta status_bar,y
        iny
        cpy #$0a
        bne copy_name_byte
        lda #$ba
        sta status_bar+34
        sta status_bar+37
        sta status_bar+45
        sta status_bar+50
        lda hours
        and #$10
        lsr a
        lsr a
        lsr a
        lsr a
        ora #$b0
        sta status_bar+32
        lda hours
        and #$0f
        ora #$b0
        sta status_bar+33
        lda minutes
        and #$f0
        lsr a
        lsr a
        lsr a
        lsr a
        ora #$b0
        sta status_bar+35
        lda minutes
        and #$0f
        ora #$b0
        sta status_bar+36
        lda seconds
        and #$f0
        lsr a
        lsr a
        lsr a
        lsr a
        ora #$b0
        sta status_bar+38
        lda seconds
        and #$0f
        ora #$b0
        sta status_bar+39
        lda tenths

; Synchronize the KERNAL jiffy clock on the hour. The hour tables map
; index 12 (12 AM) to midnight and index 24 (12 PM) to noon.
        lda temp1
        pha
        lda temp2
        pha
        lda hours
        sta temp1
        lda minutes
        bne check_local
        lda seconds
        bne check_local
        lda tenths
        bne check_local
        lda temp1
        and #$0f
        sta temp2
        lda temp1
        and #$10
        beq check_pm
        clc
        lda #$0a
        adc temp2
        sta temp2
check_pm:
        lda temp1
        bpl update_ti
        clc
        lda #$0c
        adc temp2
        sta temp2
update_ti:
        ldy temp2
        lda table1,y
        sta ti
        lda table2,y
        sta ti+1
        lda table3,y
        sta ti+2
check_local:
        lda tenths
        pla
        sta temp2
        pla
        sta temp1

; The idle level of the carrier signal is sampled in BASIC line 10081.
        lda online
        bne check_carrier
        lda #$4c
        sta status_bar+21
        jmp show_date

check_carrier:
        lda user_port
        and #$10
        cmp idle_carrier
        beq carrier_lost
        lda #$43
        sta status_bar+21
        lda #$ff
        sta carrier
        jmp show_date

carrier_lost:
        lda #$20
        sta status_bar+21
        lda #$00
        sta carrier
show_date:
        lda month
        jsr fig_num
        stx status_bar+26
        sty status_bar+27
        lda #$2f
        sta status_bar+28
        lda day
        jsr fig_num
        stx status_bar+29
        sty status_bar+30
        lda #$20
        sta status_bar+14
        sta status_bar+16
        lda fast_mode
        beq check_lf
        lda #$2f
        sta status_bar+16
check_lf:
        lda add_lf
        beq show_terminal_mode
        lda #$46
        sta status_bar+14
show_terminal_mode:
        lda terminal_mode
        bne check_ascii
        lda #$43
        sta status_bar+12
        jmp show_modem

check_ascii:
        cmp #$01
        bne check_ansi
        lda #$41
        sta status_bar+12
        jmp show_modem

check_ansi:
        cmp #$02
        bne reset_terminal_mode
        lda #$4e
        sta status_bar+12
        jmp show_modem

reset_terminal_mode:
        lda #$00
        sta terminal_mode
show_modem:
        lda #$cd
        sta status_bar+40
        sta status_bar+44
        lda #$4f
        sta status_bar+41
        lda #$44
        sta status_bar+42
        lda #$45
        sta status_bar+43
        ldy #$00
copy_baud:
        lda status_baud,y
        sta status_bar+46,y
        iny
        cpy #$04
        bne copy_baud

; Show modem signals and the receive and transmit buffer indexes.
        lda user_port
        and #$04
        beq check_sd
        lda #$54
        ldx #$52
        sta status_bar+51
        stx status_bar+52
check_sd:
        lda user_port
        and #$01
        beq check_rd
        lda #$53
        ldx #$44
        sta status_bar+54
        sta status_bar+55
check_rd:
        lda user_port
        and #$02
        beq check_cs
        lda #$52
        ldx #$44
        sta status_bar+57
        stx status_bar+58
check_cs:
        lda user_port
        and #$40
        beq check_ri
        lda #$43
        ldx #$53
        sta status_bar+60
        stx status_bar+61
check_ri:
        lda user_port
        and #$08
        beq check_cd
        lda #$52
        ldx #$49
        sta status_bar+63
        stx status_bar+64
check_cd:
        lda user_port
        and #$10
        beq check_ds
        lda #$43
        ldx #$44
        sta status_bar+66
        stx status_bar+67
check_ds:
        lda user_port
        and #$80
        beq show_buffers
        lda #$44
        ldx #$53
        sta status_bar+69
        stx status_bar+70
show_buffers:
        lda rs232_input
        sta status_bar+72
        lda rs232_output
        sta status_bar+73
        lda rx_end
        sta status_bar+75
        lda rx_start
        sta status_bar+76
        lda tx_start
        sta status_bar+78
        lda tx_end
        sta status_bar+79
        lda status_width
        beq irq_done
        ldy #$00
draw_status:
        lda status_bar,y
        ora #$80
        and #$bf
        sta screen,y
        lda #$01
        sta color_ram,y
        iny
        cpy status_width
        bne draw_status
irq_done:
        rts

; Advance the calendar and reset the daily counters.
new_day:
        jsr clear_stats
        ldx month
        lda year
        jsr days_in_month
        cmp day
        bne next_day
        cpx #12
        bne next_month
        jmp next_year
next_month:
        inc month
        lda #1
        sta day
        rts
next_day:
        inc day
        rts

        .fill $b321 - *, 0

; Return the two decimal digits in X and Y.
fig_num:
        cmp #$1e
        bcc below_thirty
        ldx #$33
        sec
        sbc #$1e
        clc
        adc #$30
        tay
        rts

below_thirty:
        cmp #$14
        bcc below_twenty
        ldx #$32
        sec
        sbc #$14
        clc
        adc #$30
        tay
        rts

below_twenty:
        cmp #$0a
        bcc single_digit
        ldx #$31
        sec
        sbc #$0a
        clc
        adc #$30
        tay
        rts

single_digit:
        ldx #$30
        clc
        adc #$30
        tay
        rts

; Translate output according to terminal_mode (0 PETSCII, 1 ASCII, 2 ANSI).
petscii_done:
        rts

translate_output:
        ldx terminal_mode
        beq petscii_done
        jsr filter_ascii
        sta translated
        lda terminal_mode
        cmp #$01
        beq to_ascii
        lda translated
        jsr ansi_color
        cmp #$12
        bne check_reverse_off
        jmp reverse_color

check_reverse_off:
        cmp #$92
        bne check_return
        lda last_color
        jsr restore_color
check_return:
        cmp #$0d
        bne check_clear
        lda last_color
        jsr restore_color
        lda #$0d
        sta translated
        jmp to_ascii

check_clear:
        cmp #$93
        bne check_down
        ldy #$76
        jmp send_escape

check_down:
        cmp #$11
        bne check_right
        ldy #$7e
        jmp send_escape

check_right:
        cmp #$1d
        bne check_up
        ldy #$8a
        jmp send_escape

check_up:
        cmp #$91
        bne check_left
        ldy #$82
        jmp send_escape

check_left:
        cmp #$9d
        bne cursor_done
        ldy #$86
        jmp send_escape

cursor_done:
        nop
to_ascii:
        lda translated
        cmp #$41
        bcc ascii_upper
        cmp #$5b
        bcs ascii_upper
        clc
        adc #$20
        jmp store_char

ascii_upper:
        cmp #$61
        bcc ascii_shifted
        cmp #$7b
        bcs ascii_shifted
        sec
        sbc #$20
        jmp map_graphics

ascii_shifted:
        cmp #$c1
        bcc ascii_delete
        cmp #$db
        bcs ascii_delete
        sec
        sbc #$80
        jmp map_graphics

ascii_delete:
        cmp #$14
        bne map_graphics
        lda #$08
        jmp store_char

map_graphics:
        ldx vic_memory
        cpx #$15
        bne map_symbols
        lda translated
        cmp #$41
        bcc map_symbols
        cmp #$60
        bcs map_symbols
        sec
        sbc #$61
        tay
        lda graphics,y
        sta translated
        jmp store_char

map_symbols:
        cmp #$a1
        bcc map_controls
        cmp #$c0
        bcs map_controls
        sec
        sbc #$a1
        tay
        lda symbols,y
        sta translated
        jmp store_char

map_controls:
        cmp #$12
        beq suppress_char
        cmp #$92
        beq suppress_char
        cmp #$0e
        beq suppress_char
        cmp #$8e
        beq suppress_char
        cmp #$93
        bne ascii_done
        lda #$0c
ascii_done:
        jmp store_char

suppress_char:
        lda #$00
        rts

store_char:
        sta translated
        rts

; Send the selected ANSI control sequence to the current output channel.
send_color:
        sta last_color
        lda #$1b
        jsr chrout
color_byte:
        lda ansi,y
        jsr chrout
        iny
        cmp #$6d
        bne color_byte
        lda #$00
        sta translated
        rts

send_escape:
        lda #$1b
        jsr chrout
escape_byte:
        lda ansi,y
        beq escape_done
        jsr chrout
        iny
        cmp #$6d
        bne escape_byte
escape_done:
        lda #$00
        sta translated
        rts

; Map PETSCII colors to offsets in the ANSI table.
ansi_color:
        sta translated
        ldx reverse_mode
        beq fg_white
        jmp bg_white

restore_color:
        sta translated
fg_white:
        cmp #$05
        bne fg_red
        ldy #$00
        jmp send_color

fg_red:
        cmp #$1c
        bne fg_cyan
        ldy #$0b
        jmp send_color

fg_cyan:
        cmp #$9f
        bne fg_purple
        ldy #$11
        jmp send_color

fg_purple:
        cmp #$9c
        bne fg_green
        ldy #$17
        jmp send_color

fg_green:
        cmp #$1e
        bne fg_yellow
        ldy #$1e
        jmp send_color

fg_yellow:
        cmp #$9e
        bne fg_brown
        ldy #$26
        jmp send_color

fg_brown:
        cmp #$95
        bne fg_light_red
        ldy #$38
        jmp send_color

fg_light_red:
        cmp #$96
        bne fg_dark_gray
        ldy #$38
        jmp send_color

fg_dark_gray:
        cmp #$97
        bne fg_gray
        ldy #$3f
        jmp send_color

fg_gray:
        cmp #$98
        bne fg_light_green
        ldy #$43
        jmp send_color

fg_light_green:
        cmp #$99
        bne fg_light_blue
        ldy #$47
        jmp send_color

fg_light_blue:
        cmp #$9a
        bne fg_light_gray
        ldy #$4b
        jmp send_color

fg_light_gray:
        cmp #$9b
        bne fg_orange
        ldy #$4f
        jmp send_color

fg_orange:
        cmp #$81
        bne fg_blue
        ldy #$32
        jmp send_color

fg_blue:
        cmp #$1f
        bne fg_done
        ldy #$22
        jmp send_color

fg_done:
        rts

reverse_color:
        lda last_color
bg_white:
        cmp #$05
        bne bg_red
        ldy #$62
        jmp send_escape

bg_red:
        cmp #$1c
        bne bg_cyan
        ldy #$66
        jmp send_escape

bg_cyan:
        cmp #$9f
        bne bg_purple
        ldy #$62
        jmp send_escape

bg_purple:
        cmp #$9c
        bne bg_green
        ldy #$6a
        jmp send_escape

bg_green:
        cmp #$1e
        bne bg_yellow
        ldy #$5e
        jmp send_escape

bg_yellow:
        cmp #$9e
        bne bg_brown
        ldy #$5e
        jmp send_escape

bg_brown:
        cmp #$95
        bne bg_light_red
        ldy #$66
        jmp send_escape

bg_light_red:
        cmp #$96
        bne bg_dark_gray
        ldy #$66
        jmp send_escape

bg_dark_gray:
        cmp #$97
        bne bg_gray
        ldy #$5e
        jmp send_escape

bg_gray:
        cmp #$98
        bne bg_light_green
        ldy #$72
        jmp send_escape

bg_light_green:
        cmp #$99
        bne bg_light_blue
        ldy #$5e
        jmp send_escape

bg_light_blue:
        cmp #$9a
        bne bg_light_gray
        ldy #$55
        jmp send_escape

bg_light_gray:
        cmp #$9b
        bne bg_orange
        ldy #$5e
        jmp send_escape

bg_orange:
        cmp #$81
        bne bg_blue
        ldy #$6e
        jmp send_escape

bg_blue:
        cmp #$1f
        bne bg_done
        ldy #$55
        jmp send_escape

bg_done:
        rts
last_color:
        .byte 0

; Filter nonprinting PETSCII codes in plain ASCII mode.
filter_ascii:
        ldx terminal_mode
        cpx #$01
        bne char_allowed
        cmp #$0d
        beq char_allowed
        cmp #$93
        beq char_allowed
        cmp #$14
        beq char_allowed
        cmp #$20
        bcc allow_shifted
        cmp #$80
        bcs allow_shifted
        jmp char_allowed

allow_shifted:
        cmp #$c0
        bcc char_blocked
        cmp #$df
        bcs char_blocked
char_allowed:
        rts

char_blocked:
        lda #$00
        rts

; ANSI escape sequences, character translation tables and IRQ data.
ansi:
        .text "[0;1;37;40m"
        .text "[0;31m"
        .text "[1;36m"
        .text "[0;35;m"
        .text "[32m"
        .text "[34m"
        .text "[1;33m"
        .text "[0;33m"
        .text "[0;33m"
        .text "[1;31;m"
        .text "[30m"
        .text "[30m"
        .text "[32m"
        .text "[34m"
        .text "[0;37m"
        .text "[0;30;44m"
        .text "[42m"
        .text "[46m"
        .text "[41m"
        .text "[45m"
        .text "[43m"
        .text "[47m"
        .text $1b,"[H",$1b,"[2J",0
        .text $1b,"[B",0
        .text $1b,"[A",0
        .text $1b,"[D",0
        .text $1b,"[C",0
symbols:
        .byte $dd,$df,$c4,$c4,$b3,$b1,$b3,$b2,$dd,$dc,$cc,$de
        .byte $c8,$bb,$df,$c9,$ca,$cb,$b9,$dd,$dd,$de,$df,$dc
        .byte $dc,$d9,$df,$bc,$de,$de
graphics:
        .byte $06,$ba,$cd,$cd,$cd,$cd,$ba,$ba,$aa,$1c,$d9,$1c
        .byte $5c,$2f,$a9,$aa,$02,$c4,$03,$b3,$da,$3a,$0f,$05
        .byte $b3,$04,$2b,$b2,$b3,$e3,$de
status_bar:
        .fill 80, 0
last_key:
        .byte 0
days:
        .byte 31,28,31,30,31,30,31,31,30,31,30,31
table1:
        .byte $00,$03,$06,$09,$0d,$10,$13,$17,$1a,$1d,$20,$24
        .byte $00,$2a,$2e,$31,$34,$38,$3b,$3e,$41,$45,$48,$4b
        .byte $27
table2:
        .byte $00,$4b,$97,$e3,$2f,$7a,$c6,$12,$5e,$a9,$f5,$41
        .byte $00,$d8,$24,$70,$bc,$07,$53,$9f,$eb,$36,$82,$ce
        .byte $8d
table3:
        .byte $00,$c0,$80,$40,$00,$c0,$80,$40,$00,$c0,$80,$40
        .byte $00,$c0,$80,$40,$00,$c0,$80,$40,$00,$c0,$80,$40
        .byte $00

        .enc "screen"
panel_title:
        .text "APOLLO64 V1.1",0
panel_keys1:
        .text "<F1>-CHAT <F5>-SHUT <F3>-FAST MODE",0
panel_keys2:
        .text "<F2>-EX/CHAT <F4>-BAUD MODE <F6>-NOISE",0
panel_keys3:
        .text "<F7>-STATUS BAR TOGGLE <F8>-INST. LOGOFF",0
panel_credit:
        .text "(C) 2026 JEFF HEATON  -  LGPL V3",0
        .enc "none"

; Paint the five-row sysop help panel at the bottom of the screen.
draw_panel:
        ldy #$00
        sty background
fill_panel:
        lda #$a0
        sta screen+800,y
        lda #$0e
        sta color_ram+800,y
        iny
        cpy #$c8
        bne fill_panel
        ldy #$00
        lda #$06
color_title:
        sta color_ram+800,y
        iny
        cpy #$28
        bne color_title
        ldy #$00
draw_title:
        lda panel_title,y
        beq panel_row_2
        ora #$80
        sta screen+800,y
        iny
        jmp draw_title

panel_row_2:
        ldy #$00
draw_row_2:
        lda panel_keys1,y
        beq panel_row_3
        ora #$80
        sta screen+840,y
        iny
        jmp draw_row_2

panel_row_3:
        ldy #$00
draw_row_3:
        lda panel_keys2,y
        beq panel_row_4
        ora #$80
        sta screen+880,y
        iny
        jmp draw_row_3

panel_row_4:
        ldy #$00
draw_row_4:
        lda panel_keys3,y
        beq panel_row_5
        ora #$80
        sta screen+920,y
        iny
        jmp draw_row_4

panel_row_5:
        ldy #$00
draw_row_5:
        lda panel_credit,y
        beq panel_done
        ora #$80
        sta screen+960,y
        iny
        jmp draw_row_5

panel_done:
        lda #$06
        sta border
        rts

; Chat until the sysop presses F2.
chat:
        lda #$00
        sta rainbow_mode
        sta voice1_control
        sta border
        lda #$00
        sta remote_only
        lda #$01
        sta abort_flag
chat_key:
        jsr my_getin
        beq chat_key
        cmp #$13
        beq chat_key
        cmp #$85
        beq chat_key
        jsr my_chrout
        lda input_key
        cmp #$89
        beq end_chat
        jmp chat_key

end_chat:
        lda #$00
        sta abort_flag
        lda #$00
        sta rainbow_mode
        rts

; Read logical file 1 into RAM under BASIC ($a000-$afff), then display it.
dump_file:
        jsr basic_out
        lda #$00
        sta dump_ptr
        lda #$a0
        sta dump_ptr+1
        lda #$00
        sta dump_toggle
        ldx #$01
        jsr chkin
read_page:
        ldy #$00
read_byte:
        jsr getin
        sta (dump_ptr),y
        ldx status
        stx dump_status
        bne prepare_dump
        cmp #$01
        beq prepare_dump
        iny
        bne read_byte
        inc dump_ptr+1
        lda dump_ptr+1
        cmp #$b0
        bne read_page
prepare_dump:
        iny
        sty dump_end
        lda dump_ptr+1
        sta dump_end+1
        lda #$00
        sta dump_ptr
        lda #$a0
        sta dump_ptr+1
        jsr clrchn
dump_next:
        jsr basic_out
        ldy #$00
        lda (dump_ptr),y
        cmp #$01
        beq dump_done
        cmp #$0d
        bne dump_byte
        ldx option
        beq dump_byte
        lda dump_toggle
        bne dump_cr
        lda #$20
        inc dump_toggle
        jmp dump_byte

dump_cr:
        dec dump_toggle
        lda #$0d
dump_byte:
        jsr my_chrout
        jsr get
        jsr functions
        cmp #$20
        bne advance_dump
        jmp abort_dump

advance_dump:
        clc
        lda dump_ptr
        adc #$01
        sta dump_ptr
        lda dump_ptr+1
        adc #$00
        sta dump_ptr+1
        lda dump_ptr+1
        cmp dump_end+1
        bne dump_next
        lda dump_ptr
        cmp dump_end
        bne dump_next
        lda dump_status
        beq continue_dump
dump_done:
        jsr clrchn
        rts
dump_status:
        .byte $60   ; Overwritten with READST while reading a file.

continue_dump:
        jmp dump_file

abort_dump:
        lda #$5e
        jsr my_chrout
        lda #$50
        jsr my_chrout
        jsr clrchn
        inc result
        rts
dump_toggle:
        .byte 0

; F6 noise effect.
noise:
        ldy #$80
noise_byte:
        ldx #$02
        jsr chkout
        lda $0000,y
        adc seconds
        inc background
        inc border
        jsr chrout
        pha
        jsr clrchn
        pla
        jsr chrout
        jsr wait_tx
        dey
        bne noise_byte
        jsr clrchn
        jsr wait_tx
        rts

        .fill $b970 - *, 0

; A = years since 1900, X = month (1-12). Return its length in A.
; The only non-leap centuries in 1900-2155 are 1900 and 2100.
days_in_month:
        cpx #2
        bne ordinary_month
        cmp #0
        beq ordinary_month
        cmp #200
        beq ordinary_month
        and #3
        bne ordinary_month
        lda #29
        rts
ordinary_month:
        lda days-1,x
        rts

; At 12/31/2155 the byte cannot represent another year. Keep the
; last representable date while the daily counters continue to reset.
next_year:
        ldx year
        inx
        beq year_limit
        stx year
        lda #1
        sta month
        sta day
year_limit:
        rts

; Arm at 11:59 PM. Only the transition to 12 AM advances the day.
; A = latched CIA hour (BCD, bit 7 = PM), X = previous clock_state.
check_midnight:
        cmp #$91
        bne check_am
        lda minutes
        cmp #$59
        bne disarm_midnight
        lda #2
        sta clock_state
        rts
check_am:
        cmp #$12
        bne disarm_midnight
        cpx #2
        bne disarm_midnight
        jsr new_day
disarm_midnight:
        lda #0
        sta clock_state
        rts

        .fill $ba00 - *, 0

; Called with BASIC banked out, both on initialization and at midnight.
clear_stats:
        ldy #$00
        tya
clear_stat_byte:
        sta daily_stats,y
        iny
        cpy #$06
        bne clear_stat_byte
        rts

; Normalize an old MM/DD/YY date, MM/DD/YYYY, or the eight-digit
; YYYYMMDD used in new relative records. A = length, X/Y = BASIC string.
; Leave the destination alone on errors (including the new-user marker).
parse_date:
        stx string_ptr
        sty string_ptr+1
        ldx #0
        stx parsed_month
        stx line_length
        cmp #10
        beq copy_date
        cmp #8
        beq date_eight
        rts
date_eight:
        ldy #2
        lda (string_ptr),y
        cmp #"/"
        beq short_date
compact_date:
        ldy date_order,x
        lda (string_ptr),y
        sta utl_buffer,x
        inx
        cpx #10
        bne compact_date
        lda #"/"
        sta utl_buffer+2
        sta utl_buffer+5
        bne validate_date
date_order:
        .byte 4,5,0,6,7,0,0,1,2,3
short_date:
        ldy #7
        lda (string_ptr),y
        sta utl_buffer+9
        dey
        lda (string_ptr),y
        sta utl_buffer+8
        cmp #"8"
        bcs old_century
        lda #"2"
        ldx #"0"
        bne store_century
old_century:
        lda #"1"
        ldx #"9"
store_century:
        sta utl_buffer+6
        stx utl_buffer+7
        lda #6
copy_date:
        tay
copy_date_char:
        dey
        lda (string_ptr),y
        sta utl_buffer,y
        tya
        bne copy_date_char
validate_date:
        lda utl_buffer+2
        cmp #"/"
        bne date_invalid
        lda utl_buffer+5
        cmp #"/"
        bne date_invalid
        ldx #6
        jsr date_pair
        bcs date_invalid
        sec
        sbc #19
        cmp #3
        bcs date_invalid
        tay
        lda century_offset,y
        sta parsed_year
        ldx #8
        jsr date_pair
        bcs date_invalid
        adc parsed_year
        bcs date_invalid
        sta parsed_year
        ldx #3
        jsr date_pair
        bcs date_invalid
        beq date_invalid
        sta parsed_day
        ldx #0
        jsr date_pair
        bcs date_invalid
        beq date_invalid
        cmp #13
        bcs date_invalid
        tax
        lda parsed_year
        jsr days_in_month
        cmp parsed_day
        bcc date_invalid
        stx parsed_month
        lda #10
        sta line_length
date_invalid:
        rts

century_offset:
        .byte 0,100,200

; Parse exactly two decimal digits. Carry set on invalid input.
date_pair:
        lda utl_buffer,x
        sec
        sbc #"0"
        cmp #10
        bcs date_invalid
        tay
        lda utl_buffer+1,x
        sec
        sbc #"0"
        cmp #10
        bcs date_invalid
        adc tens,y
        rts
tens:
        .byte 0,10,20,30,40,50,60,70,80,90

init_cursor:
        ldy #0
        tya
        sta sprite_enable
clear_sprite:
        sta cursor_sprite,y
        iny
        cpy #$40
        bne clear_sprite
        lda #$ff
        sta cursor_sprite+21
        sta cursor_sprite+24
        lda #$0e
        sta sprite_ptr_1
        rts

        .fill $bd00 - *, 0

; SCREEN from side 1. Local screen output with border, background and SID effects.
screen_output:
        jsr chrout
        ldx #$00
        stx voice1_control
        cmp #$02
        bne check_background
        ldx #$a0
        ldy #$00
flash_border:
        iny
        bne flash_border
        inc border
        dex
        bne flash_border
        jmp reset_voice

check_background:
        cmp #$03
        bne check_tone
        ldx #$c0
        ldy #$00
flash_background:
        iny
        bne flash_background
        inc background
        dex
        bne flash_background
        jmp reset_voice

check_tone:
        cmp #$16
        bne check_bell
        lda #$09
        sta voice2_ad
        lda #$00
        sta voice2_sr
        sta voice2_control
        lda #$0f
        sta sid_volume
        lda #$64
        sta voice2_freq
        sta voice2_freq+1
        lda #$21
        sta voice2_control
        jmp reset_voice

check_bell:
        cmp #$07
        bne reset_voice
        lda #$09
        sta voice2_ad
        lda #$00
        sta voice2_sr
        sta voice2_control
        lda #$0f
        sta sid_volume
        lda #$32
        sta voice2_freq
        sta voice2_freq+1
        lda #$21
        sta voice2_control
        jmp reset_voice
        nop
reset_voice:
        lda border
        and #$0f
        beq screen_done
        lda #$11
        sta voice1_control
screen_done:
        rts

        .fill $c000 - *, 0

; Public jump table. BASIC calls these addresses directly with SYS.
interface:
        jmp start                 ; SYS 49152
        jmp do_list               ; SYS 49155
        jmp read_field            ; SYS 49158
        jmp dump                  ; SYS 49161
        jmp term                  ; SYS 49164
        jmp load_overlay          ; SYS 49167
        jmp load_absolute         ; SYS 49170
        jmp force_chat            ; SYS 49173
        jmp show_panel            ; SYS 49176
        jmp display               ; SYS 49179
        jmp display2              ; SYS 49182
        jmp read_message          ; SYS 49185
        jmp reread                ; SYS 49188
        jmp post                  ; SYS 49191
        jmp autoreply             ; SYS 49194
        jmp delete                ; SYS 49197
        jmp save_base             ; SYS 49200
        jmp read_set              ; SYS 49203
        jmp blocks                ; SYS 49206

; SYS 49209,source$,destination$ returns MM/DD/YYYY and binary fields.
        .cerror * != 49209, "Calendar entry moved"
normalize_date:
        jsr get_string
        pha
        jsr basic_out
        pla
        jsr parse_date
        jsr basic_in
        jsr comma
        jmp to_string

; Initialize the cursor, IRQ, serial buffers, BASIC extensions and output hook.
start:
        jsr restor
        sei
        lda #<irq_entry
        sta irq_vec
        lda #>irq_entry
        sta irq_vec+1
        ldy #$00
copy_irq:
        lda irq_stub,y
        sta irq_entry,y
        cpy #$14
        beq irq_ready
        iny
        jmp copy_irq

irq_ready:
        cli
        lda #$00
        sta idle_tenths
        sta background
        sta border
        ldx #$02
        jsr close
        lda #$0c
        sta rx_ptr+1
        lda #$0d
        sta tx_ptr+1
        lda #$02
        tax
        tay
        jsr setlfs
        lda #$04
        ldx #<parms
        ldy #>parms
        jsr setnam
        jsr open
        lda #$02
        jsr chrout
        lda #<my_error
        sta error_vec
        lda #>my_error
        sta error_vec+1
        lda #<crash1
        sta warm_vec
        lda #>crash1
        sta warm_vec+1
        lda #<crash2
        sta brk_vec
        lda #>crash2
        sta brk_vec+1
        jsr basic_out
        jsr init_cursor
        jsr draw_panel
        lda initialized
        bne install_output
        inc initialized
        jsr clear_stats
install_output:
        jsr basic_in
        lda chrout_vec
        sta saved_chrout
        lda chrout_vec+1
        sta saved_chrout+1
        lda #<output_hook
        sta chrout_vec
        lda #>output_hook
        sta chrout_vec+1
        rts
initialized:
        .byte 0

show_panel:
        jsr basic_out
        jsr draw_panel
        jmp basic_in
parms:
        .byte $00,$00,$40,$01

; Copied to irq_entry at startup, including the signature and the next byte.
irq_stub:
        lda cpu_port
        pha
        lda #$36
        sta cpu_port
        jsr irq
        pla
        sta cpu_port
        jmp kernal_irq
signature:
        .text "JEFF"

; Intercept BASIC syntax errors only when the current character is @.
my_error:
        cpx #$0b
        beq check_at
        jmp basic_error

check_at:
        jsr chrgot
        cmp #"@"
        beq accept_at
        jmp basic_error

accept_at:
        pla
        pla
        jsr parse
        jmp scan_next

; Dispatch @ commands. CHRGET advances the BASIC text pointer.
parse:
        jsr chrget
        cmp #"P"
        bne parse_m
        jsr chrget
        jmp print

parse_m:
        cmp #"M"
        bne parse_i
        jsr chrget
        jsr gr_line
        jmp to_string

parse_i:
        cmp #"I"
        bne parse_k
        jsr chrget
        jsr reg_line
        jmp to_string

parse_k:
        cmp #"K"
        bne parse_j
        jsr chrget
        jsr get_key
        jmp key_result

parse_j:
        cmp #"J"
        bne parse_g
        jsr chrget
        jsr comma
        jmp jump

parse_g:
        cmp #"G"
        bne parse_d
        jsr chrget
        jsr get
key_result:
        lda last_char
        sta utl_buffer
        lda #$01
        sta line_length
        jmp to_string

parse_d:
        cmp #"D"
        bne parse_f
        jmp do_list

parse_f:
        cmp #"F"
        bne parse_l
        jsr chrget
        jmp read_field

parse_l:
        cmp #"L"
        bne syntax_error
        jsr chrget
        jmp load_overlay

syntax_error:
        jmp basic_error

; @F reads a carriage-return-delimited field from logical file 5.
read_field:
        ldx #$05
        jsr chkin
        ldy #$00
read_field_byte:
        jsr getin
        sta utl_buffer,y
        cmp #$0d
        beq field_done
        iny
        jmp read_field_byte

field_done:
        sty line_length
        jsr clrchn
        jsr comma
        jmp to_string

; @J patches the JSR operand and calls the address with BASIC banked out.
jump:
        jsr frmevl
        jsr qint
        lda fac+4
        sta jsr_vec+1
        lda fac+3
        sta jsr_vec+2
        jsr basic_out
jsr_vec:
        jsr $0000
        jmp basic_in

; @P prints literals and string expressions, honoring a trailing semicolon.
print:
        jsr chrgot
        beq semi
        cmp #$22
        bne print_var
        ldy #$01
print_literal:
        lda (txtptr),y
        beq skip_literal
        cmp #$22
        beq skip_literal
        jsr my_chrout
        iny
        jmp print_literal

skip_literal:
        jsr chrget
        ldy #$00
        lda (txtptr),y
        beq semi
        cmp #$22
        bne skip_literal
        jsr chrget
semi:
        cmp #$3b
        beq print_next
        lda #$0d
        jsr my_chrout
print_done:
        rts

print_next:
        jsr chrget
        beq print_done
        jmp print

print_var:
        jsr frmevl
        jsr free_string
        tax
        inx
        stx print_length
        ldy #$00
print_var_byte:
        lda (string_ptr),y
        dec print_length
        beq print_var_done
        jsr my_chrout
        iny
        jmp print_var_byte

print_var_done:
        jsr chrgot
        jmp semi
print_length:
        .byte 0

; The extra sprite DMA on a VIC-II bad line can delay the KERNAL long
; enough to miss the 1541's end-of-information pulse. Show the cursor
; while waiting for input and release the bus before returning to BASIC.
cursor_on:
        ldx #2
        bne set_cursor
cursor_off:
        ldx #0
set_cursor:
        stx sprite_enable
        rts

; @K blocks until input, carrier loss or timeout.
get_key:
        lda #$00
        sta idle_seconds
        sta idle_minutes
        sta idle_tenths
        sta result
wait_key:
        jsr cursor_on
        lda online
        beq check_timeout
        lda carrier
        beq key_timeout
check_timeout:
        lda idle_minutes
        cmp #$02
        beq key_timeout
        jsr my_getin
        cmp #0
        beq wait_key
        jsr cursor_off
        jsr functions
        beq wait_key
        sta last_char
        rts

key_timeout:
        jmp timeout

; @G polls without waiting.
get:
        lda online
        beq get_now
        lda carrier
        beq key_timeout
get_now:
        jsr my_getin
        sta last_char
        rts

; Ctrl-P aborts and Ctrl-S pauses until a space arrives.
functions:
        cmp #$10
        bne check_pause
        lda abort_flag
        beq ignore_abort
        jmp abort

ignore_abort:
        pla
        pla
        lda #$00
        rts

check_pause:
        cmp #$13
        bne functions_done
        ldy #$00
show_pause:
        lda pause_label,y
        jsr my_chrout
        iny
        cmp #$00
        bne show_pause
        lda #$14
wait_space:
        jsr get
        cmp #$20
        bne wait_space
        ldy #$07
clear_pause:
        lda #$14
        jsr my_chrout
        dey
        bne clear_pause
        lda #$00
functions_done:
        pha
        pla
        rts
pause_label:
        .text "<PAUSE>",0

; Route a character to the console and the modem, then handle pagination.
my_chrout:
        sta temp1
        tya
        pha
        txa
        pha
        lda auto_caps
        beq handle_keys
        jsr capitalize
handle_keys:
        jsr function_keys
        lda #$00
        sta quote_mode
        lda remote_only
        bne send_remote
        jsr clrchn
        lda temp1
        jsr mci
        sta temp1
        ldx #$00
        stx insert_mode
        stx quote_mode
        jsr local_output
send_remote:
        lda temp1
        jsr modem_out
        lda rainbow_mode
        beq count_lines
        jsr rainbow
count_lines:
        lda temp1
        cmp #$93
        beq reset_lines
        cmp #$13
        beq reset_lines
        jmp check_newline

reset_lines:
        ldx #$00
        stx page_lines
check_newline:
        cmp #$0d
        bne output_done
        inc page_lines
        lda page_size
        beq output_done
        cmp page_lines
        bne output_done
        lda #$13
        jsr functions
        lda #$00
        sta page_lines
output_done:
        pla
        tax
        pla
        tay
        lda temp1
        rts

local_output:
        jsr clrchn
        lda cpu_port
        pha
        jsr basic_out
        lda temp1
        jsr screen_output
        pla
        sta cpu_port
        rts

capitalize:
        lda previous_char
        and #$7f
        pha
        lda temp1
        sta previous_char
        pla
        cmp #$41
        bcc check_initial
        cmp #$5b
        bcs check_initial
        rts

check_initial:
        lda temp1
        cmp #$41
        bcc caps_done
        cmp #$5b
        bcs caps_done
        lda temp1
        ora #$80
        sta temp1
caps_done:
        rts

; Interpret Apollo64 formatting codes.
mci:
        cmp #$01
        bne mci_color
        lda #$0d
        rts

mci_color:
        cmp #$04
        bne mci_case
        jsr rainbow
        lda #$00
        rts

mci_case:
        cmp #$0f
        bne mci_rainbow
        lda #$00
        sta auto_caps
        lda #$8e
        rts

mci_rainbow:
        cmp #$0b
        bne mci_caps
        lda rainbow_mode
        eor #$ff
        sta rainbow_mode
        lda #$0b
        rts

mci_caps:
        cmp #$85
        bne mci_done
        lda auto_caps
        eor #$ff
        sta auto_caps
        lda #$00
mci_done:
        rts

; Poll the modem before trying the local keyboard.
my_getin:
        lda #$00
        sta input_key
        jsr function_keys
        jsr modem_in
        bne store_input
        lda remote_only
        bne store_input
        jsr clrchn
        jsr function_keys
        jsr getin
store_input:
        sta input_key
        rts

; Handle sysop function keys even while printing.
function_keys:
        jsr clrchn
        lda key_count
        beq keys_done
        lda key_buffer
        cmp #$85
        bne check_f5
        jsr getin
        jsr force_chat
        lda #$00
        rts

check_f5:
        cmp #$86
        bne check_f3
        jsr getin
        ldy #$ff
show_wait:
        iny
        lda s3,y
        jsr my_chrout
        bne show_wait
        jsr getin
        lda #$00
        sta online
        rts

check_f3:
        cmp #$87
        bne check_f4
        jsr getin
        lda fast_mode
        bne disable_fast
        lda #$ff
        sta fast_mode
        rts

disable_fast:
        lda #$00
        sta fast_mode
        rts

check_f4:
        cmp #$8a
        bne check_f6
        jsr getin
        lda #$ff
        sta online
keys_done:
        rts

check_f6:
        cmp #$8b
        bne check_f8
        jsr getin
        jsr send_noise
        rts

check_f8:
        cmp #$8c
        bne no_function
        jsr getin
        jmp timeout

no_function:
        rts
dump_end:
        .word 0

; Bank BASIC in and out, and wait for serial output to drain.
basic_in:
        lda #$77
        sta cpu_port
        rts

basic_out:
        lda #$76
        sta cpu_port
        rts

wait_tx:
        lda tx_start
        cmp tx_end
        bne wait_tx
        rts

enter_chat:
        jsr basic_out
        jsr chat
        jmp basic_in

; Mini terminal.
term:
        jsr cursor_on
term_loop:
        jsr clrchn
        jsr getin
        beq term_receive
        cmp #$5f
        beq term_done
        jsr modem_out
term_receive:
        jsr modem_in
        pha
        jsr clrchn
        pla
        jsr chrout
        jmp term_loop

term_done:
        jsr cursor_off
        jmp clrchn

; Read logical file 2, discarding input in local or fast mode.
modem_in:
        lda online
        bne check_fast
discard_input:
        ldx #$02
        jsr chkin
        jsr getin
        jsr clrchn
        lda #$00
        rts

check_fast:
        lda fast_mode
        bne discard_input
        txa
        pha
        tya
        pha
        jsr readst
        and #$08
        bne no_input
        ldx #$02
        jsr chkin
        jsr getin
        jsr convert_input
        sta temp1
input_done:
        jsr clrchn
        pla
        tay
        pla
        tax
        lda temp1
        rts

no_input:
        lda #$00
        sta temp1
        jmp input_done

; Send a character to device 2, optionally appending LF after CR.
modem_out:
        cmp #$03
        beq output_skip
        sta temp1
        lda online
        bne send_byte
        rts

send_byte:
        txa
        pha
        tya
        pha
        ldx #$02
        jsr chkout
        jsr wait_tx
        lda temp1
        cmp #$0b
        beq send_done
        jsr convert_output
        jsr chrout
        cmp #$0d
        bne send_done
        lda add_lf
        beq send_done
        lda #$0a
        jsr chrout
send_done:
        jsr clrchn
        pla
        tay
        pla
        tax
        lda temp1
output_skip:
        rts

fex2:
        asl msg_ptr
        rol msg_ptr+1
        rts

; F1 enters chat and returns to the BBS menu afterward.
force_chat:
        tay
        pha
        ldy #$00
show_chat_start:
        lda chat1,y
        pha
        jsr my_chrout
        iny
        pla
        cmp #$00
        bne show_chat_start
        jsr enter_chat
        ldy #$00
show_chat_end:
        lda chat2,y
        pha
        jsr my_chrout
        iny
        pla
        cmp #$00
        bne show_chat_end
        pla
        tay
        jmp abort

; @I reads a regular input line with optional masking.
reg_line:
        jsr frmevl
        jsr qint
        lda fac+4
        sta option
        jsr comma
        jsr frmevl
        jsr qint
        lda fac+4
        sta line_limit
        jsr comma
        lda #$00
        sta line_length
reg_key:
        jsr get_key
        lda last_char
        cmp #$22
        beq reg_key
        jsr filter_input
        cmp #$0d
        beq reg_done
        cmp #$14
        beq reg_delete
        ldx line_length
        cpx line_limit
        beq reg_key
        cmp #$20
        bcc reg_skip
        cmp #$7d
        bcc reg_take
        jmp reg_skip

reg_take:
        ldy line_length
        sta utl_buffer,y
        inc line_length
        pha
        lda option
        beq mask_key
        pla
        jsr my_chrout
        jmp reg_key

mask_key:
        pla
        lda #$2a
        jsr my_chrout
        jmp reg_key

reg_skip:
        jmp reg_key

reg_delete:
        lda line_length
        beq reg_key
        dec line_length
        lda #$14
        jsr my_chrout
        jmp reg_key

reg_done:
        lda #$0d
        jsr my_chrout
        rts

; @M reads a message editor line, carrying any wrapped word forward.
gr_line:
        lda wrap_position
        cmp #$ff
        beq clear_line
        cmp #$00
        bne check_wrap
clear_line:
        ldy #$00
        lda #$00
clear_line_byte:
        sta utl_buffer,y
        iny
        bne clear_line_byte
check_wrap:
        lda wrap_position
        cmp #$ff
        beq new_line
        cmp #$00
        bne resume_line
new_line:
        lda #$00
        sta line_length
        jmp line_loop

resume_line:
        jsr restore_word
line_loop:
        lda line_length
        cmp #$50
        bne line_key
        jmp line_done

line_key:
        jsr get_key
line_char:
        lda last_char
        beq line_loop
        cmp #$01
        beq line_loop
        cmp #$13
        beq line_loop
        cmp #$0d
        bne check_delete
        jmp end_line

check_delete:
        cmp #$14
        beq gr_delete
        tax
        lda cursor_column
        cmp #$26
        bcc before_margin
at_margin:
        lda wrap_position
        cmp #$ff
        beq line_loop
        txa
        ldy line_length
        sta utl_buffer,y
        inc line_length
        txa
        jmp word_wrap

before_margin:
        cmp #$4e
        beq at_margin
        txa
        cmp #$08
        beq line_loop
        cmp #$09
        beq line_loop
        ldx #$00
check_special:
        cmp x1,x
        beq save_rest
        inx
        cpx #$04
        beq check_special
        ldy line_length
        sta utl_buffer,y
        cpy #$00
        bne echo_char
        cmp #$2f
        bne echo_char
        jmp editor_command

echo_char:
        inc line_length
        jsr my_chrout
        jmp line_loop

gr_delete:
        lda line_length
        beq line_loop
        dec line_length
        lda #$14
        jsr my_chrout
        jmp line_loop

get_rest:
        lda line_length
        cmp #$c8
        beq end_line
        jsr get_key
        beq get_rest
        jsr my_chrout
        cmp #$0d
        beq end_line
save_rest:
        ldy line_length
        sta utl_buffer,y
        cpy #$fa
        beq end_line
        inc line_length
        jmp get_rest

end_line:
        ldy line_length
        lda #$0d
        sta utl_buffer,y
        inc line_length
line_done:
        lda #$00
        sta wrap_position
        rts

; Find the preceding space and erase the partial word on screen.
word_wrap:
        ldy line_length
        sty wrap_position
        lda utl_buffer,y
        txa
        cmp #$20
        beq no_wrap
        iny
        ldx #$00
find_space:
        dey
        inx
        cpx #$14
        beq no_wrap
        lda utl_buffer,y
        cmp #$20
        bne find_space
        sty line_length
        cpy wrap_position
        beq no_wrap
        bcs no_wrap
erase_word:
        ldy cursor_column
        dey
        lda (screen_ptr),y
        and #$7f
        cmp #$20
        beq save_wrap
        lda #$14
        jsr my_chrout
        jmp erase_word

save_wrap:
        lda wrap_position
        pha
        jsr end_line
        pla
        sta wrap_position
        rts

no_wrap:
        lda #$00
        sta wrap_position
        jmp end_line

restore_word:
        ldx #$00
        ldy line_length
move_word:
        lda utl_buffer,y
        sta utl_buffer,x
        jsr my_chrout
        iny
        inx
        cpy wrap_position
        bne move_word
        stx line_length
        rts

; Assign utl_buffer to a BASIC string variable.
to_string:
        lda line_length
        beq empty_string
        cmp #$ff
        beq empty_string
        pha
        pha
        jsr lookup
        sta varaddr
        sty varaddr+1
        jsr discrd
        pla
        jsr strres
        ldy #$02
copy_descriptor:
        lda fac,y
        sta (varaddr),y
        dey
        bpl copy_descriptor
        iny
        pla
        tax
copy_string:
        lda utl_buffer,y
        sta (fac+1),y
        iny
        dex
        bne copy_string
        rts

empty_string:
        jsr lookup
        rts

; Recognize slash commands at the start of an editor line.
editor_command:
        jsr my_chrout
        jsr get_key
        cmp #"E"
        beq editor_done
        cmp #"S"
        beq editor_done
        cmp #"W"
        beq editor_done
        cmp #"U"
        beq editor_done
        cmp #"L"
        beq editor_done
        inc line_length
        sta last_char
        jmp line_char

editor_done:
        jsr my_chrout
        sta result
        rts

rainbow:
        inc color_index
        tya
        pha
        ldy color_index
        cpy #$07
        bne next_color
        ldy #$00
        sty color_index
next_color:
        lda bow,y
        jsr chrout
        jsr modem_out
        pla
        tay
        rts

; Queue BASIC commands through the keyboard buffer on timeout, crash or abort.
timeout:
        jsr cursor_off
        jsr basic_in
        jsr clrchn
        ldy #$00
queue_timeout:
        lda timeout_cmd,y
        sta key_buffer,y
        iny
        cmp #$0d
        bne queue_timeout
        sty key_count
        jmp warm

crash1:
        lda initialized
        beq warm_start
        lda online
        bne crash_entry
warm_start:
        jsr basic_in
        jmp warm

crash_entry:
        jsr basic_in
        jsr function_keys
        jsr function_keys
        lda #$0d
        ldx #<crash_file
        ldy #>crash_file
        jsr setnam
        lda #$05
        ldx #$08
        ldy #$05
        jsr setlfs
        lda #$00
        sta temp1
        lda #$04
        sta temp2
        lda #$fb
        ldx #$00
        ldy #$08
        jsr save
        jsr clrchn
        ldy #$00
queue_crash:
        lda crash_cmd,y
        sta key_buffer,y
        iny
        cmp #$0d
        bne queue_crash
        sty key_count
        jmp warm

crash2:
        jsr clrchn
        jsr basic_in
        ldy #$00
print_break:
        lda break_text,y
        jsr my_chrout
        iny
        cmp #$0d
        bne print_break
        jmp crash_entry

abort:
        jsr cursor_off
        jsr basic_in
        ldx #$fa
        txs
        lda #$5e
        jsr my_chrout
        lda #$50
        jsr my_chrout
        lda #$0d
        jsr chrout
        jsr chrout
        jsr chrout
        jsr clrchn
        ldy #$00
queue_abort:
        lda abort_cmd,y
        sta key_buffer,y
        iny
        cmp #$0d
        bne queue_abort
        sty key_count
        jmp warm

; Message index at $0800-$0bff. Reset the pointer and scan for delimiters.
reset_msg:
        lda #$12
        sta msg_ptr
        lda #$08
        sta msg_ptr+1
        rts

base:
        ldy #$00
copy_base:
        lda (msg_ptr),y
        cmp #$ff
        beq base_done
        sta base_buffer,y
        iny
        cpy #$fa
        bne copy_base
base_done:
        sty line_length
        jsr search
        jmp search

search:
        ldy #$00
find_pair:
        ldx #$00
pair_byte:
        lda (msg_ptr),y
        inc msg_ptr
        bne check_pair
        inc msg_ptr+1
check_pair:
        cmp #$ff
        bne find_pair
        inx
        cpx #$02
        bne pair_byte
        rts

dsearch:
        ldy #$00
find_four:
        ldx #$00
four_byte:
        lda (msg_ptr),y
        inc msg_ptr
        bne check_four
        inc msg_ptr+1
check_four:
        cmp #$ff
        bne find_four
        inx
        cpx #$04
        bne four_byte
        rts

; Shift the index up two bytes for a new message ID.
insert:
        lda #$fc
        sta move_src
        lda #$0b
        sta move_src+1
        lda #$fe
        sta move_dst
        lda #$0b
        sta move_dst+1
shift_up:
        ldy #$00
        lda (move_src),y
        sta (move_dst),y
        sec
        lda move_src
        sbc #$01
        sta move_src
        lda move_src+1
        sbc #$00
        sta move_src+1
        sec
        lda move_dst
        sbc #$01
        sta move_dst
        lda move_dst+1
        sbc #$00
        sta move_dst+1
        lda move_dst
        cmp msg_ptr
        bne shift_up
        lda move_dst+1
        cmp msg_ptr+1
        bne shift_up
        rts

; Display message bases with counts of total and new messages.
display:
        jsr comma
        jsr frmevl
        jsr qint
        lda fac+4
        sta base_count
        lda #$09
        jsr my_chrout
        lda #$00
        sta result
        lda #$0e
        jsr my_chrout
        lda #$9a
        jsr my_chrout
        lda #$b0
        jsr my_chrout
        jsr line
        lda #$ae
        jsr my_chrout
        lda #$0d
        jsr my_chrout
        lda #$01
        sta temp
        jsr reset_msg
        jsr search
        lda #$00
        sta tot_new
display_next:
        lda #$00
        sta per_base
        sta new_base
        jsr rainbow
        lda temp
        clc
        adc #$60
        jsr my_chrout
        lda #$3e
        jsr my_chrout
        inc result
        lda #$20
        jsr my_chrout
        jsr my_chrout
        jsr my_chrout
        ldy #$00
display_name:
        lda (msg_ptr),y
        pha
        jsr my_chrout
        clc
        lda msg_ptr
        adc #$01
        sta msg_ptr
        lda msg_ptr+1
        adc #$00
        sta msg_ptr+1
        pla
        cmp #$01
        beq pad_name
        cmp #$00
        bne display_name
pad_name:
        lda #$20
        jsr my_chrout
        lda cursor_column
        cmp #$1e
        beq scan_message
        cmp #$46
        beq scan_message
        jmp pad_name

scan_message:
        ldy #$00
        lda (msg_ptr),y
        cmp #$ff
        bne count_message
        iny
        lda (msg_ptr),y
        cmp #$ff
        bne count_message
        iny
        lda (msg_ptr),y
        cmp #$ff
        bne count_message
        iny
        lda (msg_ptr),y
        cmp #$ff
        bne count_message
        jsr search
        jsr search
        inc temp
        lda per_base
        jsr number
        lda #$2f
        jsr my_chrout
        lda new_base
        jsr number
        lda #$0d
        jsr my_chrout
        ldy temp
        dey
        cpy base_count
        bne display_more
        jmp display_done

display_more:
        jmp display_next

count_message:
        ldy #$00
        lda (msg_ptr),y
        sta num_buf
        ldy #$01
        lda (msg_ptr),y
        sta num_buf+1
        clc
        lda msg_ptr
        adc #$02
        sta msg_ptr
        lda msg_ptr+1
        adc #$00
        sta msg_ptr+1
        ldy #$00
        lda num_buf
        cmp #$ff
        bne add_message
        ldy #$01
        lda num_buf+1
        cmp #$ff
        bne add_message
        jmp scan_message

add_message:
        inc per_base
        jsr dcmp
        bcc scan_next_id
        inc new_base
        inc tot_new
scan_next_id:
        jmp scan_message

display_done:
        lda #$9a
        jsr my_chrout
        lda #$ad
        jsr my_chrout
        jsr line
        lda #$bd
        jsr my_chrout
        lda #$0d
        jsr my_chrout
        ldy #$00
print_total:
        lda s1,y
        iny
        jsr my_chrout
        bne print_total
        lda tot_new
        jsr number
        ldy #$00
print_suffix:
        lda s2,y
        iny
        jsr my_chrout
        bne print_suffix
        rts

line:
        ldy #$00
line_char_out:
        lda #$c0
        jsr my_chrout
        iny
        cpy #$25
        bne line_char_out
        rts

number:
        tay
        jsr byte_to_fac
        jsr fltasc
        ldy #$01
print_number:
        lda stack,y
        jsr my_chrout
        iny
        cmp #$00
        bne print_number
        rts

dcmp:
        sec
        lda num_buf
        sbc first_new
        sta temp+1
        lda num_buf+1
        sbc first_new+1
        ora temp+1
        rts

; Display only the names of the message bases.
display2:
        jsr comma
        jsr frmevl
        jsr qint
        lda fac+4
        sta temp+1
        lda #$00
        sta result
        lda #$01
        sta temp
        jsr reset_msg
        jsr search
        jmp show_base

skip_base:
        jsr dsearch
show_base:
        ldy #$00
        jsr rainbow
        clc
        lda temp
        adc #$60
        jsr my_chrout
        lda #$3e
        jsr my_chrout
        inc result
        lda #$20
        jsr my_chrout
show_name:
        lda (msg_ptr),y
        iny
        jsr my_chrout
        cmp #$00
        bne show_name
        lda #$0d
        jsr my_chrout
        lda temp
        cmp temp+1
        beq names_done
        inc temp
        jmp skip_base

names_done:
        rts

; Select a message base and return its name as a BASIC string.
read_set:
        jsr reset_msg
        jsr search
        lda result
        beq read_name
        sta temp
seek_base:
        jsr dsearch
        dec temp
        bne seek_base
read_name:
        ldy #$00
        ldx #$00
read_name_byte:
        lda (msg_ptr),y
        inc msg_ptr
        bne check_name_end
        inc msg_ptr+1
check_name_end:
        cmp #$00
        beq read_name_done
        sta utl_buffer,x
        inx
        jmp read_name_byte

read_name_done:
        stx line_length
        jmp to_string

; Read forward or back through the message index.
read_message:
        ldx #$00
        stx result
next_id:
        ldy #$00
        lda (msg_ptr),y
        sta message_id
        iny
        lda (msg_ptr),y
        sta message_id+1
        clc
        lda msg_ptr
        adc #$02
        sta msg_ptr
        lda msg_ptr+1
        adc #$00
        sta msg_ptr+1
        lda message_id
        cmp #$ff
        bne check_new
        lda message_id+1
        cmp #$ff
        bne check_new
        inx
        inc result
        cpx #$02
        bne next_id
        lda #$32
        sta result
        rts

check_new:
        ldx #$00
        lda message_id
        sta num_buf
        lda message_id+1
        sta num_buf+1
        jsr dcmp
        bcc next_id
        rts

reread:
        sec
        lda msg_ptr
        sbc #$04
        sta msg_ptr
        lda msg_ptr+1
        sbc #$00
        sta msg_ptr+1
        ldx #$00
        stx result
        ldy #$00
        lda (msg_ptr),y
        sta message_id
        iny
        lda (msg_ptr),y
        sta message_id+1
        lda message_id
        cmp #$ff
        bne advance_id
        lda message_id+1
        cmp #$ff
        bne advance_id
        jmp reread_end

advance_id:
        clc
        lda msg_ptr
        adc #$02
        sta msg_ptr
        lda msg_ptr+1
        adc #$00
        sta msg_ptr+1
        rts

reread_end:
        lda #$01
        sta result
        rts

; Insert a new thread or a reply, then increment the next message ID.
post:
        jsr read_set
        jsr dsearch
        sec
        lda msg_ptr
        sbc #$04
        sta msg_ptr
        lda msg_ptr+1
        sbc #$00
        sta msg_ptr+1
        jsr insert
        jsr insert
        ldy #$00
        lda #$ff
        sta (msg_ptr),y
        iny
        sta (msg_ptr),y
        iny
write_id:
        lda next_message
        sta (msg_ptr),y
        iny
        lda next_message+1
        sta (msg_ptr),y
        clc
        lda next_message
        adc #$01
        sta next_message
        lda next_message+1
        adc #$00
        sta next_message+1
        rts

autoreply:
        jsr search
        sec
        lda msg_ptr
        sbc #$02
        sta msg_ptr
        lda msg_ptr+1
        sbc #$00
        sta msg_ptr+1
        jsr insert
        ldy #$00
        jmp write_id

; Save the message index to the selected drive.
save_base:
        lda #$0d
        ldx #<base_file
        ldy #>base_file
        jsr setnam
        lda #$05
        ldx drive
        ldy #$05
        jsr setlfs
        lda #$00
        sta temp1
        lda #$08
        sta temp2
        lda #$fb
        ldx #$00
        ldy #$0c
        jmp save

; Close the two-byte gap left by a deleted message ID.
del:
        lda msg_ptr
        sta move_src
        lda msg_ptr+1
        sta move_src+1
        clc
        lda msg_ptr
        adc #$02
        sta move_dst
        lda msg_ptr+1
        adc #$00
        sta move_dst+1
shift_down:
        ldy #$00
        lda (move_dst),y
        sta (move_src),y
        clc
        lda move_src
        adc #$01
        sta move_src
        lda move_src+1
        adc #$00
        sta move_src+1
        clc
        lda move_dst
        adc #$01
        sta move_dst
        lda move_dst+1
        adc #$00
        sta move_dst+1
        lda move_dst
        cmp #$00
        bne shift_down
        lda move_dst+1
        cmp #$0c
        bne shift_down
        rts

delete:
        lda msg_ptr
        pha
        lda msg_ptr+1
        pha
        jsr del
        ldy #$00
        lda (msg_ptr),y
        cmp #$ff
        bne delete_done
        iny
        lda (msg_ptr),y
        cmp #$ff
        bne delete_done
        sec
        lda msg_ptr
        sbc #$02
        sta msg_ptr
        bcs check_marker
        dec msg_ptr+1
check_marker:
        ldy #$00
        lda (msg_ptr),y
        cmp #$ff
        bne delete_done
        iny
        lda (msg_ptr),y
        cmp #$ff
        bne delete_done
        jsr del
delete_done:
        pla
        sta msg_ptr+1
        pla
        sta msg_ptr
        rts

; Look up the block count and file type in a directory listing.
blocks:
        jsr get_string
        jsr setnam
        lda #$05
        ldx drive
        ldy #$00
        jsr setlfs
        lda #$00
        ldx #<utl_buffer
        ldy #>utl_buffer
        jsr load
        lda utl_buffer+32
        ldx utl_buffer+33
        sta drive
        stx drive+1
        jsr comma
        ldy #$00
find_quote:
        lda utl_buffer+38,y
        iny
        cpy #$50
        beq return_type
        cmp #$22
        bne find_quote
find_type:
        lda utl_buffer+38,y
        iny
        cmp #$20
        beq find_type
        sta utl_buffer
return_type:
        lda #$01
        sta line_length
        jmp to_string
dir_blocks:
        .word 0

; @D lists the directory or BASIC file, expanding keywords outside quotes.
do_list:
        lda #$00
        sta dir_blocks
        jsr open_input
        jsr chrin
        jsr chrin
dir_loop:
        lda #$00
        sta quote_flag
        lda #$0d
        jsr my_chrout
        jsr back
        jsr chrin
        jsr chrin
        jsr chrin
        sta dir_blocks
        jsr chrin
        sta dir_blocks+1
        jsr readst
        bne close_dir
        jsr get
        cmp #$20
        bne print_size
close_dir:
        jmp close_input

print_size:
        lda dir_blocks+1
        ldy dir_blocks
        jsr intflt
        jsr fltasc
        ldy #$01
size_digit:
        lda stack,y
        beq add_space
        jsr my_chrout
        jsr back
        iny
        bne size_digit
add_space:
        lda #$20
        jsr my_chrout
        jsr back
dir_line:
        jsr chrin
        beq dir_loop
        bmi is_key
        jsr my_chrout
        jsr back
        cmp #$22
        bne dir_line
        inc quote_flag
        lda quote_flag
        and #$01
        sta quote_flag
        bpl dir_line
is_key:
        ldx quote_flag
        beq do_key
literal_key:
        jsr my_chrout
        jsr back
        jmp dir_line

do_key:
        cmp #$ff
        beq literal_key
        jsr list_key
        jmp dir_line
        jmp close_input

list_key:
        ldy #$00
        sec
        sbc #$80
        beq print_key
        tax
        lda #$ff
seek_keyword:
        iny
        lda keytable,y
        bmi keyword_end
        bne seek_keyword
keyword_end:
        dex
        bne seek_keyword
        iny
print_key:
        lda keytable,y
        bmi end_print_key
        jsr my_chrout
        jsr back
        iny
        bne print_key
end_print_key:
        sec
        sbc #$80
        jsr my_chrout
        jmp back

open_input:
        jsr get_string
        jsr setnam
        ldy dir_blocks
        lda #$7f
        ldx drive
        jsr setlfs
        jsr open
        ldx #$7f
        jmp chkin

close_input:
        jsr clrchn
        lda #$7f
        jmp close

get_string:
        jsr chrget
        jsr frmevl
        jmp discrd

back:
        pha
        txa
        pha
        ldx #$7f
        jsr chkin
        pla
        tax
        pla
        rts

; @L loads an overlay at TXTTAB. Relink the BASIC lines and queue GOTO10.
load_overlay:
        lda #$00
        sta status_width
        lda result
        beq load_program
        jmp reload_overlay

load_program:
        jsr get_string
        jsr setnam
        jsr comma
        jsr frmevl
        jsr qint
        lda fac+4
        sta drive
        lda #$05
        ldx drive
        ldy #$00
        jsr setlfs
        lda #$00
        ldx txttab
        ldy txttab+1
        jsr load
        stx overlay_end
        sty overlay_end+1
        jsr relink
run_overlay:
        lda #$93
        jsr chrout
        ldy #$00
queue_overlay:
        lda overlay_cmd,y
        sta key_buffer,y
        iny
        cmp #$0d
        bne queue_overlay
        sty key_count
        ; The seven arrays in apollo.bas lines 60010-60020 occupy $01c1
        ; bytes. Update this size if those DIM declarations change.
        clc
        lda arytab
        adc #$c1
        sta strend
        lda arytab+1
        adc #$01
        sta strend+1
        jmp warm

reload_overlay:
        lda txttab
        sta temp2
        lda txttab+1
        sta temp2+1
        ldx #$05
        jsr chkin
        jsr getin
        jsr getin
reload_byte:
        jsr getin
        ldy #$00
        sta (temp2),y
        clc
        lda temp2
        adc #$01
        sta temp2
        bcc check_overlay_end
        inc temp2+1
check_overlay_end:
        lda temp2
        cmp overlay_end
        bne reload_byte
        lda temp2+1
        cmp overlay_end+1
        bne reload_byte
        jsr clrchn
        jsr relink
        jmp run_overlay
overlay_end:
        .word 0

; Load a PRG using its own load address.
load_absolute:
        jsr get_string
        jsr setnam
        jsr comma
        jsr frmevl
        jsr qint
        lda fac+4
        sta drive
        lda #$05
        ldx drive
        ldy #$01
        jsr setlfs
        lda #$00
        ldx txttab
        ldy txttab+1
        jsr load
        rts

; PETSCII strings and working storage.
overlay_cmd:
        .text "GOTO10",13
x1:
        .byte $11,$91,$93,$13
s1:
        .text 13,$9f,$d4,"HERE ARE ",0
s2:
        .text " NEW MESSAGE(S).",0
s3:
        .text 13,13,13,$9f,"PLEASE WAIT...",0
base_file:
        .text "+MESSAGE BASE"
crash_file:
        .text "+SYSTEM CRASH"
chat1:
        .text 13,13,7,14,$c3,"HAT ",$cd,"ODE ",$c1,"CTIVE",13,13,0
chat2:
        .text 13,13,7,14,$c3,"HAT ",$cd,"ODE ",$c5,"XIT.",13,13,0
bow:
        .byte $05,$96,$1e,$9a,$9c,$9e,$99
color_index:
        .byte 0
flag:
        .byte 0
temp:
        .word 0
base_count:
        .byte 0
per_base:
        .byte 0
new_base:
        .byte 0
tot_new:
        .byte 0
num_buf:
        .word 0
patch:
        rts
dir_pattern:
        .text "$#"
timeout_cmd:
        .text "GOTO14500",13
crash_cmd:
        .text "GOTO14600",13
break_text:
        .text "BRK!!",13
abort_cmd:
        .text "GOTO10999",13
overlay_name:
        .text "+OVL X",0,0
last_char:
        .fill 11, 0
quote_flag:
        .byte 0

; CHROUT hook. Delegate screen and IEC output to the saved KERNAL vector.
output_hook:
        pha
        lda output_device
        cmp #$03
        bne check_output_device
        pla
        jmp (saved_chrout)

check_output_device:
        bcc output_low_device
        pla
        jmp (saved_chrout)

output_low_device:
        lsr a
        pla
        sta output_byte
        txa
        pha
        tya
        pha
        bcc output_serial
        jsr tape_check
        bne tape_byte
        jsr tape_write
        bcs return_output
        lda #$02
        ldy #$00
        sta (tape_ptr),y
        iny
        sty tape_index
tape_byte:
        lda output_byte
        sta (tape_ptr),y
output_ok:
        clc
return_output:
        pla
        tay
        pla
        tax
        lda output_byte
        bcc return_byte
        lda #$00
return_byte:
        rts

; Send serial output through the transmit queue and start CIA 2 timer A.
output_serial:
        jsr queue_serial
        jmp output_ok

retry_serial:
        jsr start_tx
queue_serial:
        ldy tx_end
        iny
        cpy tx_start
        beq retry_serial
        sty tx_end
        dey
        lda output_byte
        sta (tx_ptr),y
start_tx:
        lda cia2_mask
        lsr a
        bcs tx_done
        lda #$10
        sta timer_control
        lda baud_timer
        sta timer_a
        lda baud_timer+1
        sta timer_a+1
        lda #$81
        jsr rs232_irq_mask
        jsr rs232_next_bit
        lda #$11
        sta timer_control
tx_done:
        rts
saved_chrout:
        .word 0

; Convert the output character with BASIC temporarily banked out.
convert_output:
        pha
        lda cpu_port
        sta saved_port
        jsr basic_out
        pla
        jsr translate_output
        pha
        lda saved_port
        sta cpu_port
        pla
        rts
translated:
        .byte 0
saved_port:
        .byte 0

; Translate incoming bytes for the active terminal mode.
convert_input:
        ldx terminal_mode
        bne input_lower
        rts

input_lower:
        cmp #$41
        bcc input_upper
        cmp #$5b
        bcs input_upper
        clc
        adc #$20
        rts

input_upper:
        cmp #$61
        bcc input_shifted
        cmp #$7b
        bcs input_shifted
        sec
        sbc #$20
        rts

input_shifted:
        cmp #$c1
        bcc input_delete
        cmp #$df
        bcs input_delete
        sec
        sbc #$80
        rts

input_delete:
        cmp #$08
        bne input_return
        lda #$14
input_return:
        rts

filter_input:
        cmp #$61
        bcc strip_high
        cmp #$7f
        bcs strip_high
        lda #$00
strip_high:
        and #$7f
        rts

; Entry points for file display and the F6 noise effect.
dump:
        jsr basic_out
        jsr dump_file
        jmp basic_in

send_noise:
        lda cpu_port
        pha
        jsr basic_out
        jsr noise
        pla
        sta cpu_port
        rts

        .cerror * > $d000, "Interface exceeds RAM below I/O"
