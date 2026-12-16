# MechCommander 2 (alariq/mc2)

# Project where we build based on the latest code of alariq/mc2's master
# branch: the newest tag, v0.1.3, is behind a batch of gameplay and rendering
# fixes. Built and published at most once a day, versioned the build script's
# version plus the date (0.1.3-20261214) -- see latest_code.py.
#
# The upstream project builds for Windows and Linux only. Our macOS changes
# (clang/libc++ fixes, OpenGL 4.1 shaders, retail .fst/LZW/JPEG data reading,
# game files in Application Support/MechCommander2 with an alert if they're
# missing) are applied by the build script from
# MSPBuildSystem/mc2/msp-macos.patch. No game data is bundled; the fonts are
# generated and the 1920 UI layouts fetched from alariq/mc2srcdata at a pinned
# commit. SDL2, SDL2_mixer, SDL2_ttf, GLEW and zlib come from /usr/local.

import os
from buildbot.plugins import steps, util, changes, schedulers
from projects.version_guard import scheduler_in, and_steps, is_publish_machine, RequireProperty
from projects.latest_code import daily_scheduler, version_date_step, version_date_env, make_release_extractor, CommitGuard, last_commit_date_step

mc2_publish_schedulers = {"mc2-daily", "mc2-publish"}

# skip the nightly build when the site already has one made since the
# last commit -- see CommitGuard in latest_code.py
mc2_guard = CommitGuard("mc2", force_scheduler_names={"mc2-force", "mc2-publish"})

project_list = [
    util.Project(name="mc2",description="MechCommander 2 source port project")
]

change_source_list = [
    changes.GitPoller(
        repourl='https://github.com/alariq/mc2',
        workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/buildbot/workdirs/mc2"),
        project="mc2",
        branches=["master"],
        pollInterval=3600  # Poll every hour
    )
]

mc2_factory = util.BuildFactory()

mc2_factory.addStep(steps.Git(
    repourl='https://github.com/alariq/mc2',
    branch='master',
    mode='full',  # Equivalent to 'git fetch' + 'git reset --hard'
    method='clobber',  # Remove untracked files
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/mc2"),
    name="Git Pull Latest MechCommander 2 Code",
    alwaysUseLatest=True,
    haltOnFailure=True,
    submodules=False
))

mc2_factory.addStep(version_date_step())
mc2_factory.addStep(last_commit_date_step("~/Documents/GitHub/MacSourcePorts/mc2"))

mc2_factory.addStep(steps.SetPropertyFromCommand(
    command=["/bin/bash", os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/mc2/macsourceports_universal2.sh"), "notarize"],
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/mc2"),
    env=version_date_env(),
    name="Run Build Script",
    haltOnFailure=True,
    doStepIf=mc2_guard.should_build,
    timeout=3600,
    extract_fn=make_release_extractor("mc2_dmg_path", "mc2_version"),
))

mc2_factory.addStep(RequireProperty(
    "mc2_dmg_path",
    name="Verify Build Produced a DMG",
    haltOnFailure=True,
    doStepIf=mc2_guard.should_build,
))

mc2_factory.addStep(RequireProperty(
    "mc2_version",
    name="Verify Build Reported a Version",
    haltOnFailure=True,
    doStepIf=mc2_guard.should_build,
))

mc2_factory.addStep(steps.ShellCommand(
    command=[
        "python3",
        os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/common/publish_release.py"),
        "--project", "mc2",
        "--tag", util.Interpolate("mc2_%(prop:mc2_version)s"),
        "--version", util.Property('mc2_version'),
        "--dmg", util.Property('mc2_dmg_path')
    ],
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/mc2"),
    name="Publish Release",
    haltOnFailure=True,
    doStepIf=and_steps(
        lambda step: scheduler_in(step, mc2_publish_schedulers),
        mc2_guard.should_build,
        lambda step: is_publish_machine(),
    )
))

builder_configs = [
    util.BuilderConfig(name="mc2-builder", workernames=["worker1"], factory=mc2_factory, project="mc2")
]

scheduler_list = [
    daily_scheduler("mc2", "mc2-builder", branches=["master"]),
    schedulers.ForceScheduler(
        name="mc2-force",
        builderNames=["mc2-builder"]),
    schedulers.ForceScheduler(
        name="mc2-publish",
        builderNames=["mc2-builder"])
]
