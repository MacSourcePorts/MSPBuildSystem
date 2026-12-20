#!/usr/bin/env python3
"""
prune_releases.py -- delete old release-* folders, keeping the newest few.

package_dmg.sh copies every build's app and DMG to
MSPBuildSystem/<project>/release-<version>..., and nothing else removes them.
Buildbot runs this after each successful build on the publish machine (see
buildbot/buildmaster/projects/disk_cleanup.py); to use it by hand, from the
MSPBuildSystem folder:

    python3 common/prune_releases.py --dry-run */     # every project
    python3 common/prune_releases.py keeperfx         # just one

"Newest" is counted per app, not per folder: a folder stays if it's one of
the newest --keep for any app in it, so a project whose apps are released
under different versions doesn't lose one of them. Age is the DMG's, as
opening a folder in Finder can change the folder's own date. Folders without
a DMG are left alone.
"""

import argparse
import shutil
import sys
from pathlib import Path


def find_releases(project_dir: Path) -> list:
    """(folder, newest DMG's time, app names), newest first."""
    releases = []
    for folder in project_dir.glob("release-*"):
        if folder.is_symlink() or not folder.is_dir():
            continue
        dmgs = list(folder.glob("*.dmg"))
        if not dmgs:
            print(f"Leaving {folder}: no DMG in it")
            continue
        apps = {app.stem for app in folder.glob("*.app")} or {""}
        releases.append((folder, max(d.stat().st_mtime for d in dmgs), apps))
    return sorted(releases, key=lambda r: r[1], reverse=True)


def prune(project_dir: Path, keep: int, dry_run: bool) -> bool:
    ok = True
    kept = {}  # app name -> how many releases of it are staying
    for folder, _, apps in find_releases(project_dir):
        if any(kept.get(app, 0) < keep for app in apps):
            for app in apps:
                kept[app] = kept.get(app, 0) + 1
            print(f"Keeping {folder}")
        elif dry_run:
            print(f"[dry-run] would delete {folder}")
        else:
            print(f"Deleting {folder}", flush=True)
            try:
                shutil.rmtree(folder)
            except OSError as e:
                print(f"error: couldn't delete {folder}: {e}", file=sys.stderr)
                ok = False
    return ok


def main():
    parser = argparse.ArgumentParser(description="Delete old release-* folders.")
    parser.add_argument("projects", nargs="+", type=Path, help="project folder(s)")
    parser.add_argument("--keep", type=int, default=2, help="releases to keep per app (default 2)")
    parser.add_argument("--dry-run", action="store_true", help="only print what would be deleted")
    args = parser.parse_args()
    if args.keep < 1:
        parser.error("--keep must be at least 1")

    results = [prune(p, args.keep, args.dry_run) for p in args.projects]
    sys.exit(0 if all(results) else 1)


if __name__ == "__main__":
    main()
