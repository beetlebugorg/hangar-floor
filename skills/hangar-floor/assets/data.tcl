# SPDX-License-Identifier: MIT
#
# The data writer of the coordinator: it puts the documents of the status
# page as JSON files on a branch of the repository, which the page reads
# with the data source "GitHub branch". Run it in the folder of a clone of
# the repository:
#
#   tclsh data.tcl put PATH FILE
#   tclsh data.tcl push ?--remote origin? ?--branch hangar-floor-data? ?--folder DIR? ?--message TEXT?
#   tclsh data.tcl status
#   ztcl --allow file,channels,exec --tclsh data.tcl ...   (the same with ztcl)
#   hangar-floor data ...                                   (the same in the program)
#
# put     keeps FILE (one JSON object) for the document PATH. The branch
#         holds public data only: PATH is state/floor, and the writer
#         keeps only the public keys of the floor (lib/data.tcl,
#         PUBLIC_FLOOR_KEYS), so the token numbers and the talk go. It
#         refuses questions/*, inbox/*, river/*, state/main, and
#         state/plan: those stay in the private store. A second put of
#         the same PATH replaces the first.
# push    makes one commit with each kept document on the branch, on top of
#         the branch of the remote (or as the first commit of a new
#         branch), and pushes it without force. The list is then empty.
#         A push that the remote refuses because the branch moved tries
#         one more time on the new head.
# status  prints the kept documents.
#
# The writer uses the git of the machine and holds no token: git pushes
# with the login that it has. It changes no file of the work tree and not
# the index. The author of the commit is user.name and user.email of the
# git config. The logic is in lib/data.tcl.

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
if {![file exists [file join $lib data.tcl]]} { set lib [file join $here .. .. .. lib] }
source [file join $lib data.tcl]

proc fail {text} {
    puts stderr "data.tcl: $text"
    exit 1
}
proc git {args} {
    if {[catch {exec git {*}$args} out]} { return -code error $out }
    return $out
}
proc usage {} {
    return "usage: tclsh data.tcl put PATH FILE | push ?--remote R? ?--branch B? ?--folder DIR? ?--message TEXT? | status"
}

if {[lindex $argv 0] in {-h --help}} { puts [helpText]; exit 0 }
if {[catch {git rev-parse --git-dir} gitdir]} { fail "this folder is not in a git repository" }
set gitdir [file normalize $gitdir]
set listFile [file join $gitdir hangar-floor-data.list]

# The kept documents: a dict of file path -> blob SHA.
proc kept {} {
    global listFile
    set d [dict create]
    if {![file exists $listFile]} { return $d }
    set f [open $listFile r]
    foreach line [split [read $f] \n] {
        if {[llength $line] == 2} { dict set d [lindex $line 0] [lindex $line 1] }
    }
    close $f
    return $d
}
proc keep {d} {
    global listFile
    set f [open $listFile.new w]
    dict for {p sha} $d { puts $f "$p $sha" }
    close $f
    file rename -force $listFile.new $listFile
}

set cmd [lindex $argv 0]
set rest [lrange $argv 1 end]
switch -- $cmd {
    put {
        if {[llength $rest] != 2} { fail [usage] }
        lassign $rest path file
        set doc [hangar::data::publicPath $path]
        if {$doc eq ""} {
            if {[hangar::data::docPath $path] ne ""} { fail "\"$path\" is not public data. The branch holds only state/floor; questions, answers, the river, the plan, main, and the inbox stay in the private store." }
            fail "\"$path\" is no document path; the branch holds only state/floor"
        }
        if {[catch {open $file r} f]} { fail "cannot read $file" }
        fconfigure $f -encoding utf-8
        set text [read $f]
        close $f
        if {![hangar::data::jsonish $text]} { fail "$file is not one JSON object or list" }
        if {[string length $text] > 1048576} { fail "$file is larger than 1 MB; the page reads no such file" }
        # Only the public keys of the floor go to the branch.
        if {[catch {hangar::data::publicFloor $text} pub]} { fail "$file: $pub" }
        lassign $pub text gone
        if {[llength $gone]} { puts "removed the keys that are not public: [join $gone {, }]" }
        if {[catch {exec git hash-object -w --stdin << $text} sha]} { fail "git hash-object: $sha" }
        set d [kept]
        dict set d $doc $sha
        keep $d
        puts "kept $doc ([dict size $d] to push)"
    }
    status {
        set d [kept]
        if {![dict size $d]} { puts "nothing to push" }
        dict for {p sha} $d { puts "$p [string range $sha 0 11]" }
    }
    push {
        set remote origin
        set branch hangar-floor-data
        set folder ""
        set msg ""
        if {[llength $rest] % 2} { fail [usage] }
        foreach {k v} $rest {
            switch -- $k {
                --remote { set remote $v }
                --branch { set branch $v }
                --folder { set folder [string trim $v /] }
                --message { set msg $v }
                default { fail "unknown option $k; [usage]" }
            }
        }
        if {![regexp {^[A-Za-z0-9._/-]{1,100}$} $branch] || [string match *..* $branch]} { fail "a bad branch name: $branch" }
        if {$folder ne "" && (![regexp {^[A-Za-z0-9._/-]{1,200}$} $folder] || ".." in [split $folder /])} { fail "a bad folder: $folder" }
        set d [kept]
        # A list of an older writer can name a document that is not public.
        dict for {p sha} $d {
            if {[hangar::data::publicPath $p] eq ""} { fail "the list has $p, which is not public data; remove [file join $gitdir hangar-floor-data.list] and put state/floor again" }
        }
        if {![dict size $d]} { puts "nothing to push"; exit 0 }
        if {[catch {git config user.name} name] || [catch {git config user.email} email]} {
            fail "git has no user.name and user.email. Set them for this repository: git config user.name NAME; git config user.email ADDRESS"
        }
        if {$msg eq ""} { set msg [hangar::data::message [dict keys $d]] }
        set ref refs/hangar-floor/$branch
        for {set try 1} {$try <= 2} {incr try} {
            # The head of the branch on the remote, or none for a new branch.
            if {[catch {git ls-remote $remote refs/heads/$branch} heads]} { fail "git ls-remote $remote: $heads" }
            set files [dict create]
            set parent ""
            if {[string trim $heads] ne ""} {
                if {[catch {git fetch -q $remote +refs/heads/$branch:$ref} out]} { fail "git fetch $remote $branch: $out" }
                set parent [git rev-parse $ref]
                set private {}
                foreach line [split [git ls-tree -r --full-tree $parent] \n] {
                    if {![regexp {^(\d+) blob ([0-9a-f]+)\t(.+)$} $line - mode sha path]} continue
                    dict set files $path [list $mode $sha]
                    set inFolder [expr {$folder eq "" ? $path : [string range $path [string length $folder/] end]}]
                    if {($folder eq "" || [string match $folder/* $path]) && [hangar::data::docPath $inFolder] ne "" && [hangar::data::publicPath $inFolder] eq ""} { lappend private $path }
                }
                if {$try == 1 && [llength $private]} { puts "note: the branch still has documents that are not public: [join $private {, }]. The page does not read them; remove them from the branch." }
            }
            dict for {p sha} $d {
                dict set files [expr {$folder eq "" ? $p : "$folder/$p"}] [list 100644 $sha]
            }
            set made [dict create]
            foreach entry [hangar::data::plan $files] {
                lassign $entry dir children
                if {[catch {exec git mktree << [hangar::data::treeText $dir $children $made]} tree]} { fail "git mktree: $tree" }
                dict set made $dir $tree
            }
            set tree [dict get $made ""]
            if {$parent ne "" && [git rev-parse $parent^{tree}] eq $tree} {
                keep [dict create]
                puts "no change: the branch $branch has these documents"
                exit 0
            }
            set args [list commit-tree $tree -m $msg]
            if {$parent ne ""} { lappend args -p $parent }
            if {[catch {git {*}$args} commit]} { fail "git commit-tree: $commit" }
            # git and the remote write progress and "remote:" lines to
            # stderr even when the push works, and exec takes any text on
            # stderr as a failure. So stderr goes with stdout, and only the
            # exit status of git decides.
            if {![catch {exec git push -q $remote $commit:refs/heads/$branch 2>@1} out]} {
                foreach line [split $out \n] { if {[string trim $line] ne ""} { puts $line } }
                keep [dict create]
                puts "pushed [string range $commit 0 11] to $remote $branch: [dict size $d] documents"
                exit 0
            }
            if {$try == 2 || ![regexp {rejected|non-fast-forward|fetch first} $out]} {
                fail "git push $remote $branch: $out\nThe documents stay in the list. A program of ztcl starts git with no environment of your user, so git may find no login; run the same command with a tclsh then."
            }
        }
    }
    -h - --help { puts [helpText] }
    default { fail [usage] }
}
