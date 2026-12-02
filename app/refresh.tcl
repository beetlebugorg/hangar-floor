# SPDX-License-Identifier: MIT
#
# The refresh of each part after a change of the data, and the lazy
# drawing of the hidden tabs.
# The procs of this file are in the global namespace of the app: they are
# the callbacks of Tk and share the state of the drawing.

# Draws each part again from the data. The page calls it after each change.
proc refresh {} {
    fclean
    .top.title configure -text [ftitle]
    wm title . [ftitle]
    if {$::SHARE} {
        .top.sub configure -text "floor  ·  read-only"
        ffloorrefresh
        return
    }
    # The heading and the repos come from the data: "a and b", "a, b, and c".
    set r $::REPOS
    set names [floor::model::repoNames $r]
    .top.sub configure -text "[expr {$names ne "" ? "$names  ·  " : ""}]updated $::UPDATED"
    side
    questions
    # The other tabs draw again when they show: a hidden tab costs nothing.
    set ::tabstale {.nb.plan .nb.done .nb.r .nb.q .nb.p}
    tabfresh
    ffloorrefresh
}
proc tabfresh {} {
    set t [.nb select]
    set i [lsearch -exact $::tabstale $t]
    if {$i < 0} return
    set ::tabstale [lreplace $::tabstale $i $i]
    switch -- $t { .nb.plan plandraw .nb.done donedraw .nb.r redraw .nb.q sessions .nb.p prs }
}
set ::tabstale {}
