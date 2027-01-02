# OpenCiv3 (Civilization III)

# Project where we build based off of release tags from the project
# (v0.3-dutch-2 etc., a version and a milestone name; previews are left out).
# The version comes from the MSP_RELEASE_VERSION line the build prints.
#
# A Godot game in C#. Needs the .NET 8 SDK on the build machine; the build
# script downloads Godot itself and fetches the submodules (one has an SSH
# address, so the Git step here can't). Our macOS changes (Application
# Support/Civilization3, data files in the bundle) come from
# MSPBuildSystem/OpenCiv3/msp-macos.patch. Civilization III is optional: the
# game has its own placeholder graphics.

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

_openciv3_release_re = re.compile(r'^v\d+\.\d+(\.\d+)?(-[a-z]+(-\d+)?)?$')

openciv3_guard = VersionGuard(
    project_name="OpenCiv3",
    tag_property="openciv3_latest_tag",
    tag_filter=lambda tag: bool(_openciv3_release_re.match(tag)),
    force_scheduler_names={"OpenCiv3-force"},
    meta_url="https://www.macsourceports.com/meta.json",
    meta_stub="openciv3",
)

openciv3_publish_schedulers = {"OpenCiv3-changes", "OpenCiv3-publish"}

project_list = [
    util.Project(name="OpenCiv3",description="OpenCiv3 source port project")
]

change_source_list = [
    changes.GitPoller(
        repourl='https://github.com/C7-Game/OpenCiv3.git',
        workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/buildbot/workdirs/OpenCiv3"),
        project="OpenCiv3",
        only_tags=True,
        pollInterval=3600  # Poll every hour
    )
]

openciv3_factory = util.BuildFactory()

openciv3_factory.addStep(steps.Git(
    repourl='https://github.com/C7-Game/OpenCiv3.git',
    mode='full',  # Equivalent to 'git fetch' + 'git reset --hard'
    method='clobber',  # Remove untracked files
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/OpenCiv3"),
    name="Git Pull Latest OpenCiv3 Code",
    haltOnFailure=True
))

openciv3_factory.addStep(steps.SetPropertyFromCommand(
    command="git tag --list --sort=-creatordate | grep -E '^v[0-9]+[.][0-9]+([.][0-9]+)?(-[a-z]+(-[0-9]+)?)?$' | head -1",
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/OpenCiv3"),
    property="openciv3_latest_tag",
    name="Fetch Latest OpenCiv3 Tag",
    haltOnFailure=True
))

openciv3_factory.addStep(steps.ShellCommand(
    command=["git", "checkout", util.Property('openciv3_latest_tag')],
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/OpenCiv3"),
    name="Checkout Latest Tag",
    haltOnFailure=True,
    doStepIf=openciv3_guard.should_build
))

openciv3_factory.addStep(steps.SetPropertyFromCommand(
    command=["/bin/bash", os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/OpenCiv3/macsourceports_universal2.sh"), "notarize", util.Property('openciv3_latest_tag')],
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/OpenCiv3"),
    name="Run Build Script",
    haltOnFailure=True,
    doStepIf=openciv3_guard.should_build,
    timeout=3600,
    extract_fn=make_release_extractor("openciv3_dmg_path", "openciv3_version"),
))

openciv3_factory.addStep(RequireProperty(
    "openciv3_dmg_path",
    name="Verify Build Produced a DMG",
    doStepIf=openciv3_guard.should_build,
    haltOnFailure=True,
))

openciv3_factory.addStep(RequireProperty(
    "openciv3_version",
    name="Verify Build Reported a Version",
    doStepIf=openciv3_guard.should_build,
    haltOnFailure=True,
))

openciv3_factory.addStep(steps.ShellCommand(
    command=[
        "python3",
        os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/common/publish_release.py"),
        "--project", "OpenCiv3",
        "--tag", util.Interpolate("openciv3_%(prop:openciv3_version)s"),
        "--version", util.Property('openciv3_version'),
        "--dmg", util.Property('openciv3_dmg_path')
    ],
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/OpenCiv3"),
    name="Publish Release",
    haltOnFailure=True,
    doStepIf=and_steps(
        lambda step: scheduler_in(step, openciv3_publish_schedulers),
        openciv3_guard.should_build,
        lambda step: is_publish_machine(),
    )
))

openciv3_factory.addStep(RecordBuiltTag(openciv3_guard, doStepIf=openciv3_guard.should_build))

builder_configs = [
    util.BuilderConfig(name="OpenCiv3-builder", workernames=["worker1"], factory=openciv3_factory, project="OpenCiv3")
]

scheduler_list = [
    schedulers.SingleBranchScheduler(
        name="OpenCiv3-changes",
        change_filter=util.ChangeFilter(project='OpenCiv3'),
        treeStableTimer=60,
        builderNames=["OpenCiv3-builder"]),
    schedulers.ForceScheduler(
        name="OpenCiv3-force",
        builderNames=["OpenCiv3-builder"]),
    schedulers.ForceScheduler(
        name="OpenCiv3-publish",
        builderNames=["OpenCiv3-builder"])
]
