# SPDX-License-Identifier: MIT
#
# The particles: sparks, dust, and smoke, from one pool of items.
# The procs of this file are in the global namespace of the app: they are
# the callbacks of Tk and share the state of the drawing.

# ---- the particles: sparks, dust, and smoke.
proc fburst {x y n color {up 0}} {
    for {set k 0} {$k < $n} {incr k} {
        set a [expr {[frand] * 6.283}]
        set s [expr {0.6 + [frand] * 1.8}]
        lappend ::fparts [list $x $y [expr {cos($a) * $s}] [expr {sin($a) * $s - $up}] [expr {14 + int([frand] * 12)}] $color 0.12]
    }
    set ::fparts [lrange $::fparts end-27 end]
}
proc fparticles {} {
    set c $::FC
    set keep {}
    set k 0
    foreach p $::fparts {
        lassign $p px py vx vy life color g
        if {[incr life -1] <= 0 || $k >= 28} continue
        set px [expr {$px + $vx}]
        set py [expr {$py + $vy}]
        set vy [expr {$vy + $g}]
        set s [expr {$life > 10 ? 3 : 2}]
        $c coords p$k [expr {round($px)}] [expr {round($py)}] [expr {round($px) + $s}] [expr {round($py) + $s}]
        if {$::fpcolor($k) ne $color} { $c itemconfigure p$k -fill $color; set ::fpcolor($k) $color }
        lappend keep [list $px $py $vx $vy $life $color $g]
        incr k
    }
    # Hide only the slots that showed a particle at the last step.
    if {![info exists ::fpshown]} { set ::fpshown 28 }
    for {set j $k} {$j < $::fpshown} {incr j} { $c coords p$j -9 -9 -8 -8 }
    set ::fpshown $k
    set ::fparts $keep
}
