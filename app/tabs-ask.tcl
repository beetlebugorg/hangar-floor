# SPDX-License-Identifier: MIT
#
# The Questions tab: the open questions with their answers, and a
# message to the coordinator. A read-only page shows no controls.
# The procs of this file are in the global namespace of the app: they are
# the callbacks of Tk and share the state of the drawing.

# ---- questions and messages: the way back to the coordinator ----
proc answer {id text} {
    if {$::SHARE || $::READONLY} return
    set text [string trim $text]
    if {$text eq ""} return
    tojs answer id $id text $text
}
proc send {} {
    if {$::SHARE || $::READONLY} return
    set text [string trim $::say]
    if {$text eq ""} return
    tojs say text $text
    set ::say ""
}
proc questions {} {
    global C
    clear .nb.ask
    set f .nb.ask
    set n 0
    set open 0
    foreach q $::QUESTIONS {
        if {[dict get $q answer] ne ""} continue
        incr open
        set id [dict get $q id]
        set w [ttk::frame $f.q$n -style Card.TFrame -padding {14 10}]
        ttk::label $w.h -text "[string toupper [dict get $q from]]  ·  [dict get $q time]" -style CardHead.TLabel -foreground $C(you)
        ttk::label $w.t -text [plain [dict get $q text]] -style CardBold.TLabel -wraplength 760 -justify left
        pack $w.h -anchor w
        pack $w.t -anchor w -pady {4 8}
        # A read-only page shows the options as text, with no controls.
        if {$::READONLY} {
            ttk::label $w.ro -text "Options: [join [dict get $q options] {  ·  }]\n[expr {$::ROTEXT ne "" ? $::ROTEXT : "Answers work in the Claude artifact. This page only shows the question."}]" -style CardSoft.TLabel -wraplength 760 -justify left
            pack $w.ro -anchor w
            pack $w -fill x -padx 10 -pady {10 0}
            incr n
            continue
        }
        ttk::frame $w.o -style Card.TFrame
        set k 0
        foreach opt [dict get $q options] {
            ttk::button $w.o.b$k -text $opt -command [list answer $id $opt]
            pack $w.o.b$k -side left -padx {0 8}
            incr k
        }
        pack $w.o -anchor w
        ttk::frame $w.e -style Card.TFrame
        if {![info exists ::ans($id)]} { set ::ans($id) "" }
        ttk::entry $w.e.in -textvariable ::ans($id) -width 52
        ttk::button $w.e.go -text "Send answer" -command "answer [list $id] \$::ans($id)"
        bind $w.e.in <Return> "answer [list $id] \$::ans($id)"
        pack $w.e.in -side left
        pack $w.e.go -side left -padx 8
        pack $w.e -anchor w -pady {8 0}
        pack $w -fill x -padx 10 -pady {10 0}
        incr n
    }
    if {$open == 0} {
        ttk::label $f.none -text "No open question. Decisions that come up appear here, with buttons for the answers." -style Soft.TLabel
        pack $f.none -anchor w -padx 14 -pady {14 4}
    }
    # A message of your own to the coordinator.
    set w [ttk::frame $f.say -style Card.TFrame -padding {14 10}]
    ttk::label $w.h -text "MESSAGE TO THE COORDINATOR" -style CardHead.TLabel
    pack $w.h -anchor w
    if {$::READONLY} {
        # No entry on a read-only page.
        ttk::label $w.note -text [expr {$::ROTEXT ne "" ? $::ROTEXT : "Answers and messages work in the Claude artifact. This copy of the page is read-only."}] -style CardSoft.TLabel
        pack $w.note -anchor w -pady {6 0}
    } else {
        ttk::frame $w.e -style Card.TFrame
        ttk::entry $w.e.in -textvariable ::say -width 64
        ttk::button $w.e.go -text "Send" -command send
        bind $w.e.in <Return> send
        pack $w.e.in -side left
        pack $w.e.go -side left -padx 8
        ttk::label $w.note -text "The coordinator reads answers and messages at its next step, most often in a few minutes." -style CardSoft.TLabel
        pack $w.e -anchor w -pady {6 4}
        pack $w.note -anchor w
    }
    set k 0
    foreach m [lrange $::INBOX 0 4] {
        ttk::label $w.m$k -text "[dict get $m time]  you: [dict get $m text]" -style Card.TLabel -wraplength 760 -justify left
        pack $w.m$k -anchor w -pady {6 0}
        if {[dict get $m reply] ne ""} {
            ttk::label $w.r$k -text "      [dict get $m reply]" -style CardSoft.TLabel -wraplength 740 -justify left
            pack $w.r$k -anchor w
        }
        incr k
    }
    pack $w -fill x -padx 10 -pady {14 0}
    # The answers that you gave.
    set k 0
    foreach q $::QUESTIONS {
        if {[dict get $q answer] eq "" || $k >= 6} continue
        if {$k == 0} {
            ttk::label $f.ah -text "ANSWERED" -style Soft.TLabel
            pack $f.ah -anchor w -padx 14 -pady {16 2}
        }
        ttk::label $f.a$k -text "[plain [dict get $q text]]  →  [dict get $q answer]" -style Soft.TLabel -wraplength 800 -justify left
        pack $f.a$k -anchor w -padx 14 -pady 2
        incr k
    }
    .nb tab .nb.ask -text [expr {$open ? "Questions · $open" : "Questions"}]
}
