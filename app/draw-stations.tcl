# SPDX-License-Identifier: MIT
#
# The stations of the floor: the dock with the office, the benches, the
# gate (the test press), and the CI tunnel. The benches and the gate
# hold the token gauge of their seat (app/draw-tokens.tcl).
# The procs of this file are in the global namespace of the app: they are
# the callbacks of Tk and share the state of the drawing.

# ---- the stations. Each proc gets the phase (back or front), the left
# edge x0, the width w, and the row (a dict: top fy bot u sill chord by ret).
# The last item now; ftagfrom adds a tag to each item made after it.
proc fmark {c} { lindex [$c find all] end }
proc ftagfrom {c id tag} {
    if {$id eq ""} { set id 0 }
    foreach i [$c find all] { if {$i > $id} { $c addtag $tag withtag $i } }
}
# A signal light on a machine: green, amber, or red, with its glow.
proc fsignal {c x y u state key base} {
    # A signal light on a machine: green, amber, or red, with a soft glow.
    global FI P
    switch -- $state { green { set col $FI(green); set core $FI(greenhi) } amber { set col $FI(flame); set core $FI(gold) } red { set col $FI(redhi); set core #ffc0b0 } default { set col "" } }
    if {$col ne ""} {
        fglow $c $x $y [expr {16 + 5 * $u}] $col $base sig$key 10
        if {$state eq "red"} { lappend ::fpulse [list sig$key $col $base] }
    }
    set r [expr {3 + 1.2 * $u}]
    fr $c [expr {$x - $r - 2}] [expr {$y + $r}] [expr {$x + $r + 2}] [expr {$y + $r + 4}] $P(mach2)
    $c create oval [expr {$x - $r}] [expr {$y - $r}] [expr {$x + $r}] [expr {$y + $r}] -width 0 -fill [expr {$col eq "" ? $FI(lampoff) : $col}]
    if {$col ne ""} { $c create oval [expr {$x - $r * 0.6}] [expr {$y - $r * 0.7}] [expr {$x + $r * 0.1}] [expr {$y - $r * 0.05}] -width 0 -fill $core }
    set ::fsigat($key) [list $x $y $col]
}
proc fst_dock {c phase x0 w r f ids} {
    # The dock: the office of the owner on a platform under the windows, the
    # plate with the count of open issues, a pallet with one box for each
    # issue, a hand truck, and a punch clock on the wall.
    global FI P
    if {$phase ne "back"} return
    dict with r {}
    set bx0 [expr {$x0 + 10}]
    set bx1 [expr {$x0 + $w - 10}]
    set oy1 [expr {$sill - 4}]
    set oh [expr {min(0.72 * ($sill - $chord), 66)}]
    set oy0 [expr {$oy1 - $oh}]
    set lit [expr {$P(lampk) > 0.3}]
    set win [expr {$lit ? $FI(window) : [fmix $FI(window) $P(wall) 0.45]}]
    if {$lit} {
        fglow $c [expr {($bx0 + $bx1) / 2.0}] [expr {($oy0 + $oy1) / 2.0 + 4}] [expr {0.45 * ($bx1 - $bx0) + 10}] $FI(gold) [fsky 14] office 10
        # A wide office has a large glow that reaches up to the flip board:
        # the glow goes under the board, so it never covers the text.
        $c lower office board
    }
    fbox $c $bx0 $oy0 $bx1 $oy1 $P(wall2) [fmix $P(wall2) $P(edge) 0.5] [fmix $P(wall2) $P(shade) 0.4] office
    fr $c [expr {$bx0 - 4}] [expr {$oy0 - 6}] [expr {$bx1 + 4}] $oy0 $P(mach2) office
    fr $c [expr {$bx0 - 4}] [expr {$oy0 - 6}] [expr {$bx1 + 4}] [expr {$oy0 - 5}] [fmix $P(mach2) $P(edge) 0.6] office
    set wx0 [expr {$bx0 + 7}]
    set wx1 [expr {$bx1 - 7}]
    set wy0 [expr {$oy0 + 8}]
    set wy1 [expr {$oy1 - 6}]
    fr $c $wx0 $wy0 $wx1 $wy1 $win office
    fr $c $wx0 $wy0 $wx1 [expr {$wy0 + 2}] [fmix $win $FI(paper) 0.5] office
    set dy [expr {$wy1 - 0.3 * ($wy1 - $wy0)}]
    fr $c [expr {$wx0 + 3}] $dy [expr {$wx1 - 3}] [expr {$dy + 3}] $FI(woodsh) office
    fr $c [expr {$wx0 + 6}] [expr {$dy + 3}] [expr {$wx0 + 8}] $wy1 $FI(woodsh) office
    fr $c [expr {$wx1 - 8}] [expr {$dy + 3}] [expr {$wx1 - 6}] $wy1 $FI(woodsh) office
    set lx [expr {$wx1 - 12}]
    $c create line $lx $dy [expr {$lx - 3}] [expr {$dy - 9}] [expr {$lx + 2}] [expr {$dy - 13}] -fill $FI(sil) -width 2 -tags office
    $c create polygon [expr {$lx - 1}] [expr {$dy - 16}] [expr {$lx + 6}] [expr {$dy - 12}] [expr {$lx + 3}] [expr {$dy - 9}] -width 0 -fill $FI(sil) -tags office
    set n [openq]
    if {$n > 0} {
        set ex [expr {$wx0 + 6}]
        set ey [expr {$dy - 9}]
        fr $c $ex $ey [expr {$ex + 14}] [expr {$ey + 9}] $FI(paper) office
        $c create line $ex $ey [expr {$ex + 7}] [expr {$ey + 5}] [expr {$ex + 14}] $ey -fill $FI(warmsh) -width 1 -tags office
        set bxx [expr {$ex + 17}]
        $c create oval $bxx [expr {$ey - 10}] [expr {$bxx + 14}] [expr {$ey + 4}] -width 0 -fill $FI(red) -tags office
        $c create text [expr {$bxx + 7}] [expr {$ey - 3}] -anchor center -text $n -font FS -fill $FI(paper) -tags office
    }
    # The night light by the office door: the one sign of life of a quiet night.
    catch {unset ::fnight}
    if {$::fquiet} {
        set nx [expr {$bx1 - 8}]
        set ny [expr {$oy1 - 16}]
        set ::fnight [fmix $P(wall2) [fsky 14] 0.3]
        fglow $c $nx $ny 18 $FI(gold) $::fnight nightlight 10
        $c create oval [expr {$nx - 3}] [expr {$ny - 3}] [expr {$nx + 3}] [expr {$ny + 3}] -width 0 -fill $FI(gold)
    }
    fr $c [expr {$x0 + 2}] $oy1 [expr {$x0 + $w - 2}] [expr {$oy1 + 6}] $P(mach)
    fr $c [expr {$x0 + 2}] $oy1 [expr {$x0 + $w - 2}] [expr {$oy1 + 1}] [fmix $P(mach) $P(edge) 0.6]
    if {!$::SHARE} { $c bind office <Button-1> { .nb select .nb.ask } }
    # The plate of the day: the count of open issues, and with a known
    # count of closed issues, both as words and a bar of the closed part.
    set num [floor::model::numbers $f]
    set cnt [dict get $num open]
    set closed [dict get $num closed]
    set mid [expr {$x0 + $w / 2.0}]
    set sy [expr {$sill + 30}]
    if {$cnt == 0} {
        set t1 [$c create text $mid [expr {$sy + 8}] -anchor n -width [expr {$w - 36}] -justify center -text "the day is done" -font FS -fill $FI(text) -tags docksign]
    } else {
        set t1 [$c create text $mid [expr {$sy + 4}] -anchor n -text $cnt -font FT -fill $FI(gold) -tags docksign]
        set b1 [lindex [$c bbox $t1] 3]
        set t2 [$c create text $mid $b1 -anchor n -width [expr {$w - 36}] -justify center -text [expr {$closed eq "" ? ($cnt == 1 ? "issue open today" : "issues open today") : "open today, $closed closed"}] -font FS -fill $FI(text) -tags docksign]
    }
    if {$closed ne "" && $closed + $cnt > 0} {
        lassign [$c bbox docksign] a b cc d
        set bw [expr {max(40, $cc - $a)}]
        set bx [expr {$mid - $bw / 2.0}]
        set bar0 [$c create rectangle $bx [expr {$d + 4}] [expr {$bx + $bw}] [expr {$d + 9}] -width 0 -fill [fmix $P(pier) $P(edge) 0.5] -tags docksign]
        set bar1 [$c create rectangle $bx [expr {$d + 4}] [expr {$bx + $bw * $closed / double($closed + $cnt)}] [expr {$d + 9}] -width 0 -fill $FI(gold) -tags docksign]
    }
    lassign [$c bbox docksign] a b cc d
    fpanelr $c [expr {$a - 9}] $sy [expr {$cc + 9}] [expr {$d + 7}] 3 $P(pier) docksign
    $c create polygon {*}[fpanel [expr {$a - 7}] [expr {$sy + 2}] [expr {$cc + 7}] [expr {$d + 5}] 2] -fill "" -outline [fmix $P(pier) $P(edge) 0.6] -width 1 -tags docksign
    $c raise $t1
    if {[info exists t2]} { $c raise $t2 }
    if {[info exists bar0]} { $c raise $bar0; $c raise $bar1 }
    set signbot [expr {$d + 7}]
    $c bind docksign <Button-1> floormilestone
    # A punch clock under the plate, when there is room.
    set pcy [expr {$signbot + 10}]
    if {$fy - $pcy > 30 * $u + 40} {
        set pcx [expr {$mid - 9}]
        fbox $c $pcx $pcy [expr {$pcx + 18}] [expr {$pcy + 24}] $P(mach) [fmix $P(mach) $P(edge) 0.5] $P(mach2) {} 1
        $c create oval [expr {$pcx + 4}] [expr {$pcy + 3}] [expr {$pcx + 14}] [expr {$pcy + 13}] -width 0 -fill $FI(paper)
        $c create line [expr {$pcx + 9}] [expr {$pcy + 8}] [expr {$pcx + 9}] [expr {$pcy + 4}] -fill $FI(paperink)
        fr $c [expr {$pcx + 5}] [expr {$pcy + 16}] [expr {$pcx + 13}] [expr {$pcy + 18}] $FI(sil)
        set signbot [expr {$pcy + 24}]
    }
    # The pallet, and one box for each open issue; a click opens it.
    set px0 [expr {$x0 + 8}]
    set px1 [expr {$x0 + $w - 22}]
    set ph [expr {max(5, 2.5 * $u)}]
    fshadow $c $px0 $px1 $fy
    fr $c $px0 [expr {$fy - $ph}] $px1 [expr {$fy - $ph + 2}] $FI(wood)
    fr $c $px0 [expr {$fy - $ph}] $px1 [expr {$fy - $ph + 1}] $FI(woodhi)
    foreach bx [list $px0 [expr {($px0 + $px1) / 2.0 - 3}] [expr {$px1 - 6}]] { fr $c $bx [expr {$fy - $ph + 2}] [expr {$bx + 6}] $fy $FI(woodsh) }
    set list [fget $ids dock]
    set bs [expr {round(max(16, 7 * $u))}]
    set bh [expr {round($bs * 0.75)}]
    set cols [expr {max(1, int(($px1 - $px0 + 2) / ($bs + 2)))}]
    set rows [expr {max(1, min(6, int(($fy - $ph - $signbot - 10) / ($bh + 1))))}]
    set k 0
    if {[llength $list]} {
        set room [expr {$cols * $rows}]
        set show [expr {[llength $list] > $room ? $room - 1 : [llength $list]}]
        foreach i [lrange $list 0 [expr {$show - 1}]] {
            set row [expr {$k / $cols}]
            set x [expr {round($px0 + ($k % $cols) * ($bs + 2) + ($row % 2) * 2)}]
            set y [expr {round($fy - $ph - ($row + 1) * ($bh + 1))}]
            lassign [fcolors $::fcrate($i)] base hi sh
            set tg [list crate c$i]
            $c create rectangle $x $y [expr {$x + $bs}] [expr {$y + $bh}] -fill $base -outline $sh -width 1 -tags [list crate c$i cb$i]
            fr $c [expr {$x + 1}] [expr {$y + 1}] [expr {$x + $bs}] [expr {$y + 3}] $hi $tg
            fr $c [expr {$x + $bs - 3}] [expr {$y + 3}] [expr {$x + $bs}] [expr {$y + $bh}] $sh $tg
            fr $c [expr {$x + $bs / 2 - 1}] [expr {$y + 1}] [expr {$x + $bs / 2 + 1}] [expr {$y + $bh / 2}] $sh $tg
            $c bind c$i <Button-1> [list floorpick $i]
            $c bind c$i <Double-Button-1> [list flooropen $i]
            incr k
        }
        if {[llength $list] > $show} {
            set row [expr {$k / $cols}]
            $c create text [expr {$px0 + ($k % $cols) * ($bs + 2) + 3}] [expr {$fy - $ph - ($row + 1) * ($bh + 1) + $bh / 2}] -anchor w -text "+[expr {[llength $list] - $show}]" -font FS -fill $FI(text)
        }
    } elseif {$cnt > 0} {
        foreach _ [lrange [lrepeat $cnt x] 0 [expr {min(12, $cols * $rows) - 1}]] {
            set row [expr {$k / $cols}]
            set x [expr {$px0 + ($k % $cols) * ($bs + 2) + ($row % 2) * 2}]
            set y [expr {$fy - $ph - ($row + 1) * ($bh + 1)}]
            fbox $c $x $y [expr {$x + $bs}] [expr {$y + $bh}] $FI(box) $FI(boxhi) $FI(boxsh) {} 1
            incr k
        }
    }
    set hx [expr {$x0 + $w - 14}]
    $c create line $hx [expr {$fy - 12 * $u}] [expr {$hx - 3 * $u}] [expr {$fy - 1.5 * $u}] -fill $FI(steel) -width 2
    $c create line [expr {$hx - 3 * $u}] [expr {$fy - 1.5 * $u}] [expr {$hx + 2 * $u}] [expr {$fy - 1.5 * $u}] -fill $FI(steel) -width 2
    $c create oval [expr {$hx - 4 * $u}] [expr {$fy - 3 * $u}] [expr {$hx - 1 * $u}] $fy -width 0 -fill $FI(sil)
}
proc fst_bench {c phase x0 w r f ids} {
    # The two benches. Each worker has a free spot at the left end of its
    # bench; the crates stand on the bench to the right of it, and a tool
    # board hangs on the wall behind them.
    global FI P FCW FCH
    dict with r {}
    if {$phase ne "back"} return
    set half [expr {$w / 2.0}]
    set k 0
    foreach who {W M} {
        set bx [expr {$x0 + $k * $half + 6}]
        set bw [expr {$half - 12}]
        set px [expr {$bx + 10 * $u}]
        set tb0 [expr {$bx + 24 * $u}]
        set tb1 [expr {$bx + $bw}]
        set top [expr {$fy - 33 * $u}]
        # The tool board, behind the crates, below the band of the bubbles.
        set ty0 [expr {$top - 26 * $u}]
        set ty1 [expr {$top - 6 * $u}]
        set g0 [expr {$tb0 + 4 * $u}]
        set g1 [expr {$tb1 - 4 * $u}]
        if {$g1 - $g0 > 30} {
            fbox $c $g0 $ty0 $g1 $ty1 [fmix $FI(wood) $P(wall) 0.55] [fmix $FI(woodhi) $P(wall) 0.5] [fmix $FI(woodsh) $P(wall) 0.45] {} 1
            set tx [expr {$g0 + 6 * $u}]
            set kk 0
            set tc [fmix $FI(steel) $P(wall) 0.25]
            while {$tx < $g1 - 4 * $u} {
                fr $c [expr {$tx - 1}] [expr {$ty0 + 3 * $u}] [expr {$tx + 1}] [expr {$ty0 + 4 * $u}] $FI(sil)
                switch -- [expr {$kk % 3}] {
                    0 { fr $c [expr {$tx - 1}] [expr {$ty0 + 4 * $u}] [expr {$tx + 1}] [expr {$ty1 - 7 * $u}] $tc; fr $c [expr {$tx - 2 * $u}] [expr {$ty1 - 8 * $u}] [expr {$tx + 2 * $u}] [expr {$ty1 - 4 * $u}] [fmix $FI(redsh) $P(wall) 0.25] }
                    1 { fr $c [expr {$tx - 1}] [expr {$ty0 + 4 * $u}] [expr {$tx + 1}] [expr {$ty1 - 4 * $u}] [fmix $FI(woodsh) $P(wall) 0.2]; fr $c [expr {$tx - 3 * $u}] [expr {$ty0 + 4 * $u}] [expr {$tx + 3 * $u}] [expr {$ty0 + 7 * $u}] $tc }
                    2 { $c create oval [expr {$tx - 3 * $u}] [expr {$ty0 + 4 * $u}] [expr {$tx + 3 * $u}] [expr {$ty0 + 10 * $u}] -outline $tc -width 2; fr $c [expr {$tx - 1}] [expr {$ty0 + 10 * $u}] [expr {$tx + 1}] [expr {$ty1 - 5 * $u}] $tc }
                }
                set tx [expr {$tx + 9 * $u}]
                incr kk
            }
        }
        # The bench: a cabinet with drawers, a leg, and a thick top.
        fshadow $c $tb0 $tb1 $fy
        set fx0 [expr {$tb0 + 2 * $u}]
        set fx1 [expr {$tb1 - 2 * $u}]
        set dx1 [expr {$fx0 + ($fx1 - $fx0) * 0.5}]
        fbox $c $fx0 [expr {$top + 4 * $u}] $dx1 $fy $P(mach) [fmix $P(mach) $P(edge) 0.45] $P(mach2) {} 2
        foreach dy {0 1 2} {
            set y0 [expr {$top + (6 + $dy * 7) * $u}]
            if {$y0 > $fy - 16 * $u} break
            fr $c [expr {$fx0 + 3 * $u}] $y0 [expr {$dx1 - 3 * $u}] [expr {$y0 + 1}] $P(mach2)
            fr $c [expr {($fx0 + $dx1) / 2 - 2 * $u}] [expr {$y0 + 2 * $u}] [expr {($fx0 + $dx1) / 2 + 2 * $u}] [expr {$y0 + 3 * $u}] $FI(steelhi)
        }
        fbox $c [expr {$fx1 - 4 * $u}] [expr {$top + 4 * $u}] $fx1 $fy $P(mach) [fmix $P(mach) $P(edge) 0.45] $P(mach2) {} 1
        fbox $c $tb0 $top $tb1 [expr {$top + 4 * $u}] $FI(wood) $FI(woodhi) $FI(woodsh) {} 2
        # The stool of the worker, and a screen on the wall over the bench:
        # lit while the session works, dark when it is off.
        set st [fstatus $who]
        set sy [expr {$fy - 21 * $u}]
        set m0 [fmark $c]
        fr $c [expr {$px - 2 * $u}] $sy [expr {$px - 1.2 * $u}] $fy [fmix $P(mach2) $FI(steel) 0.3]
        fr $c [expr {$px + 1.2 * $u}] $sy [expr {$px + 2 * $u}] $fy [fmix $P(mach2) $FI(steel) 0.3]
        fr $c [expr {$px - 4 * $u}] [expr {$fy - 7 * $u}] [expr {$px + 4 * $u}] [expr {$fy - 6.4 * $u}] [fmix $P(mach2) $FI(steel) 0.3]
        fbox $c [expr {$px - 6 * $u}] [expr {$sy - 2 * $u}] [expr {$px + 6 * $u}] $sy $FI(wood) $FI(woodhi) $FI(woodsh) {} 1
        set mx0 [expr {$tb0 + 2 * $u}]
        set my0 [expr {$top - 30 * $u}]
        set mx1 [expr {$mx0 + max(26, 12 * $u)}]
        set my1 [expr {$my0 + max(18, 8 * $u)}]
        fr $c [expr {($mx0 + $mx1) / 2 - 1}] $my1 [expr {($mx0 + $mx1) / 2 + 1}] [expr {$my1 + 3 * $u}] $P(mach2)
        fbox $c $mx0 $my0 $mx1 $my1 $P(mach2) [fmix $P(mach2) $P(edge) 0.4] $P(shade) {} 1
        if {$st ne "off"} {
            set scr [expr {$P(dark) > 1 ? $FI(bluehi) : [fmix $FI(navy) $FI(bluehi) 0.55]}]
            fr $c [expr {$mx0 + 2}] [expr {$my0 + 2}] [expr {$mx1 - 3}] [expr {$my1 - 3}] $scr
            foreach sk {0 1 2} lw {0.6 0.4 0.7} { set yy [expr {$my0 + 4 + $sk * 3}]; if {$yy < $my1 - 4} { fr $c [expr {$mx0 + 4}] $yy [expr {$mx0 + 4 + $lw * ($mx1 - $mx0 - 9)}] [expr {$yy + 1}] [fmix $scr $FI(paper) 0.6] } }
        } else {
            fr $c [expr {$mx0 + 2}] [expr {$my0 + 2}] [expr {$mx1 - 3}] [expr {$my1 - 3}] [fmix $P(shade) $P(mach2) 0.3]
        }
        ftagfrom $c $m0 station$who
        if {$st eq "work"} { fworker $c $who $px $fy $u 1 }
        # The token gauge of the seat, on the wall at the right of the
        # screen. The gauge and its line of numbers stay inside the bench of
        # the seat (floor::layout::gauge). The crates stand at the right of
        # the numbers when the bench has room for one crate there; else the
        # gauge is in front of them.
        set gs [floor::layout::gauge $bx $bw $u]
        set cx0 [expr {$tb0 + 3}]
        if {[floor::model::tokens $f $who] ne "" && $tb1 - 3 - ([dict get $gs lx1] + 3) >= $FCW} { set cx0 [expr {max($cx0, [dict get $gs lx1] + 3)}] }
        # The gauge first: when it stands in front of the crates, the crates
        # keep to the tiers below its line of numbers.
        fgauge $c $f $who [dict get $gs x] $my1 $u [dict get $gs lines]
        set tiers 2
        if {[info exists ::fgaugebox($who)]} {
            lassign $::fgaugebox($who) gx0 gx1 gy0 gy1
            if {$cx0 < $gx1 && $top - 2 * ($FCH + 3) < $gy1} { set tiers 1 }
        }
        fstack $c [fget $ids bench-$who] $cx0 [expr {$tb1 - 3}] $top $tiers
        fbenchtag $c $who [fget $ids bench-$who] [expr {$tb0 + 2 * $u}] [expr {$tb1 - 2 * $u}] [expr {$top + 2}] [expr {min($fy, $by) - 2}]
        set ::fdesk($who) [list [expr {$tb1 - 8 * $u}] $top]
        set ::fbenchx($who) [list $tb0 $tb1 $top]
        incr k
    }
}
proc fst_gate {c phase x0 w r f ids} {
    # The gates: one test press for each gate of floor::model::gates, side
    # by side, each with its signal light, its crates, and (when the data
    # names gates) a plate with its name, the progress of its run, and a
    # failed check. The coordinator stands at the lever of one press: the
    # first amber gate with crates, else the first gate with crates.
    set G $::fgates
    set n [llength $G]
    set per [lrepeat $n {}]
    foreach i [fget $ids gate] {
        set k [floor::model::gateIndex $G $::fcrate($i)]
        lset per $k [concat [lindex $per $k] $i]
    }
    set main -1
    for {set k 0} {$k < $n} {incr k} { if {[llength [lindex $per $k]] && [dict get [lindex $G $k] lamp] eq "amber"} { set main $k; break } }
    if {$main < 0} { for {set k 0} {$k < $n} {incr k} { if {[llength [lindex $per $k]]} { set main $k; break } } }
    if {$main < 0} { set main 0 }
    set ::fgatemain $main
    set ::fgateids $per
    set gw [expr {$w / double($n)}]
    # With more than one gate, the token gauge of the coordinator hangs high
    # on the wall at the right end of the gate, at the right of its bubble.
    if {$phase eq "back" && $n > 1} {
        set r0 [expr {max(9.0, min(16.0, 4.6 * [dict get $r u]))}]
        fgauge $c $f L [expr {$x0 + $w - 44 - $r0 - 5}] [expr {[dict get $r sill] + 40 + $r0}] [dict get $r u]
    }
    for {set k 0} {$k < $n} {incr k} {
        fpressat $c $phase [expr {$x0 + $k * $gw}] $gw $r $f [lindex $G $k] [lindex $per $k] $k [expr {$k == $main}] $n
    }
}
# One test press in the space x0 .. x0 + w: the frame, bolts, cylinder,
# ram, gauge, and signal light, with its crates under the ram and a short
# queue on the belt at its left. The main press has the lever and the
# coordinator, and its ram moves (fpress); another press keeps its ram at
# rest. With more than one gate the press is smaller, so each one fits.
proc fpressat {c phase x0 w r f g list k main n} {
    global FI P
    dict with r {}
    set m [expr {0.37 * $u}]
    if {$n > 1} { set m [expr {max(0.3, min($m, ($w - ($main ? 18 * $u : 10)) / 100.0))}] }
    set tag [expr {$main ? "pressbody" : "pressbody$k"}]
    set px [expr {$x0 + 46 * $m + 8}]
    set lx [expr {min($x0 + $w - 12 * $u, $px + 44 * $m + 17 * $u)}]
    if {$main} { set px [expr {min($px, $lx - 14 * $u - 44 * $m)}] } else { set px [expr {$x0 + $w / 2.0}] }
    set top [expr {$fy - 146 * $m}]
    if {$phase eq "back"} {
        set sx0 [expr {$px - 44 * $m}]
        set sx1 [expr {$px + 44 * $m}]
        set y0 [expr {$fy + 12}]
        set y1 [expr {$fy + 18}]
        fr $c $sx0 $y0 $sx1 $y1 $FI(sil)
        for {set x $sx0} {$x < $sx1 - 6} {set x [expr {$x + 12}]} {
            $c create polygon $x $y1 [expr {$x + 6}] $y1 [expr {$x + 12}] $y0 [expr {$x + 6}] $y0 -width 0 -fill [fmix $FI(gold) $P(ground) 0.25]
        }
        set m0 [fmark $c]
        fsignal $c $px [expr {$top - 8 * $m}] $u [dict get $g lamp] [expr {$k ? "gate$k" : "gate"}] [fmix $P(wall) [fsky 16] 0.3]
        fshadow $c [expr {$px - 40 * $m}] [expr {$px + 40 * $m}] $fy
        fbox $c [expr {$px - 40 * $m}] [expr {$fy - 7 * $m}] [expr {$px + 40 * $m}] $fy $P(mach) [fmix $P(mach) $P(edge) 0.5] $P(mach2)
        foreach sx {-1 1} {
            set a [expr {$px + $sx * 30 * $m - 5 * $m}]
            fbox $c $a [expr {$top + 14 * $m}] [expr {$a + 10 * $m}] [expr {$fy - 7 * $m}] $P(mach) [fmix $P(mach) $P(edge) 0.55] $P(mach2) $tag
            for {set by2 [expr {$top + 24 * $m}]} {$by2 < $fy - 14 * $m} {set by2 [expr {$by2 + 22 * $m}]} {
                fr $c [expr {$a + 4 * $m}] $by2 [expr {$a + 6 * $m}] [expr {$by2 + 2 * $m}] [fmix $P(mach) $FI(steelhi) 0.5]
            }
        }
        fbox $c [expr {$px - 44 * $m}] $top [expr {$px + 44 * $m}] [expr {$top + 16 * $m}] $P(mach) [fmix $P(mach) $P(edge) 0.6] $P(mach2) $tag 3
        foreach bxk {-36 -18 18 36} { fr $c [expr {$px + $bxk * $m - 1}] [expr {$top + 6 * $m}] [expr {$px + $bxk * $m + 2}] [expr {$top + 9 * $m}] [fmix $P(mach) $FI(steelhi) 0.5] }
        fbox $c [expr {$px - 13 * $m}] [expr {$top + 16 * $m}] [expr {$px + 13 * $m}] [expr {$top + 36 * $m}] $P(mach2) [fmix $P(mach2) $P(edge) 0.5] $P(shade)
        fr $c [expr {$px - 13 * $m}] [expr {$top + 24 * $m}] [expr {$px + 13 * $m}] [expr {$top + 26 * $m}] [fmix $P(mach2) $FI(gold) 0.35]
        set gx [expr {$px - 30 * $m}]
        set gy [expr {$top + 8 * $m}]
        set gr [expr {max(5, 6.5 * $m)}]
        $c create oval [expr {$gx - $gr - 2}] [expr {$gy - $gr - 2}] [expr {$gx + $gr + 2}] [expr {$gy + $gr + 2}] -width 0 -fill $P(mach2)
        $c create oval [expr {$gx - $gr}] [expr {$gy - $gr}] [expr {$gx + $gr}] [expr {$gy + $gr}] -width 0 -fill $FI(paper)
        $c create line $gx $gy [expr {$gx + $gr * 0.7}] [expr {$gy - $gr * 0.4}] -fill $FI(red) -width 2 -tags [expr {$main ? "gauge" : "gauge$k"}]
        if {$main} {
            set ::fpress [dict create px $px top $top u $m fy $fy gx $gx gy $gy gr $gr by $by]
            # The lever, from the right post to the hand of the coordinator.
            set pvx [expr {$px + 35 * $m}]
            set pvy [expr {$fy - 26 * $u}]
            set len [expr {max(8 * $u, ($lx - 11 * $u) - $pvx)}]
            $c create line $pvx $pvy $pvx $pvy -fill $FI(steel) -width [expr {max(3, round(1.2 * $u))}] -tags lever
            $c create oval 0 0 1 1 -width 0 -fill $FI(red) -tags leverknob
            $c create oval [expr {$pvx - 3}] [expr {$pvy - 3}] [expr {$pvx + 3}] [expr {$pvy + 3}] -width 0 -fill $FI(steelhi)
            dict set ::fpress pvx $pvx
            dict set ::fpress pvy $pvy
            dict set ::fpress len $len
        }
        ftagfrom $c $m0 $tag
        # The plate of the main press stays left of the head of the coordinator.
        fgateplate $c $px [expr {$top - 8 * $m - (3 + 1.2 * $u) - 6}] $x0 [expr {$main ? max(70, $lx - 6 * $u - $x0) : $w}] $g $f
        if {$main && $n == 1} {
            # The token gauge of the coordinator, on the wall at the right of
            # its head.
            fgauge $c $f L [expr {$lx + 9 * $u + 22}] [expr {$fy - 50 * $u}] $u
        }
        if {$main} {
            if {[fstatus L] eq "work"} { fworker $c L $lx $fy $u -1 }
            fhelpers $c L $lx $fy $u
            set ::fdesk(L) [list [expr {$px + 30 * $m}] [expr {$fy - 7 * $m}]]
        }
    } else {
        # Three crates under the press, then a short queue on the belt to its left.
        # Only the crates that fit under the head of the press stand there,
        # so the head and the signal light never cover a crate.
        set cn [llength $list]
        set tiers [expr {max(1, min(3, int(($by - ($top + 40 * $m)) / ($::FCH + 3))))}]
        set stop [fstack $c [lrange $list 0 [expr {$tiers - 1}]] [expr {$px - $::FCW / 2.0}] [expr {$px + $::FCW / 2.0}] $by $tiers]
        if {$cn > $tiers} {
            set qx1 [expr {$px - $::FCW / 2.0 - 46 * $m}]
            set qx0 [expr {max($x0 - 30, $qx1 - 2 * ($::FCW + 3))}]
            fstack $c [lrange $list $tiers end] $qx0 $qx1 $by 1
        }
        set hit [expr {$cn ? $stop - 1 : $by - 2}]
        set rest [expr {$fy - 104 * $m}]
        if {$main} {
            dict set ::fpress hit $hit
            dict set ::fpress rest $rest
            dict set ::fpress busy [expr {$cn > 0 && [fstatus L] eq "work"}]
            $c create rectangle 0 0 1 1 -width 0 -fill $FI(steelhi) -tags ram
            $c create rectangle 0 0 1 1 -width 0 -fill $P(mach) -tags ramhead
            $c create rectangle 0 0 1 1 -width 0 -fill [fmix $P(mach) $P(edge) 0.6] -tags ramhi
            fpress
        } else {
            # The ram of another press waits at rest.
            set hy [expr {min($hit - 8 * $m, $rest)}]
            fr $c [expr {$px - 4 * $m}] [expr {$top + 36 * $m}] [expr {$px + 4 * $m}] $hy $FI(steelhi) $tag
            fr $c [expr {$px - 24 * $m}] $hy [expr {$px + 24 * $m}] [expr {$hy + 8 * $m}] $P(mach) $tag
            fr $c [expr {$px - 24 * $m}] $hy [expr {$px + 24 * $m}] [expr {$hy + 2}] [fmix $P(mach) $P(edge) 0.6] $tag
        }
    }
}
# The plate of a gate over its signal light: its name, the progress of
# its run, a bar of the checks that are done, and the name of a failed
# check in red. The one gate of old data (no name, no numbers) has none.
proc fgateplate {c x bottom sx0 w g f} {
    global FI P
    set run [floor::model::runText $g [fget $f now 0]]
    set label [dict get $g label]
    set failed [dict get $g failed]
    if {$label eq "" && $run eq "" && $failed eq ""} return
    set chars [expr {max(6, int(($w - 12) / 7.2))}]
    set lines {}
    set cols {}
    # The name wraps to a second line. The run keeps one line: with no room
    # for its time, it shows the checks only (the card has the time), so the
    # plate stays low and the bubble of the coordinator keeps its room.
    if {$label ne ""} { foreach l [floor::model::wrap $label $chars 2] { lappend lines $l; lappend cols $FI(text) } }
    if {$run ne ""} {
        if {[string length $run] > $chars && [regexp {^\d+/\d+} $run checks]} { set run $checks }
        lappend lines [fshort $run $chars]
        lappend cols $FI(text)
    }
    # A failed check keeps one line; the card of the press has its full name.
    if {$failed ne ""} { lappend lines [fshort "failed: $failed" $chars]; lappend cols $FI(redhi) }
    set lh 15
    set done [dict get $g done]
    set total [dict get $g total]
    set bar [expr {[string is integer -strict $total] && $total > 0 && [string is integer -strict $done]}]
    set h [expr {[llength $lines] * $lh + ($bar ? 6 : 0) + 6}]
    set most 0
    foreach t $lines { set most [expr {max($most, [string length $t])}] }
    set pw [expr {min($w - 6, max(60, 7.2 * $most + 12))}]
    # The plate stays inside the space of its gate, and moves right of a
    # token gauge that it would cover.
    set x0 [expr {max($sx0 + 3, min($x - $pw / 2.0, $sx0 + $w - 3 - $pw))}]
    foreach {who box} [array get ::fgaugebox] {
        lassign $box gx0 gx1 gy0 gy1
        if {$x0 < $gx1 && $x0 + $pw > $gx0 && $bottom - $h < $gy1 && $bottom > $gy0} { set x0 [expr {max($x0, $gx1 + 4)}] }
    }
    set x [expr {$x0 + $pw / 2.0}]
    set y0 [expr {$bottom - $h}]
    set ::fplatetop [expr {$::fplatetop eq "" ? $y0 : min($::fplatetop, $y0)}]
    fbox $c $x0 $y0 [expr {$x0 + $pw}] $bottom [fmix $P(mach2) $FI(sil) 0.4] [fmix $P(mach2) $P(edge) 0.4] $P(shade) {} 1
    set y [expr {$y0 + 3}]
    foreach line $lines col $cols {
        $c create text $x $y -anchor n -text $line -font FS -fill $col
        set y [expr {$y + $lh}]
    }
    if {$bar} {
        set bx0 [expr {$x0 + 5}]
        set bx1 [expr {$x0 + $pw - 5}]
        fr $c $bx0 [expr {$bottom - 6}] $bx1 [expr {$bottom - 3}] [fmix $FI(sil) $P(mach2) 0.3]
        set col [expr {$failed ne "" || [dict get $g lamp] eq "red" ? $FI(redhi) : ($done >= $total ? $FI(green) : $FI(gold))}]
        fr $c $bx0 [expr {$bottom - 6}] [expr {$bx0 + ($bx1 - $bx0) * min(1.0, $done / double($total))}] [expr {$bottom - 3}] $col
    }
}
# The press at this frame: the lever and the ram, with a stamp and sparks.
proc fpress {} {
    # The press at this frame: the lever and the ram, with a stamp and sparks.
    if {![info exists ::fpress] || ![dict exists $::fpress hit]} return
    set c $::FC
    dict with ::fpress {}
    set k [expr {$::fphase % 32}]
    set pull 0.0
    set down 0.0
    if {$busy} {
        if {$k < 6} { set pull [fease [expr {$k / 6.0}]] } elseif {$k < 16} { set pull 1.0 } elseif {$k < 24} { set pull [expr {1 - [fease [expr {($k - 16) / 8.0}]]}] }
        if {$k >= 4 && $k < 10} { set down [fease [expr {($k - 4) / 6.0}]] } elseif {$k >= 10 && $k < 14} { set down 1.0 } elseif {$k >= 14 && $k < 25} { set down [expr {1 - [fease [expr {($k - 14) / 11.0}]]}] }
        if {$k == 10 && $::fticking} {
            fburst [expr {$px - 20 * $u}] $hit 6 $::FI(gold) 0.6
            fburst [expr {$px + 20 * $u}] $hit 6 $::FI(flame) 0.6
            if {$::fstampwant} { set ::fstampwant 0; fsfx stamp who L x [fpan $px] }
        }
    }
    set hy [expr {min($hit - 8 * $u, $rest + ($hit - 8 * $u - $rest) * $down)}]
    $c coords ram [expr {round($px - 4 * $u)}] [expr {round($top + 36 * $u)}] [expr {round($px + 4 * $u)}] [expr {round($hy)}]
    $c coords ramhead [expr {round($px - 24 * $u)}] [expr {round($hy)}] [expr {round($px + 24 * $u)}] [expr {round($hy + 8 * $u)}]
    $c coords ramhi [expr {round($px - 24 * $u)}] [expr {round($hy)}] [expr {round($px + 24 * $u)}] [expr {round($hy + 2)}]
    set a [expr {-1.1 + 1.4 * $pull}]
    set ex [expr {$pvx + $len * cos($a)}]
    set ey [expr {$pvy + $len * sin($a)}]
    $c coords lever $pvx $pvy $ex $ey
    set kr [expr {max(4, 3 * $u)}]
    $c coords leverknob [expr {$ex - $kr}] [expr {$ey - $kr}] [expr {$ex + $kr}] [expr {$ey + $kr}]
    set ga [expr {-0.6 + 1.6 * $down}]
    $c coords gauge $gx $gy [expr {$gx + 0.75 * $gr * cos($ga)}] [expr {$gy + 0.75 * $gr * sin($ga)}]
    if {[info exists ::fwk(L)]} {
        if {$busy && [dict get $::fwk(L) mode] in {idle work lever}} {
            dict set ::fwk(L) mode lever
            dict set ::fwk(L) hx $ex
            dict set ::fwk(L) hy $ey
        } elseif {[dict get $::fwk(L) mode] eq "lever"} {
            dict set ::fwk(L) mode work
        }
    }
}
proc fst_ci {c phase x0 w r f ids} {
    # The CI line: a tunnel over the belt with flaps at its entry and exit,
    # a row of status lights in the color of the lamp, a scan beam, and a
    # clock on the wall. The crates ride through it.
    global FI P
    dict with r {}
    set m [expr {0.42 * $u}]
    # The workers of the QA pass stand at the right end, beside the release crate.
    set qa {}
    foreach who {W M L} { if {[fstatus $who] eq "qa"} { lappend qa $who } }
    set qw [expr {[llength $qa] ? (21 + 15 * ([llength $qa] - 1)) * $u : 0}]
    set cw [expr {$w - $qw}]
    set mid [expr {$x0 + $cw / 2.0}]
    set tw [expr {max(30 * $m, min(52 * $m, $cw / 2.0 - $::FCW - 10))}]
    set ht [expr {$fy - 120 * $m}]
    set lamp [fget [fget $f lamps] ci]
    switch -- $lamp { green { set lc $FI(green) } amber { set lc $FI(flame) } red { set lc $FI(redhi) } default { set lc $FI(lampoff) } }
    if {$phase eq "back"} {
        set m0 [fmark $c]
        fsignal $c [expr {$mid + $tw - 10 * $m}] [expr {$ht - 8 * $m}] $u $lamp ci [fmix $P(wall) [fsky 16] 0.3]
        # A clock on the wall, and a shelf of boxes at the left.
        set cr [expr {max(10, 4.5 * $u)}]
        set cx [expr {$x0 + $w - 16 - $cr}]
        set cy [expr {$sill + 34 + $cr}]
        $c create oval [expr {$cx - $cr - 2}] [expr {$cy - $cr - 2}] [expr {$cx + $cr + 2}] [expr {$cy + $cr + 2}] -width 0 -fill $P(mach2)
        $c create oval [expr {$cx - $cr}] [expr {$cy - $cr}] [expr {$cx + $cr}] [expr {$cy + $cr}] -width 0 -fill [expr {$P(lit) ? $FI(paper) : [fmix $FI(paper) $P(wall) 0.1]}]
        for {set k 0} {$k < 12} {incr k} {
            set a [expr {$k * 0.5236}]
            set rr [expr {$k % 3 ? 0.8 : 1.4}]
            set tx [expr {$cx + ($cr - 3) * sin($a)}]
            set ty [expr {$cy - ($cr - 3) * cos($a)}]
            fr $c [expr {$tx - $rr}] [expr {$ty - $rr}] [expr {$tx + $rr}] [expr {$ty + $rr}] $FI(paperink)
        }
        set hh 0; set mm 0
        if {[regexp {^([0-9]+):([0-9]+) *([ap]m)} [fget $f now_et] -> hh mm ap]} {
            set hh [expr {[scan $hh %d] % 12}]
            set mm [scan $mm %d]
        }
        set am [expr {$mm * 0.10472}]
        set ah [expr {($hh + $mm / 60.0) * 0.5236}]
        $c create line $cx $cy [expr {$cx + ($cr - 4) * sin($am)}] [expr {$cy - ($cr - 4) * cos($am)}] -fill $FI(paperink) -width 1
        $c create line $cx $cy [expr {$cx + ($cr - 7) * sin($ah)}] [expr {$cy - ($cr - 7) * cos($ah)}] -fill $FI(paperink) -width 2
        fr $c [expr {$cx - 1}] [expr {$cy - 1}] [expr {$cx + 1}] [expr {$cy + 1}] $FI(red)
        set ::fclockat [list $cx $cy $cr]
        # The tunnel: a housing with an opening.
        fshadow $c [expr {$mid - $tw}] [expr {$mid + $tw}] $fy
        fbox $c [expr {$mid - $tw}] $ht [expr {$mid + $tw}] $fy $P(mach) [fmix $P(mach) $P(edge) 0.55] $P(mach2) tunnel 3
        set oy [expr {$ht + 24 * $m}]
        fr $c [expr {$mid - $tw + 10 * $m}] $oy [expr {$mid + $tw - 10 * $m}] $by [fmix $P(mach2) $P(shade) 0.3] tunnel
        fr $c [expr {$mid - $tw + 10 * $m}] $oy [expr {$mid + $tw - 10 * $m}] [expr {$oy + 3}] $P(shade) tunnel
        # The status lights on the front, in the color of the lamp.
        set nl 6
        for {set k 0} {$k < $nl} {incr k} {
            set lx [expr {$mid - $tw + 14 * $m + $k * (2 * $tw - 28 * $m) / ($nl - 1)}]
            $c create oval [expr {$lx - 3}] [expr {$ht + 9 * $m - 3}] [expr {$lx + 3}] [expr {$ht + 9 * $m + 3}] -width 0 -fill $FI(lampoff) -tags [list tunnel cil$k]
        }
        set ::fcilights [list $nl $lc]
        set ::fciscan [dict create mid $mid y0 [expr {$oy + 3}] y1 $by r [expr {max(2, $tw - 16 * $m)}] col $lc]
        ftagfrom $c $m0 tunnel
        set k 0
        set n [llength $qa]
        set W [winfo width $c]
        if {$W < 200} { set W 780 }
        foreach who $qa {
            set qx [expr {$x0 + $cw + 8 * $u + $k * 15 * $u}]
            fworker $c $who $qx $fy $u 1
            $c itemconfigure wk$who-prop2 -fill $FI(paper)
            $c itemconfigure wk$who-prop1 -fill $FI(sil)
            # The bubble of the worker: a share of the free room of the row,
            # from the end of the gate (or its start when the gate is free).
            set fs [expr {$x0 + 8}]
            if {[dict exists $edges gate]} {
                lassign [dict get $edges gate] gx gw
                set fs [expr {[fstatus L] eq "qa" ? $gx + 8 : $gx + $gw + 8}]
            }
            set b0 [expr {$fs + $k * ($W - 8 - $fs) / double($n)}]
            set b1 [expr {$fs + ($k + 1) * ($W - 8 - $fs) / double($n) - 10}]
            set ::fqa($who) [list $b0 [expr {min($b1, $b0 + 230)}] $r]
            incr k
        }
    } else {
        # The flaps of the entry and the exit (the crates ride in front of them), then the scan beam.
        set oy [expr {$ht + 24 * $m}]
        foreach sx [list [expr {$mid - $tw + 10 * $m}] [expr {$mid + $tw - 18 * $m}]] {
            for {set j 0} {$j < 4} {incr j} {
                set fx [expr {$sx + $j * 2 * $m}]
                fr $c $fx $oy [expr {$fx + 1.5 * $m}] [expr {$oy + 0.35 * ($by - $oy)}] [fmix $FI(steel) $P(mach) 0.35] tunnel
            }
        }
        # The crates ride the belt in a queue. the world step moves them.
        set list [fget $ids ci]
        set ::fcix0 [expr {$x0 + 6}]
        set qn 0
        foreach who {W M L} { if {[fstatus $who] eq "qa"} { incr qn } }
        set ::fcispan [expr {max($::FCW + 4, $w - ($qn ? (21 + 15 * ($qn - 1)) * $u : 0) - $::FCW - 12)}]
        set n [llength $list]
        set slots [expr {max(1, min($n, int(($::fcispan + 4) / ($::FCW + 10))))}]
        set k 0
        foreach i $list {
            set base [expr {($k % $slots) * $::fcispan / double($slots)}]
            set x [expr {$::fcix0 + fmod($base + $::fphase * 0.6, $::fcispan)}]
            fcrate $c $x [expr {$by - $::FCH - ($k / $slots) * ($::FCH + 3)}] $i
            lappend ::fci $i $base
            set ::fcix($i) $x
            incr k
        }
        $c create polygon 0 0 1 1 2 2 -width 0 -fill [fmix $lc [fmix $P(mach2) $P(shade) 0.3] 0.93] -tags [list scanfan tunnel]
        $c create rectangle 0 0 1 1 -width 0 -fill [fmix $lc [fmix $P(mach2) $P(shade) 0.5] 0.45] -tags [list scanglow tunnel]
        $c create rectangle 0 0 1 1 -width 0 -fill [fmix $lc $FI(paper) 0.35] -tags [list scan tunnel]
        if {![llength $list]} {
            $c create text $mid [expr {$ht - 16 * $m}] -anchor s -text "the belt is empty" -font FS -fill $FI(text)
        }
        fscan
    }
}
proc fscan {} {
    # The scan beam sweeps over the opening, and the status lights run.
    if {![info exists ::fciscan]} return
    dict with ::fciscan {}
    set x [expr {round($mid + $r * sin($::fphase * 0.12))}]
    $::FC coords scan $x [expr {round($y0)}] [expr {$x + 2}] [expr {round($y1)}]
    $::FC coords scanglow [expr {$x - 3}] [expr {round($y0)}] [expr {$x + 5}] [expr {round($y1)}]
    $::FC coords scanfan [expr {$x - 2}] [expr {round($y0)}] [expr {$x + 4}] [expr {round($y0)}] [expr {$x + 14}] [expr {round($y1)}] [expr {$x - 12}] [expr {round($y1)}]
    lassign $::fcilights nl lc
    set on [expr {($::fphase / 3) % $nl}]
    for {set k 0} {$k < $nl} {incr k} { $::FC itemconfigure cil$k -fill [expr {$k == $on ? [fmix $lc $::FI(paper) 0.4] : [fmix $lc $::FI(lampoff) 0.6]}] }
}
interp alias {} frelstate {} floor::model::relstate

# The tag on the front of a bench, between its top and the belt: what
# is on the bench, as the number, the state ("waits" for the gate, "back"
# after a failure, "now" for the work of now), and the title of each crate, the crates that are
# not the work of now first (the bubble names that one). The lines that
# fit, the last one with "+N" for the rest. A line opens its crate.
proc fbenchtag {c who ids x0 x1 y0 y1} {
    global FI P
    if {![llength $ids] || $x1 - $x0 < 60} return
    set lh [font metrics FX -linespace]
    set fit [expr {int(($y1 - $y0 - 3) / $lh)}]
    if {$fit < 1} return
    set lines {}
    foreach e [floor::model::benchWords $::FLOOR $who] {
        foreach i $ids {
            set p $::fcrate($i)
            if {[dict get $e repo] eq [fget $p repo] && [dict get $e n] eq [fget $p n]} {
                # A crate over its estimate starts with a mark.
                set est [expr {[dict get $e now] ? [floor::model::workEst $::FLOOR $who] : [floor::model::prEst $p]}]
                set mk [expr {[dict size $est] && [dict get $est over] ? "▲ " : ""}]
                lappend lines [list $i "$mk[dict get $e n] [dict get {{in work} now {waits for the gate} waits {sent back} back} [dict get $e word]]: [plain [dict get $e t]]"]
            }
        }
    }
    if {![llength $lines]} return
    set chars [expr {max(8, int(($x1 - $x0 - 8) / double([font measure FX "n"])))}]
    # A narrow bench keeps the number and the title; the card has the state.
    if {$chars < 22} { set lines [lmap ln $lines { lassign $ln i text; list $i [regsub {^((?:▲ )?\S+) [^:]+: } $text {\1 }] }] }
    set n [llength $lines]
    set more [expr {$n > $fit ? $n - $fit + 1 : 0}]
    set lines [lrange $lines 0 [expr {min($n, $fit) - 1}]]
    set h [expr {[llength $lines] * $lh + 3}]
    set ink $FI(paperink)
    set paper [fmix $FI(paper) $P(mach) 0.08]
    fr $c [expr {$x0 + 2}] [expr {$y0 + 2}] [expr {$x1 + 2}] [expr {$y0 + $h + 2}] [fmix $P(shade) $P(mach) 0.4] [list benchtag$who]
    fr $c $x0 $y0 $x1 [expr {$y0 + $h}] $paper [list benchtag$who]
    set y [expr {$y0 + 1}]
    set k 0
    foreach ln $lines {
        incr k
        lassign $ln i text
        set tail [expr {$more && $k == [llength $lines] ? "  +[expr {$more - 1}]" : ""}]
        if {$tail eq "  +0"} { set tail "" }
        $c create text [expr {$x0 + 4}] $y -anchor nw -text "[fshort $text [expr {$chars - [string length $tail]}]]$tail" -font FX -fill $ink -tags [list benchtag$who btl$i]
        fhoverbind $c btl$i crate $i
        $c bind btl$i <Button-1> [list floorpick $i]
        set y [expr {$y + $lh}]
    }
}
