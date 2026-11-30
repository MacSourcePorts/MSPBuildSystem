# OpenBlood2 (Blood II: The Chosen)

# Project where we build based off of release tags from the project
# (v0.6.2 etc.; the leading v is dropped for our version).
#
# Our macOS changes (game data and settings in Application Support/Blood2,
# Steam library lookup, SDL3/ENet include order) are applied by the build
# script from MSPBuildSystem/OpenBlood2/msp-macos.patch, and msp_charconv.h
# stands in for std::from_chars on floats, which libc++ has only on macOS
# 26+. SDL3, ENet, spdlog and Dear ImGui are fetched by CMake at pinned
# revisions and linked statically. The game data isn't included: the setup
# screen can download the free demo.

import os
from buildbot.plugins import steps, util, changes, schedulers
from projects.version_guard import (
    VersionGuard,
    RecordBuiltTag,
    scheduler_in,
    and_steps,
    make_dmg_extractor,
    is_publish_machine,
    RequireProperty,
)

OpenBlood2_guard = VersionGuard(
    project_name="OpenBlood2",
    tag_property="OpenBlood2_latest_tag",
    force_scheduler_names={"OpenBlood2-force"},
    meta_url="https://www.macsourceports.com/meta.json",
    meta_stub="openblood2",
)

OpenBlood2_publish_schedulers = {"OpenBlood2-changes", "OpenBlood2-publish"}

project_list = [
    util.Project(name="OpenBlood2",description="OpenBlood2 source port project")
]

change_source_list = [
    changes.GitPoller(
        repourl='https://github.com/demonixis/OpenBlood2',
        workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/buildbot/workdirs/OpenBlood2"),
        project="OpenBlood2",
        only_tags=True,
        pollInterval=3600  # Poll every hour
    )
]

OpenBlood2_factory = util.BuildFactory()

OpenBlood2_factory.addStep(steps.Git(
    repourl='https://github.com/demonixis/OpenBlood2',
    mode='full',  # Equivalent to 'git fetch' + 'git reset --hard'
    method='clobber',  # Remove untracked files
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/OpenBlood2"),
    name="Git Pull Latest OpenBlood2 Code",
    haltOnFailure=True
))

OpenBlood2_factory.addStep(steps.SetPropertyFromCommand(
    command=["bash", "-c", "git rev-list --tags --max-count=1 | xargs git describe --tags"],
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/OpenBlood2"),
    property="OpenBlood2_latest_tag",
    name="Fetch Latest OpenBlood2 Tag",
    haltOnFailure=True
))

OpenBlood2_factory.addStep(steps.ShellCommand(
    command=["git", "checkout", util.Property('OpenBlood2_latest_tag')],
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/OpenBlood2"),
    name="Checkout Latest Tag",
    haltOnFailure=True,
    doStepIf=OpenBlood2_guard.should_build
))

OpenBlood2_factory.addStep(steps.SetPropertyFromCommand(
    command=["/bin/bash", os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/OpenBlood2/macsourceports_universal2.sh"), "notarize", util.Property('OpenBlood2_latest_tag')],
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/OpenBlood2"),
    name="Run Build Script",
    haltOnFailure=True,
    doStepIf=OpenBlood2_guard.should_build,
    timeout=3600,
    extract_fn=make_dmg_extractor("OpenBlood2_dmg_path"),
))

OpenBlood2_factory.addStep(RequireProperty(
    "OpenBlood2_dmg_path",
    name="Verify Build Produced a DMG",
    doStepIf=OpenBlood2_guard.should_build,
    haltOnFailure=True,
))

OpenBlood2_factory.addStep(steps.ShellCommand(
    command=[
        "python3",
        os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/common/publish_release.py"),
        "--project", "OpenBlood2",
        "--tag", util.Interpolate("OpenBlood2_%(prop:OpenBlood2_latest_tag)s"),
        "--version", util.Property('OpenBlood2_latest_tag'),
        "--dmg", util.Property('OpenBlood2_dmg_path')
    ],
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/OpenBlood2"),
    name="Publish Release",
    haltOnFailure=True,
    doStepIf=and_steps(
        lambda step: scheduler_in(step, OpenBlood2_publish_schedulers),
        OpenBlood2_guard.should_build,
        lambda step: is_publish_machine(),
    )
))

OpenBlood2_factory.addStep(RecordBuiltTag(OpenBlood2_guard, doStepIf=OpenBlood2_guard.should_build))

builder_configs = [
    util.BuilderConfig(name="OpenBlood2-builder", workernames=["worker1"], factory=OpenBlood2_factory, project="OpenBlood2")
]

scheduler_list = [
    schedulers.SingleBranchScheduler(
        name="OpenBlood2-changes",
        change_filter=util.ChangeFilter(project='OpenBlood2'),
        treeStableTimer=60,
        builderNames=["OpenBlood2-builder"]),
    schedulers.ForceScheduler(
        name="OpenBlood2-force",
        builderNames=["OpenBlood2-builder"]),
    schedulers.ForceScheduler(
        name="OpenBlood2-publish",
        builderNames=["OpenBlood2-builder"])
]
