# SPDX-License-Identifier: MIT
#
# The rules of the check of the skill, with no host access. Each proc
# takes the text of a file and gives a list of faults; the tool reads
# the files.

namespace eval hangar::skill {
    namespace export header links private tool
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
