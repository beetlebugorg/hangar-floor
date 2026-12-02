# SPDX-License-Identifier: MIT
#
# Estimates and actuals of a milestone: reads the lines "estimate:",
# "actual:", and "gate:" from the comments of its issues, and prints a
# table for each session, kind, and size, and the correction factor of
# each session. A session multiplies its next estimate by its factor.
#
#   tclsh estimates.tcl -R OWNER/NAME ?-R ...? --milestone TITLE ?--json? ?--gh PROGRAM?
#
# -R          a repo of the milestone.
# --milestone the title of the milestone, the same in each repo.
# --json      prints {"table": [...], "factors": {...}} in place of text.
# --gh        the gh program to run (default: gh). The tests give a fake.
#
# It uses only the GitHub CLI gh, with the login of gh: the issue list of
# the milestone with the comments. Run it with a tclsh, so that gh finds
# its login. The format of the lines and the rules are in
# lib/estimates.tcl.

set here [file dirname [info script]]
set lib [file join $here lib]
if {![file exists [file join $lib estimates.tcl]]} { set lib [file join $here .. .. .. lib] }
source [file join $lib estimates.tcl]

proc fail {text} {
    puts stderr "estimates.tcl: $text"
    exit 1
}
proc usage {} {
    return "usage: tclsh estimates.tcl -R OWNER/NAME ?-R ...? --milestone TITLE ?--json? ?--gh PROGRAM?"
}
proc gh {args} {
    if {[catch {exec $::GH {*}$args 2>@1} out]} { fail "gh [join $args { }]: [string range $out 0 400]" }
    return $out
}
proc jstr {s} {
    set s [string map {\\ \\\\ \" \\\" \n \\n \r \\r \t \\t} $s]
    return "\"$s\""
}

set repos {}
set o [dict create milestone "" json 0 gh gh]
set args $argv
while {[llength $args]} {
    set args [lassign $args k]
    switch -- $k {
        -h - --help { puts [usage]; exit 0 }
        --json { dict set o json 1; continue }
    }
    if {![llength $args]} { fail [usage] }
    set args [lassign $args v]
    switch -- $k {
        -R {
            if {![regexp {^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$} $v]} { fail "-R wants OWNER/NAME, not $v" }
            lappend repos $v
        }
        --milestone - --gh { dict set o [string range $k 2 end] $v }
        default { fail [usage] }
    }
}
if {![llength $repos] || [dict get $o milestone] eq ""} { fail [usage] }
set GH [dict get $o gh]

# One row for each line of a comment that starts with one of the three
# words: the issue, its labels, the author, and the line (@tsv of jq).
set jq {.[] | . as $i | .comments[] | .author.login as $a | (.body | split("\n")[] | select(test("^\\s*(estimate|actual|gate)\\s*:"; "i"))) as $l | [$i.number, ([$i.labels[].name] | join(",")), $a, $l] | @tsv}
set rows {}
foreach repo $repos {
    set name [lindex [split $repo /] 1]
    foreach line [split [string trim [gh issue list -R $repo --milestone [dict get $o milestone] --state all --limit 1000 --json number,labels,comments --jq $jq] \n] \n] {
        if {$line eq ""} continue
        set fields [split $line \t]
        set fields [lmap v $fields { string map {\\t \t \\n \n \\r \r \\\\ \\} $v }]
        lassign $fields n labels author text
        lappend rows [list $name/$n [split $labels ,] $author $text]
    }
}
set issues [hangar::estimates::issues $rows]
set table [hangar::estimates::table $issues]
set factors [hangar::estimates::factor $issues]
if {![dict get $o json]} {
    puts [hangar::estimates::render $table $factors]
    exit 0
}
set t [lmap r $table {
    format {{"session": %s, "kind": %s, "size": %s, "count": %d, "estimate": %s, "actual": %s, "ratio": %s}} \
        [jstr [dict get $r session]] [jstr [dict get $r kind]] [jstr [dict get $r size]] [dict get $r count] [dict get $r estimate] [dict get $r actual] [dict get $r ratio]
}]
set f {}
dict for {s v} $factors { lappend f "[jstr $s]: {\"factor\": [dict get $v factor], \"count\": [dict get $v count]}" }
puts "{\"table\": \[[join $t {, }]\], \"factors\": {[join $f {, }]}}"
