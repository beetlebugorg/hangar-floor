# SPDX-License-Identifier: MIT
#
# The logic of the static build of the status page for S3 and CloudFront
# (tools/build-app.tcl static, tools/deploy-aws.tcl), with no host access.
#
# The build puts each file that a page loads into the folder a/, with the
# start of the hash of its content in its name, such as a/ztk.3f9c2a1b7d04.js.
# A new content gives a new name, so CloudFront and the browser can keep
# such a file for a year. index.html keeps its name and a short cache
# time, and it names the files of a/. The order of the build: the files
# that name no other file first (webgpu.js, ztk.wasm, river.tcl, the
# style), then ztk.js with the new names of its files, then the script of
# the page with the new names of ztk.js and river.tcl, then index.html.
#
# The page has no inline script and no inline style, so the content
# security policy can be strict: scripts and styles of the site only,
# WebAssembly, a worker from a blob (the clock of the sound), and data
# from the site and from api.github.com only.

namespace eval hangar::static {
    namespace export hashedName rewrite csp cacheOf typeOf deployCommands shellLine
}

# The name of a file with the first 12 characters of the hash of its
# content: ztk.js -> ztk.HASH.js.
proc hangar::static::hashedName {name hash} {
    if {![regexp {^[0-9a-f]{12,}$} $hash]} { error "a bad hash: $hash" }
    set ext [file extension $name]
    return "[file rootname $name].[string range $hash 0 11]$ext"
}

# A text with each old string replaced by its new string. pairs is a list
# of {old new count}: the old string must be in the text count times, so a
# change of the engine that moves a name stops the build.
proc hangar::static::rewrite {text pairs} {
    foreach p $pairs {
        lassign $p old new count
        set n [llength [regexp -all -inline -indices -- [regsub -all {[][\\$.^*+?(){}|]} $old {\\&}] $text]]
        if {$n != $count} { error "found \"$old\" $n times, not $count" }
        set text [string map [list $old $new] $text]
    }
    return $text
}

# The content security policy of the page. extra is a list of more hosts
# for connect-src, such as the address of the sign-in. meta 1 leaves out
# frame-ancestors, which a meta element cannot set: the header of
# CloudFront sets it.
proc hangar::static::csp {{extra {}} {meta 0}} {
    set connect [concat 'self' https://api.github.com $extra]
    return [join [list \
        "default-src 'none'" \
        "script-src 'self' 'wasm-unsafe-eval'" \
        "style-src 'self'" \
        "img-src 'self' data: blob:" \
        "font-src 'self'" \
        "connect-src [join $connect { }]" \
        "worker-src blob:" \
        "base-uri 'none'" \
        "form-action 'none'"] "; "][expr {$meta ? "" : "; frame-ancestors 'none'"}]
}

# The Cache-Control of a file of the build.
proc hangar::static::cacheOf {path} {
    if {[string match a/* $path]} { return "public, max-age=31536000, immutable" }
    return "public, max-age=60, must-revalidate"
}

# The Content-Type of a file of the build.
proc hangar::static::typeOf {path} {
    switch -- [file extension $path] {
        .html { return "text/html; charset=utf-8" }
        .js { return "text/javascript; charset=utf-8" }
        .css { return "text/css; charset=utf-8" }
        .wasm { return "application/wasm" }
        .tcl - .txt { return "text/plain; charset=utf-8" }
        .json { return "application/json" }
        default { return "application/octet-stream" }
    }
}

# The commands of a deploy of the folder dir: aws s3 sync of the files of
# a/ first, one sync for each kind of file, so each has its Content-Type
# (a page never names a file that is not there yet); then each other file
# with a short cache time; then one invalidation of the files that keep
# their names. No --delete: a page that is open keeps its old files.
# files is the list of the paths of the build. Each command is a list of
# words.
proc hangar::static::deployCommands {dir files bucket distribution} {
    if {![regexp {^[a-z0-9][a-z0-9.-]{1,61}[a-z0-9]$} $bucket] || [string match *..* $bucket]} { error "a bad bucket name: $bucket" }
    if {![regexp {^[A-Z0-9]{8,20}$} $distribution]} { error "a bad distribution id: $distribution" }
    set out {}
    set exts [lsort -unique [lmap f $files { expr {[string match a/* $f] ? [file extension $f] : [continue]} }]]
    foreach ext $exts {
        lappend out [list aws s3 sync [file join $dir a] s3://$bucket/a --exclude * --include *$ext --cache-control [cacheOf a/x$ext] --content-type [typeOf x$ext]]
    }
    set paths {}
    foreach f [lsort $files] {
        if {[string match a/* $f]} continue
        lappend out [list aws s3 cp [file join $dir $f] s3://$bucket/$f --cache-control [cacheOf $f] --content-type [typeOf $f]]
        lappend paths /$f
    }
    if {"/index.html" in $paths} { lappend paths / }
    lappend out [concat [list aws cloudfront create-invalidation --distribution-id $distribution --paths] $paths]
    return $out
}

# A command as one line for sh: each word in single quotes when it has a
# character other than A-Z a-z 0-9 and _ - . / : = , +.
proc hangar::static::shellLine {words} {
    join [lmap w $words {
        expr {[regexp {^[A-Za-z0-9_./:=,+-]+$} $w] ? $w : "'[string map [list ' '\\''] $w]'"}
    }] " "
}
