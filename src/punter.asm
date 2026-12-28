; Apollo64 Punter file transfers
;
; Disassembled from +PRT 1 on the original system disk. Labels and comments
; are reconstructed. Apollo's @J command calls this code under BASIC ROM.
; File 2 is the serial port. BASIC opens file 5 for disk I/O after the
; type exchange. PEEK(512) reads the transfer result (0 success, 1 error).

; Zero page, KERNAL and Apollo64 interface
selector           = $0062
buffer_ptr         = $0064
status             = $0096
device             = $00ba
rx_ptr             = $00f7
result             = $0200
shift_flags        = $028d
rx_end             = $029b
rx_start           = $029c
cia2_mask          = $02a1
carrier            = $034a
file_type          = $03fc
idle_tenths        = $dc08
idle_seconds       = $dc09
rs232_setup        = $ef7e
readst             = $ffb7
chkin              = $ffc6
chkout             = $ffc9
clrchn             = $ffcc
chrin              = $ffcf
chrout             = $ffd2

; Protocol workspace and two alternating packet pages at $ab00 and $ac00
window             = $aa00
code_bit           = $aa03
code_index         = $aa04
accepted_codes     = $aa05
idle_count         = $aa06
reply              = $aa08
count              = $aa09
sending            = $aa0b
timeouts           = $aa0c
last_block         = $aa0d
received_sum       = $aa0e
received_xor       = $aa10
checksum           = $aa12
rolling_xor        = $aa14
active_page        = $aa16
saved_length       = $aa17
block_number       = $aa19
saved_sp           = $aa1c
sending_type       = $aa1d
send_initial_goo   = $aa1e
packet             = $ab00
next_length        = $ab04
packet_number      = $ab05
payload            = $ab07

; Offsets into codes, in three-byte steps
goo                = 0
bad                = 3
ack                = 6
send_request       = 9
syn                = 12

* = $a000

; Each entry loads the offset of a JMP in commands. The $2c opcode
; (BIT absolute) consumes the following LDA as its two operand bytes.
command_0:
        lda #$00                 ; @J,40960
        .byte $2c
upload:
        lda #$03                 ; @J,40963
        .byte $2c
download:
        lda #$06                 ; @J,40966
        .byte $2c
upload_type:
        lda #$09                 ; @J,40969
        .byte $2c
download_type:
        lda #$0c                 ; @J,40972
        .byte $2c
command_5:
        lda #$0f
        nop
        jmp select_command
        jmp init_serial          ; @J,40981. BASIC also calls rs232_setup via SYS 61310.
        jmp done

; Save the stack depth for aborts and patch the absolute JMP.
select_command:
        sta selector
        tsx
        stx saved_sp
        lda #<commands
        clc
        adc selector
        sta dispatch+1
        lda #>commands
        adc #$00
        sta dispatch+2
dispatch:
        jmp commands

commands:
        jmp wait_code
        jmp receive_file
        jmp send_file
        jmp receive_type
        jmp send_type
        jmp done
        jmp done

; Three-byte replies and requests, in the same order as the mask bits.
codes:
        .text "GOO","BAD","ACK","S/B","SYN"

; Scan a rolling three-byte window. A selects allowed codes by bit
; (1 GOO, 2 BAD, 4 ACK, 8 S/B, 16 SYN). Return the offset in code_index.
wait_code:
        sta accepted_codes
        lda #$00
        sta window
        sta window+1
        sta window+2
clear_idle:
        lda #$00
        sta idle_count
        sta idle_count+1
poll_code:
        jsr check_abort
        jsr get_byte
        lda status
        bne no_data
        lda window+1
        sta window
        lda window+2
        sta window+1
        lda result
        sta window+2
        lda #$00
        sta code_index
        lda #$01
        sta code_bit
try_code:
        lda accepted_codes
        bit code_bit
        beq next_code
        ldy code_index
        ldx #$00
compare_code:
        lda window,x
        cmp codes,y
        bne next_code
        iny
        inx
        cpx #$03
        bne compare_code
        jmp matched

next_code:
        asl code_bit
        lda code_index
        clc
        adc #$03
        sta code_index
        cmp #$0f
        bne try_code
        jmp clear_idle

; Arrange for the idle counter to wrap on the next empty poll.
matched:
        lda #$ff
        sta idle_count
        sta idle_count+1
        jmp poll_code

no_data:
        inc idle_count
        bne check_idle
        inc idle_count+1
check_idle:
        lda idle_count+1
        ora idle_count
        beq code_done
        lda idle_count
        cmp #$07
        lda idle_count+1
        cmp #$14
        bcc poll_code
        lda #$01
        sta status
        jmp timeout

code_done:
        lda #$00
        sta status
        rts
        nop

; Read the KERNAL RS-232 ring directly. Status 2 means no byte yet.
get_byte:
        tya
        pha
        lda rx_end
        cmp rx_start
        beq queue_empty
        ldy rx_start
        lda (rx_ptr),y
        pha
        inc rx_start
        lda #$00
        sta status
        pla
        sta result
        pla
        tay
        jmp restore_device

queue_empty:
        lda #$02
        sta status
        lda #$00
        sta result
        pla
        tay
restore_device:
        pha
        lda #$03
        sta device
        pla
        rts

; Send three bytes from the code table, starting at Y.
send_code:
        ldx #$02
        jsr chkout
        ldx #$00
send_code_byte:
        lda codes,y
        jsr chrout
        iny
        inx
        cpx #$03
        bne send_code_byte
        jmp clrchn

; Reply GOO or BAD, wait for ACK, then ask for the next block with S/B.
receive_block:
        sta reply
        lda #$00
        sta sending
send_reply:
        lda #$02                 ; Reuse selector as a retry counter.
        sta selector
        ldy reply
        jsr send_code
wait_ack:
        lda #$04                 ; ACK
        jsr wait_code
        lda status
        beq request_block
        dec selector
        bne wait_ack
        jmp send_reply

request_block:
        ldy #send_request
        jsr send_code
        lda last_block
        beq read_data
        lda reply
        beq receive_end
read_data:
        lda next_length
        sta count
        sta saved_length
        jsr read_block
        lda status
        cmp #$01
        beq block_done
        cmp #$02
        beq request_block
        cmp #$04
        beq block_done
        cmp #$08
        beq request_block
block_done:
        rts

; Finish receiving with the SYN and S/B handshake.
receive_end:
        lda #$10                 ; SYN
        jsr wait_code
        lda status
        bne request_block
        lda #$0a
        sta count
reply_syn:
        ldy #syn
        jsr send_code
        lda #$08                 ; S/B
        jsr wait_code
        lda status
        beq receive_done
        dec count
        bne reply_syn
receive_done:
        rts

; Wait for GOO, BAD or S/B. A good reply advances the block number.
send_block:
        lda #$01
        sta sending
send_greeting:
        lda send_initial_goo
        beq wait_reply
        ldy #goo
        jsr send_code
wait_reply:
        lda #$0b                 ; GOO, BAD or S/B
        jsr wait_code
        lda status
        bne send_greeting
        lda #$00
        sta send_initial_goo
        lda code_index
        cmp #goo
        bne resend
        lda last_block
        bne send_end
        inc block_number
        bne check_last
        inc block_number+1
check_last:
        jsr current_buffer
        ldy #$05
        iny
        lda (buffer_ptr),y
        cmp #$ff
        bne read_ahead
        lda #$01
        sta last_block
        lda active_page
        eor #$01
        sta active_page
        jsr current_buffer
        jsr prepare_final
        jmp accepted

read_ahead:
        jsr fill_buffer

; Show a dash for success or a colon for retry, then send ACK.
accepted:
        lda #"-"
        .byte $2c                ; Skip the following LDA.
resend:
        lda #":"
        jsr progress
        ldy #ack
        jsr send_code
        lda #$08                 ; S/B
        jsr wait_code
        lda status
        bne accepted
        jsr current_buffer
        ldy #$04
        lda (buffer_ptr),y
        sta count
        jsr other_buffer
        ldx #$02
        jsr chkout
        ldy #$00
send_byte:
        lda (buffer_ptr),y
        jsr chrout
        iny
        cpy count
        bne send_byte
        jsr clrchn
        lda #$00
        rts

; The peer accepted the final packet. Complete the closing handshake.
send_end:
        lda #"*"
        jsr progress
        ldy #ack
        jsr send_code
        lda #$08                 ; S/B
        jsr wait_code
        lda status
        bne send_end
        lda #$0a
        sta count
send_syn:
        ldy #syn
        jsr send_code
        lda #$10                 ; SYN
        jsr wait_code
        lda status
        beq finish_send
        dec count
        bne send_syn
finish_send:
        lda #$03
        sta count
final_request:
        ldy #send_request
        jsr send_code
        lda #$00
        jsr wait_code
        dec count
        bne final_request
        lda #$01
        rts

; Read the announced length, handling repeated ACKs and timeouts.
read_block:
        jsr reset_timer
        ldy #$00
reset_idle:
        lda #$00
        sta idle_count
        sta idle_count+1
poll_block:
        jsr check_abort
        jsr get_byte
        lda status
        bne no_block_data
        lda result
        sta packet,y
        cpy #$03
        bcs advance_byte
        sta window,y
        cpy #$02
        bne advance_byte
        lda window
        cmp #"A"
        bne advance_byte
        lda window+1
        cmp #"C"
        bne advance_byte
        lda window+2
        cmp #"K"
        beq saw_ack
advance_byte:
        iny
        cpy count
        bne reset_idle
        lda #$01
        sta status
        rts

saw_ack:
        lda #$ff
        sta idle_count
        sta idle_count+1
        jmp poll_block

no_block_data:
        inc idle_count
        bne check_block_idle
        inc idle_count+1
check_block_idle:
        lda idle_count
        ora idle_count+1
        beq repeated_ack
        lda idle_count+1
        cmp #$10
        bne poll_block
        lda #$02
        sta status
        cpy #$00
        beq block_timeout
        lda #$04
        sta status
block_timeout:
        jmp timeout

repeated_ack:
        lda #$08
        sta status
        rts

; Fill the alternate page from disk. The seven-byte header holds two
; checks, the following packet length, and a little-endian block number.
; A high byte of $ff marks the last packet.
fill_buffer:
        lda active_page
        eor #$01
        sta active_page
        jsr current_buffer
        ldy #$05
        lda block_number
        clc
        adc #$01
        sta (buffer_ptr),y
        iny
        lda block_number+1
        adc #$00
        sta (buffer_ptr),y
        ldx #$05
        jsr chkin
        ldy #$07
read_file_byte:
        jsr chrin
        sta (buffer_ptr),y
        iny
        jsr readst
        bne mark_final
        cpy max_length
        bne read_file_byte
        tya
        pha
        jmp prepare_packet

mark_final:
        tya
        pha
        ldy #$05
        iny
        lda #$ff
        sta (buffer_ptr),y
        jmp prepare_packet

prepare_final:
        pha

; The length of the newly filled packet goes into the preceding header.
prepare_packet:
        jsr clrchn
        jsr init_serial
        jsr delay
        jsr init_serial
        ldy #$04
        lda (buffer_ptr),y
        sta count
        jsr other_buffer
        pla
        ldy #$04
        sta (buffer_ptr),y
        jsr compute_checks
        rts

; Select one of the two packet pages without changing active_page.
current_buffer:
        lda #<packet
        sta buffer_ptr
        lda active_page
        clc
        adc #>packet
        sta buffer_ptr+1
        rts

other_buffer:
        lda #<packet
        sta buffer_ptr
        lda active_page
        eor #$01
        clc
        adc #>packet
        sta buffer_ptr+1
        rts

; Compute a 16-bit sum and rotating XOR over header bytes 4-6 and payload.
; Store both checks at the beginning of the packet.
compute_checks:
        lda #$00
        sta checksum
        sta checksum+1
        sta rolling_xor
        sta rolling_xor+1
        ldy #$04
add_byte:
        lda checksum
        clc
        adc (buffer_ptr),y
        sta checksum
        bcc xor_byte
        inc checksum+1
xor_byte:
        lda rolling_xor
        eor (buffer_ptr),y
        sta rolling_xor
        lda rolling_xor+1
        rol a
        rol rolling_xor
        rol rolling_xor+1
        iny
        cpy count
        bne add_byte
        ldy #$00
        lda checksum
        sta (buffer_ptr),y
        iny
        lda checksum+1
        sta (buffer_ptr),y
        iny
        lda rolling_xor
        sta (buffer_ptr),y
        iny
        lda rolling_xor+1
        sta (buffer_ptr),y
        rts

; Download from the BBS. Send the initial header and then the file data.
send_file:
        jsr reset_timer
        lda #$00
        sta last_block
        sta timeouts
        sta sending_type
        lda #$01
        sta active_page
        lda #$ff
        sta block_number
        sta block_number+1
        jsr other_buffer
        ldy #$04
        lda #$07
        sta (buffer_ptr),y
        jsr current_buffer
        ldy #$05
        lda #$00
        sta (buffer_ptr),y
        iny
        sta (buffer_ptr),y
send_loop:
        jsr send_block
        beq send_loop
file_done:
        lda #$00
        sta result
        rts

; Upload to the BBS. Write the payload only after both checks match.
receive_file:
        jsr reset_timer
        lda #$01
        sta block_number
        lda #$00
        sta block_number+1
        sta last_block
        sta active_page
        sta packet_number
        sta packet_number+1
        sta timeouts
        lda #$07
        sta next_length
        lda #goo
receive_loop:
        jsr receive_block
        lda last_block
        bne file_done
        jsr verify_block
        bne reject_block
        jsr clrchn
        lda count
        cmp #$07
        beq check_final
        ldx #$05
        jsr chkout
        ldy #$07
write_file_byte:
        lda packet,y
        jsr chrout
        iny
        cpy count
        bne write_file_byte
        jsr clrchn
check_final:
        lda packet_number+1
        cmp #$ff
        bne more_data
        lda #$01
        sta last_block
        lda #"*"
        .byte $2c                ; Skip the following LDA.
more_data:
        lda #"-"
        jsr chrout
        jsr init_serial
        lda #goo
        jmp receive_loop

reject_block:
        jsr clrchn
        lda #":"
        jsr chrout
        lda saved_length
        sta next_length
        lda #bad
        jmp receive_loop

; Save the incoming check bytes before compute_checks overwrites them.
verify_block:
        lda packet
        sta received_sum
        lda packet+1
        sta received_sum+1
        lda packet+2
        sta received_xor
        lda packet+3
        sta received_xor+1
        jsr current_buffer
        lda saved_length
        sta count
        jsr compute_checks
        lda packet
        cmp received_sum
        bne mismatch
        lda packet+1
        cmp received_sum+1
        bne mismatch
        lda packet+2
        cmp received_xor
        bne mismatch
        lda packet+3
        cmp received_xor+1
        bne mismatch
        lda #$00
        rts

mismatch:
        lda #$01
        rts

; Receive the eight-byte type packet before BASIC opens a file for writing.
receive_type:
        lda #$00
        sta block_number
        sta block_number+1
        sta last_block
        sta active_page
        sta timeouts
        lda #$07
        clc
        adc #$01
        sta next_length
        lda #goo
read_type:
        jsr receive_block
        lda last_block
        bne type_done
        jsr verify_block
        bne reject_type
        lda payload
        sta file_type
        lda #$01
        sta last_block
        lda #goo
        jmp read_type

reject_type:
        lda saved_length
        sta next_length
        lda #bad
        jmp read_type

type_done:
        lda #$00
        sta result
        rts

; Send the type packet with the one-byte file type supplied by BASIC.
send_type:
        lda #$00
        sta last_block
        sta timeouts
        lda #$01
        sta active_page
        sta sending_type
        lda #$ff
        sta block_number
        sta block_number+1
        jsr other_buffer
        ldy #$04
        lda #$07
        clc
        adc #$01
        sta (buffer_ptr),y
        jsr current_buffer
        ldy #$05
        lda #$ff
        sta (buffer_ptr),y
        iny
        sta (buffer_ptr),y
        ldy #$07
        lda file_type
        sta (buffer_ptr),y
        lda #$01
        sta send_initial_goo
write_type:
        jsr send_block
        beq write_type
        lda #$00
        sta result
        rts

; Stagger retries for sender and receiver.
timeout:
        inc timeouts
        lda timeouts
        cmp #$03
        bcc short_timeout
        lda #$00
        sta timeouts
        lda sending
        beq delay
        bne delay_done
short_timeout:
        lda sending
        beq delay_done
delay:
        ldx #$00
delay_outer:
        ldy #$00
delay_inner:
        iny
        bne delay_inner
        inx
        cpx #$78
        bne delay_outer
delay_done:
        rts

; Show progress for data blocks only.
progress:
        pha
        lda block_number
        ora block_number+1
        beq progress_done
        lda sending_type
        bne progress_done
        pla
        jsr chrout
        jsr reset_timer
        pha
progress_done:
        pla
        rts

init_serial:
        jsr rs232_setup
        lda cia2_mask
        cmp #$80
        beq init_serial
        cmp #$92
        beq init_serial
        rts

; Abort on carrier loss, a 30-second timeout or shift_flags = 2. Unwind
; the nested JSRs so the final RTS returns directly to the caller.
check_abort:
        lda carrier
        beq unwind
        lda idle_seconds
        cmp #$30
        beq unwind
        lda shift_flags
        cmp #$02
        bne set_error
unwind:
        pla
        tsx
        cpx saved_sp
        bne unwind
set_error:
        lda #$01
        sta result
done:
        rts

reset_timer:
        lda #$00
        sta idle_tenths
        sta idle_seconds
        rts

max_length:
        .byte $ff
