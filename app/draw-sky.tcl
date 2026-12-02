# SPDX-License-Identifier: MIT
#
# The sky of the windows: the palette and the weather from the pure
# modules (app/sky.tcl, app/weather.tcl), and the sun, the moon, the
# clouds, the hills, and the town.
# The procs of this file are in the global namespace of the app: they are
# the callbacks of Tk and share the state of the drawing.

interp alias {} fdark {} floor::sky::dark
proc fpalette {p} {
    # The palette of the scene at the dark p, in the array ::P.
    array set ::P [floor::sky::palette $p [fget [fget $::FLOOR sky] elev]]
}
proc fsky {k} {
    # The color of band k (0 at the top) of the sky, with the weather.
    floor::sky::band $k $::P(dark) [expr {[info exists ::WX] ? $::WX : ""}]
}
# The hall of one row: the sky and the town through the windows, the roof
# truss, the piers, the wall with its pipes, and the floor.
proc fweather {f} {
    # The weather of the data, made safe, in ::WX.
    set ::WX [floor::weather::of $f $::P(dark)]
}
proc fskyfar {c x0 x1 top sill R seed} {
    # The far layer of a window band: the sun on its real arc or the moon
    # with its phase, the clouds, the hills and the town, and the rain or
    # the snow. All of it stays behind the frames of the windows.
    global P FI
    set w [expr {$x1 - $x0}]
    set sky [fget $::FLOOR sky]
    set e [fget $sky elev]
    set az [fget $sky az]
    set cl [dict get $::WX cloud]
    set day [dict get $::WX day]
    set kind [dict get $::WX kind]
    set yh [expr {$sill - 0.36 * $R}]
    set yt [expr {$top + 0.12 * $R}]
    if {$seed == 1 && [string is double -strict $e] && [string is double -strict $az]} {
        if {$e > -1} {
            # The sun: x from the azimuth (east at the left, south in the
            # middle, west at the right), y from the elevation over the hills.
            set sx [expr {$x0 + 0.04 * $w + 0.92 * $w * max(0.0, min(1.0, ($az - 60) / 240.0))}]
            set sy [expr {$yh - max(-0.5, $e) / 75.0 * ($yh - $yt)}]
            set col [fmix #fff4d0 $FI(flame) [expr {max(0.0, min(1.0, 1 - $e / 10.0))}]]
            set k [expr {int(max(0, min(19, 20 * ($sy - $top) / $R)))}]
            if {$cl < 0.8} {
                fglow $c $sx $sy [expr {0.2 * $R + 26}] $col [fsky $k] sun 10 [expr {1 - 0.6 * $cl}]
                $c create oval [expr {$sx - 15}] [expr {$sy - 15}] [expr {$sx + 15}] [expr {$sy + 15}] -width 0 -fill $col -tags sun
            } else {
                fglow $c $sx $sy [expr {0.25 * $R + 30}] $col [fsky $k] sun 10 0.35
            }
            set ::fsunat [list $sx $sy]
        } elseif {[fget $sky moon_up 1] && $e < -6} {
            # The moon, every night, with its phase: a light disk and a disk
            # of the sky over it, to the left as it grows, to the right as it wanes.
            set ph [fget $sky moon_phase 0.5]
            if {![string is double -strict $ph]} { set ph 0.5 }
            set mx [expr {$x0 + 0.62 * $w}]
            set my [expr {$top + 0.3 * $R}]
            set r 11
            set k [expr {int(max(0, min(19, 20 * ($my - $top) / $R)))}]
            set illum [expr {1 - abs(1 - 2 * $ph)}]
            if {$cl < 0.8} {
                fglow $c $mx $my [expr {0.12 * $R + 20}] #dcd6ff [fsky $k] moon 10 [expr {0.4 + 0.6 * $illum}]
                $c create oval [expr {$mx - $r}] [expr {$my - $r}] [expr {$mx + $r}] [expr {$my + $r}] -width 0 -fill #eee8f8 -tags sun
                set o [expr {($ph < 0.5 ? -1 : 1) * 2.0 * $r * $illum}]
                if {$illum < 0.97} {
                    $c create oval [expr {$mx - $r + $o}] [expr {$my - $r - 1}] [expr {$mx + $r + $o}] [expr {$my + $r + 1}] -width 0 -fill [fsky $k] -tags sun
                }
            } else {
                fglow $c $mx $my [expr {0.14 * $R + 22}] #dcd6ff [fsky $k] moon 10 0.3
            }
            set ::fsunat [list $mx $my]
        }
    }
    # The clouds: their count and size follow the cover; they drift with the wind.
    set n [expr {round($cl * 8)}]
    set ccol [fmix [fmix #3a3850 #f2eef6 $day] [fmix #2c2a3c #b4b0c2 $day] $cl]
    for {set k 0} {$k < $n} {incr k} {
        set cw [expr {60 + 110 * $cl + ($k * 37 + $seed * 13) % 50}]
        set cx [expr {$x0 + (($k * 0.618 + $seed * 0.31) - floor($k * 0.618 + $seed * 0.31)) * ($w + $cw) - $cw / 2}]
        set cy [expr {$top + 14 + (($k * 0.38 + 0.1) - floor($k * 0.38 + 0.1)) * 0.5 * $R}]
        set ch [expr {7 + 8 * $cl}]
        set tg [list wxcloud wxc$seed-$k]
        set shade [fmix $ccol [fsky 10] 0.35]
        fr $c [expr {$cx + 0.05 * $cw}] [expr {$cy + $ch - 2}] [expr {$cx + 0.95 * $cw}] [expr {$cy + $ch + 2}] $shade $tg
        fr $c $cx $cy [expr {$cx + $cw}] [expr {$cy + $ch}] $ccol $tg
        fr $c [expr {$cx + 0.18 * $cw}] [expr {$cy - 0.8 * $ch}] [expr {$cx + 0.62 * $cw}] $cy $ccol $tg
        fr $c [expr {$cx + 0.4 * $cw}] [expr {$cy - 1.4 * $ch}] [expr {$cx + 0.58 * $cw}] [expr {$cy - 0.8 * $ch}] $ccol $tg
    }
    # The hills and the town; fog pales them, and snow puts a white line on them.
    set fogc [fmix #3a3852 #d6d2de $day]
    set fogk [expr {$kind eq "fog" ? 0.55 : 0.0}]
    set hill [fmix $P(hill) $fogc $fogk]
    set hill2 [fmix $P(hill2) $fogc [expr {$fogk * 0.8}]]
    set pts {}
    for {set x $x0} {$x <= $x1 + 40} {incr x 40} { lappend pts $x [expr {$sill - 0.36 * $R + 0.07 * $R * sin(($x + $seed * 90) / 90.0)}] }
    fhillcols $c $x0 $x1 $sill $pts $hill
    if {$kind eq "snow"} { $c create line {*}$pts -fill [fmix #f4f2fa $hill 0.25] -width 2 }
    set pts {}
    for {set x $x0} {$x <= $x1 + 30} {incr x 30} { lappend pts $x [expr {$sill - 0.22 * $R + 0.05 * $R * sin(($x * 1.7 + $seed * 40) / 60.0)}] }
    fhillcols $c $x0 $x1 $sill $pts $hill2
    if {$kind eq "snow"} { $c create line {*}$pts -fill [fmix #f4f2fa $hill2 0.3] -width 2 }
    set lk $P(lampk)
    set wcol [fmix [fmix $hill2 $FI(window) 0.3] $FI(window) $lk]
    if {$kind eq "fog"} { set wcol [fmix $wcol $fogc 0.35] }
    for {set x [expr {$x0 + 14}]} {$x < $x1} {incr x 78} {
        set hw [expr {30 + ($x * 7 + $seed) % 22}]
        set rt [expr {$sill - 0.17 * $R - ($x * 3 + $seed * 5) % 14}]
        fr $c $x $rt [expr {$x + $hw}] $sill $hill2
        $c create polygon $x [expr {$rt + 1}] [expr {$x + $hw / 2}] [expr {$rt - 14}] [expr {$x + $hw}] [expr {$rt + 1}] -width 0 -fill $hill2
        if {$kind eq "fog" && $lk > 0.3} { fr $c [expr {$x + 6}] [expr {$rt + 6}] [expr {$x + 16}] [expr {$rt + 17}] [fmix $wcol $hill2 0.5] }
        fr $c [expr {$x + 8}] [expr {$rt + 8}] [expr {$x + 14}] [expr {$rt + 15}] $wcol
    }
    if {$seed == 1} { fairitems $c $x0 $x1 $top $sill $R }
    # Rain: thin slanted streaks; snow: slow flakes. floorstep moves them.
    if {$kind in {rain storm snow}} {
        set vx [dict get $::WX vx]
        if {$kind eq "snow"} {
            set colw [fmix #f4f2fa [fsky 12] 0.15]
            set gx 34
            set gy 30
            for {set y [expr {$top - $gy}]} {$y < $sill} {set y [expr {$y + $gy}]} {
                for {set x [expr {$x0 - $gx}]} {$x < $x1 + $gx} {set x [expr {$x + $gx}]} {
                    set j [expr {(int($x * 7 + $y * 3) % 17)}]
                    set s [expr {$j % 3 ? 2 : 3}]
                    fr $c [expr {$x + $j}] [expr {$y + $j}] [expr {$x + $j + $s}] [expr {$y + $j + $s}] $colw [list wxsnow wxprecip]
                }
            }
        } else {
            set colr [fmix [fsky 12] [fmix #9aa4c4 #e8ecf8 $day] 0.55]
            set gx 44
            set gy 40
            set sl [expr {max(-6, min(6, $vx * 0.25))}]
            for {set y [expr {$top - $gy}]} {$y < $sill} {set y [expr {$y + $gy}]} {
                for {set x [expr {$x0 - $gx}]} {$x < $x1 + $gx} {set x [expr {$x + $gx}]} {
                    set j [expr {(int($x * 5 + $y * 11) % 29)}]
                    $c create line [expr {$x + $j}] [expr {$y + $j}] [expr {$x + $j + $sl}] [expr {$y + $j + 12}] -fill $colr -width 1 -tags [list wxrain wxprecip]
                }
            }
        }
    }
}
