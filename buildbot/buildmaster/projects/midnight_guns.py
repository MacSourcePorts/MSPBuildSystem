# Midnight Guns

# Project where we build based on the latest code of Midnight Guns' engine on
# GitHub (master), a fork of FTEQW -- see fteqw.py. It has no version numbers,
# only a revision counted from the git history, so the clone must not be
# shallow. Built and published at most once a day and only when there's a new
# commit, versioned the revision plus the date (6745-20261229) -- see
# latest_code.py.
#
# The build script makes its own small FFmpeg for the menu videos and keeps it
# in midnight-guns/download-cache. That needs nasm (libraries/nasm.sh).

import os
from buildbot.plugins import steps, util, changes, schedulers
from projects.version_guard import scheduler_in, and_steps, is_publish_machine, RequireProperty
from projects.latest_code import daily_scheduler, version_date_step, version_date_env, make_release_extractor, CommitGuard, last_commit_date_step

midnight_guns_publish_schedulers = {"midnight_guns-daily", "midnight_guns-publish"}

# skip the nightly build when the site already has one made since the
# last commit -- see CommitGuard in latest_code.py
midnight_guns_guard = CommitGuard("midnight-guns", force_scheduler_names={"midnight_guns-force", "midnight_guns-publish"})

project_list = [
    util.Project(name="midnight_guns",description="Midnight Guns source port project")
]

change_source_list = [
    changes.GitPoller(
        repourl='https://github.com/Jehar/fteqw-mguns.git',
        workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/buildbot/workdirs/midnight-guns"),
        project="midnight_guns",
        branches=["master"],
        pollInterval=3600  # Poll every hour
    )
]

midnight_guns_factory = util.BuildFactory()

midnight_guns_factory.addStep(steps.Git(
    repourl='https://github.com/Jehar/fteqw-mguns.git',
    branch='master',
    mode='full',  # Equivalent to 'git fetch' + 'git reset --hard'
    method='clobber',  # Remove untracked files
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/midnight-guns"),
    name="Git Pull Latest Midnight Guns Code",
    alwaysUseLatest=True,
    haltOnFailure=True
))

midnight_guns_factory.addStep(version_date_step())
midnight_guns_factory.addStep(last_commit_date_step("~/Documents/GitHub/MacSourcePorts/midnight-guns"))

midnight_guns_factory.addStep(steps.SetPropertyFromCommand(
    command=["/bin/bash", os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/midnight-guns/macsourceports_universal2.sh"), "notarize"],
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/midnight-guns"),
    env=version_date_env(),
    name="Run Build Script",
    haltOnFailure=True,
    doStepIf=midnight_guns_guard.should_build,
    timeout=3600,
    extract_fn=make_release_extractor("midnight_guns_dmg_path", "midnight_guns_version"),
))

midnight_guns_factory.addStep(RequireProperty(
    "midnight_guns_dmg_path",
    name="Verify Build Produced a DMG",
    haltOnFailure=True,
    doStepIf=midnight_guns_guard.should_build,
))

midnight_guns_factory.addStep(RequireProperty(
    "midnight_guns_version",
    name="Verify Build Reported a Version",
    haltOnFailure=True,
    doStepIf=midnight_guns_guard.should_build,
))

midnight_guns_factory.addStep(steps.ShellCommand(
    command=[
        "python3",
        os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/common/publish_release.py"),
        "--project", "midnight-guns",
        "--tag", util.Interpolate("midnight_guns_%(prop:midnight_guns_version)s"),
        "--version", util.Property('midnight_guns_version'),
        "--dmg", util.Property('midnight_guns_dmg_path')
    ],
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/midnight-guns"),
    name="Publish Release",
    haltOnFailure=True,
    doStepIf=and_steps(
        lambda step: scheduler_in(step, midnight_guns_publish_schedulers),
        midnight_guns_guard.should_build,
        lambda step: is_publish_machine(),
    )
))

builder_configs = [
    util.BuilderConfig(name="midnight_guns-builder", workernames=["worker1"], factory=midnight_guns_factory, project="midnight_guns")
]

scheduler_list = [
    daily_scheduler("midnight_guns", "midnight_guns-builder", branches=["master"]),
    schedulers.ForceScheduler(
        name="midnight_guns-force",
        builderNames=["midnight_guns-builder"]),
    schedulers.ForceScheduler(
        name="midnight_guns-publish",
        builderNames=["midnight_guns-builder"])
]
