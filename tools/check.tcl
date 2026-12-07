# SPDX-License-Identifier: MIT
#
# Checks the repo before a merge and before a release:
#
#   ztcl --allow file,channels --tclsh tools/check.tcl
#
# It checks the header of SKILL.md, each JSON file, each link between the
# Markdown files, the files that the status page loads, that each tool is
# a Tcl script, that no file holds a local path or an address of a
# person, and that the work of a seat on the floor and in the queue of
# the plan name the same issue or PR (in each JSON file with the keys
# main and floor). Give the two files of the data of a live floor to
# check them too:
#
#   ztcl --allow file,channels --tclsh tools/check.tcl ?--main state/main.json --floor state/floor.json? The rules are in lib/skill.tcl; this script reads the files.

package require ztcl::json
set root [file dirname [file dirname [file normalize [info script]]]]
source [file join $root lib skill.tcl]
set skill [file join $root skills hangar-floor]
set site [file join $skill assets site]
set faults {}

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

foreach f [hangar::skill::header [slurp [file join $skill SKILL.md]] hangar-floor] {
    lappend faults "SKILL.md: $f"
}
set rootlen [expr {[string length $root] + 1}]
foreach path [walk $root] {
    set rel [string range $path $rootlen end]
    set ext [file extension $path]
    if {$ext in {.wasm .png .jpg .ico .zip .skill .ttf .woff2}} continue
    # The JavaScript of the status page (web/, its tests, and the built site) is
    # page code, not a tool. lambda/ is the sign-in function of the site, for
    # Node.js on AWS Lambda: also not a tool of the skill. brand/kit/ is the
    # copy of the beetlebug site kit, and docs/style/kit/ the copy of the kit
    # of Flight Manual, for the doc site.
    if {[hangar::skill::tool $rel] && ![string match skills/hangar-floor/assets/site/* $rel] && ![string match web/* $rel] && ![string match tests/web/* $rel] && ![string match lambda/* $rel] && ![string match brand/kit/* $rel] && ![string match docs/style/kit/* $rel]} {
        lappend faults "$rel: a tool that is not a Tcl script"
    }
    set body [slurp $path]
    if {$ext eq ".json" && ![ztcl::json valid $body]} { lappend faults "$rel: not valid JSON" }
    if {$ext eq ".json" && [ztcl::json valid $body] && ![catch {ztcl::json parse -null "" $body} doc]} {
        foreach f [hangar::skill::workMismatch $doc] { lappend faults "$rel: $f" }
    }
    if {$ext eq ".md"} {
        foreach target [hangar::skill::links $body] {
            if {![file exists [file join [file dirname $path] $target]]} {
                lappend faults "$rel: the link $target goes to no file"
            }
        }
    }
    # The rules and their tests name the patterns that they look for.
    if {$rel ni {lib/skill.tcl tests/skill.test}} {
        foreach f [hangar::skill::private $body] { lappend faults "$rel: $f" }
    }
}
# The data of a live floor: the work against the queue of the plan.
set given [dict create]
foreach {k v} $argv {
    if {$k ni {--main --floor} || $v eq ""} { puts stderr "usage: check.tcl ?--main FILE --floor FILE?"; exit 2 }
    if {![file exists $v] || ![ztcl::json valid [set body [slurp $v]]]} { lappend faults "$v: no file of valid JSON"; continue }
    dict set given [string range $k 2 end] [ztcl::json parse -null "" $body]
}
if {[dict size $given] == 2} {
    foreach f [hangar::skill::workMismatch $given] { lappend faults "the data: $f" }
}
# The status page: each file that it loads is there, and all from this host.
foreach name {index.html river.tcl data.json ztk.js ztk.wasm webgpu.js README.md} {
    if {![file exists [file join $site $name]]} { lappend faults "the status page lacks $name" }
}
if {[regexp {(src|href)=["']https?://} [slurp [file join $site index.html]]]} {
    lappend faults "index.html loads a file from another host"
}

foreach f $faults { puts "FAULT $f" }
puts "check: [llength $faults] faults"
exit [expr {[llength $faults] > 0}]
