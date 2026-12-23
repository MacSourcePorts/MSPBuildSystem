# Warfork (Qfusion-based free arena shooter, Team Forbidden)
# Project where we build based on the latest code of the master branch:
# upstream ships to Steam from master, and its few tags (v2.16.0) are rare.
# Built and published at most once a day, versioned from
# source/qcommon/version.h plus the date (2.16.0-20261221) -- see
# latest_code.py.
#
# Our macOS changes (modules loaded by absolute path for the hardened
# runtime, servers start in the app's Resources folder, no Steam or Crashpad
# files in the bundle) are applied by the build script from
# MSPBuildSystem/warfork/msp-macos.patch. Universal build with upstream's
# Xcode generator; the dependencies are submodules, and the game data is in
# the repo (assets/), packed into pk3s by the build script. The checkout is
# warfork-qfusion, the MSP folder warfork.
import os
from buildbot.plugins import steps, util, changes, schedulers
from projects.version_guard import scheduler_in, and_steps, is_publish_machine, RequireProperty
from projects.latest_code import daily_scheduler, version_date_step, version_date_env, make_release_extractor, CommitGuard, last_commit_date_step

warfork_publish_schedulers = {"warfork-daily", "warfork-publish"}

# skip the nightly build when the site already has one made since the
# last commit -- see CommitGuard in latest_code.py
warfork_guard = CommitGuard("warfork", force_scheduler_names={"warfork-force", "warfork-publish"})

project_list = [
    util.Project(name="warfork",description="Warfork source port project")
]

change_source_list = [
    changes.GitPoller(
        repourl='https://github.com/TeamForbiddenLLC/warfork-qfusion.git',
        workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/buildbot/workdirs/warfork"),
        project="warfork",
        branches=["master"],
        pollInterval=3600  # Poll every hour
    )
]

warfork_factory = util.BuildFactory()

warfork_factory.addStep(steps.Git(
    repourl='https://github.com/TeamForbiddenLLC/warfork-qfusion.git',
    branch='master',
    mode='full',  # Equivalent to 'git fetch' + 'git reset --hard'
    # git clean, not a fresh clone: the repo is ~2.5 GB with its game data
    method='fresh',
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/warfork-qfusion"),
    name="Git Pull Latest warfork Code",
    alwaysUseLatest=True,
    submodules=True,
    haltOnFailure=True,
))

warfork_factory.addStep(version_date_step())
warfork_factory.addStep(last_commit_date_step("~/Documents/GitHub/MacSourcePorts/warfork-qfusion"))

warfork_factory.addStep(steps.SetPropertyFromCommand(
    command=["/bin/bash", os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/warfork/macsourceports_universal2.sh"), "notarize"],
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/warfork"),
    env=version_date_env(),
    name="Run Build Script",
    haltOnFailure=True,
    doStepIf=warfork_guard.should_build,
    timeout=3600,
    extract_fn=make_release_extractor("warfork_dmg_path", "warfork_version"),
))

warfork_factory.addStep(RequireProperty(
    "warfork_dmg_path",
    name="Verify Build Produced a DMG",
    haltOnFailure=True,
    doStepIf=warfork_guard.should_build,
))

warfork_factory.addStep(RequireProperty(
    "warfork_version",
    name="Verify Build Reported a Version",
    haltOnFailure=True,
    doStepIf=warfork_guard.should_build,
))

warfork_factory.addStep(steps.ShellCommand(
    command=[
        "python3",
        os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/common/publish_release.py"),
        "--project", "warfork",
        "--tag", util.Interpolate("warfork_%(prop:warfork_version)s"),
        "--version", util.Property('warfork_version'),
        "--dmg", util.Property('warfork_dmg_path')
    ],
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/warfork-qfusion"),
    name="Publish Release",
    haltOnFailure=True,
    doStepIf=and_steps(
        lambda step: scheduler_in(step, warfork_publish_schedulers),
        warfork_guard.should_build,
        lambda step: is_publish_machine(),
    )
))

builder_configs = [
    util.BuilderConfig(name="warfork-builder", workernames=["worker1"], factory=warfork_factory, project="warfork")
]

scheduler_list = [
    daily_scheduler("warfork", "warfork-builder", branches=["master"]),
    schedulers.ForceScheduler(
        name="warfork-force",
        builderNames=["warfork-builder"]),
    schedulers.ForceScheduler(
        name="warfork-publish",
        builderNames=["warfork-builder"])
]
