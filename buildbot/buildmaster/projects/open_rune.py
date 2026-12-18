# Open Rune

# Project where we build based off of release tags from the project
# (v1.2.22 etc.; vX.Y.Z tags). The version comes from the
# MSP_RELEASE_VERSION line the build prints.
#
# No patch: upstream builds for macOS as is (first-run window imports the
# Rune Classic / Rune Gold files). Universal CMake build with its own OpenAL
# Soft and MoltenVK; the build script also bundles a universal Node.js and
# the HyperDHT discovery runtime for Internet multiplayer.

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

_open_rune_release_re = re.compile(r'^v\d+\.\d+(\.\d+)?$')

open_rune_guard = VersionGuard(
    project_name="open-rune",
    tag_property="open_rune_latest_tag",
    tag_filter=lambda tag: bool(_open_rune_release_re.match(tag)),
    force_scheduler_names={"open-rune-force"},
    meta_url="https://www.macsourceports.com/meta.json",
    meta_stub="open-rune",
)

open_rune_publish_schedulers = {"open-rune-changes", "open-rune-publish"}

project_list = [
    util.Project(name="open-rune",description="Open Rune source port project")
]

change_source_list = [
    changes.GitPoller(
        repourl='https://github.com/Mokomis/open-rune.git',
        workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/buildbot/workdirs/open-rune"),
        project="open-rune",
        only_tags=True,
        pollInterval=3600  # Poll every hour
    )
]

open_rune_factory = util.BuildFactory()

open_rune_factory.addStep(steps.Git(
    repourl='https://github.com/Mokomis/open-rune.git',
    mode='full',  # Equivalent to 'git fetch' + 'git reset --hard'
    method='clobber',  # Remove untracked files
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/open-rune"),
    name="Git Pull Latest open-rune Code",
    haltOnFailure=True
))

open_rune_factory.addStep(steps.SetPropertyFromCommand(
    command="git tag --list --sort=-v:refname | grep -E '^v[0-9]+[.][0-9]+([.][0-9]+)?$' | head -1",
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/open-rune"),
    property="open_rune_latest_tag",
    name="Fetch Latest open-rune Tag",
    haltOnFailure=True
))

open_rune_factory.addStep(steps.ShellCommand(
    command=["git", "checkout", util.Property('open_rune_latest_tag')],
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/open-rune"),
    name="Checkout Latest Tag",
    haltOnFailure=True,
    doStepIf=open_rune_guard.should_build
))

open_rune_factory.addStep(steps.SetPropertyFromCommand(
    command=["/bin/bash", os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/open-rune/macsourceports_universal2.sh"), "notarize", util.Property('open_rune_latest_tag')],
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/open-rune"),
    name="Run Build Script",
    haltOnFailure=True,
    doStepIf=open_rune_guard.should_build,
    timeout=3600,
    extract_fn=make_release_extractor("open_rune_dmg_path", "open_rune_version"),
))

open_rune_factory.addStep(RequireProperty(
    "open_rune_dmg_path",
    name="Verify Build Produced a DMG",
    doStepIf=open_rune_guard.should_build,
    haltOnFailure=True,
))

open_rune_factory.addStep(RequireProperty(
    "open_rune_version",
    name="Verify Build Reported a Version",
    doStepIf=open_rune_guard.should_build,
    haltOnFailure=True,
))

open_rune_factory.addStep(steps.ShellCommand(
    command=[
        "python3",
        os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/common/publish_release.py"),
        "--project", "open-rune",
        "--tag", util.Interpolate("open-rune_%(prop:open_rune_version)s"),
        "--version", util.Property('open_rune_version'),
        "--dmg", util.Property('open_rune_dmg_path')
    ],
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/open-rune"),
    name="Publish Release",
    haltOnFailure=True,
    doStepIf=and_steps(
        lambda step: scheduler_in(step, open_rune_publish_schedulers),
        open_rune_guard.should_build,
        lambda step: is_publish_machine(),
    )
))

open_rune_factory.addStep(RecordBuiltTag(open_rune_guard, doStepIf=open_rune_guard.should_build))

builder_configs = [
    util.BuilderConfig(name="open-rune-builder", workernames=["worker1"], factory=open_rune_factory, project="open-rune")
]

scheduler_list = [
    schedulers.SingleBranchScheduler(
        name="open-rune-changes",
        change_filter=util.ChangeFilter(project='open-rune'),
        treeStableTimer=60,
        builderNames=["open-rune-builder"]),
    schedulers.ForceScheduler(
        name="open-rune-force",
        builderNames=["open-rune-builder"]),
    schedulers.ForceScheduler(
        name="open-rune-publish",
        builderNames=["open-rune-builder"])
]
