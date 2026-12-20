# Disk cleanup after a build, added to every project by master.cfg so the
# projects/*.py files don't each have to.
#
# After a successful build (or one skipped for having nothing new), on the
# publish machine only:
#   - the source checkout(s) are deleted. The Git steps all use
#     method='clobber', so the next build would start by deleting them anyway.
#   - old MSPBuildSystem/<project>/release-* folders are deleted, keeping the
#     newest KEEP_RELEASES of each app -- see common/prune_releases.py.
#
# A failed build keeps its checkout to look at, until the next build. Other
# machines (the test VM) keep everything: their checkouts get worked in.
#
# The folders come from the workdirs of the project's own steps, so a new
# project needs nothing extra. These steps have to be the last ones, as the
# publish step runs in the checkout.

import os
from collections import Counter
from buildbot.plugins import steps, util
from projects.version_guard import is_publish_machine

CHECKOUTS_ROOT = os.path.expanduser("~/Documents/GitHub/MacSourcePorts")
MSP_FOLDER = "MSPBuildSystem"
KEEP_RELEASES = 2

# MSPBuildSystem folders that aren't projects
_NOT_PROJECTS = {"common", "buildbot", "libraries"}


def project_folders(factory):
    """(checkouts, MSPBuildSystem folders) that the factory's steps work in,
    by name. A workdir inside a checkout counts as the checkout."""
    checkouts, msp_folders = set(), set()
    for step in factory.steps:
        workdir = step.kwargs.get("workdir")
        if not isinstance(workdir, str):
            continue
        path = os.path.relpath(workdir, CHECKOUTS_ROOT).split(os.sep)
        if path[0] in (os.curdir, os.pardir):
            continue
        if path[0] != MSP_FOLDER:
            checkouts.add(path[0])
        elif len(path) > 1 and path[1] not in _NOT_PROJECTS:
            msp_folders.add(path[1])
    return checkouts, msp_folders


def _should_clean_up(step):
    # build.results is the worst result so far; a step can fail without
    # halting the build, and then the checkout is worth keeping
    return is_publish_machine() and step.build.results in (util.SUCCESS, util.WARNINGS)


def _cleanup_step(**kwargs):
    # a failed cleanup only makes the build a warning: by now the release
    # may already be published
    return steps.ShellCommand(
        workdir=CHECKOUTS_ROOT,
        doStepIf=_should_clean_up,
        haltOnFailure=False,
        flunkOnFailure=False,
        warnOnFailure=True,
        timeout=1800,  # no output while a big folder is being deleted
        **kwargs
    )


def add_cleanup_steps(builders):
    """Append the cleanup steps to each builder's factory."""
    folders = {b.name: project_folders(b.factory) for b in builders}
    users = Counter(name for checkouts, _ in folders.values() for name in checkouts)

    for builder in builders:
        # "buildbot reconfig" reruns master.cfg but not projects/*.py, so
        # the factory may already have them
        if getattr(builder.factory, "msp_cleanup_added", False):
            continue
        builder.factory.msp_cleanup_added = True

        checkouts, msp_folders = folders[builder.name]
        # another builder could be using a shared checkout right now
        checkouts = sorted(name for name in checkouts if users[name] == 1)
        if checkouts:
            builder.factory.addStep(_cleanup_step(
                command=["rm", "-rf", "--"] + [os.path.join(CHECKOUTS_ROOT, name) for name in checkouts],
                name="Delete Source Checkout",
            ))
        if msp_folders:
            msp_root = os.path.join(CHECKOUTS_ROOT, MSP_FOLDER)
            builder.factory.addStep(_cleanup_step(
                command=["python3", os.path.join(msp_root, "common", "prune_releases.py"),
                         "--keep", str(KEEP_RELEASES)]
                        + [os.path.join(msp_root, name) for name in sorted(msp_folders)],
                name="Delete Old Releases",
            ))
