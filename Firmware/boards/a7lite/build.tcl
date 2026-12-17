# Vivado non-project build for the MicroPhase A7-Lite.
#
# Called from the Firmware Makefile:
#   vivado -mode batch -source boards/a7lite/build.tcl \
#          -tclargs <output dir> <part> <xdc> <source files...>

lassign $argv out_dir part xdc
set sources [lrange $argv 3 end]

file mkdir $out_dir

foreach f $sources {
    read_verilog -sv $f
}
read_xdc $xdc
# Vivado-only settings (configuration, drive strength, false paths)
read_xdc [file join [file dirname [info script]] a7lite_vivado.xdc]

synth_design -top a7lite_top -part $part
write_checkpoint -force $out_dir/post_synth.dcp
report_utilization -file $out_dir/utilization_synth.rpt

opt_design
place_design
phys_opt_design
route_design
write_checkpoint -force $out_dir/post_route.dcp

report_utilization    -file $out_dir/utilization.rpt
report_timing_summary -file $out_dir/timing.rpt
report_drc            -file $out_dir/drc.rpt

# Fail the build if timing is not met.
set wns [get_property SLACK [get_timing_paths -max_paths 1 -nworst 1 -setup]]
puts "Worst negative slack: $wns ns"
if {$wns < 0} {
    error "Timing not met (WNS $wns ns), see $out_dir/timing.rpt"
}

write_bitstream -force $out_dir/a7lite.bit
