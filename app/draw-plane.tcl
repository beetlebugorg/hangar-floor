# SPDX-License-Identifier: MIT
#
# The cargo plane of the release on the tarmac, the windsock, and the
# departure.
# The procs of this file are in the global namespace of the app: they are
# the callbacks of Tk and share the state of the drawing.

proc fplane {c ox oy s state lit tags} {
    # The cargo plane of the release: a friendly twin-prop, side view, nose
    # to the right, with a high wing, a rear ramp toward the hangar, and its
    # lights. ox oy is the point under the wheels at the middle; s the scale.
    global FI P
    set P1 [list apply {{ox oy s pts} { set r {}; foreach {x y} $pts { lappend r [expr {$ox + $x * $s}] [expr {$oy + ($y - 6) * $s}] }; return $r }} $ox $oy $s]
    set body [fmix $FI(paper) $P(wall) [expr {0.12 + 0.28 * min(1.0, $P(dark))}]]
    set bodyhi [fmix $body $FI(paper) 0.5]
    set bodysh [fmix $body $P(shade) 0.3]
    set open [expr {$state in {idle building}}]
    set ink $FI(sil)
    # The gear and the wheels.
    foreach wx {-20 34} {
        $c create line {*}[{*}$P1 [list $wx -6 $wx 2]] -fill $FI(steel) -width [expr {max(1, round(1.5 * $s))}] -tags $tags
        $c create oval {*}[{*}$P1 [list [expr {$wx - 3.5}] -1 [expr {$wx + 3.5}] 6]] -width 0 -fill $ink -tags $tags
        $c create oval {*}[{*}$P1 [list [expr {$wx - 1.4}] 1.1 [expr {$wx + 1.4}] 3.9]] -width 0 -fill $FI(steel) -tags $tags
    }
    # The rear ramp: down to the apron when it loads, up when it flies.
    if {$open} {
        $c create polygon {*}[{*}$P1 {-42 -12 -36 -7 -50 6 -60 6}] -width 0 -fill $bodysh -tags $tags
        $c create polygon {*}[{*}$P1 {-41 -11 -38 -8 -51 5 -56 5}] -width 0 -fill [fmix $bodysh $P(shade) 0.4] -tags $tags
    }
    # The body, the fin, and the tailplane.
    $c create polygon {*}[{*}$P1 {-51 -28 -48 -46 -42 -46 -34 -22}] -width 0 -fill $body -tags $tags
    $c create polygon {*}[{*}$P1 {-50 -27 -48 -44 -46 -44 -46 -28}] -width 0 -fill $bodyhi -tags $tags
    $c create polygon {*}[{*}$P1 {-40 -6 40 -6 47 -9 50 -14 48 -19 42 -22 -30 -22 -44 -27 -52 -28 -52 -24 -43 -12}] -width 0 -fill $body -tags $tags
    $c create polygon {*}[{*}$P1 {-30 -22 42 -22 46 -20 -32 -20}] -width 0 -fill $bodyhi -tags $tags
    $c create polygon {*}[{*}$P1 {-40 -6 40 -6 44 -8 -41 -8}] -width 0 -fill $bodysh -tags $tags
    $c create polygon {*}[{*}$P1 {-57 -28 -40 -28 -40 -25 -55 -25}] -width 0 -fill $bodysh -tags $tags
    # A stripe in the color of the floor, the cockpit, and the windows.
    $c create polygon {*}[{*}$P1 {-40 -12 46 -12 47 -10 -40 -10}] -width 0 -fill $FI(warm) -tags $tags
    set glass [expr {$lit ? $FI(window) : [fmix [fsky 6] $FI(paper) 0.3]}]
    $c create polygon {*}[{*}$P1 {39 -19 45 -19 48 -15 39 -15}] -width 0 -fill $glass -tags $tags
    for {set wx -24} {$wx <= 30} {incr wx 8} {
        $c create rectangle {*}[{*}$P1 [list $wx -18 [expr {$wx + 3}] -15]] -width 0 -fill [expr {$lit ? [fmix $FI(window) $body 0.3] : [fmix $glass $body 0.3]}] -tags $tags
    }
    if {!$open} { $c create line {*}[{*}$P1 {-44 -22 -38 -8}] -fill $bodysh -width 1 -tags $tags }
    # The high wing, its strut, the engine, and the prop.
    $c create polygon {*}[{*}$P1 {-10 -25 24 -25 25 -22 -10 -22}] -width 0 -fill $bodysh -tags $tags
    $c create polygon {*}[{*}$P1 {-10 -25 24 -25 24 -24 -10 -24}] -width 0 -fill $bodyhi -tags $tags
    $c create line {*}[{*}$P1 {6 -22 11 -8}] -fill $bodysh -width [expr {max(1, round($s))}] -tags $tags
    $c create polygon {*}[{*}$P1 {6 -22 23 -22 26 -19 23 -16 6 -16}] -width 0 -fill [fmix $body $FI(steel) 0.4] -tags $tags
    $c create oval {*}[{*}$P1 {25.5 -28 27 -10}] -width 0 -fill [fmix $FI(steel) $P(wall) 0.5] -tags [concat $tags planeprop]
    $c create line {*}[{*}$P1 {26.2 -28 26.2 -10}] -fill $ink -width [expr {max(1, round(1.2 * $s))}] -tags [concat $tags planeblade]
    # The lights: red on the near wing tip, white on the tail, the beacon on top.
    if {$lit} {
        foreach {lx ly col tg} [list 24 -24 $FI(redhi) planenav -51 -28 $FI(paper) planenav 10 -26 $FI(redhi) planebeacon 50 -13 $FI(paper) planenav] {
            $c create oval {*}[{*}$P1 [list [expr {$lx - 1.2}] [expr {$ly - 1.2}] [expr {$lx + 1.2}] [expr {$ly + 1.2}]]] -width 0 -fill $col -tags [concat $tags $tg]
        }
    }
    return [{*}$P1 {-60 -46 50 6}]
}
proc fwindsock {c x fy h vx mph} {
    # A windsock on a pole: it points where the wind blows, and hangs limp
    # when the air is calm.
    global FI P
    fr $c [expr {$x - 1}] [expr {$fy - $h}] [expr {$x + 1}] $fy [fmix $FI(steel) $P(wall) 0.3]
    set dir [expr {$vx >= 0 ? 1 : -1}]
    set k [expr {max(0.0, min(1.0, $mph / 15.0))}]
    set a [expr {(1 - $k) * 1.3}]
    set len [expr {0.55 * $h}]
    set y0 [expr {$fy - $h + 2}]
    set prev [list $x $y0 6]
    for {set i 1} {$i <= 4} {incr i} {
        set d [expr {$len * $i / 4.0}]
        set px [expr {$x + $dir * $d * cos($a)}]
        set py [expr {$y0 + $d * sin($a)}]
        set w [expr {6 - $i}]
        lassign $prev qx qy qw
        set col [expr {$i % 2 ? $FI(flame) : $FI(paper)}]
        $c create polygon $qx [expr {$qy - $qw / 2.0}] $px [expr {$py - $w / 2.0}] $px [expr {$py + $w / 2.0}] $qx [expr {$qy + $qw / 2.0}] -width 0 -fill [fmix $col $P(wall) [expr {0.15 + 0.3 * min(1.0, $P(dark) / 2)}]] -tags windsock
        set prev [list $px $py $w]
    }
}

proc fplanespin {} {
    # The props spin (a blade that turns, a disc that shimmers) and the
    # beacon blinks slowly.
    set c $::FC
    if {![info exists ::fplaneat]} return
    lassign $::fplaneat ox oy s
    set ph $::fphase
    set w [expr {[lindex {1.6 0.6 1.6 0.2} [expr {$ph % 4}]] * $s}]
    foreach id [$c find withtag planeblade] {
        lassign [$c coords $id] x0 y0 x1 y1
        set cx [expr {($x0 + $x1) / 2.0}]
        $c coords $id [expr {$cx - $w}] $y0 [expr {$cx + $w}] $y1
    }
    set on [expr {$ph % 12 < 2}]
    foreach id [$c find withtag planebeacon] { $c itemconfigure $id -fill [expr {$on ? $::FI(redhi) : [fmix $::FI(redsh) $::P(wall) 0.4]}] }
}
proc fherostart {} {
    # The release is out: the plane closes its ramp, spins up, taxis out to
    # the right, and climbs away into the sky band. Only while the floor shows.
    if {$::REDUCED} return
    set ::fhero [dict create t 0 dx 0]
    if {$::fair ne ""} { fairend }
    fsfx truck x [expr {[info exists ::fplaneat] ? [fpan [lindex $::fplaneat 0]] : 0.8}]
}
proc fherostep {{adv 1.0}} {
    # The departure at the time of this frame: adv is the count of frames
    # of thirty a second since the last call (a float).
    if {![info exists ::fhero]} return
    set c $::FC
    dict set ::fhero t [expr {[dict get $::fhero t] + $adv}]
    set t [dict get $::fhero t]
    if {![info exists ::fplaneat]} { unset ::fhero; return }
    lassign $::fplaneat ox oy s
    set ph $::fphase
    # The props: faster and faster.
    set w [expr {[lindex {1.6 0.4 1.6 0.1} [expr {int($t) % 4}]] * $s}]
    foreach id [$c find withtag planeblade] {
        lassign [$c coords $id] x0 y0 x1 y1
        set cx [expr {($x0 + $x1) / 2.0}]
        $c coords $id [expr {$cx - $w}] $y0 [expr {$cx + $w}] $y1
    }
    # The taxi: a slow start (anticipation), then faster to the right.
    if {$t >= 12} {
        set W [winfo width $c]
        set dist [expr {$W - $ox + 70 * $s}]
        set q [expr {min(1.0, ($t - 12) / 40.0)}]
        set target [expr {$dist * $q * $q}]
        $c move plane [expr {$target - [dict get $::fhero dx]}] [expr {$t > 40 ? -0.6 * $s * $adv : 0}]
        dict set ::fhero dx $target
    }
    if {$t >= 44 && ![dict exists $::fhero air]} { dict set ::fhero air 1; fairstart cargo hero 1 }
    if {$t >= 54} {
        $c delete plane
        catch {unset ::fplaneat}
        unset ::fhero
    }
}
