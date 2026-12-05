# OpenDW (Dragon Wars)

# Project where we build based on the latest code of devinsmith/opendw's
# master branch: the newest tag, v0.05, is from 2023 and well behind. Built
# and published at most once a day, versioned the build script's version plus
# the date (0.05-20261204) -- see latest_code.py.
#
# OpenDW is a C reimplementation of the DOS game's engine (reverse-engineered,
# not an emulator). Our macOS change (game files in
# Application Support/DragonWars, an alert if they're missing, quit on window
# close / Cmd-Q) is applied by the build script from
# MSPBuildSystem/opendw/msp-macos.patch. No game data is bundled. SDL2 comes
# from /usr/local.

import os
from buildbot.plugins import steps, util, changes, schedulers
from projects.version_guard import scheduler_in, and_steps, is_publish_machine, RequireProperty
from projects.latest_code import daily_scheduler, version_date_step, version_date_env, make_release_extractor, CommitGuard, last_commit_date_step

opendw_publish_schedulers = {"opendw-daily", "opendw-publish"}

# skip the nightly build when the site already has one made since the
# last commit -- see CommitGuard in latest_code.py
opendw_guard = CommitGuard("opendw", force_scheduler_names={"opendw-force", "opendw-publish"})

project_list = [
    util.Project(name="opendw",description="OpenDW source port project")
]

change_source_list = [
    changes.GitPoller(
        repourl='https://github.com/devinsmith/opendw',
        workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/buildbot/workdirs/opendw"),
        project="opendw",
        branches=["master"],
        pollInterval=3600  # Poll every hour
    )
]

opendw_factory = util.BuildFactory()

opendw_factory.addStep(steps.Git(
    repourl='https://github.com/devinsmith/opendw',
    branch='master',
    mode='full',  # Equivalent to 'git fetch' + 'git reset --hard'
    method='clobber',  # Remove untracked files
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/opendw"),
    name="Git Pull Latest OpenDW Code",
    alwaysUseLatest=True,
    haltOnFailure=True,
    submodules=False
))

opendw_factory.addStep(version_date_step())
opendw_factory.addStep(last_commit_date_step("~/Documents/GitHub/MacSourcePorts/opendw"))

opendw_factory.addStep(steps.SetPropertyFromCommand(
    command=["/bin/bash", os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/opendw/macsourceports_universal2.sh"), "notarize"],
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/opendw"),
    env=version_date_env(),
    name="Run Build Script",
    haltOnFailure=True,
    doStepIf=opendw_guard.should_build,
    timeout=3600,
    extract_fn=make_release_extractor("opendw_dmg_path", "opendw_version"),
))

opendw_factory.addStep(RequireProperty(
    "opendw_dmg_path",
    name="Verify Build Produced a DMG",
    haltOnFailure=True,
    doStepIf=opendw_guard.should_build,
))

opendw_factory.addStep(RequireProperty(
    "opendw_version",
    name="Verify Build Reported a Version",
    haltOnFailure=True,
    doStepIf=opendw_guard.should_build,
))

opendw_factory.addStep(steps.ShellCommand(
    command=[
        "python3",
        os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/common/publish_release.py"),
        "--project", "opendw",
        "--tag", util.Interpolate("opendw_%(prop:opendw_version)s"),
        "--version", util.Property('opendw_version'),
        "--dmg", util.Property('opendw_dmg_path')
    ],
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/opendw"),
    name="Publish Release",
    haltOnFailure=True,
    doStepIf=and_steps(
        lambda step: scheduler_in(step, opendw_publish_schedulers),
        opendw_guard.should_build,
        lambda step: is_publish_machine(),
    )
))

builder_configs = [
    util.BuilderConfig(name="opendw-builder", workernames=["worker1"], factory=opendw_factory, project="opendw")
]

scheduler_list = [
    daily_scheduler("opendw", "opendw-builder", branches=["master"]),
    schedulers.ForceScheduler(
        name="opendw-force",
        builderNames=["opendw-builder"]),
    schedulers.ForceScheduler(
        name="opendw-publish",
        builderNames=["opendw-builder"])
]
