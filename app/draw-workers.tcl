# SPDX-License-Identifier: MIT
#
# The three workers: their figures, their poses at each frame, their
# bubbles, and the note card of a seat that is off.
# The procs of this file are in the global namespace of the app: they are
# the callbacks of Tk and share the state of the drawing.

# ---- the three workers. Each one is a set of items that fpose moves.
# Windows: blue overalls and a flat cap. macOS: a violet sweater and a
# knit cap. Linux, the coordinator: a green vest with gold stripes and a
# hard hat.
proc fwcolors {who} {
    global FI
    switch -- $who {
        W { return [list $FI(blue) $FI(bluesh) $FI(bluehi) $FI(navy)] }
        M { return [list $FI(violet) $FI(violetsh) $FI(violethi) $FI(hair)] }
        default { return [list $FI(green) $FI(greensh) $FI(greenhi) $FI(navy)] }
    }
}
proc fworker {c who x fy u d} {
    # A worker: a set of items that fpose moves. Windows has blue overalls
    # and a flat cap; macOS a violet sweater and a knit cap; Linux, the
    # coordinator, a green vest with gold stripes and a hard hat.
    global FI P
    lassign [fwcolors $who] c1 csh chi leg
    set t wk$who
    set parts {shadow legb legf shoeb shoef armb handb torso tshade thi d1 d2 belt buckle neck head ear hair eye brow cheek mouth hat1 hat2 hat3 armf handf prop1 prop2}
    foreach part $parts {
        set tg [list $t $t-$part]
        switch -- $part {
            shadow { $c create oval 0 0 1 1 -width 0 -fill [fmix $P(ground) $P(shade) 0.7] -tags $tg }
            legb { fr $c 0 0 1 1 [fmix $leg $FI(sil) 0.3] $tg }
            legf { fr $c 0 0 1 1 $leg $tg }
            shoeb - shoef { fr $c 0 0 1 1 $FI(sil) $tg }
            armb { $c create line 0 0 1 1 -fill [fmix $csh $FI(sil) 0.3] -width [expr {max(3, round(4 * $u))}] -capstyle round -tags $tg }
            armf { $c create line 0 0 1 1 -fill $c1 -width [expr {max(3, round(4 * $u))}] -capstyle round -tags $tg }
            handb { fr $c 0 0 1 1 [fmix $FI(face) $FI(warmsh) 0.3] $tg }
            handf { fr $c 0 0 1 1 $FI(face) $tg }
            torso { fr $c 0 0 1 1 $c1 $tg }
            tshade { fr $c 0 0 1 1 $csh $tg }
            thi { fr $c 0 0 1 1 $chi $tg }
            d1 - d2 { fr $c 0 0 1 1 [expr {$who eq "L" ? $FI(gold) : $chi}] $tg }
            belt { fr $c 0 0 1 1 $FI(sil) $tg }
            buckle { fr $c 0 0 1 1 $FI(steelhi) $tg }
            neck - ear { fr $c 0 0 1 1 [fmix $FI(face) $FI(warmsh) 0.35] $tg }
            head { fr $c 0 0 1 1 $FI(face) $tg }
            hair { fr $c 0 0 1 1 [expr {$who eq "W" ? $FI(brown) : $FI(hair)}] $tg }
            eye { fr $c 0 0 1 1 $FI(sil) $tg }
            brow { fr $c 0 0 1 1 [expr {$who eq "W" ? $FI(brown) : $FI(hair)}] $tg }
            cheek { fr $c 0 0 1 1 [fmix $FI(face) $FI(warm) 0.45] $tg }
            mouth { fr $c 0 0 1 1 [fmix $FI(face) $FI(redsh) 0.6] $tg }
            hat1 { fr $c 0 0 1 1 [switch -- $who { W { set FI(navy) } M { set FI(warm) } default { set FI(gold) } }] $tg }
            hat2 { fr $c 0 0 1 1 [switch -- $who { W { set FI(navyhi) } M { set FI(warmsh) } default { set FI(window) } }] $tg }
            hat3 { fr $c 0 0 1 1 [switch -- $who { W { set FI(navy) } M { set FI(gold) } default { set FI(paper) } }] $tg }
            prop1 { $c create line 0 0 1 1 -fill [expr {$who eq "M" ? $FI(sil) : $FI(steel)}] -width [expr {max(2, round(2 * $u))}] -tags $tg }
            prop2 { fr $c 0 0 1 1 [expr {$who eq "M" ? $FI(greenhi) : $FI(steelhi)}] $tg }
        }
    }
    $c bind $t <Button-1> [list floorworker $who]
    set ::fwk($who) [dict create x $x home $x fy $fy u $u d $d d0 $d mode idle hx 0 hy 0 nod 0 walk 0 stride 0 sig ""]
}
# Moves the items of a worker to the pose of this frame.
proc fpose {who} {
    # Moves the items of a worker to the pose of this frame. A pose that did
    # not change since the last frame costs nothing.
    if {![info exists ::fwk($who)]} return
    set c $::FC
    set w $::fwk($who)
    dict with w {}
    set ph $::fphase
    set seed [string first $who WML]
    # The breath and the blink of the idle state; reduced motion stops them.
    set b [expr {!$::REDUCED && sin($ph * 0.16 + $seed * 2.1) > 0.35 ? -1 : 0}]
    set hb [expr {$b + ($nod > 0 ? 1 : 0) - ([info exists look] && $look ? 1 : 0)}]
    # The swing of the legs follows the distance of the walk (stride), not
    # the clock, so a planted foot moves back as fast as the body moves on:
    # the feet do not slide.
    set sw [expr {$walk ? round(2.4 * sin($stride) * 2) / 2.0 : 0}]
    set blink [expr {!$::REDUCED && ($ph + $seed * 13) % 43 < 2}]
    set talking [expr {$mode eq "talk" && $ph % 4 < 2}]
    # The hands, in local units (x to the front, y up from the feet).
    switch -- $mode {
        work {
            if {$who eq "W"} { set f [list 10 [expr {-27 - round(5 * abs(sin($ph * 0.42)))}]]; set k {6 -24} } \
            elseif {$who eq "M"} { set f [list 9 [expr {-29 + $b + round(sin($ph * 0.9))}]]; set k {7 -27} } \
            else { set f [list 4 [expr {-21 + $b}]]; set k {-4 -21} }
        }
        talk { set f [list 10 [expr {-39 + round(2.5 * sin($ph * 0.35))}]]; set k {-3 -22} }
        listen { set f [list 7 [expr {-30 + round(sin($ph * 0.3))}]]; set k {-3 -22} }
        give - take { set f {14 -33}; set k {-3 -22} }
        carry { set f {9 -33}; set k {7 -33} }
        qa {
            set q [expr {($ph + $seed * 11) % 40}]
            set f [list [expr {8 + ($q < 6 ? round(sin($q * 1.0) * 1.5) : 0)}] [expr {-33 + ($q < 6 ? 1 : 0)}]]
            set k {5 -30}
        }
        push { set f {13 -27}; set k {11 -27} }
        lever { set f {0 0}; set k {-4 -21} }
        default { set f [list 4 [expr {-20 + $b}]]; set k [list -4 [expr {-20 + $b}]] }
    }
    set s [list $x $d $b $hb $sw $blink $talking $mode $f $k $hx $hy]
    if {$s eq $sig} return
    dict set ::fwk($who) sig $s
    set t wk$who
    set L [list apply {{x fy u d x0 y0 x1 y1} {
        set a [expr {$x + $d * $x0 * $u}]
        set b [expr {$x + $d * $x1 * $u}]
        list [expr {round(min($a, $b))}] [expr {round($fy + $y0 * $u)}] [expr {round(max($a, $b))}] [expr {round($fy + $y1 * $u)}]
    }} $x $fy $u $d]
    set P [list apply {{x fy u d lx ly} { list [expr {$x + $d * $lx * $u}] [expr {$fy + $ly * $u}] }} $x $fy $u $d]
    $c coords $t-shadow {*}[{*}$L -12 -1.5 12 2]
    $c coords $t-legb {*}[{*}$L [expr {-5 + $sw}] -18 [expr {-0.5 + $sw}] -3]
    $c coords $t-legf {*}[{*}$L [expr {0.5 - $sw}] -18 [expr {5 - $sw}] -3]
    $c coords $t-shoeb {*}[{*}$L [expr {-6 + $sw}] -3 [expr {1 + $sw}] 0]
    $c coords $t-shoef {*}[{*}$L [expr {-0.5 - $sw}] -3 [expr {7 - $sw}] 0]
    lassign [{*}$P 0 [expr {-37 + $b}]] sx sy
    lassign [{*}$P {*}$k] bx by
    if {$mode eq "carry" || $mode eq "push"} { set sxb [expr {$sx - $d * 2 * $u}] } else { set sxb [expr {$sx - $d * 3 * $u}] }
    $c coords $t-armb $sxb $sy $bx $by
    set hs [expr {1.7 * $u}]
    $c coords $t-handb [expr {round($bx - $hs)}] [expr {round($by - $hs)}] [expr {round($bx + $hs)}] [expr {round($by + $hs)}]
    lassign [{*}$L -8 [expr {-41 + $b}] 8 -16] a0 a1 a2 a3
    $c coords $t-torso $a0 $a1 $a2 $a3
    $c coords $t-tshade [expr {$a2 - round(4 * $u)}] $a1 $a2 $a3
    $c coords $t-thi $a0 $a1 [expr {$a0 + round(1.5 * $u)}] $a3
    $c coords $t-belt {*}[{*}$L -8 -19 8 -16]
    $c coords $t-buckle {*}[{*}$L 1 -19 4 -16]
    switch -- $who {
        W { $c coords $t-d1 {*}[{*}$L -5 [expr {-41 + $b}] -3 -28]; $c coords $t-d2 {*}[{*}$L 3 [expr {-41 + $b}] 5 -28] }
        M { $c coords $t-d1 {*}[{*}$L -8 [expr {-41 + $b}] 8 [expr {-38 + $b}]]; $c coords $t-d2 {*}[{*}$L -3 -31 3 -30] }
        default { $c coords $t-d1 {*}[{*}$L -8 -32 8 -29]; $c coords $t-d2 {*}[{*}$L -8 -25 8 -23] }
    }
    $c coords $t-neck {*}[{*}$L -2 [expr {-43 + $hb}] 2 [expr {-41 + $b}]]
    $c coords $t-head {*}[{*}$L -6 [expr {-55 + $hb}] 6 [expr {-42 + $hb}]]
    $c coords $t-ear {*}[{*}$L -2.5 [expr {-50 + $hb}] -0.5 [expr {-47 + $hb}]]
    $c coords $t-eye {*}[{*}$L 2.5 [expr {($blink ? -49 : -50) + $hb}] 4 [expr {-48 + $hb}]]
    $c coords $t-brow {*}[{*}$L 2 [expr {-52 + $hb}] 5 [expr {-51.2 + $hb}]]
    $c coords $t-cheek {*}[{*}$L 1 [expr {-47 + $hb}] 3.5 [expr {-46 + $hb}]]
    $c coords $t-mouth {*}[{*}$L 3 [expr {($talking ? -46.5 : -45.5) + $hb}] 5.5 [expr {-44.6 + $hb}]]
    switch -- $who {
        W {
            $c coords $t-hair {*}[{*}$L -7 [expr {-53 + $hb}] -3 [expr {-46 + $hb}]]
            $c coords $t-hat1 {*}[{*}$L -7 [expr {-58 + $hb}] 6 [expr {-52 + $hb}]]
            $c coords $t-hat2 {*}[{*}$L -6 [expr {-58 + $hb}] -2 [expr {-57 + $hb}]]
            $c coords $t-hat3 {*}[{*}$L 4 [expr {-54 + $hb}] 11 [expr {-52 + $hb}]]
        }
        M {
            $c coords $t-hair {*}[{*}$L -7 [expr {-53 + $hb}] -3 [expr {-42 + $hb}]]
            $c coords $t-hat1 {*}[{*}$L -7 [expr {-60 + $hb}] 7 [expr {-52 + $hb}]]
            $c coords $t-hat2 {*}[{*}$L -7 [expr {-54 + $hb}] 7 [expr {-52 + $hb}]]
            $c coords $t-hat3 {*}[{*}$L -2 [expr {-63 + $hb}] 2 [expr {-60 + $hb}]]
        }
        default {
            $c coords $t-hair {*}[{*}$L -6 [expr {-53 + $hb}] -4 [expr {-49 + $hb}]]
            $c coords $t-hat1 {*}[{*}$L -6.5 [expr {-60 + $hb}] 6.5 [expr {-53 + $hb}]]
            $c coords $t-hat2 {*}[{*}$L -9 [expr {-54 + $hb}] 9 [expr {-52 + $hb}]]
            $c coords $t-hat3 {*}[{*}$L -5 [expr {-59 + $hb}] -1 [expr {-58 + $hb}]]
        }
    }
    if {$mode eq "lever"} {
        set fx $hx
        set fyy $hy
    } else {
        lassign [{*}$P {*}$f] fx fyy
    }
    $c coords $t-armf [expr {$sx + $d * $u}] $sy $fx $fyy
    $c coords $t-handf [expr {round($fx - $hs)}] [expr {round($fyy - $hs)}] [expr {round($fx + $hs)}] [expr {round($fyy + $hs)}]
    dict set ::fwk($who) handx $fx
    dict set ::fwk($who) handy $fyy
    if {$mode eq "qa"} {
        # The clipboard in the back hand, the pen in the front hand.
        lassign [{*}$P {*}$k] kx ky
        set cx0 [expr {min($kx, $kx + $d * 7 * $u)}]
        set cx1 [expr {max($kx, $kx + $d * 7 * $u)}]
        $c coords $t-prop2 [expr {round($cx0)}] [expr {round($ky - 8 * $u)}] [expr {round($cx1)}] [expr {round($ky + 1 * $u)}]
        $c coords $t-prop1 $fx $fyy [expr {$fx + $d * 1.5 * $u}] [expr {$fyy - 3 * $u}]
    } elseif {$who eq "W" && $mode in {work idle}} {
        $c coords $t-prop1 $fx $fyy [expr {$fx + $d * 3 * $u}] [expr {$fyy - 9 * $u}]
        $c coords $t-prop2 [expr {round($fx + $d * 3 * $u - 2 * $u)}] [expr {round($fyy - 12 * $u)}] [expr {round($fx + $d * 3 * $u + 2 * $u)}] [expr {round($fyy - 9 * $u)}]
    } elseif {$who eq "M" && $mode in {work idle}} {
        set ax [expr {$fx + $d * $u}]
        set bx2 [expr {$fx + $d * 8 * $u}]
        $c coords $t-prop1 $ax [expr {$fyy - 3 * $u}] $bx2 [expr {$fyy - 5 * $u}]
        $c coords $t-prop2 [expr {round(min($ax, $bx2))}] [expr {round($fyy - 9 * $u)}] [expr {round(max($ax, $bx2))}] [expr {round($fyy - 6 * $u)}]
    } else {
        # A prop out of use folds into the hand, so the box of the worker stays true.
        $c coords $t-prop1 $fx $fyy $fx $fyy
        $c coords $t-prop2 [expr {round($fx)}] [expr {round($fyy)}] [expr {round($fx)}] [expr {round($fyy)}]
    }
}
proc fstatus {who} {
    # The status of a seat: work (at its station), qa (the QA pass at the
    # shipping bay), or off (stopped for the day).
    floor::model::status $::FLOOR $who
}
proc freach {who} { expr {[info exists ::fwk($who)] || [info exists ::fspot($who)]} }
proc fat {who} {
    # Where a message reaches a worker: the body, or the note card at its station.
    if {[info exists ::fwk($who)]} {
        set u [dict get $::fwk($who) u]
        return [list [dict get $::fwk($who) x] [expr {[dict get $::fwk($who) fy] - 34 * $u}]]
    }
    if {[info exists ::fspot($who)]} { return $::fspot($who) }
    return {0 0}
}
proc fu {who} { expr {[info exists ::fwk($who)] ? [dict get $::fwk($who) u] : $::fu} }
# The note card of a worker that is off, pinned where its bubble would be:
# a paper with a pin and a folded corner. Its text is the item in work of
# the session, or "off".
proc fnote {c who x0 x1 bottom minTop} {
    global FI P
    set text [fnow $who]
    if {$text eq ""} { set text "off" }
    set tags [list note note$who]
    set w [expr {min($x1 - $x0, 220)}]
    set pad 9
    set h1 [$c create text [expr {$x0 + $pad}] 0 -anchor nw -width [expr {$w - 2 * $pad}] -text "[fwho $who]  ·  stopped for the day" -font FS -fill [fmix $FI(paperink) $FI(paper) 0.45] -tags $tags]
    set h2 [$c create text [expr {$x0 + $pad}] 0 -anchor nw -width [expr {$w - 2 * $pad}] -text [fshort $text 60] -font FS -fill $FI(paperink) -tags $tags]
    lassign [$c bbox $h1] a b cc d
    set th1 [expr {$d - $b}]
    lassign [$c bbox $h2] a b cc d
    set th2 [expr {$d - $b}]
    set top [expr {max($minTop, $bottom - $th1 - $th2 - 2 * $pad - 6)}]
    set bottom [expr {$top + $th1 + $th2 + 2 * $pad + 6}]
    set x1 [expr {$x0 + $w}]
    set paper [fmix $FI(paper) $FI(boxhi) 0.25]
    fpanelr $c [expr {$x0 + 3}] [expr {$top + 4}] [expr {$x1 + 3}] [expr {$bottom + 4}] 1 [fmix $P(shade) $P(wall) 0.4] $tags
    fr $c $x0 $top [expr {$x1 - 12}] $bottom $paper $tags
    fr $c [expr {$x1 - 12}] [expr {$top + 12}] $x1 $bottom $paper $tags
    $c create polygon $x0 $top [expr {$x1 - 12}] $top $x1 [expr {$top + 12}] $x1 $bottom $x0 $bottom -fill "" -outline [fmix $paper $FI(paperink) 0.3] -width 1 -tags $tags
    $c create polygon [expr {$x1 - 12}] $top $x1 [expr {$top + 12}] [expr {$x1 - 12}] [expr {$top + 12}] -width 0 -fill [fmix $paper $FI(paperink) 0.18] -tags $tags
    set mx [expr {($x0 + $x1) / 2.0}]
    $c create oval [expr {$mx - 4}] [expr {$top - 3}] [expr {$mx + 4}] [expr {$top + 5}] -width 0 -fill $FI(red) -tags $tags
    $c create oval [expr {$mx - 2}] [expr {$top - 2}] [expr {$mx}] [expr {$top}] -width 0 -fill $FI(redhi) -tags $tags
    $c raise $h1
    $c raise $h2
    $c move $h1 0 [expr {$top + $pad + 2}]
    $c move $h2 0 [expr {$top + $pad + 4 + $th1}]
    # A message reaches the card at its pin, so the light never covers the text.
    set ::fspot($who) [list $mx [expr {$top + 1}]]
    fhoverbind $c note$who worker $who
}
# A speech bubble with its bottom at y and a tail that points at px. kind
# is "work" (the item in work) or "talk" (a message, with a line of time).
proc fbubble {c who x0 x1 bottom px text kind {meta ""} {minTop 0} {fade 1.0}} {
    global FI P
    # fade below 1 mixes the bubble into the wall: a bubble that fades in.
    set paper [fmix $P(wall) $FI(paper) $fade]
    set ink [fmix $P(wall) $FI(paperink) $fade]
    $c delete bub$who
    if {$text eq ""} return
    set tags [list bub bub$who]
    set pad 9
    set w [expr {$x1 - $x0}]
    set chars [string length $text]
    # The line of the time (or the name) first: its height counts.
    set mh 0
    if {$meta ne ""} {
        set mid [$c create text [expr {$x0 + $pad}] 0 -anchor nw -width [expr {$w - 2 * $pad}] -text $meta -font FS -fill [fmix $ink $paper 0.45] -tags $tags]
        lassign [$c bbox $mid] ma mb mc md
        set mh [expr {$md - $mb + 1}]
    }
    while 1 {
        set id [$c create text [expr {$x0 + $pad}] 0 -anchor nw -width [expr {$w - 2 * $pad}] -text [fshort $text $chars] -font FS -fill $ink -tags $tags]
        lassign [$c bbox $id] a b cc d
        set th [expr {$d - $b}]
        set top [expr {$bottom - $th - $mh - 2 * $pad + 2}]
        # The bubble grows up to more lines; it cuts the text only when it
        # would reach above minTop. The card of the worker has the full text.
        if {$top >= $minTop || $chars <= 14} break
        # Before a cut, the line of the name goes: the color of the frame
        # and the worker below say who speaks. The age of old data stays.
        if {$mh > 0 && $kind eq "work" && ![regexp {^[^·]* ago$} $meta]} {
            $c delete $mid
            $c delete $id
            if {[regexp {^(\S.*? ago)  ·  } $meta -> age]} {
                set meta $age
                set mid [$c create text [expr {$x0 + $pad}] 0 -anchor nw -width [expr {$w - 2 * $pad}] -text $meta -font FS -fill [fmix $ink $paper 0.45] -tags $tags]
                lassign [$c bbox $mid] ma mb mc md
                set mh [expr {$md - $mb + 1}]
            } else {
                set meta ""
                set mh 0
            }
            continue
        }
        $c delete $id
        set chars [expr {max(14, int($chars * 0.82))}]
    }
    # Shrink the bubble to the text when the text is short.
    set x1 [expr {min($x1, $cc + $pad + 1)}]
    if {$meta ne ""} { set x1 [expr {min($x0 + $w, max($x1, $mc + $pad + 1))}] }
    # A short bubble slides toward its speaker, inside its own room.
    set rx1 [expr {$x0 + $w}]
    if {$px > $x1 - 14} {
        set sh [expr {min($rx1 - $x1, $px + 30 - $x1)}]
        if {$sh > 0} {
            set x0 [expr {$x0 + $sh}]
            set x1 [expr {$x1 + $sh}]
            $c move $id $sh 0
            if {$meta ne ""} { $c move $mid $sh 0 }
        }
    }
    set border [fmix $P(wall) [expr {$kind eq "talk" ? $FI(gold) : [lindex [fwcolors $who] 0]}] $fade]
    set px [expr {max($x0 + 12, min($x1 - 12, $px))}]
    fpanelr $c [expr {$x0 + 3}] [expr {$top + 3}] [expr {$x1 + 3}] [expr {$bottom + 3}] 3 [fmix $P(shade) $P(wall) 0.35] $tags
    fpanelr $c $x0 $top $x1 $bottom 3 $paper $tags
    $c create polygon {*}[fpanel $x0 $top $x1 $bottom] -fill "" -outline $border -width 2 -tags $tags
    if {$kind eq "talk"} {
        $c create polygon {*}[fpanel [expr {$x0 + 4}] [expr {$top + 4}] [expr {$x1 - 4}] [expr {$bottom - 4}] 2] -fill "" -outline [fmix $FI(gold) $paper 0.5] -width 1 -tags $tags
    }
    $c create polygon [expr {$px - 6}] [expr {$bottom - 1}] [expr {$px + 6}] [expr {$bottom - 1}] $px [expr {$bottom + 9}] -width 0 -fill $paper -tags $tags
    $c create line [expr {$px - 6}] $bottom $px [expr {$bottom + 9}] [expr {$px + 6}] $bottom -fill $border -width 2 -tags $tags
    $c raise $id
    $c move $id 0 [expr {$top + $pad - 1}]
    if {$meta ne ""} {
        $c raise $mid
        $c move $mid 0 [expr {$top + $pad + $th}]
    }
}

# The helpers of a seat (build agents of its session): a small worker
# for each, beside the seat at x, with a tag of its "now:" text above it.
# A helper has no walk and no pose; a hover opens its card.
proc fhelpers {c who x fy u} {
    global FI P
    set list [floor::model::helpers $::FLOOR $who]
    if {![llength $list]} return
    lassign [fwcolors $who] c1 csh chi leg
    set lh [font metrics FX -linespace]
    set k 0
    foreach h $list {
        set hx [expr {$x + (18 + 9 * $k) * $u}]
        set tags [list helper helper$who-$k]
        $c create oval [expr {$hx - 5 * $u}] [expr {$fy - 1.2 * $u}] [expr {$hx + 5 * $u}] [expr {$fy + 1.2 * $u}] -width 0 -fill [fmix $P(ground) $P(shade) 0.7] -tags $tags
        fr $c [expr {$hx - 3 * $u}] [expr {$fy - 9 * $u}] [expr {$hx - 0.5 * $u}] $fy $leg $tags
        fr $c [expr {$hx + 0.5 * $u}] [expr {$fy - 9 * $u}] [expr {$hx + 3 * $u}] $fy $leg $tags
        fr $c [expr {$hx - 4 * $u}] [expr {$fy - 20 * $u}] [expr {$hx + 4 * $u}] [expr {$fy - 9 * $u}] $c1 $tags
        fr $c [expr {$hx - 4 * $u}] [expr {$fy - 15 * $u}] [expr {$hx + 4 * $u}] [expr {$fy - 13.8 * $u}] $FI(gold) $tags
        fr $c [expr {$hx - 3 * $u}] [expr {$fy - 26 * $u}] [expr {$hx + 3 * $u}] [expr {$fy - 20 * $u}] $FI(face) $tags
        fr $c [expr {$hx - 1.6 * $u}] [expr {$fy - 24 * $u}] [expr {$hx - 0.6 * $u}] [expr {$fy - 23 * $u}] $FI(sil) $tags
        fr $c [expr {$hx - 3.6 * $u}] [expr {$fy - 28.5 * $u}] [expr {$hx + 3.6 * $u}] [expr {$fy - 25.5 * $u}] $FI(gold) $tags
        # The tag: the ref, else the text, in few letters.
        set text [expr {[dict get $h repo] ne "" ? "[dict get $h repo] [dict get $h n]" : [fshort [plain [dict get $h t]] 14]}]
        set ty [expr {$fy - 30 * $u - $k * ($lh + 3)}]
        set id [$c create text $hx $ty -anchor s -text $text -font FX -fill $FI(paperink) -tags $tags]
        lassign [$c bbox $id] a b r d
        set paper [fmix $FI(paper) $P(mach) 0.08]
        fr $c [expr {$a - 3}] [expr {$b - 1}] [expr {$r + 3}] [expr {$d + 1}] $paper $tags
        $c raise $id
        fhoverbind $c helper$who-$k helper $who-$k
        incr k
    }
}
