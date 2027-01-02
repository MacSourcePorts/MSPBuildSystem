# OpenClonk

# Project where we build based on the latest code of OpenClonk's GitHub
# repository (master). Its last release is v8.1, from 2018; development is 9.0
# in the making. Built and published at most once a day and only when there's a
# new commit, versioned the version in Version.txt plus the date (9.0-20261231)
# -- see latest_code.py.
#
# The game's data is in the repository and is bundled. SDL3, freetype,
# harfbuzz, epoxy, OpenAL Soft, ogg/vorbis, png and jpeg come from /usr/local,
# and {fmt} is used header-only. If they tag v9.0, consider building tags.

import os
from buildbot.plugins import steps, util, changes, schedulers
from projects.version_guard import scheduler_in, and_steps, is_publish_machine, RequireProperty
from projects.latest_code import daily_scheduler, version_date_step, version_date_env, make_release_extractor, CommitGuard, last_commit_date_step

openclonk_publish_schedulers = {"openclonk-daily", "openclonk-publish"}

# skip the nightly build when the site already has one made since the
# last commit -- see CommitGuard in latest_code.py
openclonk_guard = CommitGuard("openclonk", force_scheduler_names={"openclonk-force", "openclonk-publish"})

project_list = [
    util.Project(name="openclonk",description="OpenClonk source port project")
]

change_source_list = [
    changes.GitPoller(
        repourl='https://github.com/openclonk/openclonk',
        workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/buildbot/workdirs/openclonk"),
        project="openclonk",
        branches=["master"],
        pollInterval=3600  # Poll every hour
    )
]

openclonk_factory = util.BuildFactory()

openclonk_factory.addStep(steps.Git(
    repourl='https://github.com/openclonk/openclonk',
    branch='master',
    mode='full',  # Equivalent to 'git fetch' + 'git reset --hard'
    method='clobber',  # Remove untracked files
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/openclonk"),
    name="Git Pull Latest OpenClonk Code",
    alwaysUseLatest=True,
    haltOnFailure=True
))

openclonk_factory.addStep(version_date_step())
openclonk_factory.addStep(last_commit_date_step("~/Documents/GitHub/MacSourcePorts/openclonk"))

openclonk_factory.addStep(steps.SetPropertyFromCommand(
    command=["/bin/bash", os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/openclonk/macsourceports_universal2.sh"), "notarize"],
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/openclonk"),
    env=version_date_env(),
    name="Run Build Script",
    haltOnFailure=True,
    doStepIf=openclonk_guard.should_build,
    timeout=3600,
    extract_fn=make_release_extractor("openclonk_dmg_path", "openclonk_version"),
))

openclonk_factory.addStep(RequireProperty(
    "openclonk_dmg_path",
    name="Verify Build Produced a DMG",
    haltOnFailure=True,
    doStepIf=openclonk_guard.should_build,
))

openclonk_factory.addStep(RequireProperty(
    "openclonk_version",
    name="Verify Build Reported a Version",
    haltOnFailure=True,
    doStepIf=openclonk_guard.should_build,
))

openclonk_factory.addStep(steps.ShellCommand(
    command=[
        "python3",
        os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/common/publish_release.py"),
        "--project", "openclonk",
        "--tag", util.Interpolate("openclonk_%(prop:openclonk_version)s"),
        "--version", util.Property('openclonk_version'),
        "--dmg", util.Property('openclonk_dmg_path')
    ],
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/openclonk"),
    name="Publish Release",
    haltOnFailure=True,
    doStepIf=and_steps(
        lambda step: scheduler_in(step, openclonk_publish_schedulers),
        openclonk_guard.should_build,
        lambda step: is_publish_machine(),
    )
))

builder_configs = [
    util.BuilderConfig(name="openclonk-builder", workernames=["worker1"], factory=openclonk_factory, project="openclonk")
]

scheduler_list = [
    daily_scheduler("openclonk", "openclonk-builder", branches=["master"]),
    schedulers.ForceScheduler(
        name="openclonk-force",
        builderNames=["openclonk-builder"]),
    schedulers.ForceScheduler(
        name="openclonk-publish",
        builderNames=["openclonk-builder"])
]
