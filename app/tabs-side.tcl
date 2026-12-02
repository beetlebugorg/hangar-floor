# SPDX-License-Identifier: MIT
#
# The side column of the wide page: what waits for the owner, the test
# lines, and the queue of each session.
# The procs of this file are in the global namespace of the app: they are
# the callbacks of Tk and share the state of the drawing.

# ---- the side column: what waits for you, what is in test, the latest ----
proc card {w title {accent ""}} {
    ttk::frame $w -style Card.TFrame -padding {12 9}
    ttk::label $w.h -text $title -style CardHead.TLabel
    if {$accent ne ""} { $w.h configure -foreground $accent }
    pack $w.h -anchor w
    pack $w -fill x -pady {0 6}
    return $w
}
proc side {} {
    global C
    clear .body.side
    set n [openq]
    set w [card .body.side.you "WAITS FOR YOU  ·  $n" $C(you)]
    if {$n == 0} {
        ttk::label $w.none -text "Nothing waits for you." -style CardSoft.TLabel
        pack $w.none -anchor w -pady {5 0}
    }
    set i 0
    foreach q $::QUESTIONS {
        if {[dict get $q answer] ne ""} continue
        ttk::label $w.l$i -text [plain [dict get $q text]] -style Card.TLabel -wraplength 314 -justify left
        pack $w.l$i -anchor w -pady {5 0}
        bind $w.l$i <Button-1> { .nb select .nb.ask }
        incr i
    }
    if {$n > 0} {
        ttk::button $w.go -text "Answer" -command { .nb select .nb.ask }
        pack $w.go -anchor w -pady {8 0}
    }
    set w [card .body.side.test "IN TEST"]
    set i 0
    foreach item [expr {[dict exists $::NOW test] ? [dict get $::NOW test] : {}}] {
        ttk::label $w.l$i -text [plain $item] -style Card.TLabel -wraplength 314 -justify left
        pack $w.l$i -anchor w -pady {5 0}
        incr i
    }
    set w [card .body.side.latest "LATEST"]
    set n 0
    foreach e [lrange $::RIVER 0 5] {
        set row [ttk::frame $w.r$n -style Card.TFrame]
        canvas $row.d -width 12 -height 16 -background $C(card) -highlightthickness 0
        $row.d create oval 2 5 10 13 -fill $C([dict get $e kind]) -outline ""
        ttk::label $row.t -text "[dict get $e time]  [plain [dict get $e head]]" -style Card.TLabel -wraplength 290 -justify left
        pack $row.d -side left -anchor n
        pack $row.t -side left -anchor n -fill x
        pack $row -fill x -anchor w -pady {5 0}
        foreach x [list $row $row.d $row.t] { bind $x <Button-1> [list showentry $n] }
        incr n
    }
}
proc showentry {i} {
    set ::filter all; set ::query ""
    .nb select .nb.r
    redraw
    set ::sel $i
    set ::open($i) 1
    mark; reveal
    focus $::RC
}
