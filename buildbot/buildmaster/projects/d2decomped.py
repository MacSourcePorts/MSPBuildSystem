# D2Decomp (Diablo II: Lord of Destruction)

# Project where we build based off of release tags from the project
# (v0.19.1 etc.). The version comes from the MSP_RELEASE_VERSION line the build
# prints.
#
# Our macOS changes (the game's files in Application Support/DiabloII) are
# applied by the build script from MSPBuildSystem/d2decomped/msp-macos.patch.
# Universal CMake build; SDL3 and OpenAL come from /usr/local, a Bink-only
# FFmpeg is built by the script, and the launcher uses Qt 6.6.3 from ~/Qt
# (installed with aqtinstall if it's missing: pip3 install aqtinstall). CMake
# downloads StormLib and CLI11. The player supplies the Diablo II data.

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

_d2decomped_release_re = re.compile(r'^v\d+\.\d+(\.\d+)?$')

d2decomped_guard = VersionGuard(
    project_name="d2decomped",
    tag_property="d2decomped_latest_tag",
    tag_filter=lambda tag: bool(_d2decomped_release_re.match(tag)),
    force_scheduler_names={"d2decomped-force"},
    meta_url="https://www.macsourceports.com/meta.json",
    meta_stub="d2decomped",
)

d2decomped_publish_schedulers = {"d2decomped-changes", "d2decomped-publish"}

project_list = [
    util.Project(name="d2decomped",description="D2Decomp (Diablo II) source port project")
]

change_source_list = [
    changes.GitPoller(
        repourl='https://github.com/psi29a/d2decomped.git',
        workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/buildbot/workdirs/d2decomped"),
        project="d2decomped",
        only_tags=True,
        pollInterval=3600  # Poll every hour
    )
]

d2decomped_factory = util.BuildFactory()

d2decomped_factory.addStep(steps.Git(
    repourl='https://github.com/psi29a/d2decomped.git',
    mode='full',  # Equivalent to 'git fetch' + 'git reset --hard'
    method='clobber',  # Remove untracked files
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/d2decomped"),
    name="Git Pull Latest d2decomped Code",
    haltOnFailure=True
))

d2decomped_factory.addStep(steps.SetPropertyFromCommand(
    command="git tag --list --sort=-v:refname | grep -E '^v[0-9]+[.][0-9]+([.][0-9]+)?$' | head -1",
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/d2decomped"),
    property="d2decomped_latest_tag",
    name="Fetch Latest d2decomped Tag",
    haltOnFailure=True
))

d2decomped_factory.addStep(steps.ShellCommand(
    command=["git", "checkout", util.Property('d2decomped_latest_tag')],
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/d2decomped"),
    name="Checkout Latest Tag",
    haltOnFailure=True,
    doStepIf=d2decomped_guard.should_build
))

d2decomped_factory.addStep(steps.SetPropertyFromCommand(
    command=["/bin/bash", os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/d2decomped/macsourceports_universal2.sh"), "notarize", util.Property('d2decomped_latest_tag')],
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/d2decomped"),
    name="Run Build Script",
    haltOnFailure=True,
    doStepIf=d2decomped_guard.should_build,
    timeout=3600,
    extract_fn=make_release_extractor("d2decomped_dmg_path", "d2decomped_version"),
))

d2decomped_factory.addStep(RequireProperty(
    "d2decomped_dmg_path",
    name="Verify Build Produced a DMG",
    doStepIf=d2decomped_guard.should_build,
    haltOnFailure=True,
))

d2decomped_factory.addStep(RequireProperty(
    "d2decomped_version",
    name="Verify Build Reported a Version",
    doStepIf=d2decomped_guard.should_build,
    haltOnFailure=True,
))

d2decomped_factory.addStep(steps.ShellCommand(
    command=[
        "python3",
        os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/common/publish_release.py"),
        "--project", "d2decomped",
        "--tag", util.Interpolate("d2decomped_%(prop:d2decomped_version)s"),
        "--version", util.Property('d2decomped_version'),
        "--dmg", util.Property('d2decomped_dmg_path')
    ],
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/d2decomped"),
    name="Publish Release",
    haltOnFailure=True,
    doStepIf=and_steps(
        lambda step: scheduler_in(step, d2decomped_publish_schedulers),
        d2decomped_guard.should_build,
        lambda step: is_publish_machine(),
    )
))

d2decomped_factory.addStep(RecordBuiltTag(d2decomped_guard, doStepIf=d2decomped_guard.should_build))

builder_configs = [
    util.BuilderConfig(name="d2decomped-builder", workernames=["worker1"], factory=d2decomped_factory, project="d2decomped")
]

scheduler_list = [
    schedulers.SingleBranchScheduler(
        name="d2decomped-changes",
        change_filter=util.ChangeFilter(project='d2decomped'),
        treeStableTimer=60,
        builderNames=["d2decomped-builder"]),
    schedulers.ForceScheduler(
        name="d2decomped-force",
        builderNames=["d2decomped-builder"]),
    schedulers.ForceScheduler(
        name="d2decomped-publish",
        builderNames=["d2decomped-builder"])
]
