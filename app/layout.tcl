# SPDX-License-Identifier: MIT
#
# The layout of the floor from the size of the canvas, as numbers only. A
# row is one street of the hall: the windows (top to sill), a band for the
# signs and the bubbles, the workers, and the floor (fy). The unit u comes
# from the width of a bench, so the people are as big as the room allows.
# Over the windows is the strip of the flip board. A wide canvas has one
# row with the five stations; a narrow one has three rows and scrolls.
# The gate takes more width for each gate after the first (up to 4), and
# the benches, the CI, and shipping give it that width.

namespace eval floor::layout {
    namespace export rows boardHeight
    variable HUD 46
    variable FOOT 66
}

# The height of the strip of the flip board: three rows wide, two narrow.
proc floor::layout::boardHeight {W} {
    expr {$W >= 760 ? 104 : 76}
}

# The layout of a canvas of W x H: a dict of hud (the top bar), board (the
# strip {y0 y1}), u (the unit), H (the height to draw, larger than the
# canvas when it scrolls), and rows: a list of dicts top fy bot kinds seed
# sill u bu by ret head edges, where edges is a dict of each station ->
# {x width}. ng: the count of gates, 1 to 4.
proc floor::layout::rows {W H {ng 1}} {
    variable HUD
    variable FOOT
    set bandh [expr {$W >= 1200 ? 132 : 158}]
    set bh [boardHeight $W]
    set ng [expr {[string is integer -strict $ng] ? max(1, min(4, $ng)) : 1}]
    set e [expr {$ng - 1}]
    if {$W >= 760} {
        set hw [expr {$W * 0.15}]
        set fy [expr {$H - $FOOT - 60}]
        set u [expr {max(1.3, min(3.4, ($hw - 12) / 60.0, ($fy - $HUD - $bh - $bandh - 90) / 63.0))}]
        set rows [list [dict create top [expr {$HUD + $bh}] fy $fy bot $H kinds [list dock .09 bench [expr {.3 - .03 * $e}] gate [expr {.16 + .07 * $e}] ci [expr {.19 - .02 * $e}] ship [expr {.26 - .02 * $e}]] seed 1 sill [expr {$fy - 63 * $u - $bandh}]]]
    } else {
        set hw [expr {$W * 0.35}]
        set u [expr {max(1.2, min(2.6, ($hw - 12) / 60.0))}]
        set y [expr {$HUD + $bh}]
        set rows {}
        set gk [expr {$ng > 1 ? {gate .72 ci .28} : {gate .55 ci .45}}]
        foreach {kinds seed below} [list {dock .3 bench .7} 1 60 $gk 2 30 {ship 1.0} 3 [expr {$FOOT + 30}]] {
            set win [expr {$seed == 1 ? 96 : 70}]
            set sill [expr {$y + $win}]
            set fyr [expr {$seed == 3 ? $sill + 40 + round(42 * $u) : $sill + $bandh + round(63 * $u)}]
            set bot [expr {$fyr + $below}]
            lappend rows [dict create top $y fy $fyr bot $bot kinds $kinds seed $seed sill $sill]
            set y [expr {$bot + 6}]
        }
        set H [expr {$y - 6}]
    }
    set out {}
    foreach r $rows {
        set fyr [dict get $r fy]
        set bu [expr {min($u, 2.2)}]
        dict set r u $u
        dict set r bu $bu
        dict set r by [expr {$fyr - 15 * $bu}]
        dict set r ret [expr {$fyr + 32}]
        dict set r head [expr {$fyr - 63 * $u}]
        set x 0
        set edges {}
        foreach {kind frac} [dict get $r kinds] {
            set w [expr {$W * $frac}]
            dict set edges $kind [list $x $w]
            set x [expr {$x + $w}]
        }
        dict set r edges $edges
        lappend out $r
    }
    dict create hud $HUD foot $FOOT board [list $HUD [expr {$HUD + $bh}]] u $u H $H rows $out
}
