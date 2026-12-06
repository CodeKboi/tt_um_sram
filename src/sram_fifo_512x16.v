/*
 * sram_fifo_512x16
 *
 * Synchronous FIFO, 16 bits wide, built on the IHP SG13CMOS5L SRAM macro
 * RM_IHPSG13_1P_512x16_c2_bm_bist (single port, 512 x 16).
 *
 * Interfaces (valid/ready; a word moves on a clock edge where both are high):
 *   write: wr_valid, wr_ready, wr_data
 *   read : rd_valid, rd_ready, rd_data   (first-word fall-through: rd_data is
 *          the head word whenever rd_valid is high)
 *
 * Capacity: 512 words in the SRAM + up to 4 in the output buffer.
 *
 * How it works
 *   - The macro has one port, so each clock does at most one SRAM access:
 *     a write (from wr_*) or a read (to refill the output buffer).
 *     WEN and REN are never high together (that would be write-through).
 *   - Reads prefetch into a 4-word flop buffer, so rd_data does not wait for
 *     the SRAM. An SRAM read issued on edge k (port registers set) is done by
 *     the macro on edge k+1, and A_DOUT is written into the buffer on edge k+2.
 *     A read is issued only if the buffer has room for it, counting reads in flight.
 *   - When a write and a refill read both want the port, they alternate, so
 *     with both sides busy each side gets one word every two clocks. With only
 *     one side active, it gets one word per clock.
 *   - A pushed word goes through the SRAM, so the earliest it can appear at
 *     rd_data is 4 clocks after it is accepted.
 *   - Every macro input is driven from a flop.
 *
 * Status: full = SRAM holds 512 words (wr_ready is low).
 *         empty = no words anywhere in the FIFO.
 *         mem_level = words held in the SRAM (0..512).
 *
 * Combinational paths: wr_ready depends on rd_valid & rd_ready (through the
 * buffer room check). Nothing depends on wr_valid.
 *
 * Macro: A_DLY tied 1 (datasheet), A_BM all ones, BIST port tied off.
 * The macro instance is u_sram; in LibreLane's MACROS / PDN_MACRO_CONNECTIONS
 * use the flattened hierarchical name, e.g. "u_fifo.u_sram" if this module is
 * instantiated as u_fifo.
 */

`default_nettype none

module sram_fifo_512x16 (
    input  wire        clk,
    input  wire        rst_n,      // synchronous, active low

    input  wire        wr_valid,
    output wire        wr_ready,
    input  wire [15:0] wr_data,

    output wire        rd_valid,
    input  wire        rd_ready,
    output wire [15:0] rd_data,

    output wire        full,
    output wire        empty,
    output wire [9:0]  mem_level
);

  // ------------------------------------------------------------- SRAM state
  reg  [8:0]  wr_ptr;
  reg  [8:0]  rd_ptr;
  reg  [9:0]  mem_cnt;      // words in the SRAM, counted when the access is issued
  reg         prio_rd;      // 1: a refill read wins the next conflict

  // SRAM port registers
  reg         m_wen;
  reg         m_ren;
  reg  [8:0]  m_addr;
  reg  [15:0] m_din;
  wire [15:0] m_dout;

  // reads in flight: rv0 = issued (port regs set), rv1 = macro has read
  reg         rv0;
  reg         rv1;

  // --------------------------------------------------------- output buffer
  reg  [15:0] ob_mem [0:3];
  reg  [1:0]  ob_wp;
  reg  [1:0]  ob_rp;
  reg  [2:0]  ob_cnt;       // 0..4

  assign rd_valid = (ob_cnt != 3'd0);
  assign rd_data  = ob_mem[ob_rp];
  wire   pop      = rd_valid & rd_ready;

  // ------------------------------------------------------------ arbitration
  // buffer words + reads in flight - word leaving this clock
  wire [3:0] occ     = {1'b0, ob_cnt} + {3'b000, rv0} + {3'b000, rv1} - {3'b000, pop};
  wire       sram_full  = (mem_cnt == 10'd512);
  wire       sram_empty = (mem_cnt == 10'd0);
  wire       want_rd = !sram_empty && (occ < 4'd4);

  assign wr_ready = !sram_full && !(want_rd && prio_rd);
  wire   grant_wr = wr_valid && wr_ready;
  wire   grant_rd = want_rd && !grant_wr;

  // ---------------------------------------------------------------- control
  always @(posedge clk) begin
    if (!rst_n) begin
      wr_ptr  <= 9'd0;
      rd_ptr  <= 9'd0;
      mem_cnt <= 10'd0;
      prio_rd <= 1'b0;
      m_wen   <= 1'b0;
      m_ren   <= 1'b0;
      rv0     <= 1'b0;
      rv1     <= 1'b0;
      ob_wp   <= 2'd0;
      ob_rp   <= 2'd0;
      ob_cnt  <= 3'd0;
    end else begin
      m_wen <= grant_wr;
      m_ren <= grant_rd;

      if (grant_wr) wr_ptr <= wr_ptr + 9'd1;
      if (grant_rd) rd_ptr <= rd_ptr + 9'd1;

      if (grant_wr && !grant_rd)      mem_cnt <= mem_cnt + 10'd1;
      else if (grant_rd && !grant_wr) mem_cnt <= mem_cnt - 10'd1;

      // after a write, reads get priority; after a read, writes do
      if (grant_wr)      prio_rd <= 1'b1;
      else if (grant_rd) prio_rd <= 1'b0;

      rv0 <= grant_rd;
      rv1 <= rv0;

      if (rv1) ob_wp <= ob_wp + 2'd1;
      if (pop) ob_rp <= ob_rp + 2'd1;
      ob_cnt <= ob_cnt + {2'b00, rv1} - {2'b00, pop};
    end
  end

  // ---------------------------------------- data registers (no reset: area)
  always @(posedge clk) begin
    if (grant_wr) begin
      m_addr <= wr_ptr;
      m_din  <= wr_data;
    end else if (grant_rd) begin
      m_addr <= rd_ptr;
    end

    if (rv1) ob_mem[ob_wp] <= m_dout;   // A_DOUT valid the clock after the read edge
  end

  // ----------------------------------------------------------------- status
  assign full      = sram_full;
  assign empty     = sram_empty && (ob_cnt == 3'd0) && !rv0 && !rv1;
  assign mem_level = mem_cnt;

  // --------------------------------------------------------------- the SRAM
  RM_IHPSG13_1P_512x16_c2_bm_bist u_sram (
      .A_CLK       (clk),
      .A_MEN       (m_wen | m_ren),
      .A_WEN       (m_wen),
      .A_REN       (m_ren),
      .A_ADDR      (m_addr),
      .A_DIN       (m_din),
      .A_DLY       (1'b1),
      .A_DOUT      (m_dout),
      .A_BM        (16'hFFFF),
      .A_BIST_CLK  (1'b0),
      .A_BIST_EN   (1'b0),
      .A_BIST_MEN  (1'b0),
      .A_BIST_WEN  (1'b0),
      .A_BIST_REN  (1'b0),
      .A_BIST_ADDR (9'd0),
      .A_BIST_DIN  (16'd0),
      .A_BIST_BM   (16'd0)
  );

endmodule

`default_nettype wire
