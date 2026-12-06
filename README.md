![](../../workflows/gds/badge.svg) ![](../../workflows/docs/badge.svg) ![](../../workflows/test/badge.svg)

# SRAM FIFO: Tiny Tapeout, IHP SG13CMOS5L

A 512 × 16 FIFO (516 words with its output buffer) built on IHP's SRAM macro
`RM_IHPSG13_1P_512x16_c2_bm_bist`, packaged as a Tiny Tapeout CMOS5L project
in a **2x2 tile** (419.52 × 313.74 µm). The pinout and protocol are in
[docs/info.md](docs/info.md).

## Files

| Path | Purpose |
| --- | --- |
| `info.yaml` | TT project info: top module `tt_um_sram_fifo`, 2x2 tiles, sources, pinout |
| `src/project.v` | TT top level: byte protocol around the FIFO |
| `src/sram_fifo_512x16.v` | The FIFO; instantiates the SRAM as `u_sram` |
| `src/RM_IHPSG13_1P_512x16_c2_bm_bist_bb.v` | Port-only blackbox of the SRAM (the macro's `vh` view; not in `info.yaml`) |
| `src/config.json` | TT LibreLane config plus the SRAM settings (MACROS, power, sign-off) |
| `src/pdn_cfg.tcl` | Metal4-only power grid without LibreLane's per-macro grid |
| `librelane_plugin_sram_pdn.py`, `odb_stripes.py` | Step `Project.ExtendPowerStripes`, which draws the Metal4 stripes through the SRAM's supply columns. Must stay in the repository root |
| `test/` | cocotb tests (RTL and gate level) with the PDK's SRAM model |
| `.github/workflows/` | `gds` (harden, precheck, GL test), `test`, `docs` (`tt-gds-action@ihp-cmos5l`) |

## How the SRAM fits the TT flow

- **Placement:** fixed at the core's bottom-left corner, `(3.36, 3.78)`,
  orientation FS. The SRAM's signal pins are on its bottom edge, so FS turns them
  up towards the logic and the tile's I/O pins on the top edge.
- **Power:** the TT tile's grid is Metal4 stripes only, and nothing may be drawn
  on TopMetal1. The SRAM's supplies (VDD!, VDDARRAY! → VPWR, VSS! → VGND) are
  Metal4 columns that the default grid can't reach. `Project.ExtendPowerStripes`
  runs after `OpenROAD.GeneratePDN` and puts full-height stripes on them.
- **Sign-off:** Magic DRC is off, so the TT precheck's KLayout DRC is the
  sign-off. LVS treats the SRAM as an abstract cell.
- **Hierarchy name:** `u_fifo.u_sram` in `MACROS` and `PDN_MACRO_CONNECTIONS`.
  Change it there if you rename an instance.

## Running it

Push to GitHub. The `gds` workflow hardens with the TT CMOS5L action (LibreLane
3.1.0.dev3 in its own container, PDK revision `2bbec755…`), runs the precheck
and the gate-level test. `test` runs the RTL tests, and `docs` checks the datasheet.

Locally, the TT way (Docker; the PDK installed as in `tt-gds-action/install_sg13cmos5l.sh`):

```bash
git clone -b ihp-sg13cmos5l https://github.com/TinyTapeout/tt-support-tools tt
pip install -r tt/requirements.txt
export PDK_ROOT=$HOME/pdk
./tt/tt_tool.py --create-user-config --ihp
./tt/tt_tool.py --harden --ihp
```

RTL tests: `make -C test PDK_ROOT=$PDK_ROOT` (cocotb 1.9 + Icarus Verilog).

## Credits

`odb_stripes.py` and `src/pdn_cfg.tcl` are copied, and
`librelane_plugin_sram_pdn.py` is adapted, from kdp1965/ihp-um-janestreet-prism,
WilliamZhang20/protocol-emulator and UW-ASIC/TinyTracer (Apache-2.0; see the file
headers). The project is Apache-2.0 (`LICENSE`).
