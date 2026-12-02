# SPDX-License-Identifier: MIT
#
# The air traffic of the windows, as pure functions. Now and then a plane
# takes off, lands, or crosses high over the far airport; the plane of
# the release climbs away from the tarmac (the "hero" pass). Each kind has
# its shape (polygons for the body, the wing, the tail, and one more part),
# its size on the screen, and its count of steps for one pass: big planes
# are far and slow, small ones nearer and quicker. The caller gives the
# random numbers, so a seed gives the same traffic in each run.

namespace eval floor::traffic {
    namespace export shapes choose pos
    variable SHAPES {
    wide   {size 46 n 330 jet 1 body {-50 -3 -45 -9 36 -9 46 -6 50 -2 45 2 -44 2} wing {-8 -1 10 -1 -14 7 -20 7} tail {-50 -3 -50 -20 -42 -20 -30 -8} extra {-14 3 -2 3 -2 6 -14 6} tip {-17 7} nose {50 -2}}
    narrow {size 36 n 270 jet 1 body {-50 -2 -46 -6 38 -6 46 -4 50 -1 46 1 -44 1} wing {-6 -1 8 -1 -10 5 -15 5} tail {-50 -2 -50 -16 -44 -16 -34 -6} extra {-4 1 6 1 6 4 -4 4} tip {-13 5} nose {50 -1}}
    biz    {size 22 n 190 jet 1 body {-50 -2 -40 -7 30 -7 48 -3 50 0 44 2 -42 2} wing {0 0 12 0 -2 5 -6 5} tail {-50 -2 -48 -18 -38 -18 -36 -16 -44 -16 -38 -6} extra {-34 -9 -18 -9 -18 -5 -34 -5} tip {-4 5} nose {50 0}}
    twin   {size 26 n 210 jet 0 body {-50 -3 -40 -7 36 -7 48 -4 50 -1 44 2 -42 2} wing {-6 -2 10 -2 10 1 -6 1} tail {-50 -3 -48 -18 -42 -18 -34 -7} extra {12 -7 13 -7 13 3 12 3} tip {10 -1} nose {50 -1}}
    cargo  {size 32 n 250 jet 0 body {-50 -6 -44 -10 34 -10 46 -7 50 -2 44 3 -40 3 -46 -1} wing {-12 -12 18 -12 18 -9 -12 -9} tail {-50 -6 -52 -22 -44 -22 -34 -10} extra {4 -9 18 -9 18 -5 4 -5} tip {18 -10} nose {50 -2}}
    single {size 16 n 150 jet 0 body {-50 -2 -30 -6 20 -8 40 -6 50 -2 40 2 -40 1} wing {-10 -11 20 -11 20 -8 -10 -8} tail {-50 -2 -50 -14 -42 -14 -34 -4} extra {20 2 24 2 24 6 20 6} tip {20 -9} nose {50 -2}}
    heli   {size 15 n 230 jet 0 body {-10 -8 20 -10 34 -4 30 4 -6 4} wing {-40 -14 60 -14 60 -12 -40 -12} tail {-50 -6 -10 -4 -10 -1 -50 -4} extra {-8 7 30 7 30 8 -8 8} tip {30 -4} nose {34 -2}}
    biplane {size 16 n 210 jet 0 body {-50 -2 -30 -5 40 -5 50 -2 40 2 -40 1} wing {-4 -12 22 -12 22 -10 -4 -10} tail {-50 -2 -50 -12 -42 -12 -34 -4} extra {-2 2 24 2 24 4 -2 4} tip {22 -11} nose {50 -2}}
    }
}

# The shapes: a dict of each type -> {size n jet body wing tail extra tip nose}.
proc floor::traffic::shapes {} {
    variable SHAPES
    return $SHAPES
}

# The next pass from five random numbers from 0 to 1 (gap, mix, type,
# kind, and dir), the weather (a dict of floor::weather::of), the wind
# direction of the data ("" for none), and quiet (1 when all are off).
# The result: type, kind (takeoff landing cruise), dir (1 to the right),
# and gap (the steps of 0.1 s to the next pass: 40 to 120 s, two times in
# rain or snow, two and a half when quiet).
proc floor::traffic::choose {rand wx wind quiet} {
    lassign $rand rg r rt rk rd
    set kind [dict get $wx kind]
    set mul [expr {($kind in {rain snow} ? 2.0 : 1.0) * ($quiet ? 2.5 : 1.0)}]
    set gap [expr {int((400 + $rg * 800) * $mul)}]
    set types {wide narrow biz twin cargo single}
    set type [lindex $types [expr {min(5, int($rt * 6))}]]
    if {$r > 0.92} { set type heli } elseif {$r > 0.86} { set type biplane }
    set k [expr {$rk < 0.55 ? "takeoff" : ($rk < 0.8 ? "landing" : "cruise")}]
    if {$type in {heli biplane}} { set k cruise }
    if {$k eq "cruise" && ([dict get $wx cloud] > 0.8 || $kind eq "fog") && $type ne "heli"} { set k takeoff }
    # Into the wind: a wind from the west (the right) sends them to the right.
    set dir [expr {[string is double -strict $wind] ? ($wind >= 180 ? 1 : -1) : ($rd < 0.5 ? 1 : -1)}]
    dict create type $type kind $k dir $dir gap $gap
}

# The place, the pitch (degrees), the scale, and the heading of a plane at
# p (0 to 1) of its pass. pass: a dict of type kind dir yc; band: the
# window band {x0 x1 top sill R yr} (yr: the runway).
proc floor::traffic::pos {pass band p} {
    lassign $band x0 x1 top sill R yr
    set type [dict get $pass type]
    set kind [dict get $pass kind]
    set dir [dict get $pass dir]
    set w [expr {$x1 - $x0}]
    set xs [expr {$dir > 0 ? $x0 + 0.12 * $w : $x1 - 0.12 * $w}]
    set roll [expr {0.33 * $w}]
    set yx [expr {$top + 0.06 * $R}]
    switch -- $kind {
        takeoff - landing {
            set h $dir
            set q $p
            if {$kind eq "landing"} { set h [expr {-$dir}]; set q [expr {1 - $p}]; set xs [expr {$h > 0 ? $x0 + 0.12 * $w : $x1 - 0.12 * $w}] }
            if {$q < 0.4} {
                set x [expr {$xs + $h * $roll * pow($q / 0.4, 2)}]
                set y $yr
                set pitch [expr {$q > 0.32 ? 7 * ($q - 0.32) / 0.08 : 0}]
            } else {
                set k [expr {($q - 0.4) / 0.6}]
                set x [expr {$xs + $h * ($roll + $k * (0.75 * $w))}]
                set y [expr {$yr - ($yr - $yx) * pow($k, 1.4)}]
                set pitch 7
            }
            if {$kind eq "landing"} { set pitch [expr {$q < 0.4 ? 0 : 3}] }
            return [list $x $y $pitch 1.0 [expr {$kind eq "landing" ? -$dir : $dir}]]
        }
        cruise {
            set x [expr {$dir > 0 ? $x0 - 60 + $p * ($w + 120) : $x1 + 60 - $p * ($w + 120)}]
            set y [expr {$type eq "heli" ? $yr - 0.16 * $R : [dict get $pass yc]}]
            return [list $x $y 0 1.0 $dir]
        }
        hero {
            set xd [expr {$x0 + 0.68 * $w}]
            set x [expr {$xd + $p * (0.4 * $w)}]
            set y [expr {$yr - 0.05 * $R - ($yr - $yx) * pow($p, 1.2)}]
            return [list $x $y [expr {8 - 3 * $p}] [expr {1.1 - 0.75 * $p}] 1]
        }
    }
    return [list $x0 $yr 0 1.0 1]
}
