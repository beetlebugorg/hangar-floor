# SPDX-License-Identifier: MIT
#
# The air traffic of the windows: the items of a pass and their frames.
# The schedule and the paths are pure (app/traffic.tcl).
# The procs of this file are in the global namespace of the app: they are
# the callbacks of Tk and share the state of the drawing.

# ---- the air traffic of the windows: now and then a plane takes off,
# lands, or crosses high over the far airport. A pass moves from the time
# of each frame (fmotion), so it is smooth at the rate of the display. Each kind has its own shape
# (polygons for the body, the wing, the tail, and one more part), its size
# on the screen, and its frames for one pass. Big planes are far and slow,
# small ones nearer and quicker.
array set ::FAIRS [floor::traffic::shapes]
proc fairitems {c x0 x1 top sill R} {
    # The items of the air traffic for one window band, made one time for
    # each drawing and moved with coords. The far runway sits on the hills.
    global P FI
    set yr [expr {$sill - 0.27 * $R}]
    set ::fairband [list $x0 $x1 $top $sill $R $yr]
    set rc [fmix $P(hill2) $P(shade) 0.35]
    $c create line [expr {$x0 + 0.08 * ($x1 - $x0)}] $yr [expr {$x0 + 0.92 * ($x1 - $x0)}] $yr -fill $rc -width 2 -tags airrw
    if {$P(lampk) > 0.3} {
        for {set x [expr {$x0 + 0.08 * ($x1 - $x0)}]} {$x < $x0 + 0.92 * ($x1 - $x0)} {set x [expr {$x + 26}]} {
            fr $c $x [expr {$yr - 1}] [expr {$x + 2}] [expr {$yr + 1}] [fmix $FI(gold) $rc [expr {1 - $P(lampk)}]] airrw
        }
    }
    $c create line -20 -20 -21 -21 -fill $FI(paper) -width 2 -tags [list airx airc]
    foreach part {extra wing body tail} { $c create polygon -20 -20 -21 -20 -20 -21 -width 0 -fill $P(pier) -tags [list airx air$part] }
    foreach l {airll airn airtl airbc} { $c create oval -20 -20 -21 -21 -width 0 -fill $FI(paper) -tags [list airx $l] }
    fairrender
}
proc fairstart {type kind dir} {
    # A pass of one plane: takeoff, landing, cruise, or the hero (the plane
    # of the release, climbing away from the tarmac).
    if {![info exists ::fairband]} return
    lassign $::fairband x0 x1 top sill R yr
    set sp $::FAIRS($type)
    set n [dict get $sp n]
    if {$kind eq "hero"} { set n 120 }
    set yc [expr {$top + (0.1 + 0.12 * [frand]) * $R}]
    set ::fair [dict create type $type kind $kind dir $dir t 0 n $n yc $yc]
    fairrender
    # About one pass in three has a quiet sound of its kind; big planes are far.
    if {$kind ne "hero" && [frand] < 0.34} {
        set snd [expr {$type eq "heli" ? "heli" : ([dict get $sp jet] ? "jet" : "prop")}]
        fsfx air type $snd kind $kind dir $dir dur [format %.1f [expr {$n / 10.0}]] size [dict get $sp size]
    }
}
proc fairend {} {
    set ::fair ""
    if {[winfo exists $::FC]} { foreach t {airc airextra airwing airbody airtail airll airn airtl airbc} { fairhide $t } }
}
proc fairhide {t} {
    set c $::FC
    foreach id [$c find withtag $t] {
        if {[$c type $id] eq "polygon"} { $c coords $id -20 -20 -21 -20 -20 -21 } else { $c coords $id -20 -20 -21 -21 }
    }
}
proc fairpos {p} {
    # The place, the pitch, the scale, and the heading of the plane at p of its pass.
    floor::traffic::pos $::fair $::fairband $p
}
proc fairrender {} {
    # The plane at its frame: shapes turned by the pitch, colors by the light
    # and the weather, the lights at night, and a contrail by day.
    if {![info exists ::fair] || $::fair eq "" || ![info exists ::fairband]} return
    global P FI
    set c $::FC
    lassign $::fairband x0 x1 top sill R yr
    dict with ::fair {}
    set p [expr {$t / double($n)}]
    lassign [fairpos $p] x y pitch sc h
    set sp $::FAIRS($type)
    set s [expr {[dict get $sp size] / 100.0 * $sc}]
    set a [expr {-$pitch * 0.0174533}]
    set ca [expr {cos($a)}]
    set sa [expr {sin($a)}]
    set T [list apply {{x y s h ca sa pts} {
        set r {}
        foreach {px py} $pts {
            set px [expr {$h * $px}]
            set rx [expr {$px * $ca - $py * $sa * $h}]
            set ry [expr {$px * $sa * $h + $py * $ca}]
            lappend r [expr {$x + $rx * $s}] [expr {$y + $ry * $s}]
        }
        return $r
    }} $x $y $s $h $ca $sa]
    # The colors: a silhouette of the palette by day, dark at dusk, almost
    # nothing but its lights at night; fog and low cloud swallow it as it climbs.
    set k [expr {int(max(0, min(19, 20 * ($y - $top) / max(1.0, $R))))}]
    set bg [fsky $k]
    set vis 1.0
    if {[dict get $::WX cloud] > 0.8 || [dict get $::WX kind] eq "fog"} { set vis [expr {max(0.0, min(1.0, 1 - ($yr - $y) / (0.16 * $R)))}] }
    if {$p > 0.94 && $kind eq "landing"} { set vis [expr {$vis * (1 - ($p - 0.94) / 0.06)}] }
    set lk $P(lampk)
    set body [fmix $bg [fmix $P(pier) $P(hill) [expr {0.35 * (1 - min(1.0, $P(dark)))}]] [expr {$vis * (0.92 - 0.65 * $lk)}]]
    set dark [fmix $body $P(shade) 0.25]
    foreach part {body wing tail extra} col [list $body $dark $body $dark] {
        $c coords air$part {*}[{*}$T [dict get $sp $part]]
        $c itemconfigure air$part -fill $col
    }
    # The lights: the near wing tip, the tail, the beacon, and a landing light low down.
    set lights [expr {$lk > 0.2 && $vis > 0.2}]
    if {$lights} {
        lassign [{*}$T [dict get $sp tip]] tx ty
        $c coords airn [expr {$tx - 1.3}] [expr {$ty - 1.3}] [expr {$tx + 1.3}] [expr {$ty + 1.3}]
        $c itemconfigure airn -fill [expr {$h > 0 ? $FI(redhi) : $FI(greenhi)}]
        lassign [{*}$T [lrange [dict get $sp tail] 2 3]] lx ly
        $c coords airtl [expr {$lx - 1}] [expr {$ly - 1}] [expr {$lx + 1}] [expr {$ly + 1}]
        $c itemconfigure airtl -fill $FI(paper)
        lassign [{*}$T [list 0 [lindex [dict get $sp body] 3]]] bx by
        if {$::fphase % 10 < 2} { $c coords airbc [expr {$bx - 1.3}] [expr {$by - 1.3}] [expr {$bx + 1.3}] [expr {$by + 1.3}]; $c itemconfigure airbc -fill $FI(redhi) } else { fairhide airbc }
        if {$y > $yr - 0.12 * $R} {
            lassign [{*}$T [dict get $sp nose]] nx ny
            $c coords airll [expr {$nx - 2.4}] [expr {$ny - 2.4}] [expr {$nx + 2.4}] [expr {$ny + 2.4}]
            $c itemconfigure airll -fill [fmix $FI(paper) $bg 0.15]
        } else { fairhide airll }
    } else {
        foreach l {airn airtl airbc airll} { fairhide $l }
    }
    # A thin contrail behind a high jet by day.
    if {$kind eq "cruise" && [dict get $sp jet] && $lk < 0.3 && [dict get $::WX cloud] < 0.6} {
        lassign [{*}$T {-50 -2}] ex ey
        set len [expr {min(0.3 * ($x1 - $x0), $p * ($x1 - $x0 + 120))}]
        $c coords airc $ex $ey [expr {$ex - $h * $len}] $ey
        $c itemconfigure airc -fill [fmix $bg $FI(paper) 0.55]
    } else { fairhide airc }
}
proc fairstep {} {
    # One world frame of the air traffic: the pass in play, or the next one
    # after a pause of 40 to 120 seconds (longer in rain or snow, or when the
    # floor is quiet; none in a storm, with reduced motion, or while the plane
    # of the release departs).
    if {$::REDUCED || ![info exists ::fairband]} return
    if {$::fair ne ""} return
    if {[info exists ::fhero]} return
    set kind [dict get $::WX kind]
    if {$kind eq "storm"} return
    if {![info exists ::fairnext]} { set ::fairnext [expr {$::fphase + 200 + int([frand] * 400)}] }
    if {$::fphase < $::fairnext} return
    set wind [fget [fget $::FLOOR weather] wind_dir]
    set pick [floor::traffic::choose [list [frand] [frand] [frand] [frand] [frand]] $::WX $wind $::fquiet]
    set ::fairnext [expr {$::fphase + [dict get $pick gap]}]
    fairstart [dict get $pick type] [dict get $pick kind] [dict get $pick dir]
}
