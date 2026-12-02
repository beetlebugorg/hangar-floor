# SPDX-License-Identifier: MIT
#
# Milestones for a plan of one milestone for each day or release.
#
# The script uses only the GitHub CLI `gh`. A dry run is the default: the
# script reads what it needs and prints each change that it would make.
# Add --apply to make the changes. Run it with a tclsh of Tcl 8.6 or
# later.
#
#   tclsh milestones.tcl create -R OWNER/NAME ?-R ...? --start 2026-12-02 --days 5 \
#       --title "v0.{n}.0" --first 4 ?--focus-file FILE? ?--due-time 17:00 --tz Europe/Berlin?
#   tclsh milestones.tcl shift -R OWNER/NAME --from "v0.4.0" --to "v0.5.0" ?--close?
#   tclsh milestones.tcl list -R OWNER/NAME
#
# create   makes one milestone for each day from --start. The title
#          pattern takes {n} (a counter from --first), {date}
#          (YYYY-MM-DD), and {weekday}. Each line of --focus-file (or
#          each --focus) is the description of one milestone, in order.
#          An existing title is left as it is.
# shift    moves each open issue of milestone --from to milestone --to,
#          for example at the end of a day. --close also closes --from.
# list     prints each open milestone with its count of open issues.
# --gh     the gh program to run (default: gh). The tests give a fake.
#
# The logic is in lib/dates.tcl and lib/milestones.tcl. This script
# reads the focus file, finds the time of a zone, and runs gh.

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

# The folder of the logic: `lib` beside this file in an installed skill,
# or `lib` at the top of the project.
set here [file dirname [info script]]
set lib [file join $here lib]
if {![file exists [file join $lib milestones.tcl]]} { set lib [file join $here .. .. .. lib] }
source [file join $lib dates.tcl]
source [file join $lib milestones.tcl]

proc fail {text} {
    puts stderr "milestones.tcl: $text"
    exit 1
}

# Runs gh. A write in a dry run only prints the command.
proc gh {write args} {
    global apply
    set shown "gh [hangar::milestones::shown $args]"
    if {$write && !$apply} {
        puts "would run: $shown"
        return ""
    }
    if {$write} { puts "run: $shown" }
    if {[catch {exec $::GH {*}$args 2>@1} out]} {
        fail "gh failed: $shown\n[string range $out 0 400]"
    }
    return $out
}

proc milestones {repo} {
    hangar::milestones::parseList [gh 0 api --paginate "repos/$repo/milestones?state=all&per_page=100" --jq $hangar::milestones::jq]
}

# The due time of a day as a UTC time stamp. The zone needs the clock of
# the host, so it is here and not in the logic.
proc dueOn {day at tz} {
    if {$at eq ""} { return "${day}T12:00:00Z" }
    set zone [expr {$tz eq "" ? ":UTC" : ":$tz"}]
    if {[catch {clock scan "$day $at" -format "%Y-%m-%d %H:%M" -timezone $zone} t]} {
        fail "cannot read the time $day $at in the zone $tz: $t"
    }
    return [clock format $t -format "%Y-%m-%dT%H:%M:%SZ" -timezone :UTC]
}

proc create {o} {
    set focus [dict get $o focus]
    if {[dict get $o focus-file] ne ""} {
        set f [open [dict get $o focus-file]]
        fconfigure $f -encoding utf-8
        foreach line [split [read $f] \n] {
            if {[string trim $line] ne ""} { lappend focus [string trim $line] }
        }
        close $f
    }
    set plan [hangar::milestones::plan $o $focus]
    foreach repo [dict get $o repo] {
        set have [milestones $repo]
        foreach m $plan {
            set title [dict get $m title]
            if {[dict exists $have $title]} {
                puts "$repo: $title exists (number [dict get $have $title number]); no change"
                continue
            }
            set args [list api repos/$repo/milestones -f title=$title \
                -f due_on=[dueOn [dict get $m day] [dict get $o due-time] [dict get $o tz]]]
            if {[dict get $m focus] ne ""} { lappend args -f description=[dict get $m focus] }
            gh 1 {*}$args
        }
    }
}

proc shift {o} {
    global apply
    set src [dict get $o from]
    set dst [dict get $o to]
    foreach repo [dict get $o repo] {
        set have [milestones $repo]
        if {![dict exists $have $src]} { fail "$repo has no milestone \"$src\"" }
        if {![dict exists $have $dst]} {
            puts "$repo: no milestone \"$dst\" yet; make it with create first"
            if {$apply} { exit 1 }
        }
        set numbers [gh 0 issue list -R $repo --milestone $src --state open --json number -L 1000 --jq {.[].number}]
        puts "$repo: [llength $numbers] open issues in $src"
        foreach n $numbers {
            gh 1 issue edit $n -R $repo --milestone $dst
        }
        if {[dict get $o close]} {
            gh 1 api -X PATCH repos/$repo/milestones/[dict get $have $src number] -f state=closed
        }
    }
}

proc show {o} {
    foreach repo [dict get $o repo] {
        set rows {}
        dict for {title m} [milestones $repo] {
            if {[dict get $m state] eq "open"} { lappend rows [list [dict get $m due] $title $m] }
        }
        foreach row [lsort $rows] {
            lassign $row due title m
            puts [format "%s  %-24s %3d open  %3d closed  due %s  %s" $repo $title \
                [dict get $m open] [dict get $m closed] [string range $due 0 9] [dict get $m desc]]
        }
    }
}

if {[lindex $argv 0] in {-h --help}} {
    puts [helpText]
    exit 0
}
if {[catch {hangar::milestones::options $argv} o]} {
    puts stderr "milestones.tcl: $o\nusage: tclsh milestones.tcl create|shift|list -R OWNER/NAME ?options?\nThe top of the file has each option."
    exit 2
}
set GH [dict get $o gh]
if {[catch {exec $GH --version}]} { fail "no gh on the PATH" }
set apply [dict get $o apply]
if {!$apply && [dict get $o cmd] ne "list"} {
    puts "dry run: no change is made; add --apply to make the changes"
}
switch [dict get $o cmd] {
    create { create $o }
    shift { shift $o }
    list { show $o }
}
