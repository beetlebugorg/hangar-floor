# SPDX-License-Identifier: MIT
#
# The base of the floor scene: the state of the motion, the inks, and
# the small shapes (a box, a glow of rectangle rows, a cone, a hill, a
# panel). Large polygons and ovals cost much in the renderer of ztk at
# each frame, so the soft shapes are rows of rectangles.
# The procs of this file are in the global namespace of the app: they are
# the callbacks of Tk and share the state of the drawing.

# ---- the floor: the work as a factory line, from left to right ----
# The floor is a scene in a flat, hand-made style: a sky
# in twenty bands behind the windows of the hall, flat shapes with a light
# from the upper left, and lamps whose glow is a stack of rings mixed into
# the color behind them. The palette mixes day, dusk, and night by the
# phase of the shift; the dark theme is the night shift. The stations
# stand on one floor line (two lines on a narrow canvas): the dock with
# the office above it, the two benches, the gate (the test press), the CI
# tunnel, and shipping by the hangar door, with the plane on the tarmac. A crate is a pull
# request. A drawing makes the items one time; the motion (10 frames a
# second, only while the tab shows) changes them with coords. Each string of ::FLOOR is plain text: the code only
# shows it, and never runs it or uses it as a name.
set ::fphase 0
set ::fticking 0
set ::fsp 14
set ::fsel ""
set ::fselkey ""
set ::finfo ""
if {![info exists ::fsound]} { set ::fsound 0 }
# The music (on or off) and the volume (1 to 4): the page gives the saved
# values before this script. ::fpfocus is the control of the sound panel
# with the keyboard focus (0 sound, 1 music, 2 volume), or -1.
if {![info exists ::fmusic] || ![string is boolean -strict $::fmusic]} { set ::fmusic 0 }
if {![info exists ::fvol] || $::fvol ni {1 2 3 4}} { set ::fvol 3 }
if {![info exists ::fstyle] || $::fstyle ni {smooth 16bit}} { set ::fstyle smooth }
set ::fpfocus -1
# The gates of the last drawing, the gate of the coordinator, and the crates of each gate.
set ::fgates {}
set ::fgatemain 0
set ::fgateids {}
set ::fplatetop ""
set ::fready 0
set ::fparts {}
set ::fci {}
set ::fqopen -1
set ::ftalkseen {}
set ::fx ""
set ::fair ""
set ::fplanestate ""
set ::fxq {}
set ::fxgap 0
set ::fxmanual 0
if {![info exists ::REDUCED] || ![string is boolean -strict $::REDUCED]} { set ::REDUCED 0 }
set ::fstampwant 0
array set ::fcrate {}
array set ::fpos {}
array set ::fstage {}
array set ::fslide {}
array set ::fcarry {}
array set ::fcarry0 {}
array set ::fhoming {}
set ::fquiet 0
set ::fcalm 0
set ::fu 1
array set ::fcix {}
array set ::fwk {}

# The inks: the same for each phase.
array set ::FI {text #f6ecd6 dim #a89cc4 gold #ffd27a flame #ff9a3c lampoff #4c4466 face #f2d2ac sil #1a1426
    wood #a0703c woodhi #d09a5a woodsh #74502c blue #4a86a8 bluehi #74aac8 bluesh #34627e
    red #b8463e redhi #e46c5c redsh #84302c green #5fb27a greenhi #a6e6b2 greensh #3f8058
    violet #8e66b8 violethi #b494d8 violetsh #66468a navy #2b3f74 navyhi #3e5a96 warm #e0885e warmsh #b4604a
    window #e8b86a box #c49a64 boxhi #e0c08a boxsh #94703e paper #f6ecd6 paperink #241b36 hair #3a2c52
    steel #8f86b0 steelhi #c8c0e0 brown #6a4a2a}

interp alias {} fmix {} floor::color::mix
interp alias {} fease {} floor::color::ease
# A filled rectangle with no border, on whole pixels.
proc fr {c x0 y0 x1 y1 fill {tags {}}} {
    $c create rectangle [expr {round($x0)}] [expr {round($y0)}] [expr {round($x1)}] [expr {round($y1)}] -width 0 -fill $fill -tags $tags
}
# A box with a light from the upper left: a lit top and left edge, a shaded right and bottom edge.
proc fbox {c x0 y0 x1 y1 base hi sh {tags {}} {e 2}} {
    set id [fr $c $x0 $y0 $x1 $y1 $base $tags]
    fr $c $x0 $y0 $x1 [expr {$y0 + $e}] $hi $tags
    fr $c $x0 $y0 [expr {$x0 + $e}] $y1 $hi $tags
    fr $c [expr {$x1 - $e - 1}] [expr {$y0 + $e}] $x1 $y1 $sh $tags
    fr $c [expr {$x0 + $e}] [expr {$y1 - $e}] $x1 $y1 $sh $tags
    return $id
}
# A soft contact shadow on the floor under an object from x0 to x1.
proc fshadow {c x0 x1 y {tags {}}} {
    $c create oval [expr {round($x0 - 3)}] [expr {round($y - 3)}] [expr {round($x1 + 5)}] [expr {round($y + 4)}] -width 0 -fill [fmix $::P(ground) $::P(shade) 0.7] -tags $tags
}
# A glow: six rings, each one mixed more toward the light.
proc fglow {c x y r col base tags {n 6} {m 1.0}} {
    # A glow: rings, each one mixed more toward the light.
    # With n = 10 the steps are small, so the glow is soft.
    for {set k 0} {$k < $n} {incr k} {
        set t [expr {$k / double($n - 1)}]
        set rr [expr {$r * (1 - 0.8 * $t)}]
        set f [expr {(0.015 + 0.55 * pow($t, 2.2)) * $m}]
        fdisc $c $x $y $rr $rr [fmix $base $col $f] [list glow $tags $tags-$k]
    }
    set ::fglown($tags) $n
}
proc fglowset {c tag col base m} {
    set n [expr {[info exists ::fglown($tag)] ? $::fglown($tag) : 6}]
    for {set k 0} {$k < $n} {incr k} {
        set t [expr {$k / double($n - 1)}]
        $c itemconfigure $tag-$k -fill [fmix $base $col [expr {(0.015 + 0.55 * pow($t, 2.2)) * $m}]]
    }
}
# A panel with cut corners: the frame of a bubble or a sign.
proc fpanel {x0 y0 x1 y1 {k 3}} {
    list [expr {$x0 + $k}] $y0 [expr {$x1 - $k}] $y0 $x1 [expr {$y0 + $k}] $x1 [expr {$y1 - $k}] [expr {$x1 - $k}] $y1 \
        [expr {$x0 + $k}] $y1 $x0 [expr {$y1 - $k}] $x0 [expr {$y0 + $k}]
}

# The renderer of ztk fills a polygon or an oval in a cost that grows with
# its area, at each frame, while a rectangle costs almost nothing. So the
# large soft shapes of the scene are rows of rectangles: a disc, a cone, a
# hill, a panel. The steps of the rows suit the hand of the scene.
# A disc of rows of height h at most (a glow ring, a pool of light).
proc fdisc {c x y rx ry fill tags} {
    set h [expr {max(2.0, min(8.0, $ry / 3.0))}]
    set n [expr {max(1, int(ceil(2.0 * $ry / $h)))}]
    set h [expr {2.0 * $ry / $n}]
    for {set i 0} {$i < $n} {incr i} {
        set ym [expr {-$ry + ($i + 0.5) * $h}]
        set w [expr {$rx * sqrt(max(0.0, 1 - ($ym * $ym) / double($ry * $ry)))}]
        if {$w < 0.5} continue
        fr $c [expr {$x - $w}] [expr {$y - $ry + $i * $h}] [expr {$x + $w}] [expr {$y - $ry + ($i + 1) * $h}] $fill $tags
    }
}
# A trapezoid from a top edge (xa0..xa1 at ya) to a bottom edge (xb0..xb1
# at yb), in n bands.
proc ftrap {c xa0 xa1 ya xb0 xb1 yb n fill {tags {}}} {
    for {set i 0} {$i < $n} {incr i} {
        set t [expr {($i + 0.5) / $n}]
        set a [expr {$xa0 + ($xb0 - $xa0) * $t}]
        set b [expr {$xa1 + ($xb1 - $xa1) * $t}]
        fr $c $a [expr {$ya + ($yb - $ya) * $i / double($n)}] $b [expr {$ya + ($yb - $ya) * ($i + 1) / double($n)}] $fill $tags
    }
}
# A hill from its points (x y ...) down to the sill: columns of 8 pixels.
proc fhillcols {c x0 x1 sill pts fill} {
    set i 0
    for {set x $x0} {$x < $x1} {set x [expr {$x + 8}]} {
        while {$i + 3 < [llength $pts] && [lindex $pts [expr {$i + 2}]] < $x + 4} { incr i 2 }
        lassign [lrange $pts $i [expr {$i + 3}]] ax ay bx by
        set y [expr {$bx eq "" || $bx == $ax ? $ay : $ay + ($by - $ay) * ($x + 4 - $ax) / double($bx - $ax)}]
        fr $c $x [expr {round($y)}] [expr {min($x1, $x + 8)}] $sill $fill
    }
}
# A panel with cut corners of k pixels: three rectangles.
proc fpanelr {c x0 y0 x1 y1 k fill {tags {}}} {
    set id [fr $c [expr {$x0 + $k}] $y0 [expr {$x1 - $k}] $y1 $fill $tags]
    fr $c $x0 [expr {$y0 + $k}] [expr {$x0 + $k}] [expr {$y1 - $k}] $fill $tags
    fr $c [expr {$x1 - $k}] [expr {$y0 + $k}] $x1 [expr {$y1 - $k}] $fill $tags
    return $id
}

# The phase of the shift as the dark of the scene: 0 day, 1 dusk, 2 night.
