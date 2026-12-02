# SPDX-License-Identifier: MIT
#
# The Plan tab: a row for each theme and a column for each horizon.
# The procs of this file are in the global namespace of the app: they are
# the callbacks of Tk and share the state of the drawing.

# ---- the plan: a row for each theme, a column for each horizon ----
proc whocolor {who} {
    global C
    switch -- $who { W { return $C(decision) } M { return $C(design) } L { return $C(fixed) } default { return $C(soft) } }
}
proc plandraw {} {
    global PC PH C HORIZON
    set c $PC
    $c delete all
    $PH delete all
    set W [winfo width $c]
    if {$W < 300} { set W 780 }
    set x0 12
    set tcol 158
    set cw [expr {($W - $x0 - $tcol - 10) / 4.0}]
    set n 0
    foreach {key title} $HORIZON {
        set x [expr {$x0 + $tcol + $cw * $n}]
        $PH create text [expr {$x + 8}] 9 -anchor nw -text $title -font FS -fill [expr {$key eq "now" ? $C(ink) : $C(soft)}]
        incr n
    }
    $PH create line $x0 32 [expr {$W - 6}] 32 -fill $C(rule) -width 2
    set y 8
    set band 0
    foreach th $::THEMES {
        set top $y
        set rowbottom [expr {$y + 50}]
        set n 0
        foreach {key title} $HORIZON {
            set x [expr {$x0 + $tcol + $cw * $n + 8}]
            set cy [expr {$y + 8}]
            foreach it $::PLAN {
                if {[dict get $it th] ne $th || [dict get $it s] ne $key} continue
                $c create rectangle $x [expr {$cy + 4}] [expr {$x + 5}] [expr {$cy + 18}] -fill [whocolor [dict get $it who]] -outline ""
                set id [$c create text [expr {$x + 13}] $cy -anchor nw -width [expr {$cw - 30}] -text [plain [dict get $it t]] \
                    -font [expr {$key eq "now" ? "FBB" : "FB"}] -fill $C(ink)]
                set cy [expr {[lindex [$c bbox $id] 3] + 12}]
            }
            if {$cy > $rowbottom} { set rowbottom $cy }
            incr n
        }
        incr rowbottom 6
        if {$band} { $c lower [$c create rectangle $x0 $top [expr {$W - 6}] $rowbottom -fill $C(card) -outline ""] }
        set band [expr {!$band}]
        $c create text [expr {$x0 + 8}] [expr {$top + 8}] -anchor nw -width [expr {$tcol - 14}] -text $th -font FBB -fill $C(ink)
        set done 0
        foreach it $::PLAN { if {[dict get $it th] eq $th && [dict get $it s] eq "done"} { incr done } }
        $c create text [expr {$x0 + 8}] [expr {$rowbottom - 22}] -anchor nw -text "$done done" -font FM -fill $C(merged)
        for {set n 1} {$n < 4} {incr n} {
            set x [expr {$x0 + $tcol + $cw * $n}]
            $c create line $x [expr {$top + 4}] $x [expr {$rowbottom - 4}] -fill $C(rule)
        }
        set y $rowbottom
    }
    incr y 14
    set x [expr {$x0 + 8}]
    foreach {who text} [list L "[fwho L], coordinator" W "[fwho W] session" M "[fwho M] session"] {
        $c create rectangle $x [expr {$y + 3}] [expr {$x + 4}] [expr {$y + 13}] -fill [whocolor $who] -outline ""
        set id [$c create text [expr {$x + 10}] $y -anchor nw -text $text -font FM -fill $C(soft)]
        set x [expr {[lindex [$c bbox $id] 2] + 20}]
    }
    $c configure -scrollregion [list 0 0 $W [expr {$y + 40}]]
}
bind $PC <Configure> { after cancel plandraw; after 60 plandraw }
