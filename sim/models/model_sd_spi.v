// Behavioral SPI-mode SD card (SDHC) for simulation. Understands the command
// subset the vendor sector reader uses: CMD0/CMD8/CMD55+ACMD41/CMD58/CMD16/
// CMD17 (single-block read, block addressing). Card contents come from a
// $readmemh image. Mode 0: samples MOSI on SCK rising edge, shifts MISO on
// falling edge; bit/byte counters reset while CS is high, which the host
// toggles between command sessions.
`ifdef SIM
module model_sd_spi #(
    parameter IMG      = "sim/tb/fat16.memh",
    parameter IMG_SIZE = 10240
) (
    input  wire cs_n,
    input  wire sck,
    input  wire mosi,
    output wire miso
);
    reg [7:0] mem [0:IMG_SIZE-1];
    initial $readmemh(IMG, mem);

    // ---- protocol state ----
    reg  [7:0]  cmd_buf [0:5];
    integer     cmd_cnt   = 0;
    reg         in_cmd    = 0;
    reg  [5:0]  cmd;
    reg  [31:0] arg;
    integer     acmd41_cnt = 0;
    reg         is_acmd    = 0;

    reg  [7:0]  resp [0:527];
    integer     resp_len = 0, resp_pos = 0, gap = 0;
    integer     i;

    task process_cmd;
        begin
            cmd = cmd_buf[0][5:0];
            arg = {cmd_buf[1], cmd_buf[2], cmd_buf[3], cmd_buf[4]};
            resp_len = 0; resp_pos = 0; gap = 1; 
            case (cmd)
                6'd0:  begin resp[0] = 8'h01; resp_len = 1; end
                6'd8:  begin resp[0] = 8'h01; resp[1] = 8'h00; resp[2] = 8'h00;
                             resp[3] = 8'h01; resp[4] = 8'hAA; resp_len = 5; end
                6'd55: begin resp[0] = 8'h01; resp_len = 1; is_acmd = 1; end
                6'd41: begin
                           if (is_acmd) begin
                               acmd41_cnt = acmd41_cnt + 1;
                               resp[0] = (acmd41_cnt >= 2) ? 8'h00 : 8'h01;
                           end else
                               resp[0] = 8'h05;
                           resp_len = 1; is_acmd = 0;
                       end
                6'd58: begin resp[0] = 8'h00; resp[1] = 8'hC0; resp[2] = 8'hFF;
                             resp[3] = 8'h80; resp[4] = 8'h00; resp_len = 5; end  // CCS=1: SDHC
                6'd16: begin resp[0] = 8'h00; resp_len = 1; end
                6'd17: begin
                           // The host reads 4 post-R1 bytes as cmdres BEFORE
                           // it starts hunting for the 0xFE token, so the
                           // card-busy gap before the token must be > 4
                           // bytes (real cards insert many).
                           resp[0] = 8'h00;   // R1
                           for (i = 1; i <= 8; i = i + 1)
                               resp[i] = 8'hFF;
                           resp[9] = 8'hFE;   // start-of-data token
                           for (i = 0; i < 512; i = i + 1)
                               resp[10+i] = (arg*512 + i < IMG_SIZE) ? mem[arg*512 + i] : 8'h00;
                           resp[522] = 8'h00; resp[523] = 8'h00;   // CRC (unchecked)
                           resp_len = 524;
                       end
                default: begin resp[0] = 8'h05; resp_len = 1; end   // illegal command
            endcase
        end
    endtask

    // ---- RX bit engine ----
    reg [7:0] rx_sh;
    reg [2:0] rxbit = 0;

    always @(posedge sck or posedge cs_n) begin
        if (cs_n) begin
            rxbit   <= 0;
            in_cmd  <= 0;
            cmd_cnt <= 0;
        end else begin
            rx_sh = {rx_sh[6:0], mosi};
            if (rxbit == 3'd7) begin
                rxbit <= 0;
                if (!in_cmd) begin
                    if (rx_sh[7:6] == 2'b01) begin
                        cmd_buf[0] = rx_sh;
                        cmd_cnt   <= 1;
                        in_cmd    <= 1;
                    end
                end else begin
                    cmd_buf[cmd_cnt] = rx_sh;
                    if (cmd_cnt == 5) begin
                        in_cmd  <= 0;
                        cmd_cnt <= 0;
                        process_cmd;
                    end else
                        cmd_cnt <= cmd_cnt + 1;
                end
            end else
                rxbit <= rxbit + 1;
        end
    end

    // ---- TX bit engine (byte-aligned with RX; both reset on CS high) ----
    reg [7:0] txcur  = 8'hFF;
    reg [2:0] txbit  = 0;
    reg       miso_r = 1'b1;
    assign miso = miso_r;

    always @(negedge sck or posedge cs_n) begin
        if (cs_n) begin
            txbit  <= 0;
            miso_r <= 1'b1;
            txcur   = 8'hFF;
        end else begin
            if (txbit == 0) begin
                if (gap > 0) begin
                    txcur = 8'hFF;
                    gap   = gap - 1;
                end else if (resp_pos < resp_len) begin
                    txcur    = resp[resp_pos];
                    resp_pos = resp_pos + 1;
                end else
                    txcur = 8'hFF;
            end
            miso_r <= txcur[3'd7 - txbit];
            txbit  <= txbit + 1;
        end
    end
endmodule
`endif
