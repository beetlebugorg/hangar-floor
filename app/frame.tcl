# SPDX-License-Identifier: MIT
#
# The frame of the app: the heading, the notebook of the tabs, and the
# canvases of each tab.
# The procs of this file are in the global namespace of the app: they are
# the callbacks of Tk and share the state of the drawing.

# ---- the frame of the app ----
ttk::frame .top
ttk::label .top.title -text [ftitle] -style Title.TLabel
ttk::label .top.sub -text "" -style Soft.TLabel
ttk::label .top.keys -text "h l tabs   j k move   gg G   ^d ^u   za fold   / search" -style Soft.TLabel
pack .top.title -side left
pack .top.sub -side left -padx 14 -pady {8 0}
if {!$::SHARE} { pack .top.keys -side right -pady {8 0} }
pack .top -fill x -padx 16 -pady {12 6}
ttk::frame .body
pack .body -fill both -expand 1 -padx 12 -pady {0 12}
# The window has no side column: the tabs have the full width. The frame
# of the old column stays as a widget that is never shown, so the proc
# `side` still has a place to draw.
ttk::frame .body.side -width 350
ttk::notebook .nb
# The shared floor has no tabs: the notebook stays unseen, and the floor
# has a frame of its own.
if {$::SHARE} {
    ttk::frame .shf
    pack .shf -in .body -side left -fill both -expand 1
} else {
    pack .nb -in .body -side left -fill both -expand 1
}

proc scrolled {f} {
    global C
    canvas $f.c -background $C(bg) -highlightthickness 0 -yscrollincrement 1 -yscrollcommand [list $f.sb set] -takefocus 1
    ttk::scrollbar $f.sb -command [list $f.c yview]
    pack $f.sb -side right -fill y
    pack $f.c -side left -fill both -expand 1 -padx {4 0}
    # The wheel moves the view by pixels, with no rounding to lines.
    bind $f.c <MouseWheel> { %W yview scroll [expr {-(%D)}] units; break }
    bind $f.c <Next> { %W yview scroll [expr {[winfo height %W] - 60}] units }
    bind $f.c <Prior> { %W yview scroll [expr {-([winfo height %W] - 60)}] units }
    return $f.c
}

ttk::frame .nb.plan
.nb add .nb.plan -text "Plan"
canvas .nb.plan.head -background $C(bg) -highlightthickness 0 -height 34
pack .nb.plan.head -side top -fill x -padx {4 16}
set PH .nb.plan.head
set PC [scrolled .nb.plan]
# The floor: one canvas with no scroll bar. The wheel moves it when the
# window is too short for the floor.
ttk::frame .nb.floor
.nb add .nb.floor -text "Floor"
set FC [expr {$::SHARE ? ".shf.c" : ".nb.floor.c"}]
canvas $FC -background $C(bg) -highlightthickness 0 -yscrollincrement 1 -takefocus 1
pack $FC -fill both -expand 1 -padx 4
bind $FC <MouseWheel> { %W yview scroll [expr {-(%D)}] units; break }
ttk::frame .nb.ask
.nb add .nb.ask -text "Questions"
ttk::frame .nb.done
.nb add .nb.done -text "Done"
set DC [scrolled .nb.done]
ttk::frame .nb.r
.nb add .nb.r -text "River"
ttk::frame .nb.r.bar
foreach {val text} {all All merged Merged decision Decisions problem Problems you {For you}} {
    ttk::radiobutton .nb.r.bar.$val -text $text -value $val -variable ::filter -command redraw
    pack .nb.r.bar.$val -side left -padx {0 8}
}
ttk::entry .nb.r.bar.q -textvariable ::query -width 20
ttk::label .nb.r.bar.count -text "" -style Soft.TLabel
pack .nb.r.bar.q -side right
pack .nb.r.bar.count -side right -padx 8
pack .nb.r.bar -side top -fill x -padx 10 -pady {8 4}
trace add variable ::query write {apply {args { after cancel redraw; after 120 redraw }}}
set RC [scrolled .nb.r]
ttk::frame .nb.q
.nb add .nb.q -text "Sessions"
ttk::frame .nb.p
.nb add .nb.p -text "Pull requests"
ttk::treeview .nb.p.tv -columns {time repo num kind head} -show headings -yscrollcommand {.nb.p.sb set}
ttk::scrollbar .nb.p.sb -command {.nb.p.tv yview}
foreach {c text w anchor} {time When 150 w repo Repo 56 w num PR 56 e kind State 90 w head Entry 380 w} {
    .nb.p.tv heading $c -text $text -anchor $anchor -command [list sortby $c]
    .nb.p.tv column $c -width $w -anchor $anchor -stretch [expr {$c eq "head"}]
}
pack .nb.p.sb -side right -fill y -pady 8
pack .nb.p.tv -fill both -expand 1 -padx {8 0} -pady 8
