/*
 * Copyright (c) 2026
 * SPDX-License-Identifier: Apache-2.0
 *
 * tt_um_sram_fifo: a 512 x 16 FIFO on the IHP SG13CMOS5L SRAM macro
 * (RM_IHPSG13_1P_512x16_c2_bm_bist), for a Tiny Tapeout CMOS5L 2x2 tile.
 *
 * Host protocol (inputs are expected to change slowly compared with clk):
 *   ui_in[7:0]   data byte
 *   uio_in[0]    STB: a rising edge runs CMD. Set ui_in and CMD first, raise
 *                STB, and hold them until STB falls. STB is synchronised
 *                (2 flops), so a command takes effect about 3 clocks later.
 *   uio_in[2:1]  CMD
 *                  0  LO     latch the low byte of the next word
 *                  1  PUSH   push {ui_in, low byte}
 *                  2  POP    remove the head word
 *                  3  CLR    clear the ERR flag
 *   uio_in[4:3]  SEL: what uo_out shows
 *                  0  head word [7:0]   (0 when the FIFO is empty)
 *                  1  head word [15:8]  (0 when the FIFO is empty)
 *                  2  SRAM level [7:0]
 *                  3  SRAM level [9:8] in bits 1:0
 *
 * Outputs:
 *   uo_out[7:0]  selected by SEL
 *   uio_out[5]   FULL   the SRAM holds 512 words (a PUSH is dropped)
 *   uio_out[6]   EMPTY  no word anywhere in the FIFO
 *   uio_out[7]   ERR    sticky: a PUSH was dropped or a POP found the FIFO
 *                       empty; cleared by CLR or reset
 *
 * The FIFO holds up to 516 words: 512 in the SRAM and 4 in its output
 * buffer. "SRAM level" counts only the SRAM part.
 */

`default_nettype none

module tt_um_sram_fifo (
    input  wire [7:0] ui_in,
    output wire [7:0] uo_out,
    input  wire [7:0] uio_in,
    output wire [7:0] uio_out,
    output wire [7:0] uio_oe,
    input  wire       ena,
    input  wire       clk,
    input  wire       rst_n
);

  localparam [1:0] CMD_LO   = 2'd0;
  localparam [1:0] CMD_PUSH = 2'd1;
  localparam [1:0] CMD_POP  = 2'd2;
  localparam [1:0] CMD_CLR  = 2'd3;

  // ---------------------------------------------------- strobe synchroniser
  reg  [2:0] stb_sync;
  wire       stb_rise = stb_sync[1] & ~stb_sync[2];
  wire [1:0] cmd      = uio_in[2:1];
  wire [1:0] sel      = uio_in[4:3];

  always @(posedge clk) begin
    if (!rst_n) stb_sync <= 3'b000;
    else        stb_sync <= {stb_sync[1:0], uio_in[0]};
  end

  // ------------------------------------------------------------------- FIFO
  wire        wr_ready;
  wire        rd_valid;
  wire [15:0] rd_data;
  wire        full;
  wire        empty;
  wire [9:0]  mem_level;

  reg         wr_pending;
  reg  [15:0] wr_word;
  reg  [7:0]  lo_byte;
  reg         err;

  wire wr_busy = wr_pending && !wr_ready;      // previous word not taken yet
  wire do_push = stb_rise && (cmd == CMD_PUSH);
  wire do_pop  = stb_rise && (cmd == CMD_POP);
  wire rd_ready = do_pop && rd_valid;          // one-clock pop

  always @(posedge clk) begin
    if (!rst_n) begin
      wr_pending <= 1'b0;
      lo_byte    <= 8'd0;
      err        <= 1'b0;
    end else begin
      if (wr_pending && wr_ready) wr_pending <= 1'b0;

      if (stb_rise) begin
        case (cmd)
          CMD_LO: lo_byte <= ui_in;
          CMD_PUSH: begin
            if (wr_busy || full) err <= 1'b1;      // drop
            else                    wr_pending <= 1'b1;
          end
          CMD_POP: if (!rd_valid) err <= 1'b1;
          CMD_CLR: err <= 1'b0;
        endcase
      end
    end
  end

  // data register: no reset needed
  always @(posedge clk) begin
    if (do_push && !wr_busy && !full) wr_word <= {ui_in, lo_byte};
  end

  sram_fifo_512x16 u_fifo (
      .clk      (clk),
      .rst_n    (rst_n),
      .wr_valid (wr_pending),
      .wr_ready (wr_ready),
      .wr_data  (wr_word),
      .rd_valid (rd_valid),
      .rd_ready (rd_ready),
      .rd_data  (rd_data),
      .full     (full),
      .empty    (empty),
      .mem_level(mem_level)
  );

  // ----------------------------------------------------------------- outputs
  wire [15:0] head = rd_valid ? rd_data : 16'd0;

  assign uo_out  = (sel == 2'd0) ? head[7:0]  :
                   (sel == 2'd1) ? head[15:8] :
                   (sel == 2'd2) ? mem_level[7:0] :
                                   {6'd0, mem_level[9:8]};
  assign uio_out = {err, empty, full, 5'd0};
  assign uio_oe  = 8'b1110_0000;

  wire _unused = &{ena, uio_in[7:5], 1'b0};

endmodule

`default_nettype wire
