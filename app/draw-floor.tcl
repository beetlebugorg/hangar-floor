# SPDX-License-Identifier: MIT
#
# The drawing of the whole floor from the data and the layout
# (app/layout.tcl). It runs on a change of the data or of the size.
# The procs of this file are in the global namespace of the app: they are
# the callbacks of Tk and share the state of the drawing.

proc floordraw {} {
    if {$::SHARE} { .top.sub configure -text [expr {[winfo width .] < 560 ? "read-only" : "floor  ·  read-only"}] }
    if {[catch {floorpaint $::FC} err]} { puts "floor: $err" }
}
proc floorpaint {c} {
    global FI FCW FCH
    $c delete all
    set ::fslides {}
    set ::fci {}
    set ::flamps {}
    set ::fpulse {}
    set ::frows {}
    array unset ::fcrate
    array unset ::fwk
    array unset ::fbub
    array unset ::fdesk
    array unset ::fspot
    set ::fskyids {}
    array unset ::fqa
    set ::fquiet [expr {[fstatus W] eq "off" && [fstatus M] eq "off" && [fstatus L] eq "off"}]
    set n 0
    foreach w {W M L} { if {[fstatus $w] ne "off"} { incr n } }
    set ::fcalm [expr {$n <= 1}]
    array unset ::fcarry
    array unset ::fcarry0
    array unset ::fhoming
    array unset ::fbenchx
    catch {unset ::fpress}
    catch {unset ::fciscan}
    set W [winfo width $c]
    if {$W < 200} { set W 780 }
    set H [winfo height $c]
    if {$H < 200} { set H 600 }
    set f $::FLOOR
    if {[catch {dict size $f}]} { set f {} }
    set ::fdarkpaint [fdark $f]
    set ::fsig [fsignature]
    set ::fstale 0
    fpalette $::fdarkpaint
    fweather $f
    $c configure -background $::P(ground)
    # The crates, in groups by place, and the issue boxes of the dock.
    set ids {}
    set i 0
    set prs [fget $f prs]
    if {[catch {llength $prs}]} { set prs {} }
    foreach p $prs {
        if {[catch {dict size $p}]} continue
        dict set p kind pr
        set ::fcrate($i) $p
        set st [fget $p stage]
        set who [fget $p who]
        if {$who ni {W M L}} { set who L }
        switch -- $st {
            back { set g back-$who }
            gate - ci - shipped { set g $st }
            default { set g [expr {$who eq "L" ? "gate" : "bench-$who"}] }
        }
        dict lappend ids $g $i
        incr i
    }
    set iss [fget $f issues]
    if {[catch {llength $iss}]} { set iss {} }
    foreach p $iss {
        if {[catch {dict size $p}]} continue
        dict set p kind issue
        dict set p stage dock
        set ::fcrate($i) $p
        dict lappend ids dock $i
        incr i
    }
    set ::fids $ids
    # The crate that you clicked keeps its line, with its new stage.
    set ::fsel ""
    set ::finfo ""
    foreach {k p} [array get ::fcrate] {
        if {"[fget $p kind][fget $p repo]#[fget $p n]" eq $::fselkey} { set ::fsel $k; set ::finfo [finfo $p] }
    }
    # The talk, oldest first. A message that is new since the last drawing plays now.
    set talk [fget $f talk]
    if {[catch {llength $talk}]} { set talk {} }
    set ::ftalk {}
    foreach m [lreverse $talk] { if {![catch {dict size $m}]} { lappend ::ftalk $m } }
    # Each entry plays one time, when it is new. On the first drawing only
    # the newest one or two entries younger than ten minutes play (with no
    # sound); older entries are lines of the log only. Nothing loops.
    set now [fget $f now 0]
    set young {}
    foreach m $::ftalk {
        set key [ftalkkey $m]
        if {[dict exists $::ftalkseen $key]} continue
        dict set ::ftalkseen $key 1
        if {$::fready} {
            fxqueue $m [floorshown]
        } else {
            set at [fget $m at_s 0]
            if {[string is integer -strict $at] && [string is integer -strict $now] && $at > 0 && $now - $at <= 600 && $now - $at >= -60} { lappend young $m }
        }
    }
    foreach m [lrange $young end-1 end] { fxqueue $m 0 }
    # The plane of the release takes off one time, when the state turns to
    # released while the floor shows (not on the first drawing).
    set rst [frelstate $f]
    if {$::fready && $::fplanestate ne "" && $::fplanestate ne "released" && $rst eq "released" && [floorshown]} { fherostart }
    set ::fplanestate $rst
    if {[info exists ::fhero]} { dict set ::fhero dx 0 }
    # The layout. A row is one street of the hall: the windows (top to
    # sill), a band for the signs and the bubbles, the workers, and the
    # floor. The unit u comes from the width of a bench, so the people are
    # as big as the room allows. A narrow canvas has three rows and scrolls.
    set ::fgates [floor::model::gates $f]
    set ::fplatetop ""
    array unset ::fgaugebox
    set L [floor::layout::rows $W $H [llength $::fgates]]
    set hud [dict get $L hud]
    set ::fhudh $hud
    set foot [dict get $L foot]
    set ::fboardy [dict get $L board]
    set H [dict get $L H]
    set u [dict get $L u]
    set ::fu $u
    set ::FCW [expr {round(max(42, min(60, 16 * $u)))}]
    set ::FCH [expr {round($::FCW * 0.55)}]
    set ::FCF [expr {$::FCW >= 54 ? "FBB" : "FS"}]
    set n 0
    foreach r [dict get $L rows] {
        lassign [fhall $c 0 $W [dict get $r top] [dict get $r sill] [dict get $r fy] [dict get $r bot] $u [dict get $r seed]] sill chord pw np
        dict set r chord $chord
        if {$n > 0} { fr $c 0 [expr {[dict get $r top] - 6}] $W [dict get $r top] [fmix $::P(pier) $::P(shade) 0.35] }
        lappend ::frows $r
        incr n
    }
    set ::frow0 [lindex $::frows 0]
    # The flip board on the wall over the windows.
    # The flip board on the wall over the windows: the values of the last
    # drawing first, then the flaps flip to the new ones (not on the first drawing).
    fboard $c $W {*}$::fboardy
    fburn $c $W
    fboardset [expr {$::fready && [floorshown]}]
    # Lamps and signs, then the backs of the stations, the belts, and the fronts.
    set li 0
    foreach r $::frows {
        dict with r {}
        set ly [expr {$sill + 44}]
        dict for {kind e} $edges {
            lassign $e x0 w
            set xs [expr {$kind eq "bench" ? [list [expr {$x0 + $w / 4.0 + 34}] [expr {$x0 + 3 * $w / 4.0 + 20}]] : [list [expr {$x0 + $w * 0.6}]]}]
            set owners [dict get {bench {W M} gate {L} ci {-} ship {-} dock {-}} $kind]
            if {$kind ni {dock}} {
                foreach lx $xs who $owners {
                    # A lamp over a station whose worker is off is dark; the quiet night has low lamps.
                    set level [expr {$who ne "-" && [fstatus $who] eq "off" ? 0 : ($::fquiet ? 0.35 : 1)}]
                    flamp $c $lx $sill $ly $fy $u [incr li] $level
                }
            }
        }
    }
    foreach r $::frows {
        dict with r {}
        dict for {kind e} $edges { lassign $e x0 w; fst_$kind $c back $x0 $w $r $f $ids }
        # The main belt: from the benches (or the gate) to the release crate.
        set bx0 [expr {[dict exists $edges bench] ? [lindex [dict get $edges bench] 0] + 6 : 6}]
        set bx1 [expr {[dict exists $edges ship] ? [lindex [dict get $edges ship] 0] + 8 : $W - 6}]
        fbelt $c $bx0 $bx1 $by $fy $bu
        dict for {kind e} $edges { lassign $e x0 w; fst_$kind $c front $x0 $w $r $f $ids }
        # The return belt, and the rejected crates on it, each under its bench.
        if {[dict exists $edges bench]} {
            lassign [dict get $edges bench] x0 w
            set rx1 [expr {[dict exists $edges gate] ? [lindex [dict get $edges gate] 0] + [lindex [dict get $edges gate] 1] - 10 : $x0 + $w - 8}]
            fretbelt $c [expr {$x0 + 6}] $rx1 $ret $bu
            set half [expr {$w / 2.0}]
            foreach who {W M L} k {0 1 2} {
                set list [fget $ids back-$who]
                if {![llength $list]} continue
                if {$who eq "L"} { set a [expr {$rx1 - 2 * ($FCW + 3)}]; set b [expr {$rx1 - 4}] } else { set a [expr {$x0 + $k * $half + 6 + 25 * $u}]; set b [expr {$x0 + ($k + 1) * $half - 8}] }
                fstack $c $list $a $b $ret 1
            }
        }
    }
    foreach r $::frows {
        dict for {kind e} [dict get $r edges] {
            lassign $e x0 w
            if {$kind eq "dock"} continue
            set name [dict get {dock DOCK bench BENCHES gate GATE ci CI ship SHIPPING} $kind]
            fsign $c [expr {$x0 + 10}] [expr {[dict get $r sill] + 6}] $name
        }
    }
    # The pointers: hover cards for the machines, the workers, and the office.
    foreach who {W M L} {
        if {[info exists ::fwk($who)]} {
            dict set ::fwk($who) d0 [dict get $::fwk($who) d]
            dict set ::fwk($who) mode [fwmode $who]
            fhoverbind $c wk$who worker $who
            fhoverbind $c bub$who worker $who
        }
    }
    # The bubbles: the item in work of each session, over its head.
    foreach who {W M L} {
        set st [fstatus $who]
        set home [expr {$who eq "L" ? "gate" : "bench"}]
        foreach r $::frows { if {[dict exists $r edges $home]} { set rr $r } }
        if {$st eq "qa" && [info exists ::fqa($who)]} {
            # At the shipping bay: the bubble over the spot of the QA pass.
            lassign $::fqa($who) bx0 bx1 rq
            set ::fbub($who) [list $bx0 $bx1 [expr {[dict get $rq head] - 12}] [expr {[dict get $rq sill] + 34}]]
            fbubbleof $who work [fnow $who]
            continue
        }
        if {$who eq "L"} {
            lassign [dict get $rr edges gate] x0 ww
            set bx0 [expr {$x0 + 8}]
            set bx1 [expr {$x0 + $ww - 8}]
        } else {
            lassign [dict get $rr edges bench] x0 ww
            set half [expr {$ww / 2.0}]
            set bx0 [expr {$x0 + ($who eq "M" ? $half : 0) + 8}]
            set bx1 [expr {$bx0 + $half - 16}]
        }
        if {$st eq "off"} {
            # Stopped for the day: a note card where the bubble would be.
            fnote $c $who $bx0 $bx1 [expr {[dict get $rr head] - 12}] [expr {[dict get $rr sill] + 34}]
            continue
        }
        if {![info exists ::fwk($who)]} continue
        set by1 [expr {[dict get $rr head] - 12}]
        # The bubble of the coordinator stays over the plates of the gates.
        # With more than one gate, the gauge of the coordinator is at its right.
        if {$who eq "L" && [llength $::fgates] > 1} { set bx1 [expr {$bx1 - 84}] }
        if {$who eq "L" && $::fplatetop ne ""} { set by1 [expr {max([dict get $rr sill] + 80, min($by1, $::fplatetop - 4))}] }
        set ::fbub($who) [list $bx0 $bx1 $by1 [expr {[dict get $rr sill] + 34}]]
        fbubbleof $who work [fnow $who]
    }
    if {$::fx ne ""} fxcreate
    foreach who {W M L} { fpose $who }
    foreach t {gauge ram ramhead pressbody} { fhoverbind $c $t press $::fgatemain }
    for {set k 0} {$k < [llength $::fgates]} {incr k} { if {$k != $::fgatemain} { fhoverbind $c pressbody$k press $k } }
    foreach t {scan tunnel} { fhoverbind $c $t ci 0 }
    fhoverbind $c shipbox ship 0
    fhoverbind $c plane ship 0
    foreach t {tarmac windsock apronlight} { fhoverbind $c $t tarmac 0 }
    fhoverbind $c office office 0
    fhoverbind $c docksign dock 0
    fhoverbind $c shift shift 0
    foreach cell $::fbcells { fhoverbind $c bd-[lindex $cell 0] board [lindex $cell 0] }
    fhoverbind $c skyband sky 0
    fhoverbind $c sun sky 0
    foreach k [array names ::fcrate] { fhoverbind $c c$k crate $k }
    # The top bar, and the lines under the scene: the crate you clicked and the talk.
    fhud $c $W $f $hud
    set fy0 [dict get [lindex $::frows end] fy]
    set ty [expr {$H - $foot + 8}]
    set ::fhint [expr {$W >= 600 && !$::SHARE ? "Click a crate for its pull request, or the office for the questions." : "Click a crate for its pull request."}]
    set ::finfopos [list 14 $ty [expr {$W - 28}]]
    finfoshow
    set k 0
    foreach m [lrange [lreverse $::ftalk] 0 1] {
        set y [expr {$ty + 18 + $k * 17}]
        set x 14
        if {[fget $m kind] eq "file"} {
            fr $c $x [expr {$y + 2}] [expr {$x + 8}] [expr {$y + 13}] $FI(paper)
            fr $c [expr {$x + 2}] [expr {$y + 5}] [expr {$x + 6}] [expr {$y + 6}] $FI(dim)
            fr $c [expr {$x + 2}] [expr {$y + 8}] [expr {$x + 6}] [expr {$y + 9}] $FI(dim)
        } else {
            $c create oval [expr {$x + 1}] [expr {$y + 5}] [expr {$x + 7}] [expr {$y + 11}] -width 0 -fill $FI(gold)
        }
        set to [fget $m to]
        set line "[fget $m at_et]  [fwho [fget $m from]] → [expr {$to eq "all" ? "all" : [fwho $to]}]:  [fget $m text]"
        $c create text [expr {$x + 14}] $y -anchor nw -text [fshort $line [expr {int(($W - 40) / 7.6)}]] -font FS -fill [expr {$k ? $FI(dim) : $FI(text)}]
        incr k
    }
    # The pool of particles, over the scene.
    for {set k 0} {$k < 28} {incr k} { $c create rectangle -9 -9 -8 -8 -width 0 -fill $FI(gold) -tags [list part p$k]; set ::fpcolor($k) $FI(gold) }
    set ::fparts {}
    set ::fpshown 0
    $c raise bub
    $c raise card
    # The sounds of real events: a new question. A first drawing is silent.
    set q [openq]
    if {$::fready && $q > $::fqopen && $::fqopen >= 0} { fsfx letter x 0.05 }
    # A short motif when a worker starts a new item (not on the first drawing).
    foreach who {W M L} {
        set item [fnow $who]
        if {$::fready && $item ne "" && [info exists ::fitem($who)] && $::fitem($who) ne $item && [fstatus $who] ne "off" && [info exists ::fwk($who)]} {
            fsfx start who $who x [fpan [dict get $::fwk($who) x]]
        }
        set ::fitem($who) $item
    }
    set ::fqopen $q
    set ::fready 1
    # The large burn-down chart, when it is open, over all of the scene.
    # The helpers stand in front of the next station.
    $c raise helper
    fburnbig draw
    fsnaptext $c
    $c configure -scrollregion [list 0 0 $W $H]
    floorgo
}
bind $FC <Configure> { after cancel floordraw; after 60 floordraw }
# Tab and Shift-Tab move the focus through the sound panel; Escape leaves it.
bind $FC <Tab> { fpfocusstep 1; break }
bind $FC <Shift-Tab> { fpfocusstep -1; break }
catch { bind $FC <ISO_Left_Tab> { fpfocusstep -1; break } }
bind $FC <Escape> { if {$::fpfocus >= 0} { set ::fpfocus -1; fsoundbtnre } }
bind $FC <ButtonPress-1> { set ::fdrag [list %y 0] }
bind $FC <B1-Motion> { floordrag %y }
bind $FC <ButtonRelease-1> { unset -nocomplain ::fdrag }

# Each text of the scene on whole pixels: a text at a half pixel is soft,
# and two texts of one row at 10.4 and 10.6 do not share a baseline.
proc fsnaptext {c} {
    foreach id [$c find all] {
        if {[$c type $id] ne "text"} continue
        set xy [$c coords $id]
        if {[llength $xy] != 2} continue
        lassign $xy x y
        set rx [expr {round($x)}]
        set ry [expr {round($y)}]
        if {$rx != $x || $ry != $y} { $c coords $id $rx $ry }
    }
}
