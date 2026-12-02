# SPDX-License-Identifier: MIT
#
# Prints the token numbers of this Claude Code session from its own
# transcript, as the value of one seat of the key tokens of state/floor:
#
#   ztcl --allow file,channels,clock --tclsh tokens.tcl ?--limit N? ?--dir FOLDER | --file PATH?
#   tclsh tokens.tcl ?--limit N? ?--dir FOLDER | --file PATH?
#
# With ztcl the tool needs the capabilities file and channels (to read
# the transcript) and clock (for the start of the day). Without clock it
# stops with 'invalid command name "clock"'.
#
# A worker runs it in the folder of its project and puts the line in its
# report to the coordinator. The coordinator runs it for its own seat.
#
# --limit  the size of the context window of the model, in tokens. The
#          default is 200000. Give 1000000 for a session with a window of
#          one million tokens.
# --dir    the folder of the transcripts. The default is the folder of
#          the current project under ~/.claude/projects (the home folder
#          is $env(HOME), else [file home]): the path of the
#          current folder with each character other than A-Z a-z 0-9 as
#          "-". The newest .jsonl file of the folder is the transcript.
# --file   one transcript file.
#
# --mark   at the start of an issue: writes a start mark (the time and
#          the output tokens of the session so far) into FILE.
# --actual at the PR: reads the mark of FILE and prints the line of the
#          process, such as "actual: 65 min to the PR, 180K output
#          tokens, 0 rework". --rework gives the count of reworks.
#
# The output is one JSON object, such as
#   {"context": 0.41, "limit": 1000000, "used": 410000, "out_today": 228000, "at": "2026-12-02T14:02:10Z"}
# and {} when the transcript has no usage yet. The day starts at midnight
# in the time zone of this machine. The rules are in lib/tokens.tcl; this
# script finds the file and reads the clock.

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
if {![file exists [file join $lib tokens.tcl]]} { set lib [file join $here .. .. .. lib] }
source [file join $lib tokens.tcl]

proc fail {text} {
    puts stderr "tokens.tcl: $text"
    exit 1
}

set limit 200000
set dir ""
set path ""
set mark ""
set act ""
set rework 0
set now ""
foreach {k v} $argv {
    switch -- $k {
        --limit { if {![string is integer -strict $v] || $v < 1000} { fail "--limit takes a number of tokens, such as 200000" }; set limit $v }
        --dir { set dir $v }
        --file { set path $v }
        --mark { set mark $v }
        --actual { set act $v }
        --rework { if {![string is integer -strict $v] || $v < 0} { fail "--rework takes a count" }; set rework $v }
        --now { if {![string is integer -strict $v] || $v <= 0} { fail "--now takes seconds" }; set now $v }
        -h - --help { puts [helpText]; exit 0 }
        default { fail "unknown option \"$k\"; see --help" }
    }
}
if {[llength $argv] % 2} { fail "each option takes a value; see --help" }

if {$path eq ""} {
    if {$dir eq ""} {
        if {[info exists ::env(HOME)]} {
            set home $::env(HOME)
        } elseif {[catch {file home} home]} {
            fail "no home folder; give --dir or --file"
        }
        set dir [file join $home .claude projects [regsub -all {[^A-Za-z0-9]} [pwd] -]]
    }
    set files [glob -nocomplain -types f -directory $dir *.jsonl]
    if {![llength $files]} { fail "no transcript (.jsonl) in $dir; give --dir or --file" }
    set path [lindex [lsort -command {apply {{a b} { expr {[file mtime $b] - [file mtime $a]} }}} $files] 0]
}
if {[catch {open $path r} f]} { fail "cannot read $path" }
fconfigure $f -encoding utf-8
set lines [split [read $f] \n]
close $f

if {[info commands clock] eq ""} { fail "the clock is off; run it as ztcl --allow file,channels,clock --tclsh tokens.tcl" }
if {$now eq ""} { set now [clock seconds] }
# The start mark of an issue, and the "actual:" line at its PR.
if {$mark ne "" || $act ne ""} {
    set s [hangar::tokens::summary $lines "" $limit]
    set out [expr {$s eq "" ? 0 : [dict get $s out_today]}]
    if {$mark ne ""} {
        if {[catch {open $mark w} f]} { fail "cannot write $mark" }
        puts $f "start $now out $out"
        close $f
        puts "mark: $out output tokens at [clock format $now -format %Y-%m-%dT%H:%M:%SZ -timezone :UTC]"
        exit 0
    }
    if {[catch {open $act r} f]} { fail "cannot read the mark $act; write it with --mark at the start of the issue" }
    set m [read $f]
    close $f
    if {[catch {dict get $m start} st] || [catch {dict get $m out} o0] || ![string is integer -strict $st] || ![string is integer -strict $o0]} { fail "$act is not a mark of --mark" }
    puts [hangar::tokens::actual $st $o0 $now $out $rework]
    exit 0
}
set midnight [clock scan [clock format $now -format %Y-%m-%d] -format %Y-%m-%d]
set since [clock format $midnight -format %Y-%m-%dT%H:%M:%SZ -timezone :UTC]
puts [hangar::tokens::json [hangar::tokens::summary $lines $since $limit]]
