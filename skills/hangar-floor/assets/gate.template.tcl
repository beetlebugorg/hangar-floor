# SPDX-License-Identifier: MIT
#
# The gate: each check that a change must pass before its merge.
# Template of Hangar Floor skill. Copy it to tools/gate.tcl in the
# project and change the list in gate::checks below.
#
#   tclsh tools/gate.tcl ?--logs DIR? ?--list? ?--only A,B? ?--skip A,B? ?--stop?
#
#   --logs DIR    the folder of the logs (default: gate-logs)
#   --list        print the name and the command of each check, and stop
#   --only A,B    run only these checks
#   --skip A,B    do not run these checks (each one counts as a skip)
#   --stop        stop at the first failed check
#
# Run it at the top of a test tree. A check is one shell command. It
# passes when the command exits with 0. The output of a check goes to
# DIR/NAME.log, and the gate prints one line for each check:
#
#   ok    unit             12 s
#   FAIL  lint             3 s   src/a.c:4: unused variable
#   skip  web              no node on the PATH
#
# The last line is `gate: N ok, N failed, N skipped (names)`, and the exit
# status is 1 when a check failed, 2 for a bad option. A check that needs
# a program that the machine does not have is a skip, and the last line
# names it, so a skip is never silent.
#
# Use a tclsh of Tcl 8.6 or later. A sandboxed Tcl runner can start a
# program of `exec` with no environment, and then the tools of a check
# find no PATH or HOME. Some runners give the full environment only when
# they run under the name `tclsh` (a link with that name to the runner).
# The gate stops with exit 2 when it sees no PATH, and says so.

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

namespace eval gate {
    variable logs gate-logs
    variable only {}
    variable skip {}
    variable stop 0
    variable list 0
    variable results {}
}

# The checks: name, a program that the check needs (or {}), and the
# command. %L in a command is the folder of the logs.
proc gate::checks {} {
    return {
        build   {}      {make}
        unit    {}      {make test}
        lint    {}      {make lint}
        web     node    {node tools/web-test.mjs}
    }
}

# Gives the reason of a skip, or "" when the machine has what a check needs.
proc gate::missing {need} {
    if {$need eq ""} { return "" }
    if {[auto_execok $need] eq ""} { return "no $need on the PATH" }
    return ""
}

# Runs a shell command. Gives 1 when it fails.
proc gate::shell {command log} {
    return [catch {exec sh -c $command < /dev/null > $log 2>@1}]
}

# The last line of a log that is not empty, cut to 70 characters.
proc gate::lastLine {path} {
    if {[catch {open $path r} f]} { return "" }
    fconfigure $f -encoding utf-8
    set last ""
    foreach line [split [read $f] \n] {
        set line [string trim $line]
        if {$line ne ""} { set last $line }
    }
    close $f
    return [string range $last 0 69]
}

proc gate::run {name need command} {
    variable logs
    variable results
    set why [missing $need]
    if {$why ne ""} {
        puts [format "skip  %-16s %s" $name $why]
        lappend results $name skip
        return 1
    }
    set command [string map [list %L $logs] $command]
    set log [file join $logs $name.log]
    set start [clock seconds]
    set failed [shell $command $log]
    set secs [expr {[clock seconds] - $start}]
    if {$failed} {
        puts [format "FAIL  %-16s %d s   %s" $name $secs [lastLine $log]]
        lappend results $name fail
        return 0
    }
    puts [format "ok    %-16s %d s" $name $secs]
    lappend results $name ok
    return 1
}

proc gate::usage {} {
    puts stderr "usage: gate.tcl ?--logs DIR? ?--list? ?--only A,B? ?--skip A,B? ?--stop?"
    return 2
}

proc gate::main {argv} {
    variable logs
    variable only
    variable skip
    variable stop
    variable list
    variable results
    for {set i 0} {$i < [llength $argv]} {incr i} {
        set a [lindex $argv $i]
        switch -- $a {
            -h - --help { puts [helpText]; return 0 }
            --list { set list 1 }
            --stop { set stop 1 }
            --logs - --only - --skip {
                if {$i + 1 >= [llength $argv]} { return [usage] }
                set v [lindex $argv [incr i]]
                switch -- $a {
                    --logs { set logs $v }
                    --only { set only [split $v ,] }
                    --skip { set skip [split $v ,] }
                }
            }
            default { return [usage] }
        }
    }
    set names {}
    foreach {name need command} [checks] { lappend names $name }
    foreach n [concat $only $skip] {
        if {$n ni $names} {
            puts stderr "gate.tcl: no check \"$n\": --list gives the names"
            return 2
        }
    }
    if {$list} {
        foreach {name need command} [checks] { puts [format "%-16s %s" $name $command] }
        return 0
    }
    if {![info exists ::env(PATH)]} {
        puts stderr "gate.tcl: no environment: run it with a tclsh that passes the environment to exec (see the top of this file)"
        return 2
    }
    set logs [file normalize $logs]
    file mkdir $logs
    foreach {name need command} [checks] {
        if {[llength $only] && $name ni $only} continue
        if {$name in $skip} {
            puts [format "skip  %-16s %s" $name --skip]
            lappend results $name skip
            continue
        }
        if {![run $name $need $command] && $stop} break
    }
    set ok 0; set fail 0; set skipped {}
    foreach {name state} $results {
        switch -- $state {
            ok { incr ok }
            fail { incr fail }
            skip { lappend skipped $name }
        }
    }
    set tail ""
    if {[llength $skipped]} { set tail " ([join $skipped {, }])" }
    puts "gate: $ok ok, $fail failed, [llength $skipped] skipped$tail"
    return [expr {$fail > 0}]
}

exit [gate::main $argv]
