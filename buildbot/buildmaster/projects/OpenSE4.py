# Space Empires IV (OpenSE4)

# Project where we build based off of release tags from the project
# (v0.15.1 etc.; our version drops the "v", and comes from the
# MSP_RELEASE_VERSION line the build prints).
#
# OpenSE4 is a C++23 reimplementation of the Space Empires IV Deluxe engine,
# drawing with OpenGL 3.3 (Vulkan through MoltenVK is untested upstream).
# SDL3 and the other libraries are fetched by CMake at pinned versions and
# linked statically; the shaders are compiled with glslc. Our macOS changes
# (the game found in Application Support/SpaceEmpiresIV as well as Steam, the
# bundled Hegemon mod read from the bundle's Resources) are applied by the
# build script from MSPBuildSystem/OpenSE4/msp-macos.patch. The game data
# isn't included (Steam copy of Space Empires IV Deluxe).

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

_opense4_release_re = re.compile(r'^v\d+(\.\d+)+$')

opense4_guard = VersionGuard(
    project_name="OpenSE4",
    tag_property="opense4_latest_tag",
    tag_filter=lambda tag: bool(_opense4_release_re.match(tag)),
    force_scheduler_names={"OpenSE4-force"},
    meta_url="https://www.macsourceports.com/meta.json",
    meta_stub="opense4",
)

opense4_publish_schedulers = {"OpenSE4-changes", "OpenSE4-publish"}

project_list = [
    util.Project(name="OpenSE4",description="Space Empires IV (OpenSE4) source port project")
]

change_source_list = [
    changes.GitPoller(
        repourl='https://github.com/lowlevelmetal/OpenSE4',
        workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/buildbot/workdirs/OpenSE4"),
        project="OpenSE4",
        only_tags=True,
        pollInterval=3600  # Poll every hour
    )
]

opense4_factory = util.BuildFactory()

opense4_factory.addStep(steps.Git(
    repourl='https://github.com/lowlevelmetal/OpenSE4',
    mode='full',  # Equivalent to 'git fetch' + 'git reset --hard'
    method='clobber',  # Remove untracked files
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/OpenSE4"),
    name="Git Pull Latest OpenSE4 Code",
    haltOnFailure=True
))

opense4_factory.addStep(steps.SetPropertyFromCommand(
    command="git tag --list 'v*' --sort=-v:refname | grep -E '^v[0-9]+([.][0-9]+)+$' | head -1",
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/OpenSE4"),
    property="opense4_latest_tag",
    name="Fetch Latest OpenSE4 Tag",
    haltOnFailure=True
))

opense4_factory.addStep(steps.ShellCommand(
    command=["git", "checkout", util.Property('opense4_latest_tag')],
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/OpenSE4"),
    name="Checkout Latest Tag",
    haltOnFailure=True,
    doStepIf=opense4_guard.should_build
))

opense4_factory.addStep(steps.SetPropertyFromCommand(
    command=["/bin/bash", os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/OpenSE4/macsourceports_universal2.sh"), "notarize", util.Property('opense4_latest_tag')],
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/OpenSE4"),
    name="Run Build Script",
    haltOnFailure=True,
    doStepIf=opense4_guard.should_build,
    timeout=3600,
    extract_fn=make_release_extractor("opense4_dmg_path", "opense4_version"),
))

opense4_factory.addStep(RequireProperty(
    "opense4_dmg_path",
    name="Verify Build Produced a DMG",
    doStepIf=opense4_guard.should_build,
    haltOnFailure=True,
))

opense4_factory.addStep(RequireProperty(
    "opense4_version",
    name="Verify Build Reported a Version",
    doStepIf=opense4_guard.should_build,
    haltOnFailure=True,
))

opense4_factory.addStep(steps.ShellCommand(
    command=[
        "python3",
        os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/common/publish_release.py"),
        "--project", "OpenSE4",
        "--tag", util.Interpolate("OpenSE4_%(prop:opense4_version)s"),
        "--version", util.Property('opense4_version'),
        "--dmg", util.Property('opense4_dmg_path')
    ],
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/OpenSE4"),
    name="Publish Release",
    haltOnFailure=True,
    doStepIf=and_steps(
        lambda step: scheduler_in(step, opense4_publish_schedulers),
        opense4_guard.should_build,
        lambda step: is_publish_machine(),
    )
))

opense4_factory.addStep(RecordBuiltTag(opense4_guard, doStepIf=opense4_guard.should_build))

builder_configs = [
    util.BuilderConfig(name="OpenSE4-builder", workernames=["worker1"], factory=opense4_factory, project="OpenSE4")
]

scheduler_list = [
    schedulers.SingleBranchScheduler(
        name="OpenSE4-changes",
        change_filter=util.ChangeFilter(project='OpenSE4'),
        treeStableTimer=60,
        builderNames=["OpenSE4-builder"]),
    schedulers.ForceScheduler(
        name="OpenSE4-force",
        builderNames=["OpenSE4-builder"]),
    schedulers.ForceScheduler(
        name="OpenSE4-publish",
        builderNames=["OpenSE4-builder"])
]
