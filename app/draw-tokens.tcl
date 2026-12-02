# SPDX-License-Identifier: MIT
#
# The token gauge of a seat, in the manner of the fuel gauge of a car: a
# half dial from E (left, an empty context window) to F (right, a full
# one), with bands of green, amber (from 60 percent), and red (from 85
# percent), and a needle at the part of the window that the session uses
# now. Under the dial a line gives the percent and the output tokens of
# the day. The numbers come from floor::model::tokens; a seat with no
# numbers has no gauge. The dial is lines and small rectangles only, as
# large polygons and ovals cost much in the renderer.
# The procs of this file are in the global namespace of the app: they are
# the callbacks of Tk and share the state of the drawing.

# The gauge of seat who of the floor f, with the left edge of its plate at
# x0 and the bottom of the plate at y1. The line of numbers is below the
# plate; with lines 2 the percent and the tokens are on two lines, for a
# narrow space. Returns the right edge of the plate, or x0 when the seat has no
# gauge.
proc fgauge {c f who x0 y1 u {lines 1}} {
    global FI P
    set t [floor::model::tokens $f $who]
    if {$t eq ""} { return $x0 }
    set frac [dict get $t frac]
    set r [expr {max(9.0, min(16.0, 4.6 * $u))}]
    set w [expr {2 * $r + 10}]
    set cx [expr {$x0 + $w / 2.0}]
    set cy [expr {$y1 - 5}]
    set y0 [expr {$cy - $r - 5}]
    set tags [list gauge$who station$who]
    fbox $c $x0 $y0 [expr {$x0 + $w}] $y1 $P(mach2) [fmix $P(mach2) $P(edge) 0.45] $P(shade) $tags 1
    fr $c [expr {$x0 + 3}] [expr {$y0 + 3}] [expr {$x0 + $w - 3}] [expr {$y1 - 3}] [fmix $FI(sil) $P(mach2) 0.25] $tags
    # The three bands: a line of short steps along the arc.
    set bw [expr {max(2, round(0.7 * $u))}]
    foreach {f0 f1 col} [list 0.0 0.6 $FI(green) 0.6 0.85 $FI(flame) 0.85 1.0 $FI(redhi)] {
        set pts {}
        for {set f $f0} {$f < $f1 + 0.001} {set f [expr {$f + 0.05}]} {
            set a [expr {3.14159265 * (1 - min($f, $f1))}]
            lappend pts [expr {$cx + ($r - 1) * cos($a)}] [expr {$cy - ($r - 1) * sin($a)}]
        }
        $c create line {*}$pts -fill [fmix $col $FI(sil) 0.25] -width $bw -tags $tags
    }
    # The needle and its hub, in the color of the level.
    set lev [dict get $t level]
    set ncol [expr {$lev eq "red" ? $FI(redhi) : ($lev eq "amber" ? $FI(gold) : $FI(paper))}]
    set a [expr {3.14159265 * (1 - $frac)}]
    $c create line $cx $cy [expr {$cx + ($r - 3) * cos($a)}] [expr {$cy - ($r - 3) * sin($a)}] -fill $ncol -width 2 -tags $tags
    fr $c [expr {$cx - 2}] [expr {$cy - 2}] [expr {$cx + 2}] [expr {$cy + 1}] $FI(steelhi) $tags
    # The line under the plate: the percent, and the output of the day.
    set text "[expr {round($frac * 100)}]%"
    if {[dict get $t out] ne ""} { append text [expr {$lines == 2 ? "\n" : " · "}][floor::model::short [dict get $t out]] }
    # A dark plate behind the numbers keeps them clear of a crate under them.
    set bh [expr {$lines == 2 ? 30 : 16}]
    set bwh [expr {$lines == 2 ? 20 : 4.3 * [string length $text] + 4}]
    fr $c [expr {$cx - $bwh}] [expr {$y1 + 1}] [expr {$cx + $bwh}] [expr {$y1 + 2 + $bh}] [fmix $P(mach2) $FI(sil) 0.5] $tags
    $c create text $cx [expr {$y1 + 2}] -anchor n -justify center -text $text -font FS -fill [expr {$lev eq "green" ? $FI(dim) : $ncol}] -tags $tags
    # The box of the gauge and its line, so the plates of the gates keep clear of it.
    set half [expr {max($w / 2.0, $lines == 2 ? 20 : 48)}]
    set ::fgaugebox($who) [list [expr {$cx - $half}] [expr {$cx + $half}] $y0 [expr {$y1 + 18 * $lines}]]
    return [expr {$x0 + $w}]
}
