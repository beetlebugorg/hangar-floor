# SPDX-License-Identifier: MIT
#
# The path of a crate from one stage to the next, and the worker who
# carries it.
# The procs of this file are in the global namespace of the app: they are
# the callbacks of Tk and share the state of the drawing.

# ---- the path of a crate from one stage to the next: down to a lane (the
# belt, or the return belt for a rejected crate), along it, and up to the
# new place. The motion eases in and out.
proc fslidestart {key from to old new {who ""}} {
    # The path of a crate to its new stage. Along a lane (the belt, or the
    # return belt for a rejected crate), with the motion eased. When the
    # author takes the crate off its bench, or back onto it, the author
    # carries it: sA and sB are the part of the path in the hands.
    lassign $old ox oy
    lassign $new nx ny
    set r $::frow0
    foreach rr $::frows { if {$oy > [dict get $rr top] && $oy < [dict get $rr bot]} { set r $rr } }
    set u [dict get $r u]
    set lane [expr {[dict get $r by] - $::FCH}]
    if {$to eq "back" || $from eq "back"} { set lane [expr {[dict get $r ret] - $::FCH}] }
    set sA -1
    set sB -1
    set carrier [expr {$who in {W M} && [fstatus $who] eq "work" && [info exists ::fwk($who)] && [info exists ::fbenchx($who)]}]
    set half [expr {$::FCW / 2.0}]
    if {$carrier && $from eq "bench" && abs($oy - $ny) < 260} {
        lassign $::fbenchx($who) tb0 tb1 top
        set x0 [dict get $::fwk($who) x]
        set hy [expr {[dict get $::fwk($who) fy] - 40 * $u}]
        # The worker takes the crate where it is, and carries it to the end
        # of the bench; the walk stops short of another worker.
        # It faces the way of the carry, so it does not turn with the crate.
        set dropx [expr {$tb1 + 4}]
        set dd [expr {$dropx >= $ox ? 1 : -1}]
        set lock [expr {$ox + $half - $dd * 9 * $u}]
        set end [floor::model::keepClear $lock [expr {$dropx + $half - $dd * 9 * $u}] [fothers $who] [expr {22 * $u}]]
        set dropx [expr {$end - $half + $dd * 9 * $u}]
        set pts [list $ox $oy $ox $hy $dropx $hy $dropx $lane $nx $lane $nx $ny]
        set sA 0
        set sB [expr {abs($hy - $oy) + abs($dropx - $ox)}]
        set ::fcarry0($who) [list $x0 $lock $dd]
    } elseif {$carrier && $to eq "bench" && abs($oy - $ny) < 260} {
        set x0 [dict get $::fwk($who) x]
        set hy [expr {[dict get $::fwk($who) fy] - 40 * $u}]
        lassign [floor::model::grip [expr {$nx + $half}] $x0 $u] lock d
        set pts [list $ox $oy $nx $oy $nx $hy $nx $ny]
        set sA [expr {abs($nx - $ox)}]
        set sB [expr {$sA + abs($oy - $hy) + abs($hy - $ny)}]
        set ::fcarry0($who) [list $x0 $lock $d]
    } elseif {abs($oy - $ny) > 260} {
        set pts [list $ox $oy $ox [expr {$oy - 24}] $nx [expr {$ny - 24}] $nx $ny]
    } else {
        set pts [list $ox $oy $ox $lane $nx $lane]
        if {$to eq "shipped"} { lappend pts $nx [expr {min($ny, $lane) - 30}] }
        lappend pts $nx $ny
    }
    set len 0.0
    set prev [lrange $pts 0 1]
    foreach {a b} [lrange $pts 2 end] {
        set len [expr {$len + hypot($a - [lindex $prev 0], $b - [lindex $prev 1])}]
        set prev [list $a $b]
    }
    set n [expr {max(14, min(40, int($len / 12)))}]
    set ::fslide($key) [list $pts $len 0 $n $from $to [expr {$carrier ? $who : ""}] $sA $sB]
    # A crate of a worker that is off moves with no sound.
    if {$who eq "" || [fstatus $who] ne "off"} {
        set sx [fpan [lindex $pts 0]]
        switch -- $to { gate - ci { fsfx belt who $who x $sx } back { fsfx reject who $who x $sx } bench { fsfx belt who $who x $sx } }
    }
}
proc fcarrystep {tag key nx ny} {
    # The author walks to the crate before the carry, holds it in the
    # hands during the carry (its place follows the crate, so the crate
    # does not leave the hands), then goes back home. The part of the path
    # is the part of fslideat, so the two agree in each frame.
    lassign $::fslide($key) pts len k n from to who sA sB
    if {$who eq "" || ![info exists ::fwk($who)] || ![info exists ::fcarry0($who)]} return
    lassign $::fcarry0($who) x0 lock d
    set s [expr {[fease [expr {max(0, $k - 2) / double(max(1, $n - 2))}]] * $len}]
    set u [dict get $::fwk($who) u]
    set xprev [dict get $::fwk($who) x]
    if {$s < $sA || ($sA == 0 && $k < 2)} {
        # The walk to the grip: over the part before the carry, or over
        # the two frames of anticipation when the carry starts at once.
        set p [expr {$sA > 0 ? $s / $sA : $k / 2.0}]
        set x [floor::model::approach $x0 $lock $p]
        dict set ::fwk($who) x $x
        dict set ::fwk($who) d $d
        dict set ::fwk($who) walk [expr {abs($x - $xprev) > 0.2}]
        dict set ::fwk($who) stride [expr {[dict get $::fwk($who) stride] + abs($x - $xprev) / ($u * 2.4)}]
    } elseif {$s <= $sB} {
        if {![info exists ::fcarry($who)]} {
            set ::fcarry($who) 1
            $::FC raise wk$who
            $::FC raise $tag
            $::FC raise bub
            $::FC raise part
        }
        set x [expr {$nx + $::FCW / 2.0 - $d * 9 * $u}]
        dict set ::fwk($who) x $x
        dict set ::fwk($who) d $d
        dict set ::fwk($who) mode carry
        dict set ::fwk($who) walk [expr {abs($x - $xprev) > 0.2}]
        dict set ::fwk($who) stride [expr {[dict get $::fwk($who) stride] + abs($x - $xprev) / ($u * 2.4)}]
    } elseif {[info exists ::fcarry($who)]} {
        unset ::fcarry($who)
        unset ::fcarry0($who)
        dict set ::fwk($who) mode [fwmode $who]
        set ::fhoming($who) 1
    }
}
# The x of the other workers in the row of a worker.
proc fothers {who} {
    set out {}
    if {![info exists ::fwk($who)]} { return {} }
    set fy [dict get $::fwk($who) fy]
    foreach o [array names ::fwk] {
        if {$o eq $who || abs([dict get $::fwk($o) fy] - $fy) > 1} continue
        lappend out [dict get $::fwk($o) x]
    }
    return $out
}
proc floordrag {y} {
    # A drag on the canvas scrolls a tall floor (on a narrow screen).
    if {![info exists ::fdrag]} return
    lassign $::fdrag last moved
    set dy [expr {$y - $last}]
    if {!$moved && abs($dy) < 6} return
    $::FC yview scroll [expr {-$dy}] units
    set ::fdrag [list $y 1]
}
proc fslideat {key} {
    # Two frames of anticipation (the crate waits while the hands take it),
    # the eased path, and a settle of two frames when it lands.
    lassign $::fslide($key) pts len k n
    if {$k > $n} {
        lassign [lrange $pts end-1 end] ex ey
        return [list $ex [expr {$ey + ($k <= $n + 1 ? 2 : 0)}]]
    }
    set s [expr {[fease [expr {max(0, $k - 2) / double(max(1, $n - 2))}]] * $len}]
    set prev [lrange $pts 0 1]
    foreach {a b} [lrange $pts 2 end] {
        lassign $prev pa pb
        set seg [expr {hypot($a - $pa, $b - $pb)}]
        if {$s <= $seg && $seg > 0} { return [list [expr {$pa + ($a - $pa) * $s / $seg}] [expr {$pb + ($b - $pb) * $s / $seg}]] }
        set s [expr {$s - $seg}]
        set prev [list $a $b]
    }
    return [lrange $pts end-1 end]
}
