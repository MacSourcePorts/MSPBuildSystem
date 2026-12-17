# Jump 'n Bump

# Project where we build based off of release tags from the project
# (1.70 etc.; plain X.YY tags). The version comes from the
# MSP_RELEASE_VERSION line the build prints.
#
# Our macOS change (jumpbump.dat read from the bundle's Resources) is
# applied by the build script from MSPBuildSystem/jumpnbump/msp-macos.patch.
# Universal Makefile build with /usr/local's SDL2, SDL2_mixer and SDL2_net
# bundled; the game data is built from the repo by its own pack tools.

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

_jumpnbump_release_re = re.compile(r'^\d+\.\d+(\.\d+)?$')

jumpnbump_guard = VersionGuard(
    project_name="jumpnbump",
    tag_property="jumpnbump_latest_tag",
    tag_filter=lambda tag: bool(_jumpnbump_release_re.match(tag)),
    force_scheduler_names={"jumpnbump-force"},
    meta_url="https://www.macsourceports.com/meta.json",
    meta_stub="jumpnbump",
)

jumpnbump_publish_schedulers = {"jumpnbump-changes", "jumpnbump-publish"}

project_list = [
    util.Project(name="jumpnbump",description="Jump 'n Bump source port project")
]

change_source_list = [
    changes.GitPoller(
        repourl='https://gitlab.com/LibreGames/jumpnbump.git',
        workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/buildbot/workdirs/jumpnbump"),
        project="jumpnbump",
        only_tags=True,
        pollInterval=3600  # Poll every hour
    )
]

jumpnbump_factory = util.BuildFactory()

jumpnbump_factory.addStep(steps.Git(
    repourl='https://gitlab.com/LibreGames/jumpnbump.git',
    mode='full',  # Equivalent to 'git fetch' + 'git reset --hard'
    method='clobber',  # Remove untracked files
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/jumpnbump"),
    name="Git Pull Latest jumpnbump Code",
    haltOnFailure=True
))

jumpnbump_factory.addStep(steps.SetPropertyFromCommand(
    command="git tag --list --sort=-v:refname | grep -E '^[0-9]+[.][0-9]+([.][0-9]+)?$' | head -1",
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/jumpnbump"),
    property="jumpnbump_latest_tag",
    name="Fetch Latest jumpnbump Tag",
    haltOnFailure=True
))

jumpnbump_factory.addStep(steps.ShellCommand(
    command=["git", "checkout", util.Property('jumpnbump_latest_tag')],
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/jumpnbump"),
    name="Checkout Latest Tag",
    haltOnFailure=True,
    doStepIf=jumpnbump_guard.should_build
))

jumpnbump_factory.addStep(steps.SetPropertyFromCommand(
    command=["/bin/bash", os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/jumpnbump/macsourceports_universal2.sh"), "notarize", util.Property('jumpnbump_latest_tag')],
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/jumpnbump"),
    name="Run Build Script",
    haltOnFailure=True,
    doStepIf=jumpnbump_guard.should_build,
    timeout=3600,
    extract_fn=make_release_extractor("jumpnbump_dmg_path", "jumpnbump_version"),
))

jumpnbump_factory.addStep(RequireProperty(
    "jumpnbump_dmg_path",
    name="Verify Build Produced a DMG",
    doStepIf=jumpnbump_guard.should_build,
    haltOnFailure=True,
))

jumpnbump_factory.addStep(RequireProperty(
    "jumpnbump_version",
    name="Verify Build Reported a Version",
    doStepIf=jumpnbump_guard.should_build,
    haltOnFailure=True,
))

jumpnbump_factory.addStep(steps.ShellCommand(
    command=[
        "python3",
        os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/common/publish_release.py"),
        "--project", "jumpnbump",
        "--tag", util.Interpolate("jumpnbump_%(prop:jumpnbump_version)s"),
        "--version", util.Property('jumpnbump_version'),
        "--dmg", util.Property('jumpnbump_dmg_path')
    ],
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/jumpnbump"),
    name="Publish Release",
    haltOnFailure=True,
    doStepIf=and_steps(
        lambda step: scheduler_in(step, jumpnbump_publish_schedulers),
        jumpnbump_guard.should_build,
        lambda step: is_publish_machine(),
    )
))

jumpnbump_factory.addStep(RecordBuiltTag(jumpnbump_guard, doStepIf=jumpnbump_guard.should_build))

builder_configs = [
    util.BuilderConfig(name="jumpnbump-builder", workernames=["worker1"], factory=jumpnbump_factory, project="jumpnbump")
]

scheduler_list = [
    schedulers.SingleBranchScheduler(
        name="jumpnbump-changes",
        change_filter=util.ChangeFilter(project='jumpnbump'),
        treeStableTimer=60,
        builderNames=["jumpnbump-builder"]),
    schedulers.ForceScheduler(
        name="jumpnbump-force",
        builderNames=["jumpnbump-builder"]),
    schedulers.ForceScheduler(
        name="jumpnbump-publish",
        builderNames=["jumpnbump-builder"])
]
