# FTEQW

# Project where we build based on the latest code of FTEQW's GitHub repository
# (master). Upstream has no version numbers, only a revision counted from the
# git history, so the clone must not be shallow. Built and published at most
# once a day and only when there's a new commit, versioned the revision plus the
# date (6733-20261229) -- see latest_code.py.
#
# The patch (msp-macos.patch) finds game data in Application Support/Quake or
# beside the app, and loads plugins and OpenAL from the app. SDL2, OpenSSL,
# FreeType, Opus, Speex, Vorbis, OpenAL Soft and MoltenVK come from /usr/local.
#
# The app opens a launcher (launcher.m) listing the games it finds. Quake II's
# game code comes from Yamagi Quake II's repositories, at tags set in the build
# script.

import os
from buildbot.plugins import steps, util, changes, schedulers
from projects.version_guard import scheduler_in, and_steps, is_publish_machine, RequireProperty
from projects.latest_code import daily_scheduler, version_date_step, version_date_env, make_release_extractor, CommitGuard, last_commit_date_step

fteqw_publish_schedulers = {"fteqw-daily", "fteqw-publish"}

# skip the nightly build when the site already has one made since the
# last commit -- see CommitGuard in latest_code.py
fteqw_guard = CommitGuard("fteqw", force_scheduler_names={"fteqw-force", "fteqw-publish"})

project_list = [
    util.Project(name="fteqw",description="FTEQW source port project")
]

change_source_list = [
    changes.GitPoller(
        repourl='https://github.com/fte-team/fteqw.git',
        workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/buildbot/workdirs/fteqw"),
        project="fteqw",
        branches=["master"],
        pollInterval=3600  # Poll every hour
    )
]

fteqw_factory = util.BuildFactory()

fteqw_factory.addStep(steps.Git(
    repourl='https://github.com/fte-team/fteqw.git',
    branch='master',
    mode='full',  # Equivalent to 'git fetch' + 'git reset --hard'
    method='clobber',  # Remove untracked files
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/fteqw"),
    name="Git Pull Latest FTEQW Code",
    alwaysUseLatest=True,
    haltOnFailure=True
))

fteqw_factory.addStep(version_date_step())
fteqw_factory.addStep(last_commit_date_step("~/Documents/GitHub/MacSourcePorts/fteqw"))

fteqw_factory.addStep(steps.SetPropertyFromCommand(
    command=["/bin/bash", os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/fteqw/macsourceports_universal2.sh"), "notarize"],
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/fteqw"),
    env=version_date_env(),
    name="Run Build Script",
    haltOnFailure=True,
    doStepIf=fteqw_guard.should_build,
    timeout=3600,
    extract_fn=make_release_extractor("fteqw_dmg_path", "fteqw_version"),
))

fteqw_factory.addStep(RequireProperty(
    "fteqw_dmg_path",
    name="Verify Build Produced a DMG",
    haltOnFailure=True,
    doStepIf=fteqw_guard.should_build,
))

fteqw_factory.addStep(RequireProperty(
    "fteqw_version",
    name="Verify Build Reported a Version",
    haltOnFailure=True,
    doStepIf=fteqw_guard.should_build,
))

fteqw_factory.addStep(steps.ShellCommand(
    command=[
        "python3",
        os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/common/publish_release.py"),
        "--project", "fteqw",
        "--tag", util.Interpolate("fteqw_%(prop:fteqw_version)s"),
        "--version", util.Property('fteqw_version'),
        "--dmg", util.Property('fteqw_dmg_path')
    ],
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/fteqw"),
    name="Publish Release",
    haltOnFailure=True,
    doStepIf=and_steps(
        lambda step: scheduler_in(step, fteqw_publish_schedulers),
        fteqw_guard.should_build,
        lambda step: is_publish_machine(),
    )
))

builder_configs = [
    util.BuilderConfig(name="fteqw-builder", workernames=["worker1"], factory=fteqw_factory, project="fteqw")
]

scheduler_list = [
    daily_scheduler("fteqw", "fteqw-builder", branches=["master"]),
    schedulers.ForceScheduler(
        name="fteqw-force",
        builderNames=["fteqw-builder"]),
    schedulers.ForceScheduler(
        name="fteqw-publish",
        builderNames=["fteqw-builder"])
]
