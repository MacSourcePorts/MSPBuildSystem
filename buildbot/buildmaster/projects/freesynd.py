# FreeSynd (Syndicate)

# Project where we build based off of release tags from the project
# (v0.9 etc.; vX.Y tags). The repository is on SourceForge but isn't listed
# on the project's page, which still shows the old SVN one. The version comes
# from the MSP_RELEASE_VERSION line the build prints.
#
# Our macOS changes (the game's files, settings and saves in Application
# Support/Syndicate, GOG's release of the game accepted, a bigger resizable
# window, Catch2 only needed for tests) are applied by the build script from
# MSPBuildSystem/freesynd/msp-macos.patch. Universal CMake build with
# /usr/local's SDL2, SDL2_mixer, SDL2_image and libpng bundled. The build
# needs the network: CMake downloads libADLMIDI, and the script downloads
# CLI11, CRC++ and utfcpp the first time.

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

_freesynd_release_re = re.compile(r'^v\d+\.\d+(\.\d+)?$')

freesynd_guard = VersionGuard(
    project_name="freesynd",
    tag_property="freesynd_latest_tag",
    tag_filter=lambda tag: bool(_freesynd_release_re.match(tag)),
    force_scheduler_names={"freesynd-force"},
    meta_url="https://www.macsourceports.com/meta.json",
    meta_stub="freesynd",
)

freesynd_publish_schedulers = {"freesynd-changes", "freesynd-publish"}

project_list = [
    util.Project(name="freesynd",description="FreeSynd source port project")
]

change_source_list = [
    changes.GitPoller(
        repourl='https://git.code.sf.net/p/freesynd/freesynd',
        workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/buildbot/workdirs/freesynd"),
        project="freesynd",
        only_tags=True,
        pollInterval=3600  # Poll every hour
    )
]

freesynd_factory = util.BuildFactory()

freesynd_factory.addStep(steps.Git(
    repourl='https://git.code.sf.net/p/freesynd/freesynd',
    mode='full',  # Equivalent to 'git fetch' + 'git reset --hard'
    method='clobber',  # Remove untracked files
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/freesynd"),
    name="Git Pull Latest freesynd Code",
    haltOnFailure=True
))

freesynd_factory.addStep(steps.SetPropertyFromCommand(
    command="git tag --list --sort=-v:refname | grep -E '^v[0-9]+[.][0-9]+([.][0-9]+)?$' | head -1",
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/freesynd"),
    property="freesynd_latest_tag",
    name="Fetch Latest freesynd Tag",
    haltOnFailure=True
))

freesynd_factory.addStep(steps.ShellCommand(
    command=["git", "checkout", util.Property('freesynd_latest_tag')],
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/freesynd"),
    name="Checkout Latest Tag",
    haltOnFailure=True,
    doStepIf=freesynd_guard.should_build
))

freesynd_factory.addStep(steps.SetPropertyFromCommand(
    command=["/bin/bash", os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/freesynd/macsourceports_universal2.sh"), "notarize", util.Property('freesynd_latest_tag')],
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/freesynd"),
    name="Run Build Script",
    haltOnFailure=True,
    doStepIf=freesynd_guard.should_build,
    timeout=3600,
    extract_fn=make_release_extractor("freesynd_dmg_path", "freesynd_version"),
))

freesynd_factory.addStep(RequireProperty(
    "freesynd_dmg_path",
    name="Verify Build Produced a DMG",
    doStepIf=freesynd_guard.should_build,
    haltOnFailure=True,
))

freesynd_factory.addStep(RequireProperty(
    "freesynd_version",
    name="Verify Build Reported a Version",
    doStepIf=freesynd_guard.should_build,
    haltOnFailure=True,
))

freesynd_factory.addStep(steps.ShellCommand(
    command=[
        "python3",
        os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/common/publish_release.py"),
        "--project", "freesynd",
        "--tag", util.Interpolate("freesynd_%(prop:freesynd_version)s"),
        "--version", util.Property('freesynd_version'),
        "--dmg", util.Property('freesynd_dmg_path')
    ],
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/freesynd"),
    name="Publish Release",
    haltOnFailure=True,
    doStepIf=and_steps(
        lambda step: scheduler_in(step, freesynd_publish_schedulers),
        freesynd_guard.should_build,
        lambda step: is_publish_machine(),
    )
))

freesynd_factory.addStep(RecordBuiltTag(freesynd_guard, doStepIf=freesynd_guard.should_build))

builder_configs = [
    util.BuilderConfig(name="freesynd-builder", workernames=["worker1"], factory=freesynd_factory, project="freesynd")
]

scheduler_list = [
    schedulers.SingleBranchScheduler(
        name="freesynd-changes",
        change_filter=util.ChangeFilter(project='freesynd'),
        treeStableTimer=60,
        builderNames=["freesynd-builder"]),
    schedulers.ForceScheduler(
        name="freesynd-force",
        builderNames=["freesynd-builder"]),
    schedulers.ForceScheduler(
        name="freesynd-publish",
        builderNames=["freesynd-builder"])
]
