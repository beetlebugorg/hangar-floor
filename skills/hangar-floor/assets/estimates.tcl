# SPDX-License-Identifier: MIT
#
# Estimates and actuals of a milestone: reads the lines "estimate:",
# "actual:", and "gate:" from the comments of its issues, and prints a
# table for each session, kind, and size, and the correction factor of
# each session. A session multiplies its next estimate by its factor.
#
#   tclsh estimates.tcl -R ?SHORT=?OWNER/NAME ?-R ...? --milestone TITLE ?--json? ?--gh PROGRAM?
#
# -R          a repo of the milestone, with the short name of the floor
#             (default: NAME).
# --milestone the title of the milestone, the same in each repo.
# --json      prints one JSON object in place of text: table, factors,
#             team_factor (the median of the factors, or null), issues
#             (for the key work: each issue with an estimate gives
#             est_min, start, actual_min, and session), and prs (for the
#             key prs: each PR that closes such an issue gives est_min
#             and actual_min). It also reads the PR list of each repo.
# --gh        the gh program to run (default: gh). The tests give a fake.
#
# It uses only the GitHub CLI gh, with the login of gh: the issue list of
# the milestone with the comments. Run it with a tclsh, so that gh finds
# its login. The format of the lines and the rules are in
# lib/estimates.tcl.

# The text of --help: the comment at the top of this file.
proc helpText {} {
    set f [open [info script]]
    fconfigure $f -encoding utf-8
    set lines [split [read $f] \n]
    close $f
    set out {}
    foreach line [lrange $lines 1 end] {
        if {![string match "#*" $line]} break
        lappend out [regsub {^# ?} $line ""]
    }
    string trim [join $out \n] \n
}

set here [file dirname [info script]]
set lib [file join $here lib]
if {![file exists [file join $lib estimates.tcl]]} { set lib [file join $here .. .. .. lib] }
source [file join $lib estimates.tcl]

proc fail {text} {
    puts stderr "estimates.tcl: $text"
    exit 1
}
proc usage {} {
    return "usage: tclsh estimates.tcl -R ?SHORT=?OWNER/NAME ?-R ...? --milestone TITLE ?--json? ?--gh PROGRAM?"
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
        -h - --help { puts [helpText]; exit 0 }
        --json { dict set o json 1; continue }
    }
    if {![llength $args]} { fail [usage] }
    set args [lassign $args v]
    switch -- $k {
        -R {
            if {![regexp {^(?:([a-z0-9_-]{1,40})=)?([A-Za-z0-9_.-]+/([A-Za-z0-9_.-]+))$} $v -> short full name]} { fail "-R wants ?SHORT=?OWNER/NAME, not $v" }
            lappend repos [expr {$short eq "" ? $name : $short}] $full
        }
        --milestone - --gh { dict set o [string range $k 2 end] $v }
        default { fail [usage] }
    }
}
if {![llength $repos] || [dict get $o milestone] eq ""} { fail [usage] }
set GH [dict get $o gh]

set rows {}
foreach {short repo} $repos {
    lappend rows {*}[hangar::estimates::rows $short [gh issue list -R $repo --milestone [dict get $o milestone] --state all --limit 1000 --json number,labels,comments --jq $hangar::estimates::JQ]]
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
# The PRs and the issues they close, for the map of the key prs.
set links {}
foreach {short repo} $repos {
    foreach line [split [string trim [gh pr list -R $repo --state all --limit 300 --json number,closingIssuesReferences --jq {.[] | .number as $n | .closingIssuesReferences[] | [$n, .number] | @tsv}] \n] \n] {
        set fields [split $line \t]
        if {[llength $fields] == 2} { lappend links [list $short/[lindex $fields 0] $short/[lindex $fields 1]] }
    }
}
set tf [hangar::estimates::teamFactor $factors]
puts "{\"table\": \[[join $t {, }]\], \"factors\": {[join $f {, }]}, \"team_factor\": [expr {$tf eq "" ? "null" : $tf}], [hangar::estimates::mapJson $issues $links]}"
