# SPDX-License-Identifier: MIT
#
# The rules of the check of the skill, with no host access. Each proc
# takes the text of a file and gives a list of faults; the tool reads
# the files.

namespace eval hangar::skill {
    namespace export header links private tool ref workMismatch
}

# The faults of the header of a SKILL.md: it needs the name of the skill
# and a description of 40 to 1024 characters.
proc hangar::skill::header {text name} {
    if {![regexp {^---\n(.*?)\n---\n} $text -> head]} { return [list "no header"] }
    set got ""
    set desc ""
    regexp -line {^name:\s*(.*)$} $head -> got
    regexp -line {^description:\s*(.*)$} $head -> desc
    set faults {}
    if {[string trim $got] ne $name} { lappend faults "the name is not $name" }
    set n [string length [string trim $desc]]
    if {$n < 40 || $n > 1024} { lappend faults "the description has $n characters; 40 to 1024 are allowed" }
    return $faults
}

# The relative link targets of a Markdown text, with no fragment.
proc hangar::skill::links {text} {
    set out {}
    foreach {- target} [regexp -all -inline {\]\(([^)#\s]+)(?:#[^)]*)?\)} $text] {
        if {![regexp {^[a-z]+:} $target]} { lappend out $target }
    }
    return $out
}

# The faults of a text that must hold no detail of a person or a machine.
proc hangar::skill::private {text} {
    set faults {}
    if {[regexp {/home/[a-z]|/Users/[A-Za-z]|C:\\Users} $text]} { lappend faults "a local path" }
    if {[regexp {[A-Za-z0-9._-]+@[A-Za-z0-9-]+\.(com|org|net|io)\M} $text]} { lappend faults "an address of a person" }
    return $faults
}

# 1 when a file name is a tool in a language other than Tcl. The
# scripts of the status page are JavaScript of the engine, so the
# caller leaves them out.
proc hangar::skill::tool {name} {
    return [expr {[string tolower [file extension $name]] in {.py .sh .rb .pl .js .mjs}}]
}

# The first issue or PR that a text names, as "repo n" with repo one of
# the short names repos (such as "lumen 45" or "lumen #45"), or "".
proc hangar::skill::ref {text repos} {
    foreach {- r n} [regexp -all -inline {([A-Za-z0-9_.-]+) #?(\d+)} $text] {
        if {$r in $repos} { return "$r $n" }
    }
    return ""
}

# The seats whose work on the floor and "now" item in the queue of the
# plan name a different issue or PR. doc: the data of the page as a
# parsed dict (main, floor). The result: one fault text for each such
# seat. A seat with no ref on one side has no fault.
proc hangar::skill::workMismatch {doc} {
    set g {{d args} { if {[catch {dict get $d {*}$args} v]} { return "" }; return $v }}
    set repos [dict keys [apply $g $doc main repos]]
    set names [dict create W Windows M macOS L Linux]
    set seats [apply $g $doc main seats]
    set queue [apply $g $doc main queue]
    set work [apply $g $doc floor work]
    set faults {}
    foreach who {W M L} {
        if {![catch {dict get $seats $who} name] && $name ne ""} { dict set names $who $name }
        set w [apply $g $work $who]
        if {$w eq ""} continue
        if {[catch {dict get $w repo} r] || [catch {dict get $w n} n]} {
            set wr [ref [expr {[catch {dict get $w t} t] ? $w : $t}] $repos]
        } else {
            set wr "$r $n"
        }
        set qr ""
        set name [dict get $names $who]
        if {[catch {dict size $queue}]} continue
        dict for {sess items} $queue {
            if {[string first [string tolower $name] [string tolower $sess]] != 0} continue
            foreach item $items {
                if {[apply $g $item s] eq "now"} { set qr [ref [apply $g $item t] $repos]; break }
            }
        }
        if {$wr ne "" && $qr ne "" && $wr ne $qr} {
            lappend faults "the work of $name names $wr on the floor and $qr in the queue of the plan"
        }
    }
    return $faults
}
