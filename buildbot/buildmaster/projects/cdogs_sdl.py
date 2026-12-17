# C-Dogs SDL

# Project where we build based off of release tags from the project
# (2.5.0 etc.; plain X.Y.Z tags -- the repo also has old travis/windows test
# tags, which the filters skip). The version comes from the
# MSP_RELEASE_VERSION line the build prints.
#
# Our macOS change (data read from the bundle's Resources, config in
# ~/Library/Application Support/CDogs) is
# applied by the build script from MSPBuildSystem/cdogs-sdl/msp-macos.patch.
# Universal CMake build with /usr/local's SDL2 and SDL2_mixer bundled; the
# game data is all in the repo.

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

_cdogs_sdl_release_re = re.compile(r'^\d+\.\d+(\.\d+)?$')

cdogs_sdl_guard = VersionGuard(
    project_name="cdogs-sdl",
    tag_property="cdogs_sdl_latest_tag",
    tag_filter=lambda tag: bool(_cdogs_sdl_release_re.match(tag)),
    force_scheduler_names={"cdogs-sdl-force"},
    meta_url="https://www.macsourceports.com/meta.json",
    meta_stub="cdogs-sdl",
)

cdogs_sdl_publish_schedulers = {"cdogs-sdl-changes", "cdogs-sdl-publish"}

project_list = [
    util.Project(name="cdogs-sdl",description="C-Dogs SDL source port project")
]

change_source_list = [
    changes.GitPoller(
        repourl='https://github.com/cxong/cdogs-sdl.git',
        workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/buildbot/workdirs/cdogs-sdl"),
        project="cdogs-sdl",
        only_tags=True,
        pollInterval=3600  # Poll every hour
    )
]

cdogs_sdl_factory = util.BuildFactory()

cdogs_sdl_factory.addStep(steps.Git(
    repourl='https://github.com/cxong/cdogs-sdl.git',
    mode='full',  # Equivalent to 'git fetch' + 'git reset --hard'
    method='clobber',  # Remove untracked files
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/cdogs-sdl"),
    name="Git Pull Latest cdogs-sdl Code",
    haltOnFailure=True
))

cdogs_sdl_factory.addStep(steps.SetPropertyFromCommand(
    command="git tag --list --sort=-v:refname | grep -E '^[0-9]+[.][0-9]+([.][0-9]+)?$' | head -1",
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/cdogs-sdl"),
    property="cdogs_sdl_latest_tag",
    name="Fetch Latest cdogs-sdl Tag",
    haltOnFailure=True
))

cdogs_sdl_factory.addStep(steps.ShellCommand(
    command=["git", "checkout", util.Property('cdogs_sdl_latest_tag')],
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/cdogs-sdl"),
    name="Checkout Latest Tag",
    haltOnFailure=True,
    doStepIf=cdogs_sdl_guard.should_build
))

cdogs_sdl_factory.addStep(steps.SetPropertyFromCommand(
    command=["/bin/bash", os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/cdogs-sdl/macsourceports_universal2.sh"), "notarize", util.Property('cdogs_sdl_latest_tag')],
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/cdogs-sdl"),
    name="Run Build Script",
    haltOnFailure=True,
    doStepIf=cdogs_sdl_guard.should_build,
    timeout=3600,
    extract_fn=make_release_extractor("cdogs_sdl_dmg_path", "cdogs_sdl_version"),
))

cdogs_sdl_factory.addStep(RequireProperty(
    "cdogs_sdl_dmg_path",
    name="Verify Build Produced a DMG",
    doStepIf=cdogs_sdl_guard.should_build,
    haltOnFailure=True,
))

cdogs_sdl_factory.addStep(RequireProperty(
    "cdogs_sdl_version",
    name="Verify Build Reported a Version",
    doStepIf=cdogs_sdl_guard.should_build,
    haltOnFailure=True,
))

cdogs_sdl_factory.addStep(steps.ShellCommand(
    command=[
        "python3",
        os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/common/publish_release.py"),
        "--project", "cdogs-sdl",
        "--tag", util.Interpolate("cdogs-sdl_%(prop:cdogs_sdl_version)s"),
        "--version", util.Property('cdogs_sdl_version'),
        "--dmg", util.Property('cdogs_sdl_dmg_path')
    ],
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/cdogs-sdl"),
    name="Publish Release",
    haltOnFailure=True,
    doStepIf=and_steps(
        lambda step: scheduler_in(step, cdogs_sdl_publish_schedulers),
        cdogs_sdl_guard.should_build,
        lambda step: is_publish_machine(),
    )
))

cdogs_sdl_factory.addStep(RecordBuiltTag(cdogs_sdl_guard, doStepIf=cdogs_sdl_guard.should_build))

builder_configs = [
    util.BuilderConfig(name="cdogs-sdl-builder", workernames=["worker1"], factory=cdogs_sdl_factory, project="cdogs-sdl")
]

scheduler_list = [
    schedulers.SingleBranchScheduler(
        name="cdogs-sdl-changes",
        change_filter=util.ChangeFilter(project='cdogs-sdl'),
        treeStableTimer=60,
        builderNames=["cdogs-sdl-builder"]),
    schedulers.ForceScheduler(
        name="cdogs-sdl-force",
        builderNames=["cdogs-sdl-builder"]),
    schedulers.ForceScheduler(
        name="cdogs-sdl-publish",
        builderNames=["cdogs-sdl-builder"])
]
