# SPDX-License-Identifier: MIT
#
# The River tab: the events of the work on a canvas, with a filter, a
# search, folds, and links of the refs.
# The procs of this file are in the global namespace of the app: they are
# the callbacks of Tk and share the state of the drawing.

# ---- the river, drawn on a canvas ----
proc visible {e} {
    set k [dict get $e kind]
    switch -- $::filter {
        all {}
        problem { if {$k ni {problem fixed}} { return 0 } }
        decision { if {$k ni {decision design}} { return 0 } }
        default { if {$k ne $::filter} { return 0 } }
    }
    set q [string tolower [string trim $::query]]
    if {$q eq ""} { return 1 }
    set hay "[dict get $e head] [join [dict get $e body] { }] [join [dict get $e refs] { }]"
    return [expr {[string first $q [string tolower $hay]] >= 0}]
}
proc redraw {} {
    global RC C LABEL
    set c $RC
    $c delete all
    set W [winfo width $c]
    if {$W < 200} { set W 700 }
    set rail 122
    set tx 146
    set tw [expr {$W - $tx - 20}]
    set y 10
    set day ""
    set ::shown {}
    array unset ::ypos
    set first -1
    set last 0
    set i -1
    foreach e $::RIVER {
        incr i
        if {![visible $e]} continue
        lappend ::shown $i
        if {[dict get $e day] ne $day} {
            set day [dict get $e day]
            incr y 8
            $c create text 14 $y -anchor nw -text [string toupper $day] -font FS -fill $C(soft)
            incr y 26
        }
        set top $y
        set k [dict get $e kind]
        set tag e$i
        $c create text [expr {$rail - 16}] [expr {$y + 2}] -anchor ne -text [dict get $e time] -font FM -fill $C(soft) -tags $tag
        set dy [expr {$y + 9}]
        if {$first < 0} { set first $dy }
        set last $dy
        $c create oval [expr {$rail - 5}] [expr {$dy - 5}] [expr {$rail + 5}] [expr {$dy + 5}] -fill $C($k) -outline $C(bg) -width 2 -tags [list $tag dot]
        set id [$c create text [expr {$tx + 7}] [expr {$y + 3}] -anchor nw -text $LABEL($k) -font FS -fill $C($k) -tags $tag]
        lassign [$c bbox $id] x1 y1 x2 y2
        $c create rectangle [expr {$x1 - 6}] [expr {$y1 - 2}] [expr {$x2 + 6}] [expr {$y2 + 2}] -fill $C(t-$k) -outline "" -tags [list $tag chip]
        $c raise $id
        # Each ref ("lumen 41") is a link: a click opens its pull request.
        set rx [expr {$x2 + 16}]
        set rk 0
        foreach ref [dict get $e refs] {
            if {$rk} {
                set sid [$c create text $rx [expr {$y + 3}] -anchor nw -text "·" -font FM -fill $C(soft) -tags $tag]
                set rx [expr {[lindex [$c bbox $sid] 2] + 6}]
            }
            set rt ref$i-$rk
            set rid [$c create text $rx [expr {$y + 3}] -anchor nw -text $ref -font FM -fill $C(soft) -tags [list $tag ref $rt]]
            $c bind $rt <Button-1> [list openref $ref]
            $c bind $rt <Enter> [list $c itemconfigure $rt -fill $C(ink)]
            $c bind $rt <Leave> [list $c itemconfigure $rt -fill $C(soft)]
            set rx [expr {[lindex [$c bbox $rid] 2] + 6}]
            incr rk
        }
        incr y 30
        set id [$c create text $tx $y -anchor nw -width $tw -text [plain [dict get $e head]] -font FH -fill $C(ink) -tags $tag]
        set y [expr {[lindex [$c bbox $id] 3] + 5}]
        if {[info exists ::open($i)] && !$::open($i)} {
            $c create text $tx $y -anchor nw -text "+ [llength [dict get $e body]] more" -font FM -fill $C(soft) -tags $tag
            incr y 20
        } else {
            foreach p [dict get $e body] {
                set id [$c create text $tx $y -anchor nw -width $tw -text [plain $p] -font FB -fill $C(ink) -tags $tag]
                set y [expr {[lindex [$c bbox $id] 3] + 10}]
            }
        }
        set ::ypos($i) [list $top $y]
        $c bind $tag <Button-1> [list pick $i]
        incr y 24
    }
    if {[llength $::shown] == 0} {
        $c create text $tx 40 -anchor nw -text "No entry matches." -font FB -fill $C(soft)
        set y 100
    } else {
        $c create line $rail $first $rail $last -fill $C(rule) -width 2 -tags railline
        $c lower railline
    }
    $c configure -scrollregion [list 0 0 $W [expr {$y + 20}]]
    .nb.r.bar.count configure -text "[llength $::shown] of [llength $::RIVER]"
    if {$::sel ni $::shown} { set ::sel [lindex $::shown 0] }
    mark
}
proc mark {} {
    global RC C
    $RC delete selmark
    if {$::sel eq "" || ![info exists ::ypos($::sel)]} return
    lassign $::ypos($::sel) y1 y2
    set W [winfo width $RC]
    $RC create rectangle 132 [expr {$y1 - 8}] [expr {$W - 8}] [expr {$y2 + 6}] -fill $C(sel) -outline "" -tags selmark
    $RC create rectangle 132 [expr {$y1 - 8}] 136 [expr {$y2 + 6}] -fill $C([dict get [lindex $::RIVER $::sel] kind]) -outline "" -tags selmark
    $RC lower selmark
}
proc reveal {} {
    global RC
    if {![info exists ::ypos($::sel)]} return
    lassign $::ypos($::sel) y1 y2
    set total [lindex [$RC cget -scrollregion] 3]
    set h [winfo height $RC]
    set topv [expr {[lindex [$RC yview] 0] * $total}]
    if {$y1 - 30 < $topv} {
        $RC yview moveto [expr {max(0, $y1 - 30) / double($total)}]
    } elseif {$y2 + 20 > $topv + $h} {
        $RC yview moveto [expr {($y2 + 20 - $h) / double($total)}]
    }
}
proc pick {i} {
    if {$i == $::sel} { fold $i; return }
    set ::sel $i
    mark
    focus $::RC
}
proc fold {i} {
    set ::open($i) [expr {[info exists ::open($i)] ? !$::open($i) : 0}]
    set f [lindex [$::RC yview] 0]
    redraw
    $::RC yview moveto $f
    reveal
}
proc step {d} {
    set n [lsearch -exact $::shown $::sel]
    set n [expr {max(0, min([llength $::shown] - 1, $n + $d))}]
    set ::sel [lindex $::shown $n]
    mark
    reveal
}
proc foldall {v} {
    foreach i $::shown { set ::open($i) $v }
    redraw
    reveal
}
bind $RC <Configure> { after cancel redraw; after 60 redraw }
bind .nb.r.bar.q <Escape> { set ::query ""; focus $::RC }
bind .nb.r.bar.q <Return> { focus $::RC }
