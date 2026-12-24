# NVForever (Fallout: New Vegas)

# Project where we build based off of release tags from the project
# (v0.10.2 etc.; plain vx.y.z tags only, not the nightlies). The version
# comes from the MSP_RELEASE_VERSION line the build prints.
#
# Our macOS changes (the game's files looked for in Application
# Support/FalloutNewVegas, Steam and CrossOver, or asked for; MetalFX linked
# weakly) are applied by the build script from
# MSPBuildSystem/NVForever/msp-macos.patch. Pure Rust, built with cargo for
# arm64 and x86_64 and lipo'd; it needs Rust 1.97.1 or newer. The game files
# aren't included.
#
# The project has said it will move to the Forever-Engine GitHub
# organization: if polling or fetching starts to fail, change the two
# repository addresses below.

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

_nvforever_release_re = re.compile(r'^v\d+\.\d+\.\d+$')

nvforever_guard = VersionGuard(
    project_name="NVForever",
    tag_property="nvforever_latest_tag",
    tag_filter=lambda tag: bool(_nvforever_release_re.match(tag)),
    force_scheduler_names={"NVForever-force"},
    meta_url="https://www.macsourceports.com/meta.json",
    meta_stub="nvforever",
)

nvforever_publish_schedulers = {"NVForever-changes", "NVForever-publish"}

project_list = [
    util.Project(name="NVForever",description="NVForever (Fallout: New Vegas) source port project")
]

change_source_list = [
    changes.GitPoller(
        repourl='https://github.com/LootJunkieAzza/NVForever.git',
        workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/buildbot/workdirs/NVForever"),
        project="NVForever",
        only_tags=True,
        pollInterval=3600  # Poll every hour
    )
]

nvforever_factory = util.BuildFactory()

nvforever_factory.addStep(steps.Git(
    repourl='https://github.com/LootJunkieAzza/NVForever.git',
    mode='full',  # Equivalent to 'git fetch' + 'git reset --hard'
    method='clobber',  # Remove untracked files
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/NVForever"),
    name="Git Pull Latest NVForever Code",
    haltOnFailure=True
))

nvforever_factory.addStep(steps.SetPropertyFromCommand(
    command="git tag --list --sort=-v:refname | grep -E '^v[0-9]+[.][0-9]+[.][0-9]+$' | head -1",
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/NVForever"),
    property="nvforever_latest_tag",
    name="Fetch Latest NVForever Tag",
    haltOnFailure=True
))

nvforever_factory.addStep(steps.ShellCommand(
    command=["git", "checkout", util.Property('nvforever_latest_tag')],
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/NVForever"),
    name="Checkout Latest Tag",
    haltOnFailure=True,
    doStepIf=nvforever_guard.should_build
))

nvforever_factory.addStep(steps.SetPropertyFromCommand(
    command=["/bin/bash", os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/NVForever/macsourceports_universal2.sh"), "notarize", util.Property('nvforever_latest_tag')],
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/NVForever"),
    name="Run Build Script",
    haltOnFailure=True,
    doStepIf=nvforever_guard.should_build,
    timeout=21600,  # one crate alone took over 3 hours on an 8 GB VM, printing nothing
    extract_fn=make_release_extractor("nvforever_dmg_path", "nvforever_version"),
))

nvforever_factory.addStep(RequireProperty(
    "nvforever_dmg_path",
    name="Verify Build Produced a DMG",
    doStepIf=nvforever_guard.should_build,
    haltOnFailure=True,
))

nvforever_factory.addStep(RequireProperty(
    "nvforever_version",
    name="Verify Build Reported a Version",
    doStepIf=nvforever_guard.should_build,
    haltOnFailure=True,
))

nvforever_factory.addStep(steps.ShellCommand(
    command=[
        "python3",
        os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/common/publish_release.py"),
        "--project", "NVForever",
        "--tag", util.Interpolate("NVForever_%(prop:nvforever_version)s"),
        "--version", util.Property('nvforever_version'),
        "--dmg", util.Property('nvforever_dmg_path')
    ],
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/NVForever"),
    name="Publish Release",
    haltOnFailure=True,
    doStepIf=and_steps(
        lambda step: scheduler_in(step, nvforever_publish_schedulers),
        nvforever_guard.should_build,
        lambda step: is_publish_machine(),
    )
))

nvforever_factory.addStep(RecordBuiltTag(nvforever_guard, doStepIf=nvforever_guard.should_build))

builder_configs = [
    util.BuilderConfig(name="NVForever-builder", workernames=["worker1"], factory=nvforever_factory, project="NVForever")
]

scheduler_list = [
    schedulers.SingleBranchScheduler(
        name="NVForever-changes",
        change_filter=util.ChangeFilter(project='NVForever'),
        treeStableTimer=60,
        builderNames=["NVForever-builder"]),
    schedulers.ForceScheduler(
        name="NVForever-force",
        builderNames=["NVForever-builder"]),
    schedulers.ForceScheduler(
        name="NVForever-publish",
        builderNames=["NVForever-builder"])
]
