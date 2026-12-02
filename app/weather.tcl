# SPDX-License-Identifier: MIT
#
# The weather of the data, made safe, as a pure function. The page calls
# no weather service: the coordinator writes the key weather of the floor.
# The result has a known kind, a cloud cover from 0 to 1 (a default for
# each kind), the wind as a speed across the windows (vx, pixels a step:
# east is at the left), and the light of the day (0 night to 1 day). It
# uses floor::model::get.

namespace eval floor::weather {
    namespace export of
    variable KINDS {clear clouds rain snow fog storm}
    variable COVER {clear 0.1 clouds 0.6 rain 0.9 snow 0.85 fog 0.5 storm 1.0}
}

# The weather of the floor data at the dark p of the scene (for old data
# with no sun).
proc floor::weather::of {floor p} {
    variable KINDS
    variable COVER
    set w [floor::model::get $floor weather]
    set kind [floor::model::get $w kind clear]
    if {$kind ni $KINDS} { set kind clear }
    set cl [floor::model::get $w cloud]
    if {![string is double -strict $cl]} { set cl [dict get $COVER $kind] }
    set cl [expr {max(0.0, min(1.0, double($cl)))}]
    if {$kind eq "clear"} { set cl [expr {min($cl, 0.35)}] }
    if {$kind in {rain storm}} { set cl [expr {max($cl, 0.85)}] }
    set mph [floor::model::get $w wind_mph]
    if {![string is double -strict $mph]} { set mph 3 }
    set dir [floor::model::get $w wind_dir]
    if {![string is double -strict $dir]} { set dir 270 }
    set e [floor::model::get [floor::model::get $floor sky] elev]
    set day [expr {[string is double -strict $e] ? max(0.0, min(1.0, ($e + 6) / 12.0)) : max(0.0, min(1.0, 1 - $p / 1.4))}]
    # The wind blows toward dir + 180 degrees.
    set toward [expr {($dir + 180) * 3.14159265 / 180}]
    set vx [expr {-sin($toward) * min(40, $mph)}]
    set present [expr {![catch {dict size $w} n] && $n > 0}]
    dict create kind $kind cloud $cl mph $mph vx $vx day $day present $present
}
