# Vanilla Conquer (Command & Conquer and Command & Conquer: Red Alert)

# Project where we build based on the latest code of
# TheAssemblyArmada/Vanilla-Conquer's vanilla branch (its default) (the project has no release
# tags, just a rolling "latest" release). Built and published at most once a
# day, versioned 1.0 plus the date (1.0-20261202) -- see latest_code.py.
#
# One build makes two apps and DMGs, VanillaTD (Tiberian Dawn) and VanillaRA
# (Red Alert). Our macOS changes (game files, settings and saves in
# Application Support/CommandAndConquer and Application Support/RedAlert;
# Red Alert's disc folders set up for The Ultimate Collection's
# MAIN1-4.MIX; a dialog when the game files are missing) are applied by the
# build script from MSPBuildSystem/Vanilla-Conquer/msp-macos.patch. The game
# files aren't included.

import os
from buildbot.plugins import steps, util, changes, schedulers
from projects.version_guard import scheduler_in, and_steps, is_publish_machine, RequireProperty
from projects.latest_code import daily_scheduler, version_date_step, version_date_env, make_release_extractor, dmg_args, CommitGuard, last_commit_date_step

vanillaconquer_publish_schedulers = {"VanillaConquer-daily", "VanillaConquer-publish"}

# skip the nightly build when the site already has one made since the
# last commit -- see CommitGuard in latest_code.py
vanillaconquer_guard = CommitGuard("Vanilla-Conquer", force_scheduler_names={"VanillaConquer-force", "VanillaConquer-publish"})

project_list = [
    util.Project(name="VanillaConquer",description="Vanilla Conquer (Command & Conquer and Red Alert) source port project")
]

change_source_list = [
    changes.GitPoller(
        repourl='https://github.com/TheAssemblyArmada/Vanilla-Conquer.git',
        workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/buildbot/workdirs/VanillaConquer"),
        project="VanillaConquer",
        branches=["vanilla"],
        pollInterval=3600  # Poll every hour
    )
]

vanillaconquer_factory = util.BuildFactory()

vanillaconquer_factory.addStep(steps.Git(
    repourl='https://github.com/TheAssemblyArmada/Vanilla-Conquer.git',
    branch='vanilla',
    mode='full',  # Equivalent to 'git fetch' + 'git reset --hard'
    method='clobber',  # Remove untracked files
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/Vanilla-Conquer"),
    name="Git Pull Latest Vanilla Conquer Code",
    alwaysUseLatest=True,
    haltOnFailure=True,
    submodules=False
))

vanillaconquer_factory.addStep(version_date_step())
vanillaconquer_factory.addStep(last_commit_date_step("~/Documents/GitHub/MacSourcePorts/Vanilla-Conquer"))

vanillaconquer_factory.addStep(steps.SetPropertyFromCommand(
    command=["/bin/bash", os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/Vanilla-Conquer/macsourceports_universal2.sh"), "notarize"],
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/Vanilla-Conquer"),
    env=version_date_env(),
    name="Run Build Script",
    haltOnFailure=True,
    doStepIf=vanillaconquer_guard.should_build,
    timeout=3600,
    extract_fn=make_release_extractor("vanillaconquer_dmg_paths", "vanillaconquer_version", dmg_count=2),
))

vanillaconquer_factory.addStep(RequireProperty(
    "vanillaconquer_dmg_paths",
    name="Verify Build Produced Both DMGs",
    haltOnFailure=True,
    doStepIf=vanillaconquer_guard.should_build,
))

vanillaconquer_factory.addStep(RequireProperty(
    "vanillaconquer_version",
    name="Verify Build Reported a Version",
    haltOnFailure=True,
    doStepIf=vanillaconquer_guard.should_build,
))

vanillaconquer_factory.addStep(steps.ShellCommand(
    command=[
        "python3",
        os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/common/publish_release.py"),
        "--project", "Vanilla-Conquer",
        "--tag", util.Interpolate("VanillaConquer_%(prop:vanillaconquer_version)s"),
        "--version", util.Property('vanillaconquer_version'),
        dmg_args("vanillaconquer_dmg_paths"),
    ],
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/Vanilla-Conquer"),
    name="Publish Release",
    haltOnFailure=True,
    doStepIf=and_steps(
        lambda step: scheduler_in(step, vanillaconquer_publish_schedulers),
        vanillaconquer_guard.should_build,
        lambda step: is_publish_machine(),
    )
))

builder_configs = [
    util.BuilderConfig(name="VanillaConquer-builder", workernames=["worker1"], factory=vanillaconquer_factory, project="VanillaConquer")
]

scheduler_list = [
    daily_scheduler("VanillaConquer", "VanillaConquer-builder", branches=["vanilla"]),
    schedulers.ForceScheduler(
        name="VanillaConquer-force",
        builderNames=["VanillaConquer-builder"]),
    schedulers.ForceScheduler(
        name="VanillaConquer-publish",
        builderNames=["VanillaConquer-builder"])
]
