# OpenETQW (Enemy Territory: Quake Wars)

# Project where we build based on the latest code of OpenETQW's GitHub
# repository (master). Upstream has no releases or tags. Built and published at
# most once a day and only when there's a new commit, versioned the engine's
# version plus the date (1.5.5-20261231) -- see latest_code.py.
#
# OpenETQW is based on dhewm3 and needs the player's own copy of the game. Our
# macOS changes (game data found in Application Support/EnemyTerritoryQuakeWars,
# an alert when it's missing, the 1.0 disc version's GUIs, build fixes) are
# applied by the build script from MSPBuildSystem/OpenETQW/msp-macos.patch.
# SDL2 and OpenAL Soft come from /usr/local and are bundled.

import os
from buildbot.plugins import steps, util, changes, schedulers
from projects.version_guard import scheduler_in, and_steps, is_publish_machine, RequireProperty
from projects.latest_code import daily_scheduler, version_date_step, version_date_env, make_release_extractor, CommitGuard, last_commit_date_step

openetqw_publish_schedulers = {"OpenETQW-daily", "OpenETQW-publish"}

# skip the nightly build when the site already has one made since the
# last commit -- see CommitGuard in latest_code.py
openetqw_guard = CommitGuard("OpenETQW", force_scheduler_names={"OpenETQW-force", "OpenETQW-publish"})

project_list = [
    util.Project(name="OpenETQW",description="OpenETQW (Enemy Territory: Quake Wars) source port project")
]

change_source_list = [
    changes.GitPoller(
        repourl='https://github.com/jarmitage99/OpenETQW',
        workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/buildbot/workdirs/OpenETQW"),
        project="OpenETQW",
        branches=["master"],
        pollInterval=3600  # Poll every hour
    )
]

openetqw_factory = util.BuildFactory()

openetqw_factory.addStep(steps.Git(
    repourl='https://github.com/jarmitage99/OpenETQW',
    branch='master',
    mode='full',  # Equivalent to 'git fetch' + 'git reset --hard'
    method='clobber',  # Remove untracked files
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/OpenETQW"),
    name="Git Pull Latest OpenETQW Code",
    alwaysUseLatest=True,
    haltOnFailure=True
))

openetqw_factory.addStep(version_date_step())
openetqw_factory.addStep(last_commit_date_step("~/Documents/GitHub/MacSourcePorts/OpenETQW"))

openetqw_factory.addStep(steps.SetPropertyFromCommand(
    command=["/bin/bash", os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/OpenETQW/macsourceports_universal2.sh"), "notarize"],
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/OpenETQW"),
    env=version_date_env(),
    name="Run Build Script",
    haltOnFailure=True,
    doStepIf=openetqw_guard.should_build,
    timeout=3600,
    extract_fn=make_release_extractor("openetqw_dmg_path", "openetqw_version"),
))

openetqw_factory.addStep(RequireProperty(
    "openetqw_dmg_path",
    name="Verify Build Produced a DMG",
    haltOnFailure=True,
    doStepIf=openetqw_guard.should_build,
))

openetqw_factory.addStep(RequireProperty(
    "openetqw_version",
    name="Verify Build Reported a Version",
    haltOnFailure=True,
    doStepIf=openetqw_guard.should_build,
))

openetqw_factory.addStep(steps.ShellCommand(
    command=[
        "python3",
        os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/common/publish_release.py"),
        "--project", "OpenETQW",
        "--tag", util.Interpolate("openetqw_%(prop:openetqw_version)s"),
        "--version", util.Property('openetqw_version'),
        "--dmg", util.Property('openetqw_dmg_path')
    ],
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/OpenETQW"),
    name="Publish Release",
    haltOnFailure=True,
    doStepIf=and_steps(
        lambda step: scheduler_in(step, openetqw_publish_schedulers),
        openetqw_guard.should_build,
        lambda step: is_publish_machine(),
    )
))

builder_configs = [
    util.BuilderConfig(name="OpenETQW-builder", workernames=["worker1"], factory=openetqw_factory, project="OpenETQW")
]

scheduler_list = [
    daily_scheduler("OpenETQW", "OpenETQW-builder", branches=["master"]),
    schedulers.ForceScheduler(
        name="OpenETQW-force",
        builderNames=["OpenETQW-builder"]),
    schedulers.ForceScheduler(
        name="OpenETQW-publish",
        builderNames=["OpenETQW-builder"])
]
