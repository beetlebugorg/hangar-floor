# SPDX-License-Identifier: MIT
#
# A small JSON reader and writer for the tools of the skill. A tclsh has
# no JSON library, and a tool must run in each tclsh, so this file is
# plain Tcl.
#
# A value keeps its type, so a value that the reader reads, the writer
# writes back the same:
#
#   {o {KEY VALUE ...}}   an object, its keys in their order
#   {a {VALUE ...}}       an array
#   {s TEXT}              a string
#   {n TEXT}              a number, as its text
#   {b true} {b false}    a boolean
#   {z}                   null
#
# parse reads one value and refuses text after it. get walks a path of
# keys and indexes, and gives {} for a missing step. plain gives the
# text of a string, a number, or a boolean, and "" for the rest.

namespace eval hangar::json {
    namespace export parse write pretty get plain str obj arr num
}

# One JSON value from text, or an error with the place of the fault.
proc hangar::json::parse {text} {
    set i 0
    set v [Value $text i]
    Space $text i
    if {$i < [string length $text]} { error "JSON: text after the value at $i" }
    return $v
}

proc hangar::json::Space {text iv} {
    upvar 1 $iv i
    if {[regexp -start $i -indices {\A[ \t\r\n]*} $text m]} { set i [expr {[lindex $m 1] + 1}] }
}

proc hangar::json::Value {text iv} {
    upvar 1 $iv i
    Space $text i
    set c [string index $text $i]
    switch -- $c {
        "\{" {
            incr i
            set out {}
            Space $text i
            if {[string index $text $i] eq "\}"} { incr i; return [list o $out] }
            while 1 {
                Space $text i
                if {[string index $text $i] ne "\""} { error "JSON: a key wants a string at $i" }
                set k [lindex [Value $text i] 1]
                Space $text i
                if {[string index $text $i] ne ":"} { error "JSON: a colon wants to follow a key at $i" }
                incr i
                dict set out $k [Value $text i]
                Space $text i
                set c [string index $text $i]
                incr i
                if {$c eq "\}"} { return [list o $out] }
                if {$c ne ","} { error "JSON: a comma or a brace wants to follow a value at [expr {$i - 1}]" }
            }
        }
        "\[" {
            incr i
            set out {}
            Space $text i
            if {[string index $text $i] eq "\]"} { incr i; return [list a $out] }
            while 1 {
                lappend out [Value $text i]
                Space $text i
                set c [string index $text $i]
                incr i
                if {$c eq "\]"} { return [list a $out] }
                if {$c ne ","} { error "JSON: a comma or a bracket wants to follow a value at [expr {$i - 1}]" }
            }
        }
        "\"" {
            if {![regexp -start $i -indices {\A"((?:[^"\\]|\\.)*)"} $text m s]} { error "JSON: a string with no end at $i" }
            set raw [string range $text {*}$s]
            set i [expr {[lindex $m 1] + 1}]
            # The escapes of JSON are escapes of Tcl too (\u gives one code
            # unit, and \/ gives /).
            return [list s [subst -nocommands -novariables $raw]]
        }
        default {
            if {[regexp -start $i -indices {\A-?\d+(?:\.\d+)?(?:[eE][-+]?\d+)?} $text m]} {
                set i [expr {[lindex $m 1] + 1}]
                return [list n [string range $text {*}$m]]
            }
            foreach {word v} {true {b true} false {b false} null {z}} {
                if {[string range $text $i [expr {$i + [string length $word] - 1}]] eq $word} {
                    incr i [string length $word]
                    return $v
                }
            }
            error "JSON: no value at $i"
        }
    }
}

# A JSON string of a text.
proc hangar::json::str {s} {
    set s [string map {\\ \\\\ \" \\\" \n \\n \r \\r \t \\t} $s]
    regsub -all {[\x00-\x1f]} $s {} s
    return "\"$s\""
}

# The text of a value, in one line.
proc hangar::json::write {v} {
    switch -- [lindex $v 0] {
        o {
            set parts {}
            dict for {k x} [lindex $v 1] { lappend parts "[str $k]: [write $x]" }
            return "\{[join $parts {, }]\}"
        }
        a { return "\[[join [lmap x [lindex $v 1] { write $x }] {, }]\]" }
        s { return [str [lindex $v 1]] }
        n - b { return [lindex $v 1] }
        default { return null }
    }
}

# The text of a value for a person to edit: an object or an array of
# objects and arrays on more lines, with two spaces for each level; the
# rest on one line.
proc hangar::json::pretty {v {pad ""}} {
    set in "$pad  "
    switch -- [lindex $v 0] {
        o {
            if {![dict size [lindex $v 1]]} { return "\{\}" }
            set parts {}
            dict for {k x} [lindex $v 1] { lappend parts "$in[str $k]: [pretty $x $in]" }
            return "\{\n[join $parts ",\n"]\n$pad\}"
        }
        a {
            set l [lindex $v 1]
            if {[lsearch -index 0 -exact $l o] < 0 && [lsearch -index 0 -exact $l a] < 0} { return [write $v] }
            return "\[\n[join [lmap x $l { set _ "$in[pretty $x $in]" }] ",\n"]\n$pad\]"
        }
        default { return [write $v] }
    }
}

# The value at a path of keys (of objects) and indexes (of arrays), or {}.
proc hangar::json::get {v args} {
    foreach step $args {
        switch -- [lindex $v 0] {
            o { if {![dict exists [lindex $v 1] $step]} { return {} }; set v [dict get [lindex $v 1] $step] }
            a { if {![string is integer -strict $step]} { return {} }; set v [lindex [lindex $v 1] $step]; if {$v eq ""} { return {} } }
            default { return {} }
        }
    }
    return $v
}

# The plain text of a string, a number, or a boolean, else "".
proc hangar::json::plain {v} {
    expr {[lindex $v 0] in {s n b} ? [lindex $v 1] : ""}
}

# Typed values from Tcl values.
proc hangar::json::obj {args} { list o $args }
proc hangar::json::arr {list} { list a $list }
proc hangar::json::num {n} { list n $n }
