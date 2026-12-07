# MDK (mdk-sdl)

# Project where we build based off of release tags from the project
# (v2.0.0 etc.; our version drops the "v", and comes from the
# MSP_RELEASE_VERSION line the build prints). Pre-release tags
# (v1.0.0-beta.1, v0.9.0-alpha) are skipped.
#
# mdk-sdl is a C++20/SDL3 reimplementation of MDK (reverse engineered from
# MDKD3D.EXE), rendering through SDL_GPU (Metal). Our macOS changes (game
# data, settings and saves in Application Support/MDK, an alert if the data
# is missing, no search of the folders above the app) are applied by the
# build script from MSPBuildSystem/mdk-sdl/msp-macos.patch. SDL3 is upstream's
# vendored copy, linked statically; the shaders are compiled with dxc and
# spirv-cross from the Vulkan SDK in /usr/local/bin. The game data isn't
# included (GOG or Steam copy of MDK).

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

_mdk_sdl_release_re = re.compile(r'^v\d+(\.\d+)+$')

mdk_sdl_guard = VersionGuard(
    project_name="mdk-sdl",
    tag_property="mdk_sdl_latest_tag",
    tag_filter=lambda tag: bool(_mdk_sdl_release_re.match(tag)),
    force_scheduler_names={"mdk-sdl-force"},
    meta_url="https://www.macsourceports.com/meta.json",
    meta_stub="mdk-sdl",
)

mdk_sdl_publish_schedulers = {"mdk-sdl-changes", "mdk-sdl-publish"}

project_list = [
    util.Project(name="mdk-sdl",description="MDK (mdk-sdl) source port project")
]

change_source_list = [
    changes.GitPoller(
        repourl='https://github.com/nautilusbits/mdk-sdl',
        workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/buildbot/workdirs/mdk-sdl"),
        project="mdk-sdl",
        only_tags=True,
        pollInterval=3600  # Poll every hour
    )
]

mdk_sdl_factory = util.BuildFactory()

mdk_sdl_factory.addStep(steps.Git(
    repourl='https://github.com/nautilusbits/mdk-sdl',
    mode='full',  # Equivalent to 'git fetch' + 'git reset --hard'
    method='clobber',  # Remove untracked files
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/mdk-sdl"),
    name="Git Pull Latest mdk-sdl Code",
    haltOnFailure=True
))

mdk_sdl_factory.addStep(steps.SetPropertyFromCommand(
    command="git tag --list 'v*' --sort=-v:refname | grep -E '^v[0-9]+([.][0-9]+)+$' | head -1",
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/mdk-sdl"),
    property="mdk_sdl_latest_tag",
    name="Fetch Latest mdk-sdl Tag",
    haltOnFailure=True
))

mdk_sdl_factory.addStep(steps.ShellCommand(
    command=["git", "checkout", util.Property('mdk_sdl_latest_tag')],
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/mdk-sdl"),
    name="Checkout Latest Tag",
    haltOnFailure=True,
    doStepIf=mdk_sdl_guard.should_build
))

mdk_sdl_factory.addStep(steps.SetPropertyFromCommand(
    command=["/bin/bash", os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/mdk-sdl/macsourceports_universal2.sh"), "notarize", util.Property('mdk_sdl_latest_tag')],
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/mdk-sdl"),
    name="Run Build Script",
    haltOnFailure=True,
    doStepIf=mdk_sdl_guard.should_build,
    timeout=3600,
    extract_fn=make_release_extractor("mdk_sdl_dmg_path", "mdk_sdl_version"),
))

mdk_sdl_factory.addStep(RequireProperty(
    "mdk_sdl_dmg_path",
    name="Verify Build Produced a DMG",
    doStepIf=mdk_sdl_guard.should_build,
    haltOnFailure=True,
))

mdk_sdl_factory.addStep(RequireProperty(
    "mdk_sdl_version",
    name="Verify Build Reported a Version",
    doStepIf=mdk_sdl_guard.should_build,
    haltOnFailure=True,
))

mdk_sdl_factory.addStep(steps.ShellCommand(
    command=[
        "python3",
        os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/common/publish_release.py"),
        "--project", "mdk-sdl",
        "--tag", util.Interpolate("mdk-sdl_%(prop:mdk_sdl_version)s"),
        "--version", util.Property('mdk_sdl_version'),
        "--dmg", util.Property('mdk_sdl_dmg_path')
    ],
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/mdk-sdl"),
    name="Publish Release",
    haltOnFailure=True,
    doStepIf=and_steps(
        lambda step: scheduler_in(step, mdk_sdl_publish_schedulers),
        mdk_sdl_guard.should_build,
        lambda step: is_publish_machine(),
    )
))

mdk_sdl_factory.addStep(RecordBuiltTag(mdk_sdl_guard, doStepIf=mdk_sdl_guard.should_build))

builder_configs = [
    util.BuilderConfig(name="mdk-sdl-builder", workernames=["worker1"], factory=mdk_sdl_factory, project="mdk-sdl")
]

scheduler_list = [
    schedulers.SingleBranchScheduler(
        name="mdk-sdl-changes",
        change_filter=util.ChangeFilter(project='mdk-sdl'),
        treeStableTimer=60,
        builderNames=["mdk-sdl-builder"]),
    schedulers.ForceScheduler(
        name="mdk-sdl-force",
        builderNames=["mdk-sdl-builder"]),
    schedulers.ForceScheduler(
        name="mdk-sdl-publish",
        builderNames=["mdk-sdl-builder"])
]
