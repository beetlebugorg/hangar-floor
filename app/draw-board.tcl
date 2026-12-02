# SPDX-License-Identifier: MIT
#
# The flip board on the wall over the windows: its drawing and the flips
# of its flaps. The rows are pure (app/board.tcl).
# The procs of this file are in the global namespace of the app: they are
# the callbacks of Tk and share the state of the drawing.

# ---- the flip board: a split-flap display on the wall over the windows.
# A dark housing holds rows of cream flaps; each flap shows one letter and
# has a hinge line across its middle. A small lamp starts each value.
# When a value changes, each changed flap steps through some letters of
# the drum between its old and its new letter (at most five steps), the
# flaps start one frame apart from left to right, and each step shows the
# falling leaf for one frame. The steps run at thirty frames a second only
# while a flap moves; then the board is still. With reduced motion a value
# just changes. All the values come from ::FLOOR; each text is plain text.
array set ::fbshown {}
set ::fbflip {}
set ::fbticking 0
set ::fbt 0
set ::fbrot 0
set ::fbstat 0
set ::fbcells {}
set ::fbrotreq ""
set ::fboardy {0 0}
# The height of the strip of the board: three rows wide, two rows narrow.
interp alias {} fboardh {} floor::layout::boardHeight
interp alias {} fbpad {} floor::board::pad
proc fboard {c W y0 y1} {
    global FI P
    set ::fbcells {}
    set ::fbflip {}
    set ::fbticking 0
    set wide [expr {$W >= 760}]
    set pitch 13
    set fh 20
    set rowh 24
    set pad 12
    if {$wide} {
        set rows [list {merged "MERGED TODAY" 3 open "OPEN PRS" 3 gate "IN THE GATE" 3} {ci "CI" 7 release "NEXT RELEASE" 18 issues "ISSUES OPEN" 3} {rot "" 0}]
    } else {
        set rows [list {stat "" 0} {rot "" 0}]
    }
    set bw 0
    foreach r $rows {
        set w 0
        foreach {k lab n} $r { if {$n} { set w [expr {$w + 10 + ($lab ne "" ? [font measure FS $lab] + 6 : 0) + $n * $pitch + 20}] } }
        set bw [expr {max($bw, $w - 20)}]
    }
    set bw [expr {$wide ? min($W - 24, $bw + 2 * $pad) : $W - 24}]
    set bx0 [expr {round(($W - $bw) / 2.0)}]
    set bx1 [expr {$bx0 + $bw}]
    set bh [expr {[llength $rows] * $rowh + 12}]
    set by0 [expr {round(($y0 + $y1 - $bh) / 2.0) + 2}]
    set by1 [expr {$by0 + $bh}]
    # The wall, a ledge over the windows, two rods, and the housing.
    fr $c 0 $y0 $W $y1 $P(wall) board
    fr $c 0 [expr {$y1 - 4}] $W $y1 [fmix $P(pier) $P(shade) 0.4] board
    foreach x [list [expr {$bx0 + 30}] [expr {$bx1 - 30}]] {
        fr $c [expr {$x - 1}] $y0 [expr {$x + 1}] $by0 $P(shade) board
    }
    set house #1c1724
    fr $c [expr {$bx0 - 3}] [expr {$by0 - 3}] [expr {$bx1 + 3}] [expr {$by1 + 3}] [fmix $house $P(edge) 0.35] board
    fr $c $bx0 $by0 $bx1 $by1 $house board
    fr $c $bx0 $by0 $bx1 [expr {$by0 + 2}] [fmix $house $FI(paper) 0.12] board
    set nfill [expr {int(($bw - 2 * $pad - 10) / $pitch)}]
    set y [expr {$by0 + 6}]
    set flap #efe2c2
    set ink #2a2030
    foreach r $rows {
        set x [expr {$bx0 + $pad}]
        foreach {k lab n} $r {
            if {!$n} { set n [expr {min(44, $nfill)}] }
            set t [list board bd-$k]
            $c create oval $x [expr {$y + 7}] [expr {$x + 6}] [expr {$y + 13}] -width 0 -fill $FI(lampoff) -tags [concat $t bdl-$k]
            set x [expr {$x + 10}]
            if {$lab ne ""} {
                $c create text $x [expr {$y + 3}] -anchor nw -text $lab -font FS -fill $FI(text) -tags $t
                set x [expr {$x + [font measure FS $lab] + 6}]
            }
            set fx $x
            for {set i 0} {$i < $n} {incr i} {
                set a [expr {$fx + $i * $pitch}]
                $c create rectangle $a $y [expr {$a + $pitch - 1}] [expr {$y + $fh}] -width 0 -fill $flap -tags $t
                $c create text [expr {$a + ($pitch - 1) / 2.0}] [expr {$y + $fh / 2.0 + 1}] -anchor center -text " " -font FM -fill $ink -tags [concat $t flt-$k-$i]
                $c create rectangle -20 -20 -19 -19 -width 0 -fill [fmix $flap $ink 0.22] -tags [concat $t fll-$k-$i]
            }
            $c create line $fx [expr {$y + $fh / 2}] [expr {$fx + $n * $pitch}] [expr {$y + $fh / 2}] -fill [fmix $flap $ink 0.22] -tags $t
            lappend ::fbcells [list $k $n $fx $y]
            $c bind bd-$k <Button-1> [list fboardclick $k]
            set x [expr {$fx + $n * $pitch + 20}]
        }
        incr y $rowh
    }
    set ::fbbox [list $bx0 $by0 $bx1 $by1]
}
# The values of the board, from ::FLOOR.
proc fboardvals {} {
    # The values of the board from the data of now.
    floor::board::values $::FLOOR [ftitle]
}
# A path of letters from one flap letter to the next: at most five steps
# around the drum, the last one the new letter.
proc fbpath {a b} {
    # The letters of a flap from a to b, with a seeded count of steps.
    floor::board::path $a $b [frand]
}
proc fbdraw {k s} {
    set n [string length $s]
    for {set i 0} {$i < $n} {incr i} { $::FC itemconfigure flt-$k-$i -text [string index $s $i] }
}
# Sets the board to the values of now. With anim, the changed flaps flip.
proc fboardset {anim} {
    if {![llength $::fbcells] || ![winfo exists $::FC]} return
    set v [fboardvals]
    set rl [dict get $v rotlist]
    set rot [lindex $rl [expr {$::fbrot % [llength $rl]}]]
    dict set v rot [lindex $rot 0]
    set ::fbrotreq [lindex $rot 1]
    set sl [dict get $v statlist]
    dict set v stat [lindex $sl [expr {$::fbstat % [llength $sl]}]]
    set anim [expr {$anim && !$::REDUCED && [floorshown]}]
    set changed 0
    set xs 0
    foreach cell $::fbcells {
        lassign $cell k n fx fy
        set val [dict get $v $k]
        # A long name of a release drops its time, so the name stays whole.
        if {$k eq "release" && [string length $val] > $n} { set val [dict get $v release_short] }
        set new [fbpad [string toupper $val] $n]
        set old [expr {[info exists ::fbshown($k)] ? [fbpad $::fbshown($k) $n] : [string repeat " " $n]}]
        set ::fbshown($k) $new
        if {$new eq $old || !$anim} { fbdraw $k $new; continue }
        fbdraw $k $old
        for {set i 0} {$i < $n} {incr i} {
            set a [string index $old $i]
            set b [string index $new $i]
            if {$a eq $b} continue
            lappend ::fbflip [list $k $i [expr {$::fbt + 1 + $i}] [fbpath $a $b] $fx $fy]
            incr changed
        }
        set xs $fx
    }
    fbstatus
    if {$changed} {
        lassign $::fbbox bx0 by0 bx1 by1
        # A quiet floor (all off) makes no clack.
        if {!$::fquiet} { fsfx flap n [expr {min(16, $changed)}] x [fpan [expr {($bx0 + $bx1) / 2.0}]] }
        fbgo
    }
}
# The lamps of the cells: the color of CI, amber for a busy gate, the
# state of the release; the others glow a dim gold.
proc fbstatus {} {
    global FI
    set f $::FLOOR
    foreach cell $::fbcells {
        set k [lindex $cell 0]
        set col [fmix $FI(gold) $FI(lampoff) 0.5]
        switch -- $k {
            ci { set l [fget [fget $f lamps] ci]; set col [expr {$l eq "green" ? $FI(green) : ($l eq "amber" ? $FI(flame) : ($l eq "red" ? $FI(redhi) : $FI(lampoff)))}] }
            gate { if {[string trim $::fbshown(gate)] ni {"" 0}} { set col $FI(flame) } }
            release { set col [expr {[frelstate $f] eq "publishing" ? $FI(flame) : ($::fbshown(release) eq "" ? $FI(lampoff) : $FI(gold))}] }
        }
        $::FC itemconfigure bdl-$k -fill $col
    }
}
proc fbgo {} {
    if {$::fbticking || ![llength $::fbflip]} return
    set ::fbticking 1
    after 33 fbtick
}
proc fbtick {} {
    set ::fbticking 0
    if {![winfo exists $::FC]} return
    set c $::FC
    set done [expr {![floorshown]}]
    incr ::fbt
    set next {}
    foreach fl $::fbflip {
        lassign $fl k i start steps fx fy
        set e [expr {$::fbt - $start}]
        set ax [expr {$fx + $i * 13}]
        if {!$done && $e < 0} { lappend next $fl; continue }
        set s [expr {$e / 2}]
        if {$done || $s >= [llength $steps]} {
            $c itemconfigure flt-$k-$i -text [lindex $steps end]
            $c coords fll-$k-$i -20 -20 -19 -19
            continue
        }
        if {$e % 2 == 0} {
            # The leaf falls: the new letter under it, the old top over it.
            $c itemconfigure flt-$k-$i -text [lindex $steps $s]
            $c coords fll-$k-$i $ax $fy [expr {$ax + 12}] [expr {$fy + 10}]
        } else {
            $c coords fll-$k-$i $ax [expr {$fy + 8}] [expr {$ax + 12}] [expr {$fy + 11}]
        }
        lappend next $fl
    }
    set ::fbflip $next
    if {[llength $next]} { set ::fbticking 1; after 33 fbtick }
}
proc fboardclick {k} {
    switch -- $k {
        merged - open - gate - stat { if {!$::SHARE} { .nb select .nb.p } }
        release - issues { floormilestone }
        rot { if {[llength $::fbrotreq] == 3} { fopenreq {*}$::fbrotreq } }
    }
}
proc fboardcard {k} {
    set L {}
    set ms [expr {![catch {dict size [fget $::FLOOR milestones]} n] && $n > 0}]
    switch -- $k {
        merged {
            set num [floor::model::numbers $::FLOOR]
            lappend L [list "Merged today" FBB] [list "[dict get $num merged] pull requests merged today." FB]
            dict for {r n} [dict get $num by_repo] { lappend L [list "$r: $n" FB] }
        }
        open { lappend L [list "Open pull requests" FBB] [list "On the benches, in the gate, or back at a bench." FB] }
        gate { lappend L [list "In the gate" FBB] [list "The pull requests in the test tree now. The lamp is amber while the gate holds some." FB] }
        ci { lappend L [list "CI of main" FBB] [list "GREEN: passed. RUNNING: a run is in work. RED: it failed. IDLE: no run." FB] }
        release { lappend L [list "Next release" FBB] [list "The name of the release and the time the plane leaves (the end of QA)." FB] }
        issues { lappend L [list "Issues open" FBB] [list "The issues of the milestone of today: [floor::model::issueText [floor::model::numbers $::FLOOR]]." FB] }
        burn {
            set b [fget $::FLOOR burn]
            set f [floor::burn::forecast $b [floor::model::clock $::FLOOR]]
            lappend L [list "Burn-down of the day" FBB] [list [dict get $f text] FB]
            set ss [floor::burn::samples $b]
            if {[llength $ss]} {
                set s [lindex $ss end]
                lappend L [list "[dict get $s open] open, [dict get $s closed] closed, [dict get $s merged] PRs merged" FS]
            }
            if {[dict get $f rate] ne ""} { lappend L [list "pace: [dict get $f rate] issues each hour, over the last hours" FS] }
            # The open issues with no estimate are not in the open work.
            set ne [fget $b no_estimate]
            set k [fget $ne count 0]
            if {[dict exists $f work_min] && [string is integer -strict $k] && $k > 0} {
                set names [lmap e [fget $ne list] { expr {"[fget $e repo] [fget $e n]"} }]
                lappend L [list "[expr {$k == 1 ? "1 open issue has" : "$k open issues have"}] no estimate: [join $names {, }][expr {$k > [llength $names] ? ", and more" : ""}]" FS]
            }
            lappend L [list "thick: open  ·  thin: scope  ·  dashed: ideal  ·  dotted: forecast" FS]
            if {[dict get $f state] eq "cut"} {
                set cand [fget $b candidates]
                if {![catch {llength $cand} k] && $k > 0} {
                    lappend L [list "Open issues with no PR, to move to the next milestone (the owner decides):" FB]
                    foreach e [lrange $cand 0 7] { lappend L [list "[fget $e repo] [fget $e n]  [plain [fget $e t]]" FS] }
                    if {$k > 8} { lappend L [list "and [expr {$k - 8}] more" FS] }
                }
            }
        }
        stat { lappend L [list "The numbers of the floor" FBB] [list "Merged today, open PRs, in the gate, CI, the next release, and the issues open, one after the other." FB] }
        rot { lappend L [list "The turning line" FBB] [list "Every eight seconds: the last shipped PR, the weather, the sun, and the rows of the data." FB] }
    }
    if {$k in {merged open gate stat} && !$::SHARE} { lappend L [list "click for the list of pull requests" hint] }
    if {$k in {release issues} && $ms} { lappend L [list "click for the milestone" hint] }
    if {$k eq "rot" && [llength $::fbrotreq] == 3} { lappend L [list "click to open the pull request" hint] }
    return $L
}

# ---- the burn-down chart: a framed paper chart on the wall beside the
# board, when the data has the key burn and the wall has room. The x axis
# is the day, from the start of work to the end of QA, with a mark at the
# end of work. Lines: the scope (thin), the ideal line (dashed), the open
# issues (thick), and the forecast at the pace of the last hours (dotted,
# in the color of the state). The state is also a word and a mark, and
# the app gives its sentence to the page for a screen reader.
set ::fburntext ""
proc fburn {c W} {
    global FI P
    set b [fget $::FLOOR burn]
    if {[catch {dict size $b} n] || $n == 0} { fburnsay ""; return }
    set f [floor::burn::forecast $b [floor::model::clock $::FLOOR]]
    fburnsay [dict get $f text]
    lassign $::fbbox bx0 by0 bx1 by1
    lassign $::fboardy y0 y1
    set x0 [expr {$bx1 + 18}]
    set x1 [expr {min($W - 14, $x0 + 380)}]
    if {$x1 - $x0 < 150} {
        set x1 [expr {$bx0 - 18}]
        set x0 [expr {max(14, $x1 - 380)}]
        if {$x1 - $x0 < 150} return
    }
    set cy0 [expr {$y0 + 5}]
    set cy1 [expr {$y1 - 8}]
    if {$cy1 - $cy0 < 60} return
    set st [dict get $f state]
    set bg $FI([dict get {on_pace greenhi at_risk gold cut redhi none steelhi} $st])
    set fc $FI([dict get {on_pace greensh at_risk flame cut redsh none steel} $st])
    set ink $FI(paperink)
    # The frame, the paper, and the words of the state.
    fr $c [expr {$x0 - 3}] [expr {$cy0 - 3}] [expr {$x1 + 3}] [expr {$cy1 + 3}] $FI(woodsh) burn
    fr $c [expr {$x0 - 2}] [expr {$cy0 - 2}] [expr {$x1 + 2}] [expr {$cy1 + 2}] $FI(wood) burn
    fr $c $x0 $cy0 $x1 $cy1 $FI(paper) burn
    $c create text [expr {$x0 + 6}] [expr {$cy0 + 3}] -anchor nw -text "BURN-DOWN" -font FS -fill [fmix $ink $FI(paper) 0.35] -tags burn
    set tag [$c create text [expr {$x1 - 6}] [expr {$cy0 + 3}] -anchor ne -text "[dict get $f mark] [dict get $f word]" -font FS -fill $ink -tags burn]
    lassign [$c bbox $tag] la lb lr ld
    $c create rectangle [expr {$la - 3}] [expr {$lb - 1}] [expr {$lr + 3}] [expr {$ld + 1}] -width 0 -fill $bg -tags burn
    $c raise $tag
    fhoverbind $c burn board burn
    # The plot; a click opens the large chart (fburnbig).
    set times [expr {$cy1 - $ld > 70}]
    fburnplot $c $b $f [expr {$x0 + 8}] [expr {$ld + 6}] [expr {$x1 - 8}] [expr {$cy1 - 6}] burn $times $fc 1
    $c bind burn <Button-1> {fburnbig toggle}
}
# The plot of the burn-down in the box px0 py0 px1 py1, with the tag
# tag: the grid, the mark of the end of work, the ideal line, the scope,
# the open issues with their count of now, the forecast in the color fc,
# and with times 1 the times of the shift under it. k scales the lines.
proc fburnplot {c b f px0 py0 px1 py1 tag times fc k} {
    global FI P
    set ink $FI(paperink)
    set py1 [expr {$py1 - ($times ? [font metrics FX -linespace] + 2 : 0)}]
    set sc [floor::burn::scale $b]
    set t0 [dict get $sc t0]
    set t1 [dict get $sc t1]
    set top [dict get $sc top]
    if {![string is integer -strict $t0] || ![string is integer -strict $t1] || $t1 <= $t0 || $py1 - $py0 < 20} return
    set X [list apply {{px0 px1 t0 t1 t} { expr {$px0 + ($px1 - $px0) * double(min(max($t, $t0), $t1) - $t0) / ($t1 - $t0)} }} $px0 $px1 $t0 $t1]
    set Y [list apply {{py0 py1 top v} { expr {$py1 - ($py1 - $py0) * double($v) / $top} }} $py0 $py1 $top]
    set grid [fmix $FI(paper) $ink 0.18]
    $c create line $px0 $py1 $px1 $py1 -fill $grid -tags $tag
    $c create line $px0 $py0 $px0 $py1 -fill $grid -tags $tag
    # The top of the scale, in issues.
    if {$k > 1} { $c create text [expr {$px0 - 4}] $py0 -anchor ne -text $top -font FX -fill [fmix $ink $FI(paper) 0.35] -tags $tag }
    set we [fget $b work_end_s 0]
    set weok [expr {[string is integer -strict $we] && $we > $t0 && $we <= $t1}]
    if {$weok} {
        set xw [{*}$X $we]
        $c create line $xw $py0 $xw $py1 -fill $grid -dash {2 3} -tags $tag
    }
    set ss [floor::burn::samples $b]
    if {![llength $ss]} return
    # The ideal line: from the first open count to zero at the end of work.
    if {$weok} {
        $c create line [{*}$X $t0] [{*}$Y [dict get [lindex $ss 0] open]] [{*}$X $we] [{*}$Y 0] -fill [fmix $FI(paper) $ink 0.4] -dash {4 3} -width $k -tags $tag
    }
    set scope {}
    set open {}
    foreach s $ss {
        set x [{*}$X [dict get $s t]]
        lappend scope $x [{*}$Y [expr {[dict get $s open] + [dict get $s closed]}]]
        lappend open $x [{*}$Y [dict get $s open]]
    }
    if {[llength $open] == 2} { lappend scope {*}$scope; lappend open {*}$open }
    $c create line {*}$scope -fill [fmix $FI(paper) $ink 0.45] -width [expr {1.5 * $k}] -tags $tag
    $c create line {*}$open -fill $ink -width [expr {3 * $k}] -tags $tag
    # The open count of now at the end of its line.
    set last [lindex $ss end]
    $c create text [expr {[lindex $open end-1] + 4}] [expr {[lindex $open end] - 3}] -anchor sw -text [dict get $last open] -font [expr {$k > 1 ? "FBB" : "FS"}] -fill $ink -tags $tag
    if {$times} {
        # The ends first; the mark of the end of work only when it has room.
        set placed {}
        foreach {key anchor} {start_et nw qa_end_et ne work_end_et n} ks {start_s qa_end_s work_end_s} {
            set tt [fget $b $ks 0]
            set lbl [fget $b $key]
            if {$lbl eq "" || ![string is integer -strict $tt]} continue
            set xx [expr {$anchor eq "nw" ? $px0 : ($anchor eq "ne" ? $px1 : [{*}$X $tt])}]
            set id [$c create text $xx [expr {$py1 + 3}] -anchor $anchor -text [expr {$key eq "work_end_et" ? "QA $lbl" : $lbl}] -font FX -fill [fmix $ink $FI(paper) 0.35] -tags $tag]
            lassign [$c bbox $id] a1 - a2 -
            foreach p $placed { lassign $p b1 b2; if {$a1 < $b2 + 6 && $a2 > $b1 - 6} { $c delete $id; set id "" } }
            if {$id ne ""} { lappend placed [list $a1 $a2] }
        }
    }
    set from [dict get $f from]
    if {[llength $from] == 2} {
        lassign $from lt lo
        set rate [dict get $f rate]
        set end [expr {$rate > 0 ? min($t1, $lt + $lo / ($rate / 3600.0)) : $t1}]
        set eo [expr {$rate > 0 ? max(0, $lo - $rate * ($end - $lt) / 3600.0) : $lo}]
        if {$end > $lt} { $c create line [{*}$X $lt] [{*}$Y $lo] [{*}$X $end] [{*}$Y $eo] -fill $fc -width [expr {3 * $k}] -dash {3 3} -tags $tag }
    }
}
# The large chart: a click on the small chart opens it under the board,
# with the sentence of the forecast and the times of the shift; a click on
# it closes it. It stays open when the floor draws again.
set ::fburnopen 0
proc fburnbig {what} {
    global FI P
    set c $::FC
    $c delete burnbig
    if {$what eq "toggle"} { set ::fburnopen [expr {!$::fburnopen}] }
    if {!$::fburnopen} return
    set b [fget $::FLOOR burn]
    if {[catch {dict size $b} n] || $n == 0} { set ::fburnopen 0; return }
    set f [floor::burn::forecast $b [floor::model::clock $::FLOOR]]
    set st [dict get $f state]
    set bg $FI([dict get {on_pace greenhi at_risk gold cut redhi none steelhi} $st])
    set fc $FI([dict get {on_pace greensh at_risk flame cut redsh none steel} $st])
    set W [winfo width $c]
    lassign $::fboardy y0 y1
    set w [expr {min($W - 32, 640)}]
    set h 300
    set x0 [expr {round(($W - $w) / 2.0)}]
    set x1 [expr {$x0 + $w}]
    set cy0 [expr {round($y1 + 8)}]
    set cy1 [expr {$cy0 + $h}]
    set ink $FI(paperink)
    fr $c [expr {$x0 + 4}] [expr {$cy0 + 4}] [expr {$x1 + 4}] [expr {$cy1 + 4}] [fmix $P(shade) $P(wall) 0.35] burnbig
    fr $c [expr {$x0 - 3}] [expr {$cy0 - 3}] [expr {$x1 + 3}] [expr {$cy1 + 3}] $FI(woodsh) burnbig
    fr $c [expr {$x0 - 2}] [expr {$cy0 - 2}] [expr {$x1 + 2}] [expr {$cy1 + 2}] $FI(wood) burnbig
    fr $c $x0 $cy0 $x1 $cy1 $FI(paper) burnbig
    $c create text [expr {$x0 + 12}] [expr {$cy0 + 10}] -anchor nw -text "Burn-down of the day" -font FBB -fill $ink -tags burnbig
    set tg [$c create text [expr {$x1 - 12}] [expr {$cy0 + 10}] -anchor ne -text "[dict get $f mark] [dict get $f word]" -font FBB -fill $ink -tags burnbig]
    lassign [$c bbox $tg] la lb lr ld
    $c create rectangle [expr {$la - 4}] [expr {$lb - 2}] [expr {$lr + 4}] [expr {$ld + 2}] -width 0 -fill $bg -tags burnbig
    $c raise $tg
    set tx [$c create text [expr {$x0 + 12}] [expr {$ld + 6}] -anchor nw -width [expr {$w - 24}] -text [dict get $f text] -font FB -fill $ink -tags burnbig]
    set ty [lindex [$c bbox $tx] 3]
    set ky [expr {$cy1 - 10}]
    $c create text [expr {$x0 + 12}] $ky -anchor sw -text "thick: open  ·  thin: scope  ·  dashed: ideal  ·  dotted: forecast  ·  click to close" -font FX -fill [fmix $ink $FI(paper) 0.35] -tags burnbig
    fburnplot $c $b $f [expr {$x0 + 32}] [expr {$ty + 10}] [expr {$x1 - 30}] [expr {$ky - [font metrics FX -linespace] - 6}] burnbig 1 $fc 1.5
    $c raise burnbig
    $c bind burnbig <Button-1> {fburnbig toggle}
}
# The sentence of the forecast to the page, for a screen reader, when it changes.
proc fburnsay {text} {
    if {$text eq $::fburntext} return
    set ::fburntext $text
    tojs status text $text
}
