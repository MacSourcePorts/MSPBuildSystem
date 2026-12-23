# FreeGish (Gish)

# Project where we build based on the latest code of freegish/freegish's master
# branch: the newest tag, v2.0.0, has a crash at startup that's fixed since.
# Built and published at most once a day, versioned the build script's version
# plus the date (2.0.0-20261221) -- see latest_code.py.
#
# Our macOS changes (the original game's files from Application Support/Gish or
# Steam, fixes for the lighting and window events) are applied by the build
# script from MSPBuildSystem/freegish/msp-macos.patch. Only FreeGish's own free
# levels are bundled. SDL2, Vorbis and libpng come from /usr/local.

import os
from buildbot.plugins import steps, util, changes, schedulers
from projects.version_guard import scheduler_in, and_steps, is_publish_machine, RequireProperty
from projects.latest_code import daily_scheduler, version_date_step, version_date_env, make_release_extractor, CommitGuard, last_commit_date_step

freegish_publish_schedulers = {"freegish-daily", "freegish-publish"}

# skip the nightly build when the site already has one made since the
# last commit -- see CommitGuard in latest_code.py
freegish_guard = CommitGuard("freegish", force_scheduler_names={"freegish-force", "freegish-publish"})

project_list = [
    util.Project(name="freegish",description="FreeGish source port project")
]

change_source_list = [
    changes.GitPoller(
        repourl='https://github.com/freegish/freegish',
        workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/buildbot/workdirs/freegish"),
        project="freegish",
        branches=["master"],
        pollInterval=3600  # Poll every hour
    )
]

freegish_factory = util.BuildFactory()

freegish_factory.addStep(steps.Git(
    repourl='https://github.com/freegish/freegish',
    branch='master',
    mode='full',  # Equivalent to 'git fetch' + 'git reset --hard'
    method='clobber',  # Remove untracked files
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/freegish"),
    name="Git Pull Latest FreeGish Code",
    alwaysUseLatest=True,
    haltOnFailure=True
))

freegish_factory.addStep(version_date_step())
freegish_factory.addStep(last_commit_date_step("~/Documents/GitHub/MacSourcePorts/freegish"))

freegish_factory.addStep(steps.SetPropertyFromCommand(
    command=["/bin/bash", os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/freegish/macsourceports_universal2.sh"), "notarize"],
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/freegish"),
    env=version_date_env(),
    name="Run Build Script",
    haltOnFailure=True,
    doStepIf=freegish_guard.should_build,
    timeout=3600,
    extract_fn=make_release_extractor("freegish_dmg_path", "freegish_version"),
))

freegish_factory.addStep(RequireProperty(
    "freegish_dmg_path",
    name="Verify Build Produced a DMG",
    haltOnFailure=True,
    doStepIf=freegish_guard.should_build,
))

freegish_factory.addStep(RequireProperty(
    "freegish_version",
    name="Verify Build Reported a Version",
    haltOnFailure=True,
    doStepIf=freegish_guard.should_build,
))

freegish_factory.addStep(steps.ShellCommand(
    command=[
        "python3",
        os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/common/publish_release.py"),
        "--project", "freegish",
        "--tag", util.Interpolate("freegish_%(prop:freegish_version)s"),
        "--version", util.Property('freegish_version'),
        "--dmg", util.Property('freegish_dmg_path')
    ],
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/freegish"),
    name="Publish Release",
    haltOnFailure=True,
    doStepIf=and_steps(
        lambda step: scheduler_in(step, freegish_publish_schedulers),
        freegish_guard.should_build,
        lambda step: is_publish_machine(),
    )
))

builder_configs = [
    util.BuilderConfig(name="freegish-builder", workernames=["worker1"], factory=freegish_factory, project="freegish")
]

scheduler_list = [
    daily_scheduler("freegish", "freegish-builder", branches=["master"]),
    schedulers.ForceScheduler(
        name="freegish-force",
        builderNames=["freegish-builder"]),
    schedulers.ForceScheduler(
        name="freegish-publish",
        builderNames=["freegish-builder"])
]
