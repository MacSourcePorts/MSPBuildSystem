# Lilium Salvation (Dark Salvation)

# Project where we build based on the latest code of clover-moe's
# lilium-salvation (an ioquake3-based engine): it has no tags or releases.
# Built and published at most once a day, versioned by date (1.36-20261223)
# -- see latest_code.py.
#
# Our changes (a helpful error when the game files are missing, desktop
# resolution by default) are applied by the build script from
# MSPBuildSystem/lilium-salvation/msp-macos.patch. No game data is bundled.

import os
from buildbot.plugins import steps, util, changes, schedulers
from projects.version_guard import scheduler_in, and_steps, is_publish_machine, RequireProperty
from projects.latest_code import daily_scheduler, version_date_step, version_date_env, make_release_extractor, CommitGuard, last_commit_date_step

lilium_salvation_publish_schedulers = {"lilium-salvation-daily", "lilium-salvation-publish"}

# skip the nightly build when the site already has one made since the
# last commit -- see CommitGuard in latest_code.py
lilium_salvation_guard = CommitGuard("lilium-salvation", force_scheduler_names={"lilium-salvation-force", "lilium-salvation-publish"})

project_list = [
    util.Project(name="lilium-salvation",description="Lilium Salvation source port project")
]

change_source_list = [
    changes.GitPoller(
        repourl='https://github.com/clover-moe/lilium-salvation',
        workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/buildbot/workdirs/lilium-salvation"),
        project="lilium-salvation",
        branches=["master"],
        pollInterval=3600  # Poll every hour
    )
]

lilium_salvation_factory = util.BuildFactory()

lilium_salvation_factory.addStep(steps.Git(
    repourl='https://github.com/clover-moe/lilium-salvation',
    branch='master',
    mode='full',  # Equivalent to 'git fetch' + 'git reset --hard'
    method='clobber',  # Remove untracked files
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/lilium-salvation"),
    name="Git Pull Latest Lilium Salvation Code",
    alwaysUseLatest=True,
    haltOnFailure=True,
))

lilium_salvation_factory.addStep(version_date_step())
lilium_salvation_factory.addStep(last_commit_date_step("~/Documents/GitHub/MacSourcePorts/lilium-salvation"))

lilium_salvation_factory.addStep(steps.SetPropertyFromCommand(
    command=["/bin/bash", os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/lilium-salvation/macsourceports_universal2.sh"), "notarize"],
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/lilium-salvation"),
    env=version_date_env(),
    name="Run Build Script",
    haltOnFailure=True,
    doStepIf=lilium_salvation_guard.should_build,
    timeout=3600,
    extract_fn=make_release_extractor("lilium_salvation_dmg_path", "lilium_salvation_version"),
))

lilium_salvation_factory.addStep(RequireProperty(
    "lilium_salvation_dmg_path",
    name="Verify Build Produced a DMG",
    haltOnFailure=True,
    doStepIf=lilium_salvation_guard.should_build,
))

lilium_salvation_factory.addStep(RequireProperty(
    "lilium_salvation_version",
    name="Verify Build Reported a Version",
    haltOnFailure=True,
    doStepIf=lilium_salvation_guard.should_build,
))

lilium_salvation_factory.addStep(steps.ShellCommand(
    command=[
        "python3",
        os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/common/publish_release.py"),
        "--project", "lilium-salvation",
        "--tag", util.Interpolate("lilium-salvation_%(prop:lilium_salvation_version)s"),
        "--version", util.Property('lilium_salvation_version'),
        "--dmg", util.Property('lilium_salvation_dmg_path')
    ],
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/lilium-salvation"),
    name="Publish Release",
    haltOnFailure=True,
    doStepIf=and_steps(
        lambda step: scheduler_in(step, lilium_salvation_publish_schedulers),
        lilium_salvation_guard.should_build,
        lambda step: is_publish_machine(),
    )
))

builder_configs = [
    util.BuilderConfig(name="lilium-salvation-builder", workernames=["worker1"], factory=lilium_salvation_factory, project="lilium-salvation")
]

scheduler_list = [
    daily_scheduler("lilium-salvation", "lilium-salvation-builder", branches=["master"]),
    schedulers.ForceScheduler(
        name="lilium-salvation-force",
        builderNames=["lilium-salvation-builder"]),
    schedulers.ForceScheduler(
        name="lilium-salvation-publish",
        builderNames=["lilium-salvation-builder"])
]
