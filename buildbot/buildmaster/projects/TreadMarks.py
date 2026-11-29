# TreadMarks (Tread Marks)

# Project where we build based on the latest code of ptitSeb/TreadMarks,
# which has no tags. Built and published at most once a day, versioned by
# the game's own version plus the date (1.7.0-20261126) -- see
# latest_code.py.
#
# Our macOS changes (Application Support folder, bundled data lookup,
# std::filesystem) are applied by the build script from
# MSPBuildSystem/TreadMarks/msp-macos.patch. Tread Marks is freeware and
# the game data is in the repo, so the whole game is bundled in the app.
# Needs SFML 2.x in /usr/local (libraries/sfml.sh).

import os
from buildbot.plugins import steps, util, changes, schedulers
from projects.version_guard import scheduler_in, and_steps, is_publish_machine, RequireProperty
from projects.latest_code import daily_scheduler, version_date_step, version_date_env, make_release_extractor, CommitGuard, last_commit_date_step

TreadMarks_publish_schedulers = {"TreadMarks-daily", "TreadMarks-publish"}

# skip the nightly build when the site already has one made since the
# last commit -- see CommitGuard in latest_code.py
TreadMarks_guard = CommitGuard("TreadMarks", force_scheduler_names={"TreadMarks-force", "TreadMarks-publish"})

project_list = [
    util.Project(name="TreadMarks",description="Tread Marks source port project")
]

change_source_list = [
    changes.GitPoller(
        repourl='https://github.com/ptitSeb/TreadMarks',
        workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/buildbot/workdirs/TreadMarks"),
        project="TreadMarks",
        branches=["master"],
        pollInterval=3600  # Poll every hour
    )
]

TreadMarks_factory = util.BuildFactory()

TreadMarks_factory.addStep(steps.Git(
    repourl='https://github.com/ptitSeb/TreadMarks',
    branch='master',
    mode='full',  # Equivalent to 'git fetch' + 'git reset --hard'
    method='clobber',  # Remove untracked files
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/TreadMarks"),
    name="Git Pull Latest TreadMarks Code",
    alwaysUseLatest=True,
    haltOnFailure=True
))

TreadMarks_factory.addStep(version_date_step())
TreadMarks_factory.addStep(last_commit_date_step("~/Documents/GitHub/MacSourcePorts/TreadMarks"))

TreadMarks_factory.addStep(steps.SetPropertyFromCommand(
    command=["/bin/bash", os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/TreadMarks/macsourceports_universal2.sh"), "notarize"],
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/TreadMarks"),
    env=version_date_env(),
    name="Run Build Script",
    haltOnFailure=True,
    doStepIf=TreadMarks_guard.should_build,
    timeout=3600,
    extract_fn=make_release_extractor("TreadMarks_dmg_path", "TreadMarks_version"),
))

TreadMarks_factory.addStep(RequireProperty(
    "TreadMarks_dmg_path",
    name="Verify Build Produced a DMG",
    haltOnFailure=True,
    doStepIf=TreadMarks_guard.should_build,
))

TreadMarks_factory.addStep(RequireProperty(
    "TreadMarks_version",
    name="Verify Build Reported a Version",
    haltOnFailure=True,
    doStepIf=TreadMarks_guard.should_build,
))

TreadMarks_factory.addStep(steps.ShellCommand(
    command=[
        "python3",
        os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/common/publish_release.py"),
        "--project", "TreadMarks",
        "--tag", util.Interpolate("TreadMarks_%(prop:TreadMarks_version)s"),
        "--version", util.Property('TreadMarks_version'),
        "--dmg", util.Property('TreadMarks_dmg_path')
    ],
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/TreadMarks"),
    name="Publish Release",
    haltOnFailure=True,
    doStepIf=and_steps(
        lambda step: scheduler_in(step, TreadMarks_publish_schedulers),
        TreadMarks_guard.should_build,
        lambda step: is_publish_machine(),
    )
))

builder_configs = [
    util.BuilderConfig(name="TreadMarks-builder", workernames=["worker1"], factory=TreadMarks_factory, project="TreadMarks")
]

scheduler_list = [
    daily_scheduler("TreadMarks", "TreadMarks-builder", branches=["master"]),
    schedulers.ForceScheduler(
        name="TreadMarks-force",
        builderNames=["TreadMarks-builder"]),
    schedulers.ForceScheduler(
        name="TreadMarks-publish",
        builderNames=["TreadMarks-builder"])
]
