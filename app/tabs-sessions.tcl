# SPDX-License-Identifier: MIT
#
# The Sessions tab and the Pull requests tab.
# The procs of this file are in the global namespace of the app: they are
# the callbacks of Tk and share the state of the drawing.

# ---- the sessions and the pull requests ----
proc sessions {} {
    clear .nb.q
    set col 0
    dict for {who items} $::QUEUE {
        set f [ttk::frame .nb.q.c$col -style Card.TFrame -padding {14 10}]
        ttk::label $f.h -text [string toupper $who] -style CardHead.TLabel
        pack $f.h -anchor w -pady {0 4}
        set n 0
        foreach item $items {
            lassign $item state text
            set now [expr {$state eq "now"}]
            set row [ttk::frame $f.r$n -style Card.TFrame]
            ttk::label $row.m -text [expr {$now ? "▶" : [expr {$n + 1}]}] -width 2 -style CardMono.TLabel
            ttk::label $row.t -text [plain $text] -wraplength 250 -justify left -style [expr {$now ? "CardBold.TLabel" : "CardSoft.TLabel"}]
            pack $row.m -side left -anchor n -pady {1 0}
            pack $row.t -side left -anchor n -fill x
            pack $row -fill x -anchor w -pady 3
            incr n
        }
        grid $f -row 0 -column $col -sticky nsew -padx 4 -pady 10
        grid columnconfigure .nb.q $col -weight 1 -uniform q
        incr col
    }
}
set ::rows {}
set ::sortcol ""
set ::sortdir 1
proc prs {} {
    set ::rows {}
    set i -1
    set seq 0
    foreach e $::RIVER {
        incr i
        foreach ref [dict get $e refs] {
            lassign $ref repo num
            lappend ::rows [list "[dict get $e day], [dict get $e time]" $repo $num [string tolower $::LABEL([dict get $e kind])] [plain [dict get $e head]] $seq $i]
            incr seq
        }
    }
    fillrows
}
proc fillrows {} {
    .nb.p.tv delete [.nb.p.tv children {}]
    foreach r $::rows { .nb.p.tv insert {} end -id row[lindex $r 5] -values [lrange $r 0 4] }
}
proc sortby {c} {
    set idx [lsearch {time repo num kind head} $c]
    if {$c eq "time"} { set idx 5 }
    if {$::sortcol eq $c} { set ::sortdir [expr {-$::sortdir}] } else { set ::sortcol $c; set ::sortdir 1 }
    set opt [expr {$idx in {2 5} ? "-integer" : "-dictionary"}]
    set dir [expr {$::sortdir > 0 ? "-increasing" : "-decreasing"}]
    set ::rows [lsort $opt $dir -index $idx $::rows]
    fillrows
}
# A double click on a row opens its pull request; Enter shows its entry in the river.
proc prrow {} {
    set id [.nb.p.tv focus]
    foreach r $::rows { if {"row[lindex $r 5]" eq $id} { return $r } }
    return ""
}
proc openref {ref} {
    lassign $ref repo n
    fopenreq pr $repo $n
}
bind .nb.p.tv <Double-Button-1> { set r [prrow]; if {$r ne ""} { fopenreq pr [lindex $r 1] [lindex $r 2] } }
