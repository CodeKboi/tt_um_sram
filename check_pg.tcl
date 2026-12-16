# Power-grid sign-off on the final layout (run with LibreLane's OpenROAD):
#   openroad -exit check_pg.tcl runs/<tag>/final/odb/tt_um_sram_fifo.odb
read_db [lindex $argv 0]
foreach n {VPWR VGND} {
  puts "=== $n ==="
  if {[catch {check_power_grid -net $n -error_file pg_$n.rpt} e]} { puts "FAILED: $e" } else { puts "OK" }
}
