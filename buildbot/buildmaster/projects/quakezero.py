# Quake Zero (formerly ioquakezero / ioquakelive)

# Project where we build based off of release tags from the project,
# previews included (v4.0.0-preview-3, v4.0.0 etc.; the project moves fast
# and its previews are where the work is). The version comes from the
# MSP_RELEASE_VERSION line the build prints.
#
# Our macOS change (Application Support folder named QuakeLive) is applied
# by the build script from MSPBuildSystem/quakezero/msp-macos.patch.
# Universal Makefile build (arm64 + x86_64, lipo'd) with /usr/local's SDL3,
# ogg and vorbis bundled, plus upstream's H.264-only FFmpeg built from its
# submodule. Players supply pak00.pk3 from Quake Live.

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

_quakezero_release_re = re.compile(r'^v?(\d+)\.(\d+)\.(\d+)(?:-preview-(\d+))?$')


def quakezero_version_tuple(tag):
    """v4.0.0-preview-3 -> (4, 0, 0, 0, 3); v4.0.0 -> (4, 0, 0, 1, 0), so
    a release outranks its own previews (the default digit extractor would
    put v4.0.0-preview-3 above v4.0.0)."""
    m = _quakezero_release_re.match(tag or "")
    if not m:
        return ()
    major, minor, patch, preview = m.groups()
    if preview is None:
        return (int(major), int(minor), int(patch), 1, 0)
    return (int(major), int(minor), int(patch), 0, int(preview))


quakezero_guard = VersionGuard(
    project_name="quakezero",
    tag_property="quakezero_latest_tag",
    tag_filter=lambda tag: bool(_quakezero_release_re.match(tag)),
    force_scheduler_names={"quakezero-force"},
    meta_url="https://www.macsourceports.com/meta.json",
    meta_stub="quakezero",
    extractor=quakezero_version_tuple,
)

quakezero_publish_schedulers = {"quakezero-changes", "quakezero-publish"}

project_list = [
    util.Project(name="quakezero",description="Quake Zero source port project")
]

change_source_list = [
    changes.GitPoller(
        repourl='https://github.com/foressssst/quakezero.git',
        workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/buildbot/workdirs/quakezero"),
        project="quakezero",
        only_tags=True,
        pollInterval=3600  # Poll every hour
    )
]

quakezero_factory = util.BuildFactory()

quakezero_factory.addStep(steps.Git(
    repourl='https://github.com/foressssst/quakezero.git',
    mode='full',  # Equivalent to 'git fetch' + 'git reset --hard'
    method='clobber',  # Remove untracked files
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/quakezero"),
    name="Git Pull Latest quakezero Code",
    haltOnFailure=True
))

# versionsort.suffix puts v4.0.0 after v4.0.0-preview-N
quakezero_factory.addStep(steps.SetPropertyFromCommand(
    command="git -c versionsort.suffix=-preview tag --list --sort=-v:refname | grep -E '^v[0-9]+[.][0-9]+[.][0-9]+(-preview-[0-9]+)?$' | head -1",
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/quakezero"),
    property="quakezero_latest_tag",
    name="Fetch Latest quakezero Tag",
    haltOnFailure=True
))

quakezero_factory.addStep(steps.ShellCommand(
    command=["git", "checkout", util.Property('quakezero_latest_tag')],
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/quakezero"),
    name="Checkout Latest Tag",
    haltOnFailure=True,
    doStepIf=quakezero_guard.should_build
))

quakezero_factory.addStep(steps.SetPropertyFromCommand(
    command=["/bin/bash", os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/quakezero/macsourceports_universal2.sh"), "notarize", util.Property('quakezero_latest_tag')],
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/quakezero"),
    name="Run Build Script",
    haltOnFailure=True,
    doStepIf=quakezero_guard.should_build,
    timeout=3600,
    extract_fn=make_release_extractor("quakezero_dmg_path", "quakezero_version"),
))

quakezero_factory.addStep(RequireProperty(
    "quakezero_dmg_path",
    name="Verify Build Produced a DMG",
    doStepIf=quakezero_guard.should_build,
    haltOnFailure=True,
))

quakezero_factory.addStep(RequireProperty(
    "quakezero_version",
    name="Verify Build Reported a Version",
    doStepIf=quakezero_guard.should_build,
    haltOnFailure=True,
))

quakezero_factory.addStep(steps.ShellCommand(
    command=[
        "python3",
        os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/common/publish_release.py"),
        "--project", "quakezero",
        "--tag", util.Interpolate("quakezero_%(prop:quakezero_version)s"),
        "--version", util.Property('quakezero_version'),
        "--dmg", util.Property('quakezero_dmg_path')
    ],
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/quakezero"),
    name="Publish Release",
    haltOnFailure=True,
    doStepIf=and_steps(
        lambda step: scheduler_in(step, quakezero_publish_schedulers),
        quakezero_guard.should_build,
        lambda step: is_publish_machine(),
    )
))

quakezero_factory.addStep(RecordBuiltTag(quakezero_guard, doStepIf=quakezero_guard.should_build))

builder_configs = [
    util.BuilderConfig(name="quakezero-builder", workernames=["worker1"], factory=quakezero_factory, project="quakezero")
]

scheduler_list = [
    schedulers.SingleBranchScheduler(
        name="quakezero-changes",
        change_filter=util.ChangeFilter(project='quakezero'),
        treeStableTimer=60,
        builderNames=["quakezero-builder"]),
    schedulers.ForceScheduler(
        name="quakezero-force",
        builderNames=["quakezero-builder"]),
    schedulers.ForceScheduler(
        name="quakezero-publish",
        builderNames=["quakezero-builder"])
]
