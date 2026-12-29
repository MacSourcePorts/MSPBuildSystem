# Cortex Command

# Project where we build based on the latest code of the Cortex Command
# Community Project's GitHub repository (development branch). Its last release
# is v6.2.2, from February 2024, which has no Apple Silicon support; development
# is 7.0.0 in the making. Built and published at most once a day and only when
# there's a new commit, versioned the build script's version plus the date
# (7.0.0-20261228) -- see latest_code.py.
#
# The game's data is in the repository, which makes for a big checkout (about
# 1 GB). FMOD comes with it as a binary library; SDL3, FLAC, minizip, lz4, png
# and jpeg come from /usr/local. If they tag v7.0.0, consider building tags.

import os
from buildbot.plugins import steps, util, changes, schedulers
from projects.version_guard import scheduler_in, and_steps, is_publish_machine, RequireProperty
from projects.latest_code import daily_scheduler, version_date_step, version_date_env, make_release_extractor, CommitGuard, last_commit_date_step

cortex_command_publish_schedulers = {"cortex-command-daily", "cortex-command-publish"}

# skip the nightly build when the site already has one made since the
# last commit -- see CommitGuard in latest_code.py
cortex_command_guard = CommitGuard("cortex-command", force_scheduler_names={"cortex-command-force", "cortex-command-publish"})

project_list = [
    util.Project(name="cortex-command",description="Cortex Command source port project")
]

change_source_list = [
    changes.GitPoller(
        repourl='https://github.com/cortex-command-community/Cortex-Command-Community-Project.git',
        workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/buildbot/workdirs/cortex-command"),
        project="cortex-command",
        branches=["development"],
        pollInterval=3600  # Poll every hour
    )
]

cortex_command_factory = util.BuildFactory()

cortex_command_factory.addStep(steps.Git(
    repourl='https://github.com/cortex-command-community/Cortex-Command-Community-Project.git',
    branch='development',
    mode='full',  # Equivalent to 'git fetch' + 'git reset --hard'
    method='clobber',  # Remove untracked files
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/cortex-command"),
    name="Git Pull Latest Cortex Command Code",
    alwaysUseLatest=True,
    haltOnFailure=True
))

cortex_command_factory.addStep(version_date_step())
cortex_command_factory.addStep(last_commit_date_step("~/Documents/GitHub/MacSourcePorts/cortex-command"))

cortex_command_factory.addStep(steps.SetPropertyFromCommand(
    command=["/bin/bash", os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/cortex-command/macsourceports_universal2.sh"), "notarize"],
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/cortex-command"),
    env=version_date_env(),
    name="Run Build Script",
    haltOnFailure=True,
    doStepIf=cortex_command_guard.should_build,
    timeout=3600,
    extract_fn=make_release_extractor("cortex_command_dmg_path", "cortex_command_version"),
))

cortex_command_factory.addStep(RequireProperty(
    "cortex_command_dmg_path",
    name="Verify Build Produced a DMG",
    haltOnFailure=True,
    doStepIf=cortex_command_guard.should_build,
))

cortex_command_factory.addStep(RequireProperty(
    "cortex_command_version",
    name="Verify Build Reported a Version",
    haltOnFailure=True,
    doStepIf=cortex_command_guard.should_build,
))

cortex_command_factory.addStep(steps.ShellCommand(
    command=[
        "python3",
        os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/common/publish_release.py"),
        "--project", "cortex-command",
        "--tag", util.Interpolate("cortex_command_%(prop:cortex_command_version)s"),
        "--version", util.Property('cortex_command_version'),
        "--dmg", util.Property('cortex_command_dmg_path')
    ],
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/cortex-command"),
    name="Publish Release",
    haltOnFailure=True,
    doStepIf=and_steps(
        lambda step: scheduler_in(step, cortex_command_publish_schedulers),
        cortex_command_guard.should_build,
        lambda step: is_publish_machine(),
    )
))

builder_configs = [
    util.BuilderConfig(name="cortex-command-builder", workernames=["worker1"], factory=cortex_command_factory, project="cortex-command")
]

scheduler_list = [
    daily_scheduler("cortex-command", "cortex-command-builder", branches=["development"]),
    schedulers.ForceScheduler(
        name="cortex-command-force",
        builderNames=["cortex-command-builder"]),
    schedulers.ForceScheduler(
        name="cortex-command-publish",
        builderNames=["cortex-command-builder"])
]
