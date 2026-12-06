// Blackbox (port list only) of the IHP SRAM macro RM_IHPSG13_1P_512x16_c2_bm_bist.
// Port names and widths copied from the PDK model
//   ihp-sg13cmos5l/libs.ref/sg13cmos5l_sram/verilog/RM_IHPSG13_1P_512x16_c2_bm_bist.v
// (IHP-Open-PDK dev, 2bbec755dc67ca3db0261c3d6163e15735d66710).
// config.json passes this file to LibreLane as the macro's "vh" view, so the
// linter and Yosys treat the macro as a blackbox. Do not use it for simulation:
// simulate with the PDK model (see test/Makefile).
(* blackbox *)
module RM_IHPSG13_1P_512x16_c2_bm_bist (
    input  wire        A_CLK,
    input  wire        A_MEN,
    input  wire        A_WEN,
    input  wire        A_REN,
    input  wire [8:0]  A_ADDR,
    input  wire [15:0] A_DIN,
    input  wire        A_DLY,
    output wire [15:0] A_DOUT,
    input  wire [15:0] A_BM,
    input  wire        A_BIST_CLK,
    input  wire        A_BIST_EN,
    input  wire        A_BIST_MEN,
    input  wire        A_BIST_WEN,
    input  wire        A_BIST_REN,
    input  wire [8:0]  A_BIST_ADDR,
    input  wire [15:0] A_BIST_DIN,
    input  wire [15:0] A_BIST_BM
);
endmodule
