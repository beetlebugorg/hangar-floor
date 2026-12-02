# SPDX-License-Identifier: MIT
#
# The update of the coordinator in one command: it makes the floor and
# the plan from GitHub, from the file tick.json, and from the logs of the
# gates, and writes them to each store of the config:
#
#   tclsh tick.tcl ?--file tick.json? ?--check? ?--dry? ?--print-patch? ?--gh PROGRAM? ?--now STAMP?
#   tclsh tick.tcl --init ?--main state/main.json? ?--floor state/floor.json? ?--file tick.json? ?--force?
#   hangar-floor tick ...                     (the same in the program)
#
# --file  the file of the coordinator (default: tick.json in the current
#         folder). The format is in references/data-shapes.md, "tick.json".
# --check prints the faults of the data and writes nothing: a seat with no
#         work, a gate with PRs and no start, a crate of a merged PR that
#         is not shipped, and a plan older than the floor. The exit code
#         is 1 with a fault.
# --dry   prints the floor and writes nothing.
# --print-patch
#         prints only the keys that changed since the last update, as one
#         JSON object {"floor": {...}, "main": {...}} (a key that is gone
#         is null), for a store that a person or another tool updates by
#         hand. The other lines go to stderr.
# --init  writes a first tick.json from the plan and the floor files of a
#         running setup (the repos, the zone, the shift, the release, the
#         work, the gates in progress, the crates sent back, the queue).
#         It keeps a tick.json that is there; --force replaces it. Check
#         config.milestone after it: it is the name of the release.
# --gh    the gh program to run (default: gh). The tests give a fake.
# --now   the time of now as a UTC stamp (default: the clock).
#
# From GitHub (with gh and its login): the open PRs and the PRs merged
# since the start of the day of each repo (the crates), the issues of the
# milestone (counts, dock, issues, burn), and the lines estimate: and
# actual: of the issues (the forecast in hours, and the estimate and the
# start of the work of each seat). updated is the clock of this machine.
#
# The stores: stores.floor and stores.main are JSON files. The tool keeps
# each key of the file that it does not make (talk, tokens, weather, the
# river), and prints the path. With stores.github, it puts the floor on
# the data branch of the clone stores.github.clone with data.tcl (public
# keys only) and pushes it; the plan never goes there. It prints one
# line: the time, the merges, the open and closed issues, and each change
# from the last update. The rules are in lib/tick.tcl.

set here [file dirname [file normalize [info script]]]
set lib [file join $here lib]
if {![file exists [file join $lib tick.tcl]]} { set lib [file join $here .. .. .. lib] }
foreach f {json data dates counts estimates tick} { source [file join $lib $f.tcl] }

proc fail {text} {
    puts stderr "tick.tcl: $text"
    exit 1
}
proc usage {} {
    return "usage: tclsh tick.tcl ?--file tick.json? ?--check? ?--dry? ?--print-patch? ?--gh PROGRAM? ?--now STAMP?\n   or: tclsh tick.tcl --init ?--main FILE? ?--floor FILE? ?--file tick.json? ?--force?"
}
proc gh {args} {
    if {[catch {exec $::GH {*}$args 2>@1} out]} { fail "gh [join $args { }]: [string range $out 0 400]" }
    return $out
}
proc rows {text} {
    lmap line [split [string trim $text \n] \n] { if {$line eq ""} continue; hangar::counts::tsv $line }
}
proc slurp {path} {
    if {[catch {open $path r} f]} { return "" }
    fconfigure $f -encoding utf-8
    set t [read $f]
    close $f
    return $t
}
proc spit {path text} {
    file mkdir [file dirname $path]
    set f [open $path.new w]
    fconfigure $f -encoding utf-8
    puts -nonewline $f $text
    close $f
    file rename -force $path.new $path
}
proc readJson {path} {
    set t [slurp $path]
    if {[string trim $t] eq ""} { return {} }
    if {[catch {hangar::json::parse $t} v]} { fail "$path: $v" }
    return $v
}

set o [dict create file tick.json check 0 dry 0 print-patch 0 init 0 force 0 main state/main.json floor state/floor.json gh gh now ""]
set args $argv
while {[llength $args]} {
    set args [lassign $args k]
    switch -- $k {
        -h - --help { puts [usage]; exit 0 }
        --check - --dry - --print-patch - --init - --force { dict set o [string range $k 2 end] 1; continue }
    }
    if {![llength $args]} { fail [usage] }
    set args [lassign $args v]
    switch -- $k {
        --file - --gh - --now - --main - --floor { dict set o [string range $k 2 end] $v }
        default { fail [usage] }
    }
}
set GH [dict get $o gh]
set J hangar::json

# A first tick.json from the files of a running setup.
if {[dict get $o init]} {
    set out [dict get $o file]
    if {[file exists $out] && ![dict get $o force]} { fail "$out is there; give --force to replace it" }
    set main [readJson [dict get $o main]]
    set floor [readJson [dict get $o floor]]
    if {$main eq "" && $floor eq ""} { fail "no [dict get $o main] and no [dict get $o floor]" }
    set tz [${J}::plain [${J}::get $main tz]]
    set zone [expr {$tz eq "" ? [list] : [list -timezone :$tz]}]
    set shift [dict create start "" work_end "" qa_end ""]
    foreach k {work_end qa_end} {
        set st [${J}::plain [${J}::get $floor shift $k]]
        if {$st ne "" && ![catch {clock scan $st -format "%Y-%m-%dT%H:%M:%SZ" -timezone :UTC} t]} { dict set shift $k [clock format $t -format %H:%M {*}$zone] }
    }
    set st [${J}::plain [${J}::get $floor burn start]]
    if {$st ne "" && ![catch {clock scan $st -format "%Y-%m-%dT%H:%M:%SZ" -timezone :UTC} t]} { dict set shift start [clock format $t -format %H:%M {*}$zone] }
    if {[dict get $shift start] eq "" && [dict get $shift work_end] ne ""} { dict set shift start 09:00 }
    set t [hangar::tick::init $main $floor $shift [dict create floor [dict get $o floor] main [dict get $o main]]]
    spit $out "[${J}::pretty $t]\n"
    puts "wrote $out; check config.milestone ([${J}::plain [${J}::get $t config milestone]]) and add the history, the authors, and the logs of the gates"
    exit 0
}
if {![file exists [dict get $o file]]} { fail "no [dict get $o file]; see references/data-shapes.md, \"tick.json\"" }
set tick [readJson [dict get $o file]]
set cfg [${J}::get $tick config]
set repos [dict create]
foreach {short full} [lindex [${J}::get $cfg repos] 1] {
    set full [${J}::plain $full]
    if {![regexp {^[a-z0-9_-]{1,40}$} $short] || ![regexp {^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$} $full]} { fail "config.repos: $short is not SHORT: OWNER/NAME" }
    dict set repos $short $full
}
set milestone [${J}::plain [${J}::get $cfg milestone]]
if {![dict size $repos] || $milestone eq ""} { fail "config needs repos and milestone" }
set tz [${J}::plain [${J}::get $cfg tz]]
set zone [expr {$tz eq "" ? [list] : [list -timezone :$tz]}]

# The clock: now, the start of the day, and the times of the shift.
set now [dict get $o now]
if {$now eq ""} { set now [clock format [clock seconds] -format "%Y-%m-%dT%H:%M:%SZ" -timezone :UTC] }
if {[catch {clock scan $now -format "%Y-%m-%dT%H:%M:%SZ" -timezone :UTC} nowS]} { fail "--now wants a UTC stamp such as 2026-12-02T10:00:00Z" }
if {[catch {clock format $nowS -format %Y-%m-%d {*}$zone} day]} { fail "the zone: $day" }
set start [clock format [clock scan "$day 00:00:00" -format "%Y-%m-%d %H:%M:%S" {*}$zone] -format "%Y-%m-%dT%H:%M:%SZ" -timezone :UTC]
set stamps {}
set prev ""
foreach k {start work_end qa_end} {
    set hm [${J}::plain [${J}::get $cfg shift $k]]
    if {$hm eq ""} { set stamps {}; break }
    if {![regexp {^\d\d:\d\d$} $hm]} { fail "config.shift.$k is HH:MM, not $hm" }
    set t [clock scan "$day $hm" -format "%Y-%m-%d %H:%M" {*}$zone]
    while {$prev ne "" && $t <= $prev} { set t [clock add $t 1 day {*}$zone] }
    set prev $t
    lappend stamps [clock format $t -format "%Y-%m-%dT%H:%M:%SZ" -timezone :UTC]
}

# GitHub.
set merged {}
set mergedRows {}
set open {}
set iss {}
set closing {}
set erows {}
set history [lmap h [lindex [${J}::get $cfg history] 1] { ${J}::plain $h }]
dict for {short full} $repos {
    foreach r [rows [gh pr list -R $full --state merged --limit 300 --json number,mergedAt,title,author --jq {.[] | [.number, .mergedAt, .title, .author.login] | @tsv}]] {
        lassign $r n at title author
        lappend merged [list $short $n $at]
        lappend mergedRows [list $short $n $at $title $author]
    }
    foreach r [rows [gh pr list -R $full --state open --limit 200 --json number,title,isDraft,createdAt,author,closingIssuesReferences --jq {.[] | [.number, .title, .isDraft, .createdAt, .author.login, ([.closingIssuesReferences[].number | tostring] | join(","))] | @tsv}]] {
        lassign $r n title draft created author closes
        set closes [split $closes ,]
        lappend open [list $short $n $title $draft $created $author $closes]
        foreach c $closes { lappend closing $short/$c }
    }
    foreach r [rows [gh issue list -R $full --milestone $milestone --state all --limit 1000 --json number,state,createdAt,closedAt,title --jq {.[] | [.number, .state, .createdAt, (.closedAt // ""), .title] | @tsv}]] {
        lappend iss [list $short {*}$r]
    }
    foreach ms [concat [list $milestone] $history] {
        lappend erows {*}[hangar::estimates::rows $short [gh issue list -R $full --milestone $ms --state all --limit 1000 --json number,labels,comments --jq $hangar::estimates::JQ]]
    }
}
set est [hangar::estimates::issues $erows]
set m [hangar::counts::merged $merged $start [dict keys $repos]]
set i [hangar::counts::issues $iss]
set keys [hangar::counts::json $m $i]
if {[llength $stamps] == 3} {
    lassign $stamps s0 s1 s2
    if {[catch {hangar::counts::burn [dict create start $s0 day $start work_end $s1 qa_end $s2 now $now] $iss $merged $closing} burn]} { fail $burn }
    set openIs {}
    foreach r $iss { lassign $r short n state - - title; if {[string toupper $state] eq "OPEN"} { lappend openIs [list $short/$n $title] } }
    set seats [${J}::plain [${J}::get $cfg seats]]
    set factor [hangar::estimates::teamFactor [hangar::estimates::factor $est]]
    set burn "[string range $burn 0 end-1], [hangar::estimates::burnJson [hangar::estimates::openWork $est $openIs] $factor $seats]\}"
    lappend keys burn $burn shift "\{\"work_end\": [${J}::str $s1], \"qa_end\": [${J}::str $s2]\}"
}

# The logs of the gates.
set logs [dict create]
foreach g [lindex [${J}::get $tick gates] 1] {
    set log [${J}::plain [${J}::get $g log]]
    if {$log ne ""} { dict set logs [${J}::plain [${J}::get $g id]] [slurp $log] }
}
set pat [${J}::get $cfg patterns]
set done [${J}::plain [${J}::get $pat done]]
set failed [${J}::plain [${J}::get $pat failed]]
if {$done eq ""} { set done {^(ok|PASS|pass)\M} }
if {$failed eq ""} { set failed {^(?:FAIL|not ok|FAILED)\s*:?\s*(.*)$} }

# The stores, and the floor before this update.
set stores [${J}::get $cfg stores]
set floorFile [${J}::plain [${J}::get $stores floor]]
set mainFile [${J}::plain [${J}::get $stores main]]
if {$floorFile eq ""} { set floorFile state/floor.json }
set oldFloorText [slurp $floorFile]
set oldFloor [expr {[string trim $oldFloorText] eq "" ? {} : [readJson $floorFile]}]
set oldMain [expr {$mainFile eq "" ? {} : [readJson $mainFile]}]

lappend keys prs [${J}::write [hangar::tick::crates $open $mergedRows $start $tick $est $oldFloor]] \
    gates [${J}::write [hangar::tick::gates $tick $logs $done $failed]] \
    work [${J}::write [hangar::tick::work $tick $est]] \
    updated [${J}::str $now]
foreach k {status release} {
    set v [${J}::get $tick $k]
    if {$v eq ""} { set v [${J}::get $cfg $k] }
    if {$v ne ""} { lappend keys $k [${J}::write $v] }
}

if {[dict get $o check]} {
    set mk [lmap r $mergedRows { lassign $r short n at; if {[string compare $at $start] < 0} continue; set _ $short/$n }]
    set faults [hangar::tick::check $tick $oldFloor $oldMain $mk]
    foreach f $faults { puts "FAULT $f" }
    puts "check: [llength $faults] faults"
    exit [expr {[llength $faults] > 0}]
}

if {[catch {hangar::counts::merge $oldFloorText $keys} floorText]} { fail "$floorFile: $floorText" }
if {[dict get $o dry]} { puts -nonewline $floorText; exit 0 }
# With --print-patch, stdout has the patch only: each other line of the
# tool (and of data.tcl) goes to stderr.
if {[dict get $o print-patch]} {
    rename puts _puts
    proc puts {args} {
        if {[llength $args] == 1} { return [_puts stderr [lindex $args 0]] }
        if {[llength $args] == 2 && [lindex $args 0] eq "-nonewline"} { return [_puts -nonewline stderr [lindex $args 1]] }
        _puts {*}$args
    }
}
spit $floorFile $floorText
puts "wrote $floorFile"
if {$mainFile ne ""} {
    set mkeys [list updated [${J}::str $now]]
    set q [${J}::get $tick queue]
    if {$q ne ""} { lappend mkeys queue [${J}::write $q] }
    if {[catch {hangar::counts::merge [slurp $mainFile] $mkeys} mainText]} { fail "$mainFile: $mainText" }
    spit $mainFile $mainText
    puts "wrote $mainFile"
}
if {[dict get $o print-patch]} {
    set pt [list floor [hangar::tick::patch $oldFloor [${J}::parse $floorText]]]
    if {$mainFile ne ""} { lappend pt main [hangar::tick::patch $oldMain [${J}::parse $mainText]] }
    _puts stdout [${J}::write [list o $pt]]
}
set old [dict create]
if {$oldFloor ne ""} {
    foreach {k p} {merged merged open issues_open closed issues_closed} {
        set v [${J}::plain [${J}::get $oldFloor counts $p]]
        if {$v ne ""} { dict set old $k $v }
    }
}
set at [string trimleft [clock format $nowS -format "%I:%M %p" {*}$zone] 0]
puts [hangar::tick::line [string tolower $at] $old [dict create merged [dict get $m merged] open [dict get $i open] closed [dict get $i closed]]]

# The data branch: the floor only, its public keys only (data.tcl).
set gh [${J}::get $stores github]
if {$gh ne "" && [${J}::plain [${J}::get $gh clone]] ne ""} {
    set clone [${J}::plain [${J}::get $gh clone]]
    set floorFile [file normalize $floorFile]
    cd $clone
    set argv [list put state/floor $floorFile]
    source [file join $here data.tcl]
    set argv [list push]
    foreach k {branch folder remote} {
        set v [${J}::plain [${J}::get $gh $k]]
        if {$v ne ""} { lappend argv --$k $v }
    }
    source [file join $here data.tcl]
}
