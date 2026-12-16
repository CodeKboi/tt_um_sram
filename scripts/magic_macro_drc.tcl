# Magic DRC on the SRAM macro GDS alone, with the same DRC settings as
# LibreLane's Magic.DRC step. FLAT=1 applies IHP's read_sram_gds.tcl patterns.
# Env: MACRO_GDS, MACRO_CELL, FLAT.
crashbackups disable
locking disable
gds noduplicates true
gds readonly true
if {$::env(FLAT)} {
  foreach g {lvsres_* *_CELL_SUB VIA_M1_* VIA_M2_* RSC_* *_CELL_CORNER *_BITKIT_CORNER} { gds flatglob $g }
}
gds read $::env(MACRO_GDS)
load $::env(MACRO_CELL)
select top cell
drc euclidean on
drc style drc(full)
drc check
set n 0
foreach {why coords} [drc listall why] {
  puts [format "RULE %7d  %s" [llength $coords] $why]
  incr n [llength $coords]
}
puts "TOTAL $n"
quit -noprompt
