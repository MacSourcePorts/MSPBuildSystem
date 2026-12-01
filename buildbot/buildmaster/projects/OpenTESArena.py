# OpenTESArena (The Elder Scrolls: Arena)

# Project where we build based off of release tags from the project
# (opentesarena-0.18.0 etc.; our version drops the prefix, and comes from
# the MSP_RELEASE_VERSION line the build prints).
#
# Our macOS changes (Arena data in Application Support/TESArena, software
# renderer fallback when Vulkan can't start, a MIDI config lookup in
# Application Support/TESArena, no Homebrew bundling step, the
# vulkan.h-before-SDL2 include) are applied by the build script from
# MSPBuildSystem/OpenTESArena/msp-macos.patch. Jolt Physics is fetched by
# CMake at a pinned revision; SDL2, OpenAL Soft, WildMIDI and the Vulkan
# loader come from /usr/local, MoltenVK from the Vulkan SDK, and the eawpats
# MIDI patches from upstream's 0.1.0 release (checksummed, bundled). The game data
# isn't included (GOG or Steam copy of Arena).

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

_OpenTESArena_release_re = re.compile(r'^opentesarena-\d+(\.\d+)+$')

OpenTESArena_guard = VersionGuard(
    project_name="OpenTESArena",
    tag_property="OpenTESArena_latest_tag",
    tag_filter=lambda tag: bool(_OpenTESArena_release_re.match(tag)),
    force_scheduler_names={"OpenTESArena-force"},
    meta_url="https://www.macsourceports.com/meta.json",
    meta_stub="opentesarena",
)

OpenTESArena_publish_schedulers = {"OpenTESArena-changes", "OpenTESArena-publish"}

project_list = [
    util.Project(name="OpenTESArena",description="OpenTESArena source port project")
]

change_source_list = [
    changes.GitPoller(
        repourl='https://github.com/afritz1/OpenTESArena',
        workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/buildbot/workdirs/OpenTESArena"),
        project="OpenTESArena",
        only_tags=True,
        pollInterval=3600  # Poll every hour
    )
]

OpenTESArena_factory = util.BuildFactory()

OpenTESArena_factory.addStep(steps.Git(
    repourl='https://github.com/afritz1/OpenTESArena',
    mode='full',  # Equivalent to 'git fetch' + 'git reset --hard'
    method='clobber',  # Remove untracked files
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/OpenTESArena"),
    name="Git Pull Latest OpenTESArena Code",
    haltOnFailure=True
))

OpenTESArena_factory.addStep(steps.SetPropertyFromCommand(
    command="git tag --list 'opentesarena-*' --sort=-v:refname | grep -E '^opentesarena-[0-9]+([.][0-9]+)+$' | head -1",
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/OpenTESArena"),
    property="OpenTESArena_latest_tag",
    name="Fetch Latest OpenTESArena Tag",
    haltOnFailure=True
))

OpenTESArena_factory.addStep(steps.ShellCommand(
    command=["git", "checkout", util.Property('OpenTESArena_latest_tag')],
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/OpenTESArena"),
    name="Checkout Latest Tag",
    haltOnFailure=True,
    doStepIf=OpenTESArena_guard.should_build
))

OpenTESArena_factory.addStep(steps.SetPropertyFromCommand(
    command=["/bin/bash", os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/OpenTESArena/macsourceports_universal2.sh"), "notarize", util.Property('OpenTESArena_latest_tag')],
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/OpenTESArena"),
    name="Run Build Script",
    haltOnFailure=True,
    doStepIf=OpenTESArena_guard.should_build,
    timeout=3600,
    extract_fn=make_release_extractor("OpenTESArena_dmg_path", "OpenTESArena_version"),
))

OpenTESArena_factory.addStep(RequireProperty(
    "OpenTESArena_dmg_path",
    name="Verify Build Produced a DMG",
    doStepIf=OpenTESArena_guard.should_build,
    haltOnFailure=True,
))

OpenTESArena_factory.addStep(RequireProperty(
    "OpenTESArena_version",
    name="Verify Build Reported a Version",
    doStepIf=OpenTESArena_guard.should_build,
    haltOnFailure=True,
))

OpenTESArena_factory.addStep(steps.ShellCommand(
    command=[
        "python3",
        os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/common/publish_release.py"),
        "--project", "OpenTESArena",
        "--tag", util.Interpolate("OpenTESArena_%(prop:OpenTESArena_version)s"),
        "--version", util.Property('OpenTESArena_version'),
        "--dmg", util.Property('OpenTESArena_dmg_path')
    ],
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/OpenTESArena"),
    name="Publish Release",
    haltOnFailure=True,
    doStepIf=and_steps(
        lambda step: scheduler_in(step, OpenTESArena_publish_schedulers),
        OpenTESArena_guard.should_build,
        lambda step: is_publish_machine(),
    )
))

OpenTESArena_factory.addStep(RecordBuiltTag(OpenTESArena_guard, doStepIf=OpenTESArena_guard.should_build))

builder_configs = [
    util.BuilderConfig(name="OpenTESArena-builder", workernames=["worker1"], factory=OpenTESArena_factory, project="OpenTESArena")
]

scheduler_list = [
    schedulers.SingleBranchScheduler(
        name="OpenTESArena-changes",
        change_filter=util.ChangeFilter(project='OpenTESArena'),
        treeStableTimer=60,
        builderNames=["OpenTESArena-builder"]),
    schedulers.ForceScheduler(
        name="OpenTESArena-force",
        builderNames=["OpenTESArena-builder"]),
    schedulers.ForceScheduler(
        name="OpenTESArena-publish",
        builderNames=["OpenTESArena-builder"])
]
