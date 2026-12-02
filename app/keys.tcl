# SPDX-License-Identifier: MIT
#
# The keys of the app: the keys of vim in each tab, and the keys of the
# shared floor.
# The procs of this file are in the global namespace of the app: they are
# the callbacks of Tk and share the state of the drawing.

# ---- the keys of vim, in each tab ----
#   h l, gt gT, 1-7   the tab          j k        down and up
#   gg G              top and bottom   ^d ^u ^f ^b  half and full pages
#   za, Enter         fold             zM zR      close and open each entry
#   / n N             search and the next and the previous match
set ::pend ""
proc tabfocus {} {
    tabfresh
    if {[.nb select] eq ".nb.floor" && $::fstale} { floordraw }
    switch -- [.nb select] { .nb.plan { focus $::PC } .nb.floor { focus $::FC; floorgo } .nb.done { focus $::DC } .nb.r { focus $::RC } .nb.p { focus .nb.p.tv } default { focus .nb } }
}
bind .nb <<NotebookTabChanged>> tabfocus
proc tabstep {d} {
    set n [.nb index end]
    .nb select [expr {([.nb index current] + $d + $n) % $n}]
}
# The canvas of the current tab, or "" for a tab with no canvas.
proc curcanvas {} {
    if {$::SHARE} { return $::FC }
    switch -- [.nb select] { .nb.plan { return $::PC } .nb.floor { return $::FC } .nb.done { return $::DC } .nb.r { return $::RC } }
    return ""
}
proc page {frac} {
    set c [curcanvas]
    if {$c eq ""} return
    $c yview scroll [expr {int([winfo height $c] * $frac)}] units
}
proc rowstep {d} {
    set tv .nb.p.tv
    set ids [$tv children {}]
    if {[llength $ids] == 0} return
    set n [lsearch -exact $ids [$tv focus]]
    set n [expr {max(0, min([llength $ids] - 1, $n + $d))}]
    set id [lindex $ids $n]
    $tv focus $id; $tv selection set $id; $tv see $id
}
proc ends {where} {
    set tab [.nb select]
    if {$tab eq ".nb.r" && [llength $::shown]} {
        set ::sel [lindex $::shown [expr {$where eq "top" ? 0 : "end"}]]
        mark
        if {$where eq "top"} { $::RC yview moveto 0 } else { reveal }
    } elseif {$tab eq ".nb.p"} {
        rowstep [expr {$where eq "top" ? -100000 : 100000}]
    } else {
        set c [curcanvas]
        if {$c ne ""} { $c yview moveto [expr {$where eq "top" ? 0 : 1}] }
    }
}
proc vim {w key} {
    if {[winfo class $w] in {TEntry Entry}} return
    if {$::SHARE} { sharekey $key; return }
    set tab [.nb select]
    set p $::pend
    set ::pend ""
    if {$p eq "g"} {
        switch -- $key { g { ends top } t { tabstep 1 } T { tabstep -1 } }
        return
    }
    if {$p eq "z"} {
        if {$tab eq ".nb.r"} { switch -- $key { a { fold $::sel } o { set ::open($::sel) 0; fold $::sel } c { set ::open($::sel) 1; fold $::sel } M { foldall 0 } R { foldall 1 } } }
        return
    }
    switch -- $key {
        g - z { set ::pend $key }
        h - Left { tabstep -1 }
        l - Right { tabstep 1 }
        1 - 2 - 3 - 4 - 5 - 6 - 7 { .nb select [expr {$key - 1}] }
        j - Down - n { if {$tab eq ".nb.r"} { step 1 } elseif {$tab eq ".nb.p"} { rowstep 1 } else { set c [curcanvas]; if {$c ne ""} { $c yview scroll 60 units } } }
        k - Up - N { if {$tab eq ".nb.r"} { step -1 } elseif {$tab eq ".nb.p"} { rowstep -1 } else { set c [curcanvas]; if {$c ne ""} { $c yview scroll -60 units } } }
        G - End { ends bottom }
        Home { ends top }
        m { floorsound }
        M { floormusic }
        s { floorstyle }
        plus - equal { floorvol [expr {min(4, $::fvol + 1)}] }
        minus { floorvol [expr {max(1, $::fvol - 1)}] }
        o { if {$tab eq ".nb.p"} { set r [prrow]; if {$r ne ""} { fopenreq pr [lindex $r 1] [lindex $r 2] } } }
        Return - space { if {$tab eq ".nb.floor" && $::fpfocus >= 0} { fpactivate } elseif {$tab eq ".nb.floor"} { if {$::fsel ne ""} { flooropen $::fsel } } elseif {$tab eq ".nb.r"} { fold $::sel } elseif {$tab eq ".nb.p"} { set r [prrow]; if {$r ne ""} { showentry [lindex $r 6] } } }
        slash { .nb select .nb.r; after 30 { focus .nb.r.bar.q } }
    }
}
# The keys of the shared floor: m (sound), M (music), s (the style of
# the sound), j k and the arrows (move), gg G
# Home End, and Enter (open the selected crate). No key changes a tab.
proc sharekey {key} {
    set p $::pend
    set ::pend ""
    if {$p eq "g"} { if {$key eq "g"} { $::FC yview moveto 0 }; return }
    switch -- $key {
        g { set ::pend g }
        m { floorsound }
        M { floormusic }
        s { floorstyle }
        plus - equal { floorvol [expr {min(4, $::fvol + 1)}] }
        minus { floorvol [expr {max(1, $::fvol - 1)}] }
        j - Down { $::FC yview scroll 60 units }
        k - Up { $::FC yview scroll -60 units }
        G - End { $::FC yview moveto 1 }
        Home { $::FC yview moveto 0 }
        Return - space { if {$::fpfocus >= 0} { fpactivate } elseif {$::fsel ne ""} { flooropen $::fsel } }
    }
}
bind all <KeyPress> { vim %W %K }
bind all <Control-d> { page 0.5 }
bind all <Control-u> { page -0.5 }
bind all <Control-f> { page 0.9 }
bind all <Control-b> { page -0.9 }
