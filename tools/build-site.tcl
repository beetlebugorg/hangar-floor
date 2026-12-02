# SPDX-License-Identifier: MIT
#
# Builds the doc site into a folder:
#
#   ztcl --allow file,channels --tclsh tools/build-site.tcl OUT
#
# Each page comes from one Markdown file. The pages of docs/ are written
# for a person. The pages of the gate, the milestones, the release, the
# briefs, the data format, and the faults come from the files of the
# skill, so the site and the skill never differ. The status page with
# its sample data goes to demo/.
#
# The Markdown reader is lib/markdown.tcl. This script reads and writes
# the files.

set root [file dirname [file dirname [file normalize [info script]]]]
set skill [file join $root skills hangar-floor]
set ref [file join $skill references]
set repoURL https://github.com/beetlebugorg/hangar-floor

# source, output name, group, title in the menu
set pages [list \
    [file join $root docs index.md] index.html "" Home \
    [file join $root docs install.md] install.html Start Install \
    [file join $root docs how-it-works.md] how-it-works.html Start "How it works" \
    [file join $ref github.md] github.html Start "GitHub access" \
    [file join $ref gate.md] gate.html "The process" "The gate" \
    [file join $ref milestones.md] milestones.html "The process" Milestones \
    [file join $ref release.md] release.html "The process" "The release" \
    [file join $ref briefs.md] briefs.html "The process" "Briefs for workers" \
    [file join $ref troubleshooting.md] troubleshooting.html "The process" "Faults and fixes" \
    [file join $skill assets site README.md] status-page.html "The status page" "The status page" \
    [file join $ref data-shapes.md] data-shapes.html "The status page" "The data format" \
    [file join $root docs hosting-aws.md] hosting-aws.html "The status page" "Host it on AWS" \
    [file join $root CHANGELOG.md] changelog.html Project Changes]
foreach {src name group label} $pages { set bySource([file normalize $src]) $name }

proc slurp {path} {
    set f [open $path]
    fconfigure $f -encoding utf-8
    set text [read $f]
    close $f
    return $text
}
proc spit {path text} {
    set f [open $path w]
    fconfigure $f -encoding utf-8
    puts -nonewline $f $text
    close $f
}
source [file join $root lib markdown.tcl]

# The address of a link of a page. A link to a Markdown file of the site
# goes to its page, and a link to another file of the repo goes to GitHub.
proc href {src target} {
    global bySource root repoURL
    if {[regexp {^[a-z]+:} $target] || [string index $target 0] eq "#" || [string index $target end] eq "/"} {
        return $target
    }
    set frag ""
    regexp {^([^#]*)(#.*)$} $target -> target frag
    set path [file normalize [file join [file dirname $src] $target]]
    if {[info exists bySource($path)]} { return $bySource($path)$frag }
    return $repoURL/blob/main/[string range $path [expr {[string length $root] + 1}] end]$frag
}
proc esc {text} { hangar::markdown::esc $text }

proc menu {current} {
    global pages
    set out ""
    set last ""
    foreach {src name group label} $pages {
        if {![file exists $src]} continue
        if {$group ne $last && $group ne ""} { append out "<h2>[esc $group]</h2>\n" }
        set last $group
        set cur [expr {$name eq $current ? " aria-current=\"page\"" : ""}]
        append out "<a href=\"$name\"$cur>[esc $label]</a>\n"
    }
    return $out
}

if {[llength $argv] != 1} {
    puts stderr "usage: ztcl --allow file,channels --tclsh tools/build-site.tcl OUT"
    exit 2
}
set out [file normalize [lindex $argv 0]]
file delete -force $out
file mkdir $out
set css [slurp [file join $root tools site.css]]
set logo [string trim [slurp [file join $root tools logo.svg]]]
set count 0
foreach {src name group label} $pages {
    if {![file exists $src]} continue
    set text [slurp $src]
    set title $label
    regexp -line {^# (.+)$} $text -> title
    set full [expr {$name eq "index.html" ? $title : "$title · Hangar Floor"}]
    spit [file join $out $name] "<!doctype html>
<html lang=\"en\"><head><meta charset=\"utf-8\"><meta name=\"viewport\" content=\"width=device-width,initial-scale=1\">
<title>[esc $full]</title><meta name=\"description\" content=\"Hangar Floor: a Claude Code skill that runs a small team of AI coding sessions on a project, with a status page.\">
<link rel=\"icon\" href=\"data:,\"><style>$css</style></head><body>
<header><a class=\"name\" href=\"index.html\">$logo Hangar Floor</a><div class=\"right\"><a href=\"demo/\">Demo</a><a href=\"$repoURL/releases/latest\">Download</a><a href=\"$repoURL\">GitHub</a></div></header>
<div class=\"wrap\"><nav id=\"nav\"><button class=\"menu\" aria-expanded=\"false\" aria-controls=\"links\">Pages</button><div class=\"links\" id=\"links\">[menu $name]</div></nav>
<main>[hangar::markdown::render $text [list href $src]]</main></div>
<footer>Hangar Floor · MIT</footer>
<script>var n=document.getElementById(\"nav\"),b=n.querySelector(\".menu\");b.onclick=function(){var o=n.classList.toggle(\"open\");b.setAttribute(\"aria-expanded\",o)};</script>
</body></html>
"
    incr count
}
file copy [file join $skill assets site] [file join $out demo]
file delete [file join $out demo README.md]
spit [file join $out .nojekyll] ""
puts "wrote $count pages and the demo to $out"
