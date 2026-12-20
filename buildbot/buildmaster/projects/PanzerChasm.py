# PanzerChasm (Chasm: The Rift)

# Project where we build based on the latest code of Panzerschrek/Chasm-Reverse's
# master branch: the newest tag, 0.3, is from 2017, before it built on macOS.
# Built and published at most once a day, versioned the build script's version
# plus the date (0.3-20261219) -- see latest_code.py.
#
# The MSPBuildSystem folder is PanzerChasm (the port's name), the checkout is
# Chasm-Reverse. Our macOS changes (game files in
# Application Support/ChasmTheRift, shaders from the bundle, a few fixes) are
# applied by the build script from MSPBuildSystem/PanzerChasm/msp-macos.patch.
# No game data is bundled. SDL2 comes from /usr/local.

import os
from buildbot.plugins import steps, util, changes, schedulers
from projects.version_guard import scheduler_in, and_steps, is_publish_machine, RequireProperty
from projects.latest_code import daily_scheduler, version_date_step, version_date_env, make_release_extractor, CommitGuard, last_commit_date_step

PanzerChasm_publish_schedulers = {"PanzerChasm-daily", "PanzerChasm-publish"}

# skip the nightly build when the site already has one made since the
# last commit -- see CommitGuard in latest_code.py
PanzerChasm_guard = CommitGuard("PanzerChasm", force_scheduler_names={"PanzerChasm-force", "PanzerChasm-publish"})

project_list = [
    util.Project(name="PanzerChasm",description="PanzerChasm source port project")
]

change_source_list = [
    changes.GitPoller(
        repourl='https://github.com/Panzerschrek/Chasm-Reverse',
        workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/buildbot/workdirs/PanzerChasm"),
        project="PanzerChasm",
        branches=["master"],
        pollInterval=3600  # Poll every hour
    )
]

PanzerChasm_factory = util.BuildFactory()

PanzerChasm_factory.addStep(steps.Git(
    repourl='https://github.com/Panzerschrek/Chasm-Reverse',
    branch='master',
    mode='full',  # Equivalent to 'git fetch' + 'git reset --hard'
    method='clobber',  # Remove untracked files
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/Chasm-Reverse"),
    name="Git Pull Latest PanzerChasm Code",
    alwaysUseLatest=True,
    haltOnFailure=True,
    submodules=True  # panzer_ogl_lib
))

PanzerChasm_factory.addStep(version_date_step())
PanzerChasm_factory.addStep(last_commit_date_step("~/Documents/GitHub/MacSourcePorts/Chasm-Reverse"))

PanzerChasm_factory.addStep(steps.SetPropertyFromCommand(
    command=["/bin/bash", os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/PanzerChasm/macsourceports_universal2.sh"), "notarize"],
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/PanzerChasm"),
    env=version_date_env(),
    name="Run Build Script",
    haltOnFailure=True,
    doStepIf=PanzerChasm_guard.should_build,
    timeout=3600,
    extract_fn=make_release_extractor("PanzerChasm_dmg_path", "PanzerChasm_version"),
))

PanzerChasm_factory.addStep(RequireProperty(
    "PanzerChasm_dmg_path",
    name="Verify Build Produced a DMG",
    haltOnFailure=True,
    doStepIf=PanzerChasm_guard.should_build,
))

PanzerChasm_factory.addStep(RequireProperty(
    "PanzerChasm_version",
    name="Verify Build Reported a Version",
    haltOnFailure=True,
    doStepIf=PanzerChasm_guard.should_build,
))

PanzerChasm_factory.addStep(steps.ShellCommand(
    command=[
        "python3",
        os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/common/publish_release.py"),
        "--project", "PanzerChasm",
        "--tag", util.Interpolate("PanzerChasm_%(prop:PanzerChasm_version)s"),
        "--version", util.Property('PanzerChasm_version'),
        "--dmg", util.Property('PanzerChasm_dmg_path')
    ],
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/Chasm-Reverse"),
    name="Publish Release",
    haltOnFailure=True,
    doStepIf=and_steps(
        lambda step: scheduler_in(step, PanzerChasm_publish_schedulers),
        PanzerChasm_guard.should_build,
        lambda step: is_publish_machine(),
    )
))

builder_configs = [
    util.BuilderConfig(name="PanzerChasm-builder", workernames=["worker1"], factory=PanzerChasm_factory, project="PanzerChasm")
]

scheduler_list = [
    daily_scheduler("PanzerChasm", "PanzerChasm-builder", branches=["master"]),
    schedulers.ForceScheduler(
        name="PanzerChasm-force",
        builderNames=["PanzerChasm-builder"]),
    schedulers.ForceScheduler(
        name="PanzerChasm-publish",
        builderNames=["PanzerChasm-builder"])
]
