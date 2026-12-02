# SPDX-License-Identifier: MIT
#
# The hall of one row: the sky through the windows, the roof truss, the
# piers, the back wall, the lamps, and the signs.
# The procs of this file are in the global namespace of the app: they are
# the callbacks of Tk and share the state of the drawing.

proc fhall {c x0 x1 top sill fy bot u seed} {
    # The hall of one row: the sky and the town through the windows (from
    # top to sill), the roof truss, the piers, the back wall of the floor
    # with its details, and the floor.
    global P FI
    set R [expr {max(20, $sill - $top)}]
    # The sky in twenty bands (kept for the storm flash and the hover card).
    for {set k 0} {$k < 20} {incr k} {
        set col [fsky $k]
        set id [fr $c $x0 [expr {$top + $k * $R / 20.0}] $x1 [expr {$top + ($k + 1) * $R / 20.0 + 1}] $col [list skyband]]
        lappend ::fskyids $id $col
    }
    # The stars fade out from -12 to -4 degrees, and hide behind a cloudy sky.
    set e [fget [fget $::FLOOR sky] elev]
    set sa [expr {[string is double -strict $e] ? max(0.0, min(1.0, (-4 - $e) / 8.0)) : max(0.0, min(1.0, ($P(dark) - 1.1) * 1.4))}]
    set sa [expr {$sa * max(0.0, 1 - 1.6 * [dict get $::WX cloud])}]
    if {$sa > 0.05} {
        set col [fmix $P(sky0) #dcd6ff $sa]
        for {set k 0} {$k < 34} {incr k} {
            set x [expr {$x0 + ($k * 131 + $seed * 57) % int(max(1, $x1 - $x0))}]
            set y [expr {$top + 12 + ($k * 37 + $seed * 11) % int(max(1, $R * 0.5))}]
            fr $c $x $y [expr {$x + 2}] [expr {$y + 2}] $col
        }
    }
    if {![string is double -strict $e] && $seed == 1} {
        # Old data with no sky: the sun and the moon of the shift, as before.
        set p $P(dark)
        set sx [expr {$x0 + 0.16 * ($x1 - $x0)}]
        if {$p < 1.35} {
            set sy [expr {$top + 0.25 * $R + 0.45 * $R * min(1.0, $p)}]
            set col [fmix #fff2c8 $FI(flame) [expr {$p * 0.8}]]
            fglow $c $sx $sy [expr {0.2 * $R + 26}] $col [fsky [expr {int(min(19, 20 * ($sy - $top) / $R))}]] sun 10
            $c create oval [expr {$sx - 15}] [expr {$sy - 15}] [expr {$sx + 15}] [expr {$sy + 15}] -width 0 -fill $col
        } else {
            set mx [expr {$x0 + 0.46 * ($x1 - $x0)}]
            set my [expr {$top + 0.3 * $R}]
            fglow $c $mx $my [expr {0.12 * $R + 20}] #dcd6ff [fsky 4] moon 10
            $c create oval [expr {$mx - 11}] [expr {$my - 11}] [expr {$mx + 11}] [expr {$my + 11}] -width 0 -fill #eee8f8
            $c create oval [expr {$mx - 5}] [expr {$my - 13}] [expr {$mx + 15}] [expr {$my + 7}] -width 0 -fill [fsky 4]
        }
    }
    fskyfar $c $x0 $x1 $top $sill $R $seed
    set w [expr {$x1 - $x0}]
    # A few drops run down the panes on a rainy day.
    if {[dict get $::WX kind] in {rain storm}} {
        set dc [fmix [fsky 14] #e8ecf8 0.45]
        for {set k 0} {$k < 7} {incr k} {
            set dx [expr {$x0 + 30 + ($k * 197 + $seed * 61) % int(max(1, $w - 60))}]
            set dy [expr {$top + 30 + ($k * 53) % int(max(1, $R - 60))}]
            fr $c $dx $dy [expr {$dx + 2}] [expr {$dy + 5}] $dc [list wxdrop]
        }
        set ::fdroprange [list $top $sill]
    }
    set chord [expr {$top + max(14, min(26, 0.1 * $R))}]
    fr $c $x0 $top $x1 [expr {$top + 5}] $P(pier)
    set step [expr {max(28, 2 * ($chord - $top))}]
    set tcol [fmix $P(pier) [fsky 4] 0.25]
    for {set x $x0} {$x < $x1} {set x [expr {$x + $step}]} {
        $c create line $x [expr {$top + 4}] [expr {$x + $step / 2.0}] $chord [expr {$x + $step}] [expr {$top + 4}] -fill $tcol -width 2
    }
    fr $c $x0 $chord $x1 [expr {$chord + 6}] $P(pier)
    fr $c $x0 $chord $x1 [expr {$chord + 1}] [fmix $P(pier) $P(edge) 0.5]
    set n [expr {max(3, round($w / 170.0))}]
    set pw [expr {$w / double($n)}]
    fr $c $x0 [expr {($chord + $sill) / 2.0 - 1}] $x1 [expr {($chord + $sill) / 2.0 + 1}] $P(pier)
    for {set k 0} {$k <= $n} {incr k} {
        set x [expr {$x0 + $k * $pw}]
        fr $c [expr {$x - 6}] $chord [expr {$x + 6}] $sill $P(pier)
        fr $c [expr {$x - 6}] $chord [expr {$x - 4}] $sill [fmix $P(pier) $P(edge) 0.45]
        if {$k < $n} { fr $c [expr {$x + $pw / 2 - 1}] $chord [expr {$x + $pw / 2 + 1}] $sill $P(pier) }
    }
    # The back wall of the floor: the light of the day falls on it in shafts.
    fr $c $x0 [expr {$sill - 3}] $x1 [expr {$sill + 5}] [fmix $P(pier) $P(edge) 0.3]
    fr $c $x0 [expr {$sill - 3}] $x1 [expr {$sill - 2}] [fmix $P(pier) $P(edge) 0.8]
    if {[dict get $::WX kind] eq "snow"} { fr $c $x0 [expr {$sill - 5}] $x1 [expr {$sill - 2}] [fmix #f4f2fa $P(pier) 0.15] }
    fr $c $x0 [expr {$sill + 5}] $x1 $fy $P(wall)
    # The light of the sun through the windows: shafts away from the sun,
    # faint when the sun is low or the sky is grey.
    set e [fget [fget $::FLOOR sky] elev]
    set az [fget [fget $::FLOOR sky] az]
    if {[string is double -strict $e] && [string is double -strict $az]} {
        set a [expr {$e > 0 ? 0.09 * min(1.0, $e / 15.0) * (1 - 0.9 * [dict get $::WX cloud]) : 0}]
        set sdir [expr {$az < 180 ? 1 : -1}]
    } else {
        set a [expr {$P(dark) < 1.2 ? 0.09 * (1 - $P(dark) / 1.2) : 0}]
        set sdir 1
    }
    set shafts [expr {$a > 0.004}]
    if {$shafts} {
        set d [expr {$sdir * 0.4 * ($fy - $sill)}]
        set col [fmix $P(wall) $FI(paper) $a]
        for {set k 0} {$k < $n} {incr k} {
            set a0 [expr {$x0 + $k * $pw + 8}]
            set a1 [expr {$a0 + $pw - 16}]
            ftrap $c $a0 $a1 [expr {$sill + 5}] [expr {$a0 + $d}] [expr {$a1 + $d}] $fy 12 $col
        }
    }
    # A band of panels at the foot of the wall, with seams, and a pipe run under the sill.
    set wb [expr {$fy - 22 * $u}]
    fr $c $x0 $wb $x1 $fy $P(wall2)
    fr $c $x0 $wb $x1 [expr {$wb + 2}] [fmix $P(wall2) $P(edge) 0.4]
    for {set x [expr {$x0 + 40}]} {$x < $x1} {incr x 96} { fr $c $x [expr {$wb + 4}] [expr {$x + 1}] $fy [fmix $P(wall2) $P(shade) 0.35] }
    set py [expr {$sill + 12}]
    foreach dy {0 9} {
        set y [expr {$py + $dy}]
        fr $c $x0 $y $x1 [expr {$y + 5}] [fmix $P(mach2) $P(wall) 0.25]
        fr $c $x0 $y $x1 [expr {$y + 1}] [fmix $P(mach2) $FI(steel) 0.4]
    }
    for {set x [expr {$x0 + 60}]} {$x < $x1} {incr x 150} {
        fr $c [expr {$x - 2}] [expr {$py - 3}] [expr {$x + 3}] [expr {$py + 17}] $P(mach)
        fr $c [expr {$x - 2}] [expr {$py - 3}] [expr {$x - 1}] [expr {$py + 17}] [fmix $P(mach) $FI(steel) 0.4]
    }
    # The floor: a lit edge, tile seams, a painted lane, and marks of wear.
    fr $c $x0 $fy $x1 $bot $P(ground)
    fr $c $x0 $fy $x1 [expr {$fy + 3}] $P(edge)
    set seam [fmix $P(ground) $P(edge) 0.18]
    set prev [expr {$fy + 3}]
    foreach dy {14 32 56} k {0 1 2} {
        set y [expr {$fy + $dy}]
        if {$y >= $bot - 2} break
        fr $c $x0 $y $x1 [expr {$y + 1}] $seam
        for {set x [expr {$x0 + 30 + $k * 23}]} {$x < $x1} {incr x 70} { fr $c $x $prev [expr {$x + 1}] $y $seam }
        set prev [expr {$y + 1}]
    }
    set lane [fmix $P(ground) $FI(gold) 0.22]
    for {set x [expr {$x0 + 12}]} {$x < $x1 - 20} {incr x 36} { fr $c $x [expr {$fy + 7}] [expr {$x + 20}] [expr {$fy + 9}] $lane }
    if {$shafts} {
        set colf [fmix $P(ground) $FI(paper) [expr {$a * 0.7}]]
        for {set k 0} {$k < $n} {incr k} {
            set a0 [expr {$x0 + $k * $pw + 8 + $d}]
            set a1 [expr {$a0 + $pw - 16}]
            ftrap $c $a0 $a1 [expr {$fy + 3}] [expr {$a0 + 16 * $sdir}] [expr {$a1 + 16 * $sdir}] [expr {$fy + 20}] 4 $colf
        }
    }
    for {set x [expr {$x0 + 50 + $seed * 13}]} {$x < $x1} {incr x 190} {
        fr $c $x [expr {$fy + 22}] [expr {$x + 9}] [expr {$fy + 23}] [fmix $P(ground) $P(edge) 0.3]
        fr $c [expr {$x + 14}] [expr {$fy + 25}] [expr {$x + 18}] [expr {$fy + 26}] [fmix $P(ground) $P(edge) 0.24]
    }
    return [list $sill $chord $pw $n]
}
# A lamp that hangs from the truss. Lit lamps glow and light a pool on the floor.
proc flamp {c x sill y fy u key {level 1}} {
    # A lamp that hangs from the sill beam. A lit lamp has a soft glow, a
    # warm cone and a pool of light on the floor. level: 1 lit, below 1 a
    # low lamp of the quiet night, 0 dark. The lamps come on as the sun goes
    # down (P(lampk), eased from 1 to -3 degrees).
    global P FI
    $c create line $x [expr {$sill - 2}] $x [expr {$y - 5}] -fill $P(pier) -width 1
    set k $P(lampk)
    set lit [expr {$P(lit) && $level > 0}]
    # The glow stays on the wall under the sill, so it mixes into the wall.
    set base $P(wall)
    set gr [expr {min(38, $y - $sill - 4)}]
    if {$lit && $level < 1} {
        fglow $c $x [expr {$y + 4}] [expr {0.6 * $gr}] $FI(gold) $base lamp$key 10 [expr {$level * $k}]
    } elseif {$lit} {
        foreach j {0 1 2} f {0.035 0.06 0.085} {
            set top [expr {$y + 6}]
            set wt [expr {6 + 2 * $j}]
            set wb [expr {(46 + 16 * $u) * (1 - 0.28 * $j)}]
            ftrap $c [expr {$x - $wt}] [expr {$x + $wt}] $top [expr {$x - $wb}] [expr {$x + $wb}] $fy 14 [fmix $P(wall) $FI(gold) [expr {$f * $k}]]
        }
        fglow $c $x [expr {$y + 4}] $gr $FI(gold) $base lamp$key 10 $k
        lappend ::flamps [list lamp$key $base]
        set pw [expr {60 + 22 * $u}]
        foreach j {0 1 2 3} f {0.05 0.08 0.11 0.14} {
            set rx [expr {$pw * (1 - 0.2 * $j)}]
            fdisc $c $x [expr {$fy + 12.5 - 0.5 * $j}] $rx [expr {11.5 - 2.5 * $j}] [fmix $P(ground) $FI(gold) [expr {$f * $k}]] pool
        }
    }
    set s 9
    $c create polygon [expr {$x - 3}] [expr {$y - 5}] [expr {$x + 3}] [expr {$y - 5}] [expr {$x + $s}] [expr {$y + 2}] [expr {$x - $s}] [expr {$y + 2}] -width 0 -fill $P(mach)
    $c create polygon [expr {$x - 3}] [expr {$y - 5}] [expr {$x - 1}] [expr {$y - 5}] [expr {$x - $s + 3}] [expr {$y + 2}] [expr {$x - $s}] [expr {$y + 2}] -width 0 -fill [fmix $P(mach) $FI(steel) 0.4]
    set bulb [expr {$lit ? [fmix $FI(lampoff) $FI(gold) [expr {$k * ($level < 1 ? 0.6 : 1)}]] : $FI(lampoff)}]
    $c create oval [expr {$x - 3}] [expr {$y + 1}] [expr {$x + 3}] [expr {$y + 6}] -width 0 -fill $bulb
}
# A sign that hangs from the truss: a plate with the name of a station.
proc fsign {c x y text} {
    global P FI
    set id [$c create text [expr {$x + 8}] [expr {$y + 4}] -anchor nw -text $text -font FS -fill $FI(text)]
    lassign [$c bbox $id] a b cc d
    set pl [fpanelr $c $x $y [expr {$cc + 8}] [expr {$d + 4}] 2 $P(pier)]
    $c create line [expr {$x + 6}] [expr {$y - 10}] [expr {$x + 6}] $y -fill $P(pier)
    $c create line [expr {$cc + 2}] [expr {$y - 10}] [expr {$cc + 2}] $y -fill $P(pier)
    $c raise $id
    return [expr {$d + 4}]
}
