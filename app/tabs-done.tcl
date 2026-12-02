# SPDX-License-Identifier: MIT
#
# The Done tab: the done items of the plan by day and theme.
# The procs of this file are in the global namespace of the app: they are
# the callbacks of Tk and share the state of the drawing.

# ---- what is done, by day and theme ----
proc donedraw {} {
    global DC C
    set c $DC
    $c delete all
    set W [winfo width $c]
    if {$W < 300} { set W 780 }
    set days {}
    foreach it $::PLAN {
        if {[dict get $it s] ne "done"} continue
        set d [dict get $it d]
        if {$d ni $days} { lappend days $d }
    }
    set y 10
    foreach d $days {
        set n 0
        foreach it $::PLAN { if {[dict get $it s] eq "done" && [dict get $it d] eq $d} { incr n } }
        $c create text 14 $y -anchor nw -text "[string toupper $d]  ·  $n" -font FS -fill $C(soft)
        incr y 26
        foreach th $::THEMES {
            set first 1
            foreach it $::PLAN {
                if {[dict get $it s] ne "done" || [dict get $it d] ne $d || [dict get $it th] ne $th} continue
                if {$first} {
                    $c create text 14 [expr {$y + 1}] -anchor nw -width 176 -text $th -font FBB -fill $C(ink)
                    set first 0
                }
                $c create text 204 $y -anchor nw -text "✓" -font FBB -fill $C(merged)
                set id [$c create text 228 $y -anchor nw -width [expr {$W - 252}] -text [plain [dict get $it t]] -font FB -fill $C(ink)]
                set y [expr {[lindex [$c bbox $id] 3] + 9}]
            }
            if {!$first} {
                $c create line 14 [expr {$y + 2}] [expr {$W - 10}] [expr {$y + 2}] -fill $C(rule)
                incr y 10
            }
        }
        incr y 14
    }
    $c configure -scrollregion [list 0 0 $W [expr {$y + 30}]]
}
bind $DC <Configure> { after cancel donedraw; after 60 donedraw }
