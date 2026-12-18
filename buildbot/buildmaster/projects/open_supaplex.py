# OpenSupaplex

# Project where we build based off of release tags from the project
# (v7.2.2 etc.; vX.Y.Z tags -- the filters skip the beta, test and nightly
# tags). The version comes from the
# MSP_RELEASE_VERSION line the build prints.
#
# Our macOS change (bundle lookups find files in subfolders, music and sound
# effects read from the bundle's Resources) is
# applied by the build script from MSPBuildSystem/open-supaplex/msp-macos.patch.
# Universal clang build of the Xcode project's sources with /usr/local's SDL2
# and SDL2_mixer bundled; the full freeware game is in the repo.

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

_open_supaplex_release_re = re.compile(r'^v\d+\.\d+(\.\d+)?$')

open_supaplex_guard = VersionGuard(
    project_name="open-supaplex",
    tag_property="open_supaplex_latest_tag",
    tag_filter=lambda tag: bool(_open_supaplex_release_re.match(tag)),
    force_scheduler_names={"open-supaplex-force"},
    meta_url="https://www.macsourceports.com/meta.json",
    meta_stub="open-supaplex",
)

open_supaplex_publish_schedulers = {"open-supaplex-changes", "open-supaplex-publish"}

project_list = [
    util.Project(name="open-supaplex",description="OpenSupaplex source port project")
]

change_source_list = [
    changes.GitPoller(
        repourl='https://github.com/sergiou87/open-supaplex.git',
        workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/buildbot/workdirs/open-supaplex"),
        project="open-supaplex",
        only_tags=True,
        pollInterval=3600  # Poll every hour
    )
]

open_supaplex_factory = util.BuildFactory()

open_supaplex_factory.addStep(steps.Git(
    repourl='https://github.com/sergiou87/open-supaplex.git',
    mode='full',  # Equivalent to 'git fetch' + 'git reset --hard'
    method='clobber',  # Remove untracked files
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/open-supaplex"),
    name="Git Pull Latest open-supaplex Code",
    haltOnFailure=True
))

open_supaplex_factory.addStep(steps.SetPropertyFromCommand(
    command="git tag --list --sort=-v:refname | grep -E '^v[0-9]+[.][0-9]+([.][0-9]+)?$' | head -1",
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/open-supaplex"),
    property="open_supaplex_latest_tag",
    name="Fetch Latest open-supaplex Tag",
    haltOnFailure=True
))

open_supaplex_factory.addStep(steps.ShellCommand(
    command=["git", "checkout", util.Property('open_supaplex_latest_tag')],
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/open-supaplex"),
    name="Checkout Latest Tag",
    haltOnFailure=True,
    doStepIf=open_supaplex_guard.should_build
))

open_supaplex_factory.addStep(steps.SetPropertyFromCommand(
    command=["/bin/bash", os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/open-supaplex/macsourceports_universal2.sh"), "notarize", util.Property('open_supaplex_latest_tag')],
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/open-supaplex"),
    name="Run Build Script",
    haltOnFailure=True,
    doStepIf=open_supaplex_guard.should_build,
    timeout=3600,
    extract_fn=make_release_extractor("open_supaplex_dmg_path", "open_supaplex_version"),
))

open_supaplex_factory.addStep(RequireProperty(
    "open_supaplex_dmg_path",
    name="Verify Build Produced a DMG",
    doStepIf=open_supaplex_guard.should_build,
    haltOnFailure=True,
))

open_supaplex_factory.addStep(RequireProperty(
    "open_supaplex_version",
    name="Verify Build Reported a Version",
    doStepIf=open_supaplex_guard.should_build,
    haltOnFailure=True,
))

open_supaplex_factory.addStep(steps.ShellCommand(
    command=[
        "python3",
        os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/common/publish_release.py"),
        "--project", "open-supaplex",
        "--tag", util.Interpolate("open-supaplex_%(prop:open_supaplex_version)s"),
        "--version", util.Property('open_supaplex_version'),
        "--dmg", util.Property('open_supaplex_dmg_path')
    ],
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/open-supaplex"),
    name="Publish Release",
    haltOnFailure=True,
    doStepIf=and_steps(
        lambda step: scheduler_in(step, open_supaplex_publish_schedulers),
        open_supaplex_guard.should_build,
        lambda step: is_publish_machine(),
    )
))

open_supaplex_factory.addStep(RecordBuiltTag(open_supaplex_guard, doStepIf=open_supaplex_guard.should_build))

builder_configs = [
    util.BuilderConfig(name="open-supaplex-builder", workernames=["worker1"], factory=open_supaplex_factory, project="open-supaplex")
]

scheduler_list = [
    schedulers.SingleBranchScheduler(
        name="open-supaplex-changes",
        change_filter=util.ChangeFilter(project='open-supaplex'),
        treeStableTimer=60,
        builderNames=["open-supaplex-builder"]),
    schedulers.ForceScheduler(
        name="open-supaplex-force",
        builderNames=["open-supaplex-builder"]),
    schedulers.ForceScheduler(
        name="open-supaplex-publish",
        builderNames=["open-supaplex-builder"])
]
