# SPDX-License-Identifier: MIT
#
# The numbers of the day of the floor from GitHub: the keys counts, dock,
# and issues of state/floor, and with the times of the shift the key burn
# (the burn-down of the day). No session types these numbers.
#
#   tclsh counts.tcl -R SHORT=OWNER/NAME ?-R ...? --milestone TITLE \
#       ?--tz ZONE? ?--day YYYY-MM-DD? ?--limit N? ?--into FILE? ?--gh PROGRAM? \
#       ?--start HH:MM --work-end HH:MM --qa-end HH:MM? ?--now STAMP?
#       ?--estimates ?--history TITLE ...? ?--seats N??
#
# -R          a repo of the floor: its short name (the key of repos in
#             state/main) and its name on GitHub.
# --milestone the title of the milestone of today, the same in each repo.
# --tz        the zone of the day (default: the zone of this machine).
# --day       the day (default: today in that zone).
# --limit     the most PRs to read of each repo, newest first (default
#             300). Raise it when a day has more merges.
# --into      a floor file: the tool writes the three keys into it and
#             keeps each other key. Without it, the tool prints the keys.
# --gh        the gh program to run (default: gh). The tests give a fake.
# --start, --work-end, --qa-end
#             the times of the shift on the day (in the zone), for the
#             key burn. A time at or before the one before it is on the
#             next day, so "--qa-end 00:00" is midnight.
# --now       the time of now as a UTC stamp (default: the clock).
# --estimates adds the forecast in hours to burn: open_min (the sum of
#             the last "estimate:" line of each open issue of the
#             milestone), factor (the median of the correction factors
#             of the sessions, from the issues with an estimate and an
#             actual), and no_estimate (the open issues with none). The
#             rules are in lib/estimates.tcl.
# --history   a milestone more for the factor (repeat it).
# --seats     the sessions that work on the milestone (burn.seats).
#
# It uses only the GitHub CLI gh, with the login of gh: the PR list of each
# repo (merged, with mergedAt; not the search, which is late) and the
# issue list of the milestone. Run it with a tclsh, so that gh finds its
# login. The rules are in lib/counts.tcl.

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
if {![file exists [file join $lib counts.tcl]]} { set lib [file join $here .. .. .. lib] }
source [file join $lib data.tcl]
source [file join $lib dates.tcl]
source [file join $lib counts.tcl]
source [file join $lib estimates.tcl]

proc fail {text} {
    puts stderr "counts.tcl: $text"
    exit 1
}
proc usage {} {
    return "usage: tclsh counts.tcl -R SHORT=OWNER/NAME ?-R ...? --milestone TITLE ?--tz ZONE? ?--day YYYY-MM-DD? ?--limit N? ?--into FILE? ?--gh PROGRAM? ?--start HH:MM --work-end HH:MM --qa-end HH:MM? ?--now STAMP? ?--estimates? ?--history TITLE ...? ?--seats N?"
}
proc gh {args} {
    if {[catch {exec $::GH {*}$args 2>@1} out]} { fail "gh [join $args { }]: [string range $out 0 400]" }
    return $out
}
proc rows {text} {
    lmap line [split [string trim $text \n] \n] { if {$line eq ""} continue; hangar::counts::tsv $line }
}

set repos {}
set o [dict create milestone "" tz "" day "" limit 300 into "" gh gh start "" work-end "" qa-end "" now "" estimates 0 seats ""]
set history {}
set args $argv
while {[llength $args]} {
    set args [lassign $args k]
    if {$k in {-h --help}} { puts [helpText]; exit 0 }
    if {$k eq "--estimates"} { dict set o estimates 1; continue }
    if {![llength $args]} { fail [usage] }
    set args [lassign $args v]
    switch -- $k {
        -R {
            if {![regexp {^([a-z0-9_-]{1,40})=([A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+)$} $v -> short full]} { fail "-R wants SHORT=OWNER/NAME, not $v" }
            dict set repos $short $full
        }
        --history { lappend history $v }
        --seats {
            if {![string is integer -strict $v] || $v < 1 || $v > 20} { fail "--seats takes a number from 1 to 20" }
            dict set o seats $v
        }
        --milestone - --tz - --day - --limit - --into - --gh - --start - --work-end - --qa-end - --now { dict set o [string range $k 2 end] $v }
        default { fail [usage] }
    }
}
if {![dict size $repos] || [dict get $o milestone] eq ""} { fail [usage] }
if {([llength $history] || [dict get $o seats] ne "") && ![dict get $o estimates]} { fail "--history and --seats go with --estimates" }
if {[dict get $o estimates] && [dict get $o work-end] eq ""} { fail "--estimates needs the burn-down: give --start, --work-end, and --qa-end" }
set GH [dict get $o gh]
if {![string is integer -strict [dict get $o limit]] || [dict get $o limit] < 1} { fail "--limit wants a number" }

# The start of the day as a UTC time stamp. The zone needs the clock of the
# host, so it is here and not in the logic.
set zone [expr {[dict get $o tz] eq "" ? [list] : [list -timezone :[dict get $o tz]]}]
set day [dict get $o day]
if {$day eq ""} {
    if {[catch {clock format [clock seconds] -format %Y-%m-%d {*}$zone} day]} { fail "the zone: $day" }
}
if {[catch {clock scan "$day 00:00:00" -format "%Y-%m-%d %H:%M:%S" {*}$zone} t]} { fail "cannot read the day $day: $t" }
set start [clock format $t -format "%Y-%m-%dT%H:%M:%SZ" -timezone :UTC]

set prs {}
set iss {}
set closing {}
dict for {short full} $repos {
    foreach r [rows [gh pr list -R $full --state merged --limit [dict get $o limit] --json number,mergedAt --jq {.[] | [.number, .mergedAt] | @tsv}]] {
        lappend prs [list $short {*}$r]
    }
    foreach r [rows [gh issue list -R $full --milestone [dict get $o milestone] --state all --limit 1000 --json number,state,createdAt,closedAt,title --jq {.[] | [.number, .state, .createdAt, (.closedAt // ""), .title] | @tsv}]] {
        lappend iss [list $short {*}$r]
    }
    if {[dict get $o work-end] ne ""} {
        foreach r [rows [gh pr list -R $full --state open --limit 200 --json closingIssuesReferences --jq {.[] | .closingIssuesReferences[] | [.number] | @tsv}]] {
            lappend closing $short/[lindex $r 0]
        }
    }
}
set keys [hangar::counts::json [hangar::counts::merged $prs $start [dict keys $repos]] [hangar::counts::issues $iss]]

# The burn-down, with the times of the shift.
set shift [list [dict get $o start] [dict get $o work-end] [dict get $o qa-end]]
if {[lsearch -exact -not $shift ""] >= 0} {
    if {[lsearch -exact $shift ""] >= 0} { fail "the burn-down needs --start, --work-end, and --qa-end" }
    set prev ""
    set stamps {}
    foreach hm $shift {
        if {![regexp {^\d\d:\d\d$} $hm]} { fail "a time of the shift is HH:MM, not $hm" }
        if {[catch {clock scan "$day $hm" -format "%Y-%m-%d %H:%M" {*}$zone} t]} { fail "cannot read the time $hm: $t" }
        while {$prev ne "" && $t <= $prev} { set t [clock add $t 1 day {*}$zone] }
        set prev $t
        lappend stamps [clock format $t -format "%Y-%m-%dT%H:%M:%SZ" -timezone :UTC]
    }
    set now [dict get $o now]
    if {$now eq ""} { set now [clock format [clock seconds] -format "%Y-%m-%dT%H:%M:%SZ" -timezone :UTC] }
    lassign $stamps s0 s1 s2
    if {[catch {hangar::counts::burn [dict create start $s0 day $start work_end $s1 qa_end $s2 now $now] $iss $prs $closing} burn]} { fail $burn }
    # The forecast in hours: the last estimate of each open issue of the
    # milestone, and the factor of the team from the estimates and the
    # actuals of this milestone and of the --history milestones.
    if {[dict get $o estimates]} {
        set erows {}
        set open {}
        foreach ms [concat [list [dict get $o milestone]] $history] {
            dict for {short full} $repos {
                lappend erows {*}[hangar::estimates::rows $short [gh issue list -R $full --milestone $ms --state all --limit 1000 --json number,labels,comments --jq $hangar::estimates::JQ]]
            }
        }
        foreach r $iss {
            lassign $r short n state - - title
            if {[string toupper $state] eq "OPEN"} { lappend open [list $short/$n $title] }
        }
        set eis [hangar::estimates::issues $erows]
        set work [hangar::estimates::openWork $eis $open]
        set factor [hangar::estimates::teamFactor [hangar::estimates::factor $eis]]
        set burn "[string range $burn 0 end-1], [hangar::estimates::burnJson $work $factor [dict get $o seats]]\}"
    }
    lappend keys burn $burn
}

set into [dict get $o into]
if {$into eq ""} {
    puts [string trimright [hangar::counts::merge "" $keys]]
    exit 0
}
set text ""
if {[file exists $into]} {
    set f [open $into]
    set text [read $f]
    close $f
}
if {[catch {hangar::counts::merge $text $keys} new]} { fail "$into: $new" }
set f [open $into.new w]
puts -nonewline $f $new
close $f
file rename -force $into.new $into
puts "wrote counts, dock, and issues into $into"
