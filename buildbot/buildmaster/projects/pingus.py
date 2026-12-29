# Pingus

# Project where we build based on the latest code of Pingus' GitHub repository
# (master). Its last release tag is v0.7.6, from 2011; master is 0.8.0 in
# development. Built and published at most once a day and only when there's a new
# commit, versioned the build script's version plus the date (0.8.0-20261228) --
# see latest_code.py.
#
# There's no patch: the build script only swaps std::format for {fmt}, to run on
# macOS 11. The game's data is in the repository. SDL3, SDL3_image, OpenAL Soft,
# modplug and vorbis come from /usr/local.

import os
from buildbot.plugins import steps, util, changes, schedulers
from projects.version_guard import scheduler_in, and_steps, is_publish_machine, RequireProperty
from projects.latest_code import daily_scheduler, version_date_step, version_date_env, make_release_extractor, CommitGuard, last_commit_date_step

pingus_publish_schedulers = {"pingus-daily", "pingus-publish"}

# skip the nightly build when the site already has one made since the
# last commit -- see CommitGuard in latest_code.py
pingus_guard = CommitGuard("pingus", force_scheduler_names={"pingus-force", "pingus-publish"})

project_list = [
    util.Project(name="pingus",description="Pingus source port project")
]

change_source_list = [
    changes.GitPoller(
        repourl='https://github.com/Pingus/pingus.git',
        workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/buildbot/workdirs/pingus"),
        project="pingus",
        branches=["master"],
        pollInterval=3600  # Poll every hour
    )
]

pingus_factory = util.BuildFactory()

pingus_factory.addStep(steps.Git(
    repourl='https://github.com/Pingus/pingus.git',
    branch='master',
    mode='full',  # Equivalent to 'git fetch' + 'git reset --hard'
    method='clobber',  # Remove untracked files
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/pingus"),
    name="Git Pull Latest Pingus Code",
    alwaysUseLatest=True,
    haltOnFailure=True
))

pingus_factory.addStep(version_date_step())
pingus_factory.addStep(last_commit_date_step("~/Documents/GitHub/MacSourcePorts/pingus"))

pingus_factory.addStep(steps.SetPropertyFromCommand(
    command=["/bin/bash", os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/pingus/macsourceports_universal2.sh"), "notarize"],
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/pingus"),
    env=version_date_env(),
    name="Run Build Script",
    haltOnFailure=True,
    doStepIf=pingus_guard.should_build,
    timeout=3600,
    extract_fn=make_release_extractor("pingus_dmg_path", "pingus_version"),
))

pingus_factory.addStep(RequireProperty(
    "pingus_dmg_path",
    name="Verify Build Produced a DMG",
    haltOnFailure=True,
    doStepIf=pingus_guard.should_build,
))

pingus_factory.addStep(RequireProperty(
    "pingus_version",
    name="Verify Build Reported a Version",
    haltOnFailure=True,
    doStepIf=pingus_guard.should_build,
))

pingus_factory.addStep(steps.ShellCommand(
    command=[
        "python3",
        os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/common/publish_release.py"),
        "--project", "pingus",
        "--tag", util.Interpolate("pingus_%(prop:pingus_version)s"),
        "--version", util.Property('pingus_version'),
        "--dmg", util.Property('pingus_dmg_path')
    ],
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/pingus"),
    name="Publish Release",
    haltOnFailure=True,
    doStepIf=and_steps(
        lambda step: scheduler_in(step, pingus_publish_schedulers),
        pingus_guard.should_build,
        lambda step: is_publish_machine(),
    )
))

builder_configs = [
    util.BuilderConfig(name="pingus-builder", workernames=["worker1"], factory=pingus_factory, project="pingus")
]

scheduler_list = [
    daily_scheduler("pingus", "pingus-builder", branches=["master"]),
    schedulers.ForceScheduler(
        name="pingus-force",
        builderNames=["pingus-builder"]),
    schedulers.ForceScheduler(
        name="pingus-publish",
        builderNames=["pingus-builder"])
]
