# SPDX-License-Identifier: BSD-2-Clause
#
# Checks the skill before a merge and before a release:
#
#   ztcl --allow file,channels --tclsh tools/check.tcl
#
# It checks the header of SKILL.md, each JSON file, each link between the
# Markdown files, the files that the status page loads, that each tool of
# the skill is a Tcl script, and that no file holds a local path or an
# address of a person.

package require ztcl::json
set root [file dirname [file dirname [file normalize [info script]]]]
set skill [file join $root skills hangar-floor]
set faults {}
proc fault {text} { lappend ::faults $text }
proc slurp {path} {
    set f [open $path]
    fconfigure $f -encoding utf-8
    set text [read $f]
    close $f
    return $text
}
# Each file below a folder, with no .git, dist, _site, or build.
proc walk {dir} {
    set out {}
    foreach p [lsort [glob -nocomplain -directory $dir -- * .github]] {
        if {[file tail $p] in {.git dist _site build}} continue
        if {[file isdirectory $p]} { lappend out {*}[walk $p] } else { lappend out $p }
    }
    return $out
}

# The header of SKILL.md: a name that matches the folder, and a description.
set text [slurp [file join $skill SKILL.md]]
if {![regexp {^---\n(.*?)\n---\n} $text -> head]} {
    fault "SKILL.md: no header"
} else {
    set name ""
    set desc ""
    regexp -line {^name:\s*(.*)$} $head -> name
    regexp -line {^description:\s*(.*)$} $head -> desc
    if {[string trim $name] ne "hangar-floor"} { fault "SKILL.md: the name is not hangar-floor" }
    set n [string length [string trim $desc]]
    if {$n < 40 || $n > 1024} { fault "SKILL.md: the description has $n characters; 40 to 1024 are allowed" }
}

set rootlen [expr {[string length $root] + 1}]
foreach path [walk $root] {
    set rel [string range $path $rootlen end]
    set ext [file extension $path]
    if {$ext in {.wasm .png .jpg .ico .zip .skill}} continue
    # The skill and the tools of the repo are Tcl only.
    if {$ext in {.py .sh .rb .pl} || ($ext in {.js .mjs} && ![string match skills/hangar-floor/assets/site/* $rel])} {
        fault "$rel: a tool that is not a Tcl script"
    }
    set body [slurp $path]
    if {$ext eq ".json" && ![ztcl::json valid $body]} { fault "$rel: not valid JSON" }
    if {$ext eq ".md"} {
        # Each relative link goes to a file that exists.
        foreach {- target} [regexp -all -inline {\]\(([^)#\s]+)(?:#[^)]*)?\)} $body] {
            if {[regexp {^[a-z]+:} $target]} continue
            if {![file exists [file join [file dirname $path] $target]]} {
                fault "$rel: the link $target goes to no file"
            }
        }
    }
    if {$rel ne "tools/check.tcl"} {
        if {[regexp {/home/[a-z]|/Users/[A-Za-z]|C:\\Users} $body]} { fault "$rel: a local path" }
        if {[regexp {[A-Za-z0-9._-]+@[A-Za-z0-9-]+\.(com|org|net|io)\M} $body]} { fault "$rel: an address of a person" }
    }
}

# The status page: each file that it loads is there, and all from this host.
set site [file join $skill assets site]
foreach name {index.html river.tcl data.json ztk.js ztk.wasm webgpu.js README.md} {
    if {![file exists [file join $site $name]]} { fault "the status page lacks $name" }
}
if {[regexp {(src|href)=["']https?://} [slurp [file join $site index.html]]]} {
    fault "index.html loads a file from another host"
}

foreach f $faults { puts "FAULT $f" }
puts "check: [llength $faults] faults"
exit [expr {[llength $faults] > 0}]
