# SkyRoads SDL (SkyRoads and SkyRoads Xmas Special)

# Project where we build based off of release tags from the project
# (1.6 etc.; plain X.Y tags). The version comes from the
# MSP_RELEASE_VERSION line the build prints.
#
# Our macOS change (settings, high scores and editor roads in
# Application Support/SkyRoads) is applied by the build script from
# MSPBuildSystem/skyroads-sdl/msp-macos.patch. Universal CMake build with
# /usr/local's SDL2 bundled. Like upstream's own app, the freeware game data
# (SkyRoads, the Xmas Special) and the TimGM6mb SoundFont are included,
# downloaded once by the build script into MacSourcePorts/skyroads-extern.

import os
import re
from buildbot.plugins import steps, util, changes, schedulers
from projects.version_guard import (
    VersionGuard,
    RecordBuiltTag,
    scheduler_in,
    and_steps,
    is_publish_machine,
    RequireProperty,
)
from projects.latest_code import make_release_extractor

_skyroads_release_re = re.compile(r'^\d+\.\d+(\.\d+)?$')

skyroads_guard = VersionGuard(
    project_name="skyroads-sdl",
    tag_property="skyroads_latest_tag",
    tag_filter=lambda tag: bool(_skyroads_release_re.match(tag)),
    force_scheduler_names={"skyroads-sdl-force"},
    meta_url="https://www.macsourceports.com/meta.json",
    meta_stub="skyroads-sdl",
)

skyroads_publish_schedulers = {"skyroads-sdl-changes", "skyroads-sdl-publish"}

project_list = [
    util.Project(name="skyroads-sdl",description="SkyRoads SDL source port project")
]

change_source_list = [
    changes.GitPoller(
        repourl='https://github.com/pedrocatalao/skyroads-sdl.git',
        workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/buildbot/workdirs/skyroads-sdl"),
        project="skyroads-sdl",
        only_tags=True,
        pollInterval=3600  # Poll every hour
    )
]

skyroads_factory = util.BuildFactory()

skyroads_factory.addStep(steps.Git(
    repourl='https://github.com/pedrocatalao/skyroads-sdl.git',
    mode='full',  # Equivalent to 'git fetch' + 'git reset --hard'
    method='clobber',  # Remove untracked files
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/skyroads-sdl"),
    name="Git Pull Latest skyroads-sdl Code",
    haltOnFailure=True
))

skyroads_factory.addStep(steps.SetPropertyFromCommand(
    command="git tag --list --sort=-v:refname | grep -E '^[0-9]+[.][0-9]+([.][0-9]+)?$' | head -1",
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/skyroads-sdl"),
    property="skyroads_latest_tag",
    name="Fetch Latest skyroads-sdl Tag",
    haltOnFailure=True
))

skyroads_factory.addStep(steps.ShellCommand(
    command=["git", "checkout", util.Property('skyroads_latest_tag')],
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/skyroads-sdl"),
    name="Checkout Latest Tag",
    haltOnFailure=True,
    doStepIf=skyroads_guard.should_build
))

skyroads_factory.addStep(steps.SetPropertyFromCommand(
    command=["/bin/bash", os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/skyroads-sdl/macsourceports_universal2.sh"), "notarize", util.Property('skyroads_latest_tag')],
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/skyroads-sdl"),
    name="Run Build Script",
    haltOnFailure=True,
    doStepIf=skyroads_guard.should_build,
    timeout=3600,
    extract_fn=make_release_extractor("skyroads_dmg_path", "skyroads_version"),
))

skyroads_factory.addStep(RequireProperty(
    "skyroads_dmg_path",
    name="Verify Build Produced a DMG",
    doStepIf=skyroads_guard.should_build,
    haltOnFailure=True,
))

skyroads_factory.addStep(RequireProperty(
    "skyroads_version",
    name="Verify Build Reported a Version",
    doStepIf=skyroads_guard.should_build,
    haltOnFailure=True,
))

skyroads_factory.addStep(steps.ShellCommand(
    command=[
        "python3",
        os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/common/publish_release.py"),
        "--project", "skyroads-sdl",
        "--tag", util.Interpolate("skyroads-sdl_%(prop:skyroads_version)s"),
        "--version", util.Property('skyroads_version'),
        "--dmg", util.Property('skyroads_dmg_path')
    ],
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/skyroads-sdl"),
    name="Publish Release",
    haltOnFailure=True,
    doStepIf=and_steps(
        lambda step: scheduler_in(step, skyroads_publish_schedulers),
        skyroads_guard.should_build,
        lambda step: is_publish_machine(),
    )
))

skyroads_factory.addStep(RecordBuiltTag(skyroads_guard, doStepIf=skyroads_guard.should_build))

builder_configs = [
    util.BuilderConfig(name="skyroads-sdl-builder", workernames=["worker1"], factory=skyroads_factory, project="skyroads-sdl")
]

scheduler_list = [
    schedulers.SingleBranchScheduler(
        name="skyroads-sdl-changes",
        change_filter=util.ChangeFilter(project='skyroads-sdl'),
        treeStableTimer=60,
        builderNames=["skyroads-sdl-builder"]),
    schedulers.ForceScheduler(
        name="skyroads-sdl-force",
        builderNames=["skyroads-sdl-builder"]),
    schedulers.ForceScheduler(
        name="skyroads-sdl-publish",
        builderNames=["skyroads-sdl-builder"])
]
