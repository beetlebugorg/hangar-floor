# SPDX-License-Identifier: BSD-2-Clause
#
# Milestones for a plan of one milestone for each day or release.
#
# The script uses only the GitHub CLI `gh`. A dry run is the default: the
# script reads what it needs and prints each change that it would make.
# Add --apply to make the changes. Run it with a tclsh of Tcl 8.6 or
# later, or with ztcl under the name tclsh.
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

proc fail {text} {
    puts stderr "milestones.tcl: $text"
    exit 1
}

# Runs gh. A write in a dry run only prints the command.
proc gh {write args} {
    global apply
    set shown "gh [join [lmap a $args {expr {[regexp {^[\w./:=?&{}\[\]-]+$} $a] ? $a : "'[string map {' '\\''} $a]'"}}] " "]"
    if {$write && !$apply} {
        puts "would run: $shown"
        return ""
    }
    if {$write} { puts "run: $shown" }
    if {[catch {exec gh {*}$args 2>@1} out]} {
        fail "gh failed: $shown\n[string range $out 0 400]"
    }
    return $out
}

# A dict from the title of each milestone of a repo to a dict of its
# fields. gh prints one line for each milestone, with a tab between the
# fields, so the script needs no JSON reader.
proc milestones {repo} {
    set jq {.[] | [.title, .number, .state, .open_issues, .closed_issues, (.due_on // "-"), ((.description // "") | gsub("[\t\n\r]"; " "))] | @tsv}
    set have [dict create]
    foreach line [split [gh 0 api --paginate "repos/$repo/milestones?state=all&per_page=100" --jq $jq] \n] {
        if {$line eq ""} continue
        lassign [split $line \t] title number state open closed due desc
        dict set have $title [dict create number $number state $state open $open closed $closed due $due desc $desc]
    }
    return $have
}

# The due time of a day as a UTC time stamp.
proc dueOn {day at tz} {
    if {$at eq ""} { return "${day}T12:00:00Z" }
    if {![regexp {^\d\d?:\d\d$} $at]} { fail "--due-time is HH:MM, not $at" }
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
    foreach name {start days title} {
        if {[dict get $o $name] eq ""} { fail "create needs --$name" }
    }
    if {[catch {clock scan [dict get $o start] -format %Y-%m-%d -timezone :UTC} start]} {
        fail "--start is YYYY-MM-DD, not [dict get $o start]"
    }
    foreach repo [dict get $o repo] {
        set have [milestones $repo]
        for {set k 0} {$k < [dict get $o days]} {incr k} {
            set t [clock add $start $k days -timezone :UTC]
            set day [clock format $t -format %Y-%m-%d -timezone :UTC]
            set title [string map [list \{n\} [expr {[dict get $o first] + $k}] \{date\} $day \
                \{weekday\} [clock format $t -format %A -timezone :UTC]] [dict get $o title]]
            if {[dict exists $have $title]} {
                puts "$repo: $title exists (number [dict get $have $title number]); no change"
                continue
            }
            set args [list api repos/$repo/milestones -f title=$title \
                -f due_on=[dueOn $day [dict get $o due-time] [dict get $o tz]]]
            set desc [lindex $focus $k]
            if {$desc ne ""} { lappend args -f description=$desc }
            gh 1 {*}$args
        }
    }
}

proc shift {o} {
    global apply
    set src [dict get $o from]
    set dst [dict get $o to]
    if {$src eq "" || $dst eq ""} { fail "shift needs --from and --to" }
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

proc list_ {o} {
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

proc main {argv} {
    global apply
    set cmd [lindex $argv 0]
    if {$cmd ni {create shift list}} {
        puts stderr "usage: tclsh milestones.tcl create|shift|list -R OWNER/NAME ?options?\nThe top of the file has each option."
        exit 2
    }
    set o [dict create repo {} apply 0 start "" days "" title "" first 1 focus {} focus-file "" \
        due-time "" tz "" from "" to "" close 0]
    set args [lrange $argv 1 end]
    for {set i 0} {$i < [llength $args]} {incr i} {
        set a [lindex $args $i]
        switch -- $a {
            --apply - --close { dict set o [string range $a 2 end] 1 }
            -R - --repo { dict lappend o repo [lindex $args [incr i]] }
            --focus { dict lappend o focus [lindex $args [incr i]] }
            --start - --days - --title - --first - --focus-file - --due-time - --tz - --from - --to {
                if {$i + 1 >= [llength $args]} { fail "$a needs a value" }
                dict set o [string range $a 2 end] [lindex $args [incr i]]
            }
            default { fail "unknown option $a" }
        }
    }
    if {[dict get $o repo] eq ""} { fail "give -R OWNER/NAME" }
    foreach r [dict get $o repo] {
        if {![regexp {^[^/\s]+/[^/\s]+$} $r]} { fail "a repo is OWNER/NAME, not \"$r\"" }
    }
    if {$cmd eq "create" && ![string is integer -strict [dict get $o days]]} { fail "--days is a number" }
    if {[catch {exec gh --version}]} { fail "no gh on the PATH" }
    set apply [dict get $o apply]
    if {!$apply && $cmd ne "list"} {
        puts "dry run: no change is made; add --apply to make the changes"
    }
    switch $cmd {
        create { create $o }
        shift { shift $o }
        list { list_ $o }
    }
}

main $argv
