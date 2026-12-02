# SPDX-License-Identifier: MIT
#
# Builds the status page from its sources, app/ (the Tcl app) and web/
# (the shells of the pages and the JavaScript modules):
#
#   ztcl --allow file,channels --tclsh tools/build-app.tcl site ?--check?
#   ztcl --allow file,channels --tclsh tools/build-app.tcl live DIR --home FILE ?--engine DIR? ?--check?
#
# site  writes the package site, skills/hangar-floor/assets/site/:
#       index.html (title "Hangar Floor", #home {}) and river.tcl. It keeps
#       data.json, README.md, and the engine files (ztk.js, webgpu.js,
#       ztk.wasm) that are there.
# live  writes a copy for a Claude artifact into DIR: river.html (the full
#       page), floor.html (the shared floor), and river/ with river.tcl and
#       the engine files. FILE is a JSON object with the settings of that
#       copy: "title" (the <title>) and "home" (the element #home; in
#       floor.html, "tokens": false keeps the token data off). The
#       settings of a copy stay outside this repo.
# --check builds in memory and compares: exit 1 when an output is stale.
#
# The app is one file, river.tcl: the files of app/files.list joined in
# order, each part after a line that names its source file. The pages
# are the shells of web/ with the modules joined into one module script:
# a line "import ..." goes, and a word "export" at the start of a line
# goes, so the modules share one scope. The engine will be able to put
# the app into one wasm file (ztk issue 684); the list of app/files.list
# is the one list of the app files for that too.

set root [file dirname [file dirname [file normalize [info script]]]]
set siteDir [file join $root skills hangar-floor assets site]
set PAGE {sun.mjs data.mjs github.mjs music.mjs sound.mjs page.mjs main.mjs}
set SHARE {sun.mjs data.mjs music.mjs sound.mjs page.mjs share.mjs}
set ENGINE {ztk.js webgpu.js ztk.wasm}

proc fail {text} { puts stderr "build-app: $text"; exit 1 }
proc slurp {path} {
    set f [open $path r]
    fconfigure $f -encoding utf-8
    set text [read $f]
    close $f
    return $text
}

# The joined app: the files of app/files.list in order.
proc joinApp {} {
    set dir [file join $::root app]
    set out "# river.tcl: built by tools/build-app.tcl from app/ (the order of app/files.list).\n# Edit the files of app/, not this file.\n"
    foreach line [split [slurp [file join $dir files.list]] \n] {
        set name [string trim $line]
        if {$name eq "" || [string index $name 0] eq "#"} continue
        if {![regexp {^[a-z0-9-]+\.tcl$} $name]} { fail "app/files.list: a bad name \"$name\"" }
        append out "\n# ---- app/$name ----\n" [slurp [file join $dir $name]]
    }
    return $out
}

# The joined modules of a page, as the text of one module script.
proc joinWeb {names} {
    set out {}
    foreach name $names {
        set lines {}
        foreach line [split [string trimright [slurp [file join $::root web $name]] \n] \n] {
            if {[string match "import *" $line]} continue
            if {[string match "export *" $line]} { set line [string range $line 7 end] }
            lappend lines $line
        }
        append out "// ---- web/$name ----\n" [join $lines \n] \n
    }
    return [string trimright $out \n]
}

# A page from its shell: the title, the text of #home, and the script.
proc page {shell title home names} {
    set text [slurp [file join $::root web $shell]]
    set title [string map {& &amp; < &lt; > &gt;} $title]
    # The text of #home ends no script element.
    set home [string map [list </ "<\\/"] $home]
    string map [list @TITLE@ $title @HOME@ $home @SCRIPT@ [joinWeb $names]] $text
}

# Writes (or with check, compares) the text of a file.
proc emit {path text check} {
    if {$check} {
        if {![file exists $path] || [slurp $path] ne $text} { lappend ::stale $path }
        return
    }
    file mkdir [file dirname $path]
    set f [open $path.new w]
    fconfigure $f -encoding utf-8 -translation lf
    puts -nonewline $f $text
    close $f
    file rename -force $path.new $path
}
proc copyFile {from to check} {
    if {![file exists $from]} { fail "missing $from" }
    if {$check} {
        if {![file exists $to] || [file size $to] != [file size $from]} { lappend ::stale $to }
        return
    }
    file mkdir [file dirname $to]
    file copy -force $from $to
}

set args $argv
set check [expr {"--check" in $args}]
set args [lsearch -all -inline -not -exact $args --check]
set stale {}
set app [joinApp]
switch -- [lindex $args 0] {
    site {
        if {[llength $args] != 1} { fail "usage: build-app.tcl site ?--check?" }
        emit [file join $siteDir index.html] [page page.html "Hangar Floor" "{}" $PAGE] $check
        emit [file join $siteDir river.tcl] $app $check
        foreach name [concat $ENGINE data.json] {
            if {![file exists [file join $siteDir $name]]} { fail "the site lacks $name" }
        }
    }
    live {
        set opts [lrange $args 2 end]
        set dir [lindex $args 1]
        if {$dir eq "" || [llength $opts] % 2} { fail "usage: build-app.tcl live DIR --home FILE ?--engine DIR? ?--check?" }
        set o [dict create --home "" --engine ""]
        foreach {k v} $opts { if {![dict exists $o $k]} { fail "unknown option $k" }; dict set o $k $v }
        if {[dict get $o --home] eq ""} { fail "live needs --home FILE" }
        set conf [slurp [dict get $o --home]]
        # The settings file: {"title": "...", "home": {...}} on one line each.
        if {![regexp {"title"\s*:\s*"([^"\\<>]{1,60})"} $conf -> title]} { fail "the settings need a title" }
        if {![regexp {"home"\s*:\s*(\{.*\})\s*\}\s*$} $conf -> home]} { fail "the settings need a home object" }
        emit [file join $dir river.html] [page page.html $title $home $PAGE] $check
        emit [file join $dir floor.html] [page share.html $title $home $SHARE] $check
        emit [file join $dir river river.tcl] $app $check
        set engine [dict get $o --engine]
        if {$engine eq ""} { set engine $siteDir }
        foreach name $ENGINE { copyFile [file join $engine $name] [file join $dir river $name] $check }
    }
    default { fail "usage: build-app.tcl site|live ... ?--check?" }
}
if {$check} {
    if {[llength $stale]} { foreach p $stale { puts stderr "build-app: stale: $p" }; exit 1 }
    puts "build-app: up to date"
} else {
    puts "build-app: ok"
}
