# GLtron

# Project where we build based on the latest code of GLtron's Git repository on
# SourceForge (master), which has no tags. The last commit is from 2017; polling
# it means we'd pick up anything the author pushes. Built and published at most
# once a day and only when there's a new commit, versioned the build script's
# version plus the date (0.72-20261222) -- see latest_code.py. The first build
# needs gltron-publish.
#
# Our macOS changes (CMake build, Apple Silicon and Retina fixes) are applied by
# the build script from MSPBuildSystem/gltron/msp-macos.patch. The game's data is
# in the repository. SDL2 comes from /usr/local.

import os
from buildbot.plugins import steps, util, changes, schedulers
from projects.version_guard import scheduler_in, and_steps, is_publish_machine, RequireProperty
from projects.latest_code import daily_scheduler, version_date_step, version_date_env, make_release_extractor, CommitGuard, last_commit_date_step

gltron_publish_schedulers = {"gltron-daily", "gltron-publish"}

# skip the nightly build when the site already has one made since the
# last commit -- see CommitGuard in latest_code.py
gltron_guard = CommitGuard("gltron", force_scheduler_names={"gltron-force", "gltron-publish"})

project_list = [
    util.Project(name="gltron",description="GLtron source port project")
]

change_source_list = [
    changes.GitPoller(
        repourl='https://git.code.sf.net/p/gltron/git',
        workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/buildbot/workdirs/gltron"),
        project="gltron",
        branches=["master"],
        pollInterval=3600  # Poll every hour
    )
]

gltron_factory = util.BuildFactory()

gltron_factory.addStep(steps.Git(
    repourl='https://git.code.sf.net/p/gltron/git',
    branch='master',
    mode='full',  # Equivalent to 'git fetch' + 'git reset --hard'
    method='clobber',  # Remove untracked files
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/gltron"),
    name="Git Pull Latest GLtron Code",
    alwaysUseLatest=True,
    haltOnFailure=True
))

gltron_factory.addStep(version_date_step())
gltron_factory.addStep(last_commit_date_step("~/Documents/GitHub/MacSourcePorts/gltron"))

gltron_factory.addStep(steps.SetPropertyFromCommand(
    command=["/bin/bash", os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/gltron/macsourceports_universal2.sh"), "notarize"],
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/gltron"),
    env=version_date_env(),
    name="Run Build Script",
    haltOnFailure=True,
    doStepIf=gltron_guard.should_build,
    timeout=3600,
    extract_fn=make_release_extractor("gltron_dmg_path", "gltron_version"),
))

gltron_factory.addStep(RequireProperty(
    "gltron_dmg_path",
    name="Verify Build Produced a DMG",
    haltOnFailure=True,
    doStepIf=gltron_guard.should_build,
))

gltron_factory.addStep(RequireProperty(
    "gltron_version",
    name="Verify Build Reported a Version",
    haltOnFailure=True,
    doStepIf=gltron_guard.should_build,
))

gltron_factory.addStep(steps.ShellCommand(
    command=[
        "python3",
        os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/common/publish_release.py"),
        "--project", "gltron",
        "--tag", util.Interpolate("gltron_%(prop:gltron_version)s"),
        "--version", util.Property('gltron_version'),
        "--dmg", util.Property('gltron_dmg_path')
    ],
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/gltron"),
    name="Publish Release",
    haltOnFailure=True,
    doStepIf=and_steps(
        lambda step: scheduler_in(step, gltron_publish_schedulers),
        gltron_guard.should_build,
        lambda step: is_publish_machine(),
    )
))

builder_configs = [
    util.BuilderConfig(name="gltron-builder", workernames=["worker1"], factory=gltron_factory, project="gltron")
]

scheduler_list = [
    daily_scheduler("gltron", "gltron-builder", branches=["master"]),
    schedulers.ForceScheduler(
        name="gltron-force",
        builderNames=["gltron-builder"]),
    schedulers.ForceScheduler(
        name="gltron-publish",
        builderNames=["gltron-builder"])
]
