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
# its sample data goes to demo/. The icons and the social picture come
# from brand/.
#
# The header of each page is the header of the beetlebug site kit, the
# same on each beetlebug site: brand/kit/ has a copy of the kit (update
# it with the sync.sh of the kit, and copy bb-header.html and
# bb-head.html). The header has a short menu, the home link and {{SELF}};
# menu.js of bb-head.html puts the whole menu of the kit in it. The site sets only the color tokens, in tools/site.css.
# The kit goes to kit/.
#
# The Markdown reader is lib/markdown.tcl. This script reads and writes
# the files.

set root [file dirname [file dirname [file normalize [info script]]]]
set skill [file join $root skills hangar-floor]
set ref [file join $skill references]
set repoURL https://github.com/beetlebugorg/hangar-floor

# source, output name, group, title in the menu
# The groups: Start (a first team), Guides (one task each), Reference
# (each tool and each key, exact), and Explanation (why).
set pages [list \
    [file join $root docs index.md] index.html "" Home \
    [file join $root docs install.md] install.html Start Install \
    [file join $root docs first-team.md] first-team.html Start "A first team" \
    [file join $root docs guide-update.md] guide-update.html Guides "The update with tick" \
    [file join $ref gate.md] gate.html Guides "The gate" \
    [file join $ref milestones.md] milestones.html Guides Milestones \
    [file join $ref release.md] release.html Guides "The release" \
    [file join $root docs guide-estimates.md] guide-estimates.html Guides Estimates \
    [file join $root docs guide-second-repo.md] guide-second-repo.html Guides "A second repository" \
    [file join $root docs guide-helper.md] guide-helper.html Guides "A helper agent" \
    [file join $ref briefs.md] briefs.html Guides "Briefs for workers" \
    [file join $ref troubleshooting.md] troubleshooting.html Guides "Faults and fixes" \
    [file join $root docs hosting-aws.md] hosting-aws.html Guides "Host it on AWS" \
    [file join $root docs guide-offline.md] guide-offline.html Guides "Try it with no GitHub" \
    [file join $skill assets] tools.html Reference "The tools" \
    [file join $ref data-shapes.md] data-shapes.html Reference "The data format" \
    [file join $skill assets site README.md] status-page.html Reference "The status page" \
    [file join $ref github.md] github.html Reference "GitHub access" \
    [file join $root CHANGELOG.md] changelog.html Reference Changes \
    [file join $root docs how-it-works.md] how-it-works.html Explanation "How it works" \
    [file join $root docs limits.md] limits.html Explanation Limits]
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

# The page of the tools, made from the header comment of each tool, so
# that it cannot differ from the code.
proc toolsPage {assets} {
    set out "# The tools\n\nThis page has the header of each tool of the skill, with each option. It is the same text as the `--help` of the tool.\n\nRun a tool with a tclsh of Tcl 8.6 or later, or with the program `hangar-floor` (`hangar-floor tick`, `hangar-floor data`).\n"
    foreach name {tick counts estimates tokens milestones data serve gate.template} {
        set lines [split [slurp [file join $assets $name.tcl]] \n]
        set body {}
        foreach line [lrange $lines 1 end] {
            if {![string match "#*" $line]} break
            lappend body [regsub {^# ?} $line ""]
        }
        append out "\n## assets/$name.tcl\n\n```\n[string trim [join $body \n] \n]\n```\n"
    }
    append out "\nNext: \[the data format\](references/data-shapes.md).\n"
    return $out
}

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
set kit [file join $root brand kit]
set head [string trim [slurp [file join $kit bb-head.html]]]
set menuURL https://beetlebug.org/hangar-floor/
set header [string map [list \
    {{{SELF}}} "<a href=\"$menuURL\" aria-current=\"page\"><span class=\"bb-glyph\">hf</span><span class=\"bb-name\">Hangar Floor</span><small>Projects run by AI</small></a>" \
    {{{HERE_URL}}} index.html {{{GLYPH}}} hf {{{HERE_NAME}}} "Hangar Floor" \
    {{{LINKS}}} "<a class=\"bb-keep\" href=\"demo/\">Demo</a><a href=\"$repoURL/releases/latest\">Download</a><a href=\"$repoURL\">GitHub</a>" \
    {{{SIBS}}} ""] [string trim [slurp [file join $kit bb-header.html]]]]
set count 0
foreach {src name group label} $pages {
    if {![file exists $src]} continue
    set text [expr {[file isdirectory $src] ? [toolsPage $src] : [slurp $src]}]
    set title $label
    regexp -line {^# (.+)$} $text -> title
    set full [expr {$name eq "index.html" ? $title : "$title · Hangar Floor"}]
    spit [file join $out $name] "<!doctype html>
<html lang=\"en\"><head><meta charset=\"utf-8\"><meta name=\"viewport\" content=\"width=device-width,initial-scale=1\">
<title>[esc $full]</title><meta name=\"description\" content=\"Hangar Floor: a Claude Code skill that runs a small team of AI coding sessions on a project, with a status page.\">
$head<link rel=\"stylesheet\" href=\"kit/bb.css\"><script src=\"kit/bb.js\" defer></script>
<link rel=\"icon\" href=\"favicon.svg\" type=\"image/svg+xml\"><link rel=\"icon\" href=\"favicon-32.png\" sizes=\"32x32\"><link rel=\"apple-touch-icon\" href=\"apple-touch-icon.png\"><meta property=\"og:image\" content=\"https://beetlebug.org/hangar-floor/social.png\"><style>$css</style></head><body>
$header
<div class=\"wrap\"><nav id=\"nav\"><button class=\"menu\" aria-expanded=\"false\" aria-controls=\"links\">Pages</button><div class=\"links\" id=\"links\">[menu $name]</div></nav>
<main>[hangar::markdown::render $text [list href $src]]</main></div>
<footer>Hangar Floor · MIT</footer>
<script>var n=document.getElementById(\"nav\"),b=n.querySelector(\".menu\");b.onclick=function(){var o=n.classList.toggle(\"open\");b.setAttribute(\"aria-expanded\",o)};</script>
</body></html>
"
    incr count
}
file copy [file join $skill assets site] [file join $out demo]
file mkdir [file join $out kit]
foreach f {bb.css bb.js fonts} { file copy [file join $kit $f] [file join $out kit $f] }
# The icons and the social picture of brand/.
foreach f {favicon.svg favicon.ico favicon-32.png apple-touch-icon.png social.png} { file copy [file join $root brand $f] [file join $out $f] }
file delete [file join $out demo README.md]
spit [file join $out .nojekyll] ""
puts "wrote $count pages and the demo to $out"
