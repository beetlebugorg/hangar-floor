# SPDX-License-Identifier: MIT
#
# The hover cards of the floor: a short delay, then a paper card with
# the words of the item under the pointer.
# The procs of this file are in the global namespace of the app: they are
# the callbacks of Tk and share the state of the drawing.

# ---- the hover cards: a short delay, then a panel next to the pointer.
proc fhoverbind {c tag kind key} {
    $c bind $tag <Enter> [list floorenter $kind $key %x %y]
    $c bind $tag <Motion> [list floormotion %x %y]
    $c bind $tag <Leave> [list floorleave $kind $key]
}
proc floorenter {kind key x y} {
    if {$kind eq "crate"} { floorhover $key 1 }
    after cancel $::fcardjob
    set ::fcardpt [list $x $y]
    set ::fcardkey "$kind $key"
    $::FC delete card
    set ::fcardjob [after 150 [list fcardshow $kind $key]]
}
proc floormotion {x y} { set ::fcardpt [list $x $y] }
proc floorleave {kind key} {
    if {$kind eq "crate"} { floorhover $key 0 }
    # The leave of an item can come after the enter of the next one.
    if {$::fcardkey ne "$kind $key"} return
    set ::fcardkey ""
    after cancel $::fcardjob
    $::FC delete card
}
set ::fcardjob ""
set ::fcardkey ""
set ::fcardpt {0 0}
proc fstagewords {p} {
    set rel [fget $::FLOOR release]
    switch -- [fget $p stage] {
        gate { return "at the test press" }
        ci { return "on the CI belt" }
        shipped { return [expr {$rel eq "" ? "shipped" : "shipped in $rel"}] }
        back { return "sent back to the bench" }
        dock { return "open at the dock" }
        default { return "on the bench of [fwho [fget $p who]]" }
    }
}
proc flampwords {key {lamp -}} {
    if {$lamp eq "-"} {
        set note [fget [fget $::FLOOR lamp_notes] $key]
        if {$note ne ""} { return $note }
        set lamp [fget [fget $::FLOOR lamps] $key]
    }
    switch -- $lamp {
        green { return [expr {$key eq "gate" ? "the gate is open: the checks pass" : "the runs pass"}] }
        amber { return [expr {$key eq "gate" ? "the gate is busy" : "a run is busy"}] }
        red { return "a check failed" }
    }
    return "idle"
}
proc fnext {who} {
    if {$::SHARE} { return "" }
    set name [fwho $who]
    if {[catch {dict size $::QUEUE}]} { return "" }
    dict for {sess items} $::QUEUE {
        if {[string first [string tolower $name] [string tolower $sess]] != 0} continue
        foreach item $items { if {[lindex $item 0] eq "next"} { return [plain [lindex $item 1]] } }
    }
    return ""
}
proc fdur {s} {
    set s [expr {max(0, $s)}]
    set h [expr {$s / 3600}]
    set m [expr {($s % 3600) / 60}]
    if {$h > 0} { return "$h h $m min" }
    return "$m min"
}
proc fcardlines {kind key} {
    set f $::FLOOR
    set L {}
    switch -- $kind {
        board { return [fboardcard $key] }
        crate {
            if {![info exists ::fcrate($key)]} { return {} }
            set p $::fcrate($key)
            lappend L [list "[fget $p repo] [fget $p n]" FBB]
            lappend L [list [plain [fget $p t]] FB]
            if {[fget $p kind] eq "issue"} {
                lappend L [list "an open issue of today" FS]
            } else {
                lappend L [list "[fwho [fget $p who]]  ·  [fstagewords $p]" FS]
                set since [fget $p since_s 0]
                set now [fget $f now 0]
                if {[string is integer -strict $since] && $since > 0 && [string is integer -strict $now] && $now > $since} { lappend L [list "for [fdur [expr {$now - $since}]]" FS] }
                if {[fget $p note] ne ""} { lappend L [list [plain [fget $p note]] FS] }
                # The estimate: the time used of the work of now, else the
                # estimate and the actual time of the PR.
                set ref [floor::model::workRef $f [fget $p who]]
                set est {}
                if {[dict size $ref] && [dict get $ref repo] eq [fget $p repo] && [dict get $ref n] eq [fget $p n]} { set est [floor::model::workEst $f [fget $p who]] }
                if {![dict size $est]} { set est [floor::model::prEst $p] }
                if {[dict size $est]} { lappend L [list [dict get $est text] FS] }
            }
            lappend L [list "click to open" hint]
        }
        helper {
            lassign [split $key -] who k
            set h [lindex [floor::model::helpers $f $who] $k]
            if {$h eq ""} { return {} }
            lappend L [list "A helper of [fwho $who]" FBB]
            if {[dict get $h t] ne ""} { lappend L [list "now: [plain [dict get $h t]]" FB] }
            if {[dict get $h repo] ne ""} { lappend L [list "[dict get $h repo] [dict get $h n]" FS] }
            lappend L [list "a build agent of the session; it reports to [fwho $who]" FS]
        }
        worker {
            lappend L [list "[fwho $key] session[expr {$key eq "L" ? ", the coordinator" : ""}]" FBB]
            switch -- [fstatus $key] {
                off { lappend L [list "stopped for the day" FB] }
                qa { lappend L [list "runs the QA pass" FB] }
            }
            set now [fnow $key]
            lappend L [list "now: [expr {$now eq "" ? "nothing in work" : $now}]" FB]
            set est [floor::model::workEst $f $key]
            if {[dict size $est]} { lappend L [list "time: [dict get $est text]" FS] }
            set nx [fnext $key]
            if {$nx ne ""} { lappend L [list "next: $nx" FS] }
        }
        press {
            # The press of gate key: its name, its lamp, its run, and its crates.
            set g [lindex $::fgates $key]
            if {$g eq ""} { return {} }
            set label [dict get $g label]
            lappend L [list [expr {$label eq "" ? "The test press" : "The gate $label"}] FBB]
            if {[dict get $g note] ne ""} {
                lappend L [list [plain [dict get $g note]] FB]
            } else {
                lappend L [list [flampwords gate [dict get $g lamp]] FB]
            }
            set run [floor::model::runText $g [fget $f now 0]]
            if {$run ne ""} { lappend L [list "checks $run" FS] }
            if {[dict get $g failed] ne ""} { lappend L [list "failed: [dict get $g failed]" FS] }
            lappend L [list "[llength [lindex $::fgateids $key]] at this gate" FS]
        }
        ci {
            lappend L [list "CI: one runner" FBB]
            lappend L [list [flampwords ci] FB]
            lappend L [list "[llength [fget $::fids ci]] on the belt" FS]
        }
        ship {
            set rel [fget $f release]
            lappend L [list [expr {$rel eq "" ? "The release crate" : $rel}] FBB]
            lappend L [list "[llength [fget $::fids shipped]] shipped today" FB]
            set qe [fget [fget $f shift] qa_end_et]
            set rs [frelstate $f]
            lappend L [list [dict get {idle "the plane waits on the tarmac" building "the plane waits on the tarmac" publishing "the plane is ready to go" released "the plane left"} $rs] FS]
            if {$qe ne "" && $rs in {idle building}} { lappend L [list "it leaves at $qe" FS] }
        }
        shift {
            set sh [fget $f shift]
            lappend L [list "The shift, Eastern time" FBB]
            lappend L [list "work until [fget $sh work_end_et]" FB]
            lappend L [list "QA until [fget $sh qa_end_et], then the plane leaves" FB]
            set now [fget $f now 0]
            set we [fget $sh work_end_s 0]
            set qe [fget $sh qa_end_s 0]
            if {[string is integer -strict $now] && [string is integer -strict $we] && [string is integer -strict $qe] && $now > 0 && $we > 0} {
                if {$now < $we} { lappend L [list "[fdur [expr {$we - $now}]] until QA" FS] } \
                elseif {$now < $qe} { lappend L [list "[fdur [expr {$qe - $now}]] until the plane leaves" FS] } \
                else { lappend L [list "the shift is over" FS] }
            }
        }
        office {
            if {$::SHARE} {
                lappend L [list "The office" FBB]
                lappend L [list "The owner of [ftitle] works here." FB]
                return $L
            }
            set n [openq]
            lappend L [list "The office" FBB]
            lappend L [list [expr {$n == 0 ? "no question waits" : ($n == 1 ? "1 question waits" : "$n questions wait")}] FB]
            foreach q $::QUESTIONS { if {[dict get $q answer] eq ""} { lappend L [list [plain [dict get $q text]] FS]; break } }
            if {$n} { lappend L [list "click to answer" hint] }
        }
        tarmac {
            lappend L [list "The tarmac" FBB]
            lappend L [list [dict get {idle "the cargo plane of the release waits here" building "the cargo plane of the release waits here" publishing "the plane is ready to go" released "the plane left; the tarmac is empty"} [frelstate $f]] FB]
            set w [fget $f weather]
            if {[string is double -strict [fget $w wind_mph]]} { lappend L [list "wind [expr {round([fget $w wind_mph])}] mph[expr {[string is double -strict [fget $w wind_dir]] ? " from [expr {round([fget $w wind_dir])}]°" : ""}]" FS] }
        }
        sky {
            set w [fget $f weather]
            set parts {}
            if {[dict size $w] > 0} {
                set first [fget $w text]
                if {$first eq ""} { set first [string totitle [dict get $::WX kind]] }
                if {[string is double -strict [fget $w temp_f]]} { append first ", [expr {round([fget $w temp_f])}] °F" }
                if {[string is double -strict [fget $w wind_mph]]} { append first ", wind [expr {round([fget $w wind_mph])}] mph" }
                lappend parts $first
                if {[fget $w place] ne ""} { lappend parts [fget $w place] }
                if {[fget $w at_et] ne ""} { lappend parts "observed [fget $w at_et]" }
                lappend L [list [join $parts "  ·  "] FBB]
            } else {
                lappend L [list "The sky" FBB]
            }
            set sky [fget $f sky]
            if {[fget $sky rise_et] ne ""} { lappend L [list "sunrise [fget $sky rise_et], sunset [fget $sky set_et][expr {[fget $sky place] ne "" ? ", [fget $sky place]" : ""}]" FB] }
        }
        dock {
            lappend L [list "The dock" FBB]
            lappend L [list "Issues of the milestone of today: [floor::model::issueText [floor::model::numbers $f]]" FB]
            if {[dict size [fget $f milestones]] > 0} { lappend L [list "click for the milestone" hint] }
        }
    }
    return $L
}
proc fcardshow {kind key} {
    global FI P
    set c $::FC
    $c delete card
    set L [fcardlines $kind $key]
    if {![llength $L]} return
    set W [winfo width $c]
    set H [winfo height $c]
    lassign $::fcardpt px py
    catch { set px [$c canvasx $px]; set py [$c canvasy $py] }
    set cw [expr {min(300, $W - 24)}]
    set y 0
    set ids {}
    foreach ln $L {
        lassign $ln text font
        set col $FI(paperink)
        if {$font eq "FS"} { set col [fmix $FI(paperink) $FI(paper) 0.3] }
        if {$font eq "hint"} { set font FS; set col $FI(warmsh) }
        set id [$c create text 0 $y -anchor nw -width [expr {$cw - 24}] -text $text -font $font -fill $col -tags card]
        lappend ids $id
        set y [expr {[lindex [$c bbox $id] 3] + 3}]
    }
    lassign [$c bbox card] a b r d
    set w [expr {$r - $a + 24}]
    set h [expr {$d - $b + 20}]
    # The first place, of four around the pointer, that covers no worker.
    set H [lindex [$c cget -scrollregion] 3]
    if {$H eq ""} { set H [winfo height $c] }
    set boxes {}
    foreach who {W M L} { set b [$c bbox wk$who]; if {[llength $b] == 4} { lappend boxes $b } }
    set best ""
    set heads 1e9
    foreach b $boxes { set heads [expr {min($heads, [lindex $b 1])}] }
    foreach {cx cy} [list [expr {$px + 16}] [expr {$py + 18}] [expr {$px - 16 - $w}] [expr {$py + 18}] [expr {$px + 16}] [expr {$py - 14 - $h}] [expr {$px - 16 - $w}] [expr {$py - 14 - $h}] \
            [expr {$px + 16}] [expr {$heads - $h - 14}] [expr {$px - 16 - $w}] [expr {$heads - $h - 14}]] {
        set cx [expr {max(8, min($W - 8 - $w, $cx))}]
        set cy [expr {max(8, min($H - 8 - $h, $cy))}]
        if {$best eq ""} { set best [list $cx $cy] }
        set hit 0
        foreach b $boxes {
            lassign $b b0 b1 b2 b3
            if {$cx - 2 < $b2 && $cx + $w + 6 > $b0 && $cy - 2 < $b3 && $cy + $h + 6 > $b1} { set hit 1; break }
        }
        if {!$hit} { set best [list $cx $cy]; break }
    }
    lassign $best x yy
    fpanelr $c [expr {$x + 4}] [expr {$yy + 4}] [expr {$x + $w + 4}] [expr {$yy + $h + 4}] 3 [fmix $P(shade) $P(ground) 0.2] card
    fpanelr $c $x $yy [expr {$x + $w}] [expr {$yy + $h}] 3 $FI(paper) card
    $c create polygon {*}[fpanel $x $yy [expr {$x + $w}] [expr {$yy + $h}]] -fill "" -outline [fmix $FI(paperink) $FI(paper) 0.35] -width 1 -tags card
    fr $c [expr {$x + 3}] [expr {$yy + 1}] [expr {$x + $w - 3}] [expr {$yy + 3}] $FI(gold) card
    foreach id $ids { $c raise $id; $c move $id [expr {$x + 12}] [expr {$yy + 10}] }
}
