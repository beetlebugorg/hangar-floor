#!/usr/bin/env python3
# SPDX-License-Identifier: BSD-2-Clause
"""Milestones for a plan of one milestone for each day or release.

Uses only the GitHub CLI `gh`. A dry run is the default: the script reads
what it needs and prints each change that it would make. Add --apply to
make the changes.

  milestones.py create -R OWNER/NAME [-R ...] --start 2026-12-02 --days 5 \
      --title "v0.{n}.0" --first 4 [--focus-file focus.txt] [--due-time 17:00 --tz Europe/Berlin]
  milestones.py shift -R OWNER/NAME --from "v0.4.0" --to "v0.5.0" [--close]
  milestones.py list -R OWNER/NAME

create   makes one milestone for each day from --start. The title pattern
         takes {n} (a counter from --first), {date} (YYYY-MM-DD), and
         {weekday}. Each line of --focus-file (or each --focus) is the
         description of one milestone, in order. An existing title is
         left as it is.
shift    moves each open issue of milestone --from to milestone --to, for
         example at the end of a day. --close also closes --from.
list     prints each open milestone with its count of open issues.
"""
import argparse
import datetime
import json
import shutil
import subprocess
import sys

try:
    from zoneinfo import ZoneInfo
except ImportError:  # Python before 3.9
    ZoneInfo = None


def gh(args, write, apply):
    """Runs gh. A write in a dry run only prints the command."""
    shown = "gh " + " ".join(_quote(a) for a in args)
    if write and not apply:
        print("would run: " + shown)
        return ""
    if write:
        print("run: " + shown)
    r = subprocess.run(["gh", *args], capture_output=True, text=True)
    if r.returncode != 0:
        sys.exit("milestones.py: gh failed: %s\n%s" % (shown, r.stderr.strip()[:400]))
    return r.stdout


def _quote(a):
    return a if a and all(c.isalnum() or c in "-_./:=?&{}[]" for c in a) else "'" + a.replace("'", "'\\''") + "'"


def milestones(repo):
    out = gh(["api", "--paginate", "repos/%s/milestones?state=all&per_page=100" % repo], False, True)
    # --paginate prints one JSON array for each page.
    items = []
    dec = json.JSONDecoder()
    i, out = 0, out.strip()
    while i < len(out):
        part, i = dec.raw_decode(out, i)
        items.extend(part)
        while i < len(out) and out[i].isspace():
            i += 1
    return {m["title"]: m for m in items}


def due_on(day, at, tz):
    if not at:
        return day.isoformat() + "T12:00:00Z"
    hh, mm = (int(x) for x in at.split(":"))
    local = datetime.datetime(day.year, day.month, day.day, hh, mm)
    if tz:
        if ZoneInfo is None:
            sys.exit("milestones.py: --tz needs Python 3.9 or later")
        local = local.replace(tzinfo=ZoneInfo(tz))
        utc = local.astimezone(datetime.timezone.utc)
    else:
        utc = local.replace(tzinfo=datetime.timezone.utc)
    return utc.strftime("%Y-%m-%dT%H:%M:%SZ")


def cmd_create(a):
    focus = list(a.focus or [])
    if a.focus_file:
        with open(a.focus_file, encoding="utf-8") as f:
            focus += [line.strip() for line in f if line.strip()]
    start = datetime.date.fromisoformat(a.start)
    for repo in a.repo:
        have = milestones(repo)
        for k in range(a.days):
            day = start + datetime.timedelta(days=k)
            title = a.title.format(n=a.first + k, date=day.isoformat(), weekday=day.strftime("%A"))
            desc = focus[k] if k < len(focus) else ""
            if title in have:
                print("%s: %s exists (number %d); no change" % (repo, title, have[title]["number"]))
                continue
            args = ["api", "repos/%s/milestones" % repo, "-f", "title=" + title,
                    "-f", "due_on=" + due_on(day, a.due_time, a.tz)]
            if desc:
                args += ["-f", "description=" + desc]
            gh(args, True, a.apply)


def cmd_shift(a):
    for repo in a.repo:
        have = milestones(repo)
        if a.src not in have:
            sys.exit("milestones.py: %s has no milestone %r" % (repo, a.src))
        if a.dst not in have:
            print("%s: no milestone %r yet; make it with create first" % (repo, a.dst))
            if a.apply:
                sys.exit(1)
        out = gh(["issue", "list", "-R", repo, "--milestone", a.src, "--state", "open",
                  "--json", "number,title", "-L", "1000"], False, True)
        issues = json.loads(out or "[]")
        print("%s: %d open issues in %s" % (repo, len(issues), a.src))
        for i in issues:
            gh(["issue", "edit", str(i["number"]), "-R", repo, "--milestone", a.dst], True, a.apply)
        if a.close:
            gh(["api", "-X", "PATCH", "repos/%s/milestones/%d" % (repo, have[a.src]["number"]),
                "-f", "state=closed"], True, a.apply)


def cmd_list(a):
    for repo in a.repo:
        for title, m in sorted(milestones(repo).items(), key=lambda x: (x[1].get("due_on") or "", x[0])):
            if m.get("state") != "open":
                continue
            print("%s  %-24s %3d open  %3d closed  due %s  %s" % (
                repo, title, m.get("open_issues", 0), m.get("closed_issues", 0),
                (m.get("due_on") or "-")[:10], m.get("description") or ""))


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = p.add_subparsers(dest="cmd", required=True)

    def common(sp):
        sp.add_argument("-R", "--repo", action="append", required=True, help="OWNER/NAME; give it once for each repo")
        sp.add_argument("--apply", action="store_true", help="make the changes (default: a dry run)")

    c = sub.add_parser("create", help="one milestone for each day")
    common(c)
    c.add_argument("--start", required=True, help="the first day, YYYY-MM-DD")
    c.add_argument("--days", type=int, required=True, help="the count of days")
    c.add_argument("--title", required=True, help='the title pattern, such as "v0.{n}.0" or "{date}"')
    c.add_argument("--first", type=int, default=1, help="the first value of {n}")
    c.add_argument("--focus", action="append", help="the focus line of a day, in order")
    c.add_argument("--focus-file", help="a file with one focus line for each day")
    c.add_argument("--due-time", help="the due time HH:MM of each day (default 12:00 UTC)")
    c.add_argument("--tz", help="the IANA time zone of --due-time")
    s = sub.add_parser("shift", help="move open issues to the next milestone")
    common(s)
    s.add_argument("--from", dest="src", required=True, help="the title of the old milestone")
    s.add_argument("--to", dest="dst", required=True, help="the title of the new milestone")
    s.add_argument("--close", action="store_true", help="close the old milestone too")
    l = sub.add_parser("list", help="the open milestones")
    l.add_argument("-R", "--repo", action="append", required=True)
    a = p.parse_args()
    if shutil.which("gh") is None:
        sys.exit("milestones.py: no gh on the PATH")
    for r in a.repo:
        parts = r.split("/")
        if len(parts) != 2 or not all(parts):
            sys.exit("milestones.py: a repo is OWNER/NAME, not %r" % r)
    if getattr(a, "apply", False) is False and a.cmd != "list":
        print("dry run: no change is made; add --apply to make the changes")
    {"create": cmd_create, "shift": cmd_shift, "list": cmd_list}[a.cmd](a)


if __name__ == "__main__":
    main()
