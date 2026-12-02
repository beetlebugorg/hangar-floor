# SPDX-License-Identifier: MIT
#
# The start of the program hangar-floor. It has no logic: lib/cli.tcl
# reads the command line, and this script does what the result says with
# the files and the programs of the host.

set here [file dirname [info script]]
source [file join $here lib cli.tcl]
set skill [file join $here skills hangar-floor]
set assets [file join $skill assets]

# Copies a folder of the program to the disk, file by file.
proc copyTree {from to} {
    file mkdir $to
    foreach p [lsort [glob -nocomplain -directory $from -- *]] {
        set dst [file join $to [file tail $p]]
        if {[file isdirectory $p]} {
            copyTree $p $dst
        } else {
            # The mode comes from fconfigure: `open FILE rb` reads a file
            # of the program as text in ztcl 1.0.0-beta.7.
            set in [open $p]
            set out [open $dst w]
            fconfigure $in -translation binary
            fconfigure $out -translation binary
            fcopy $in $out
            close $in
            close $out
        }
    }
}

proc stop {text {code 1}} {
    puts stderr "hangar-floor: $text"
    exit $code
}

# A program of ztcl starts each other program with no environment of the
# user today. gh then finds no login, and the checks of a gate find no
# tools. Until ztcl has a key for that, the two commands that need it
# say so and name the way that works.
proc needEnv {name script} {
    if {[catch {exec sh -c {test -n "$HOME"}}]} {
        stop "`$name` needs the environment of your user for the programs that it starts.\nThis build cannot give it yet. Use a tclsh for now:  tclsh $script"
    }
}

set plan [hangar::cli::parse $argv]
switch [dict get $plan do] {
    install {
        switch [dict get $plan where] {
            dir { set dir [dict get $plan dir] }
            project { set dir [file join [pwd] .claude skills] }
            home {
                if {[info exists env(HOME)]} {
                    set dir [file join $env(HOME) .claude skills]
                } elseif {[info exists env(USERPROFILE)]} {
                    set dir [file join $env(USERPROFILE) .claude skills]
                } else {
                    stop "no home folder; give the skills folder: hangar-floor install DIR"
                }
            }
        }
        set to [file join $dir hangar-floor]
        if {[file exists $to]} { stop "$to exists. Remove it first, so no old file stays." }
        copyTree $skill $to
        # The tools of the skill find their logic in `lib` beside them.
        copyTree [file join $here lib] [file join $to assets lib]
        # The logos are for the repo and its sites, not for the skill.
        file delete [file join $to assets lib logo.tcl]
        puts "The skill is in $to"
        puts "Start Claude Code in your project and say: Set up Hangar Floor for this project."
    }
    site {
        set to [dict get $plan dir]
        if {[file exists $to]} { stop "$to exists. Give a new folder." }
        copyTree [file join $assets site] $to
        puts "The status page is in $to. It reads data.json of that folder."
    }
    serve {
        set argv [list [dict get $plan dir] [dict get $plan port]]
        source [file join $assets serve.tcl]
    }
    gate {
        set gate [file join [pwd] tools gate.tcl]
        if {![file exists $gate]} {
            stop "no tools/gate.tcl in this folder. The skill makes it from its template at the setup."
        }
        needEnv gate tools/gate.tcl
        set argv [dict get $plan argv]
        set argv0 $gate
        source $gate
    }
    milestones {
        needEnv milestones "milestones.tcl (in the folder assets of the skill)"
        set argv [dict get $plan argv]
        source [file join $assets milestones.tcl]
    }
    tick {
        needEnv tick "tick.tcl (in the folder assets of the skill)"
        set argv [dict get $plan argv]
        source [file join $assets tick.tcl]
    }
    data {
        # git for local work needs no environment of the user; a push that
        # finds no login says to use a tclsh.
        set argv [dict get $plan argv]
        source [file join $assets data.tcl]
    }
    version { puts [dict get $plan text] }
    help { puts [hangar::cli::usage] }
    error {
        puts stderr "hangar-floor: [dict get $plan text]\n[hangar::cli::usage]"
        exit 2
    }
}
