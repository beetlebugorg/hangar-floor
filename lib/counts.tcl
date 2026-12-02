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
#
# A row of gh is one line of tab-separated values (the @tsv of jq). jq
# writes a tab, a new line, a return, and a backslash in a value as \t,
# \n, \r, and \\.

namespace eval hangar::counts {
    namespace export tsv merged issues json merge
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

# The issues of the milestone: rows of {repo number state title}, where
# state is OPEN or CLOSED. The result: a dict of open, closed, and list
# (the open issues as dicts of repo n t, in the order of the rows).
proc hangar::counts::issues {rows} {
    set open 0
    set closed 0
    set list {}
    set seen [dict create]
    foreach row $rows {
        lassign $row repo n state title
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
