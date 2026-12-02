# SPDX-License-Identifier: MIT
#
# The logic of the milestone tool, with no host access: the options, the
# titles and days of a plan, and the reader of the lines that gh prints.
# The start script runs gh with the results.

namespace eval hangar::milestones {
    namespace export options plan parseList shown
    variable jq {.[] | [.title, .number, .state, .open_issues, .closed_issues, (.due_on // "-"), ((.description // "") | gsub("[\t\n\r]"; " "))] | @tsv}
}

# The options of a command line as a dict, or an error with its text.
# The first word is the command: create, shift, or list.
proc hangar::milestones::options {argv} {
    set cmd [lindex $argv 0]
    if {$cmd ni {create shift list}} {
        return -code error "the command is create, shift, or list"
    }
    set o [dict create cmd $cmd repo {} apply 0 start "" days "" title "" first 1 focus {} \
        focus-file "" due-time "" tz "" from "" to "" close 0 gh gh]
    set args [lrange $argv 1 end]
    for {set i 0} {$i < [llength $args]} {incr i} {
        set a [lindex $args $i]
        switch -- $a {
            --apply - --close { dict set o [string range $a 2 end] 1 }
            -R - --repo - --focus - --start - --days - --title - --first - --focus-file - --due-time - --tz - --from - --to - --gh {
                if {$i + 1 >= [llength $args]} { return -code error "$a needs a value" }
                set value [lindex $args [incr i]]
                switch -- $a {
                    -R - --repo { dict lappend o repo $value }
                    --focus { dict lappend o focus $value }
                    default { dict set o [string range $a 2 end] $value }
                }
            }
            default { return -code error "unknown option $a" }
        }
    }
    if {[dict get $o repo] eq ""} { return -code error "give -R OWNER/NAME" }
    foreach r [dict get $o repo] {
        if {![regexp {^[^/\s]+/[^/\s]+$} $r]} { return -code error "a repo is OWNER/NAME, not \"$r\"" }
    }
    if {$cmd eq "create"} {
        foreach name {start days title} {
            if {[dict get $o $name] eq ""} { return -code error "create needs --$name" }
        }
        if {![string is integer -strict [dict get $o days]] || [dict get $o days] < 1} {
            return -code error "--days is a count of 1 or more"
        }
        if {![string is integer -strict [dict get $o first]]} { return -code error "--first is a number" }
        hangar::dates::parse [dict get $o start]
        if {[dict get $o due-time] ne "" && ![regexp {^([01]?\d|2[0-3]):[0-5]\d$} [dict get $o due-time]]} {
            return -code error "--due-time is HH:MM, not [dict get $o due-time]"
        }
    }
    if {$cmd eq "shift" && ([dict get $o from] eq "" || [dict get $o to] eq "")} {
        return -code error "shift needs --from and --to"
    }
    return $o
}

# The milestones of a plan: one dict for each day with its title, its
# date, and its focus line. The title pattern takes {n}, {date}, and
# {weekday}.
proc hangar::milestones::plan {o focus} {
    set start [hangar::dates::dayNumber {*}[hangar::dates::parse [dict get $o start]]]
    set out {}
    for {set k 0} {$k < [dict get $o days]} {incr k} {
        set n [expr {$start + $k}]
        set day [hangar::dates::format [hangar::dates::fromDayNumber $n]]
        set title [string map [list \{n\} [expr {[dict get $o first] + $k}] \{date\} $day \
            \{weekday\} [hangar::dates::weekday $n]] [dict get $o title]]
        lappend out [dict create title $title day $day focus [lindex $focus $k]]
    }
    return $out
}

# A dict from the title of each milestone to its fields, from the lines
# that gh prints with the filter of the variable jq: one line for each
# milestone, with a tab between the fields.
proc hangar::milestones::parseList {text} {
    set have [dict create]
    foreach line [split $text \n] {
        if {$line eq ""} continue
        lassign [split $line \t] title number state open closed due desc
        dict set have $title [dict create number $number state $state open $open closed $closed due $due desc $desc]
    }
    return $have
}

# A command line as text for a person, with quotes where a shell needs them.
proc hangar::milestones::shown {words} {
    set out {}
    foreach a $words {
        if {[regexp {^[\w./:=?&{}\[\]-]+$} $a]} { lappend out $a } else { lappend out '[string map {' '\\''} $a]' }
    }
    return [join $out " "]
}
