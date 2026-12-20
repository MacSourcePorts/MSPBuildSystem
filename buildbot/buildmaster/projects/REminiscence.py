# REminiscence (Flashback)

# Project where we build based on the latest code of bni/REminiscence's main
# branch, a fork of REminiscence with SDL3, Metal and a CRT shader: it has no
# tags or releases. Built and published at most once a day, versioned the
# REminiscence release it's based on (from README.txt) plus the date
# (0.5.6-20261219) -- see latest_code.py.
#
# Our macOS changes (game files in Application Support/Flashback, AdLib music
# by default, Alt+Enter) are applied by the build script from
# MSPBuildSystem/REminiscence/msp-macos.patch. No game data is bundled. SDL3,
# modplug, zlib and mt32emu come from /usr/local.

import os
from buildbot.plugins import steps, util, changes, schedulers
from projects.version_guard import scheduler_in, and_steps, is_publish_machine, RequireProperty
from projects.latest_code import daily_scheduler, version_date_step, version_date_env, make_release_extractor, CommitGuard, last_commit_date_step

REminiscence_publish_schedulers = {"REminiscence-daily", "REminiscence-publish"}

# skip the nightly build when the site already has one made since the
# last commit -- see CommitGuard in latest_code.py
REminiscence_guard = CommitGuard("REminiscence", force_scheduler_names={"REminiscence-force", "REminiscence-publish"})

project_list = [
    util.Project(name="REminiscence",description="REminiscence source port project")
]

change_source_list = [
    changes.GitPoller(
        repourl='https://github.com/bni/REminiscence',
        workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/buildbot/workdirs/REminiscence"),
        project="REminiscence",
        branches=["main"],
        pollInterval=3600  # Poll every hour
    )
]

REminiscence_factory = util.BuildFactory()

REminiscence_factory.addStep(steps.Git(
    repourl='https://github.com/bni/REminiscence',
    branch='main',
    mode='full',  # Equivalent to 'git fetch' + 'git reset --hard'
    method='clobber',  # Remove untracked files
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/REminiscence"),
    name="Git Pull Latest REminiscence Code",
    alwaysUseLatest=True,
    haltOnFailure=True,
))

REminiscence_factory.addStep(version_date_step())
REminiscence_factory.addStep(last_commit_date_step("~/Documents/GitHub/MacSourcePorts/REminiscence"))

REminiscence_factory.addStep(steps.SetPropertyFromCommand(
    command=["/bin/bash", os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/REminiscence/macsourceports_universal2.sh"), "notarize"],
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/REminiscence"),
    env=version_date_env(),
    name="Run Build Script",
    haltOnFailure=True,
    doStepIf=REminiscence_guard.should_build,
    timeout=3600,
    extract_fn=make_release_extractor("REminiscence_dmg_path", "REminiscence_version"),
))

REminiscence_factory.addStep(RequireProperty(
    "REminiscence_dmg_path",
    name="Verify Build Produced a DMG",
    haltOnFailure=True,
    doStepIf=REminiscence_guard.should_build,
))

REminiscence_factory.addStep(RequireProperty(
    "REminiscence_version",
    name="Verify Build Reported a Version",
    haltOnFailure=True,
    doStepIf=REminiscence_guard.should_build,
))

REminiscence_factory.addStep(steps.ShellCommand(
    command=[
        "python3",
        os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/common/publish_release.py"),
        "--project", "REminiscence",
        "--tag", util.Interpolate("REminiscence_%(prop:REminiscence_version)s"),
        "--version", util.Property('REminiscence_version'),
        "--dmg", util.Property('REminiscence_dmg_path')
    ],
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/REminiscence"),
    name="Publish Release",
    haltOnFailure=True,
    doStepIf=and_steps(
        lambda step: scheduler_in(step, REminiscence_publish_schedulers),
        REminiscence_guard.should_build,
        lambda step: is_publish_machine(),
    )
))

builder_configs = [
    util.BuilderConfig(name="REminiscence-builder", workernames=["worker1"], factory=REminiscence_factory, project="REminiscence")
]

scheduler_list = [
    daily_scheduler("REminiscence", "REminiscence-builder", branches=["main"]),
    schedulers.ForceScheduler(
        name="REminiscence-force",
        builderNames=["REminiscence-builder"]),
    schedulers.ForceScheduler(
        name="REminiscence-publish",
        builderNames=["REminiscence-builder"])
]
