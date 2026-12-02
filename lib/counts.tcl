# SPDX-License-Identifier: MIT
#
# The numbers of the day of the floor, from the lists of GitHub, so that
# no session types them. The tool skills/hangar-floor/assets/counts.tcl
# runs gh and gives these procs its rows; the rules are here:
#
#   - A merged PR counts when its mergedAt is at or after the start of
#     the day. Both are UTC time stamps of the form 2026-12-02T08:00:00Z,
#     so the order of the texts is the order of the times. The list comes
#     from the PR list of each repo, not from the search: the index of
#     the search is late.
#   - The issues are those of the milestone of today: the closed ones and
#     the open ones. The open ones are the boxes of the dock (the key
#     issues), and dock is their count.
#   - The burn-down (the key burn) has a sample every STEP seconds from
#     the start of work to now (at most the end of QA), and one at now.
#     The open count at a time t: the issues made at or before t and not
#     closed at t. The closed count: the issues closed at or before t.
#     merged: the PRs merged from the start of the day to t. So the full
#     day is there from the first run, and no session keeps a history.
#     The candidates are the open issues that no open PR closes.
#
# A row of gh is one line of tab-separated values (the @tsv of jq). jq
# writes a tab, a new line, a return, and a backslash in a value as \t,
# \n, \r, and \\.

namespace eval hangar::counts {
    namespace export tsv merged issues json merge secs iso burn
    variable STEP 1800
}

# The seconds of a UTC time stamp 2026-12-02T08:00:00Z, or "" for another
# text. It needs dayNumber of lib/dates.tcl.
proc hangar::counts::secs {at} {
    if {![regexp {^(\d{4})-(\d\d)-(\d\d)T(\d\d):(\d\d):(\d\d)Z$} $at -> y m d H M S]} { return "" }
    scan "$y $m $d $H $M $S" "%d %d %d %d %d %d" y m d H M S
    expr {[hangar::dates::dayNumber $y $m $d] * 86400 + $H * 3600 + $M * 60 + $S}
}

# The UTC time stamp of seconds.
proc hangar::counts::iso {s} {
    lassign [hangar::dates::fromDayNumber [expr {$s / 86400}]] y m d
    set r [expr {$s % 86400}]
    format %04d-%02d-%02dT%02d:%02d:%02dZ $y $m $d [expr {$r / 3600}] [expr {$r % 3600 / 60}] [expr {$r % 60}]
}

# The key burn as JSON text. shift: a dict of start, day (the start of
# the day), work_end, qa_end, and now, each a UTC time stamp. issues:
# rows of {repo number state createdAt closedAt title}. merged: rows of
# {repo number mergedAt}. closing: the numbers "repo/n" that an open PR
# closes.
proc hangar::counts::burn {shift issues merged closing} {
    variable STEP
    foreach k {start day work_end qa_end now} {
        set $k [secs [dict get $shift $k]]
        if {[set $k] eq ""} { error "the time $k is not a UTC time stamp" }
    }
    set made {}
    set gone {}
    set seen [dict create]
    set cand {}
    foreach row $issues {
        lassign $row repo n state c x title
        if {![string is integer -strict $n] || [dict exists $seen $repo/$n]} continue
        dict set seen $repo/$n 1
        set cs [secs $c]
        if {$cs eq ""} continue
        lappend made $cs
        lappend gone [expr {[string toupper $state] eq "CLOSED" ? [secs $x] : ""}]
        if {[string toupper $state] eq "OPEN" && "$repo/$n" ni $closing} {
            lappend cand "\{\"repo\": [str $repo], \"n\": $n, \"t\": [str $title]\}"
        }
    }
    set ms {}
    foreach row $merged {
        set t [secs [lindex $row 2]]
        if {$t ne "" && $t >= $day} { lappend ms $t }
    }
    set end [expr {min($now, $qa_end)}]
    set times {}
    for {set t $start} {$t <= $end} {incr t $STEP} { lappend times $t }
    if {$end > $start && [lindex $times end] != $end} { lappend times $end }
    set samples {}
    foreach t $times {
        set open 0
        set closed 0
        foreach cs $made x $gone {
            if {$x ne "" && $x <= $t} { incr closed } elseif {$cs <= $t} { incr open }
        }
        set mg 0
        foreach m $ms { if {$m <= $t} { incr mg } }
        lappend samples "\{\"t\": \"[iso $t]\", \"open\": $open, \"closed\": $closed, \"merged\": $mg\}"
    }
    return "\{\"start\": \"[iso $start]\", \"work_end\": \"[iso $work_end]\", \"qa_end\": \"[iso $qa_end]\", \"samples\": \[[join $samples {, }]\], \"candidates\": \[[join $cand {, }]\]\}"
}

# The values of one line of @tsv.
proc hangar::counts::tsv {line} {
    lmap v [split $line \t] { string map {\\t \t \\n \n \\r \r \\\\ \\} $v }
}

# The merges since start: rows of {repo number mergedAt}. The result: a
# dict of merged (the count) and by_repo (each repo of repos, in order,
# with its count; 0 for a repo with no merge).
proc hangar::counts::merged {rows start repos} {
    set by [dict create]
    foreach r $repos { dict set by $r 0 }
    set seen [dict create]
    foreach row $rows {
        lassign $row repo n at
        if {![string is integer -strict $n] || ![regexp {^\d{4}-\d\d-\d\dT\d\d:\d\d:\d\dZ$} $at]} continue
        if {[string compare $at $start] < 0 || [dict exists $seen $repo/$n]} continue
        dict set seen $repo/$n 1
        dict incr by $repo
    }
    set total 0
    dict for {r k} $by { incr total $k }
    dict create merged $total by_repo $by
}

# The issues of the milestone: rows of {repo number state createdAt
# closedAt title}, where
# state is OPEN or CLOSED. The result: a dict of open, closed, and list
# (the open issues as dicts of repo n t, in the order of the rows).
proc hangar::counts::issues {rows} {
    set open 0
    set closed 0
    set list {}
    set seen [dict create]
    foreach row $rows {
        lassign $row repo n state - - title
        if {![string is integer -strict $n] || [dict exists $seen $repo/$n]} continue
        dict set seen $repo/$n 1
        switch -- [string toupper $state] {
            OPEN { incr open; lappend list [dict create repo $repo n $n t $title] }
            CLOSED { incr closed }
        }
    }
    dict create open $open closed $closed list $list
}

# A JSON string.
proc hangar::counts::str {s} {
    set s [string map {\\ \\\\ \" \\\" \n \\n \r \\r \t \\t} $s]
    regsub -all {[\x00-\x1f]} $s {} s
    return "\"$s\""
}

# The keys counts, dock, and issues of the floor, as a list of key and
# JSON text.
proc hangar::counts::json {m i} {
    set by {}
    dict for {r k} [dict get $m by_repo] { lappend by "[str $r]: $k" }
    set counts "\{\"merged\": [dict get $m merged], \"merged_by_repo\": \{[join $by {, }]\}, \"issues_open\": [dict get $i open], \"issues_closed\": [dict get $i closed]\}"
    set list {}
    foreach e [dict get $i list] {
        lappend list "\{\"repo\": [str [dict get $e repo]], \"n\": [dict get $e n], \"t\": [str [dict get $e t]]\}"
    }
    list counts $counts dock [dict get $i open] issues "\[[join $list {, }]\]"
}

# A floor (JSON text) with the keys of json in place of its own. The
# other keys stay as they are, in their order. The keys of json follow.
# It needs topKeys of lib/data.tcl.
proc hangar::counts::merge {text keys} {
    set out {}
    set old [expr {[string trim $text] eq "" ? {} : [hangar::data::topKeys $text]}]
    foreach {k v} $old {
        if {[dict exists $keys $k]} continue
        # The key is the text of the file, with its escapes.
        lappend out "  \"$k\": $v"
    }
    foreach {k v} $keys { lappend out "  [str $k]: $v" }
    return "\{\n[join $out ",\n"]\n\}\n"
}
