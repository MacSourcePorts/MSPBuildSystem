# Atlantis Native (Atlantis: The Lost Tales, Atlantis II, Atlantis III,
# Atlantis Evolution and The Secrets of Atlantis)

# Project where we build based off of release tags from the project
# (v1.0.0 etc.; plain vx.y.z tags only, not "nightly"). The version comes
# from the MSP_RELEASE_VERSION line the build prints.
#
# One app, whose game library plays each of the games. Our macOS changes
# (each game's files also looked for in its own folder of Application
# Support: Atlantis, Atlantis2, Atlantis3, AtlantisEvolution,
# SecretsOfAtlantis) are applied by the build script from
# MSPBuildSystem/atlantis-native/msp-macos.patch. Pure Rust, built with
# cargo for arm64 and x86_64 and lipo'd; nothing from /usr/local is
# bundled. The game files aren't included.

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

_atlantis_native_release_re = re.compile(r'^v\d+\.\d+\.\d+$')

atlantis_native_guard = VersionGuard(
    project_name="atlantis-native",
    tag_property="atlantis_native_latest_tag",
    tag_filter=lambda tag: bool(_atlantis_native_release_re.match(tag)),
    force_scheduler_names={"atlantis-native-force"},
    meta_url="https://www.macsourceports.com/meta.json",
    meta_stub="atlantis-native",
)

atlantis_native_publish_schedulers = {"atlantis-native-changes", "atlantis-native-publish"}

project_list = [
    util.Project(name="atlantis-native",description="Atlantis Native (Atlantis I-V) source port project")
]

change_source_list = [
    changes.GitPoller(
        repourl='https://github.com/ripleyXLR8/atlantis-native.git',
        workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/buildbot/workdirs/atlantis-native"),
        project="atlantis-native",
        only_tags=True,
        pollInterval=3600  # Poll every hour
    )
]

atlantis_native_factory = util.BuildFactory()

atlantis_native_factory.addStep(steps.Git(
    repourl='https://github.com/ripleyXLR8/atlantis-native.git',
    mode='full',  # Equivalent to 'git fetch' + 'git reset --hard'
    method='clobber',  # Remove untracked files
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/atlantis-native"),
    name="Git Pull Latest Atlantis Native Code",
    haltOnFailure=True
))

atlantis_native_factory.addStep(steps.SetPropertyFromCommand(
    command="git tag --list --sort=-v:refname | grep -E '^v[0-9]+[.][0-9]+[.][0-9]+$' | head -1",
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/atlantis-native"),
    property="atlantis_native_latest_tag",
    name="Fetch Latest Atlantis Native Tag",
    haltOnFailure=True
))

atlantis_native_factory.addStep(steps.ShellCommand(
    command=["git", "checkout", util.Property('atlantis_native_latest_tag')],
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/atlantis-native"),
    name="Checkout Latest Tag",
    haltOnFailure=True,
    doStepIf=atlantis_native_guard.should_build
))

atlantis_native_factory.addStep(steps.SetPropertyFromCommand(
    command=["/bin/bash", os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/atlantis-native/macsourceports_universal2.sh"), "notarize", util.Property('atlantis_native_latest_tag')],
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/atlantis-native"),
    name="Run Build Script",
    haltOnFailure=True,
    doStepIf=atlantis_native_guard.should_build,
    timeout=3600,
    extract_fn=make_release_extractor("atlantis_native_dmg_path", "atlantis_native_version"),
))

atlantis_native_factory.addStep(RequireProperty(
    "atlantis_native_dmg_path",
    name="Verify Build Produced a DMG",
    doStepIf=atlantis_native_guard.should_build,
    haltOnFailure=True,
))

atlantis_native_factory.addStep(RequireProperty(
    "atlantis_native_version",
    name="Verify Build Reported a Version",
    doStepIf=atlantis_native_guard.should_build,
    haltOnFailure=True,
))

atlantis_native_factory.addStep(steps.ShellCommand(
    command=[
        "python3",
        os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/common/publish_release.py"),
        "--project", "atlantis-native",
        "--tag", util.Interpolate("atlantis-native_%(prop:atlantis_native_version)s"),
        "--version", util.Property('atlantis_native_version'),
        "--dmg", util.Property('atlantis_native_dmg_path')
    ],
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/atlantis-native"),
    name="Publish Release",
    haltOnFailure=True,
    doStepIf=and_steps(
        lambda step: scheduler_in(step, atlantis_native_publish_schedulers),
        atlantis_native_guard.should_build,
        lambda step: is_publish_machine(),
    )
))

atlantis_native_factory.addStep(RecordBuiltTag(atlantis_native_guard, doStepIf=atlantis_native_guard.should_build))

builder_configs = [
    util.BuilderConfig(name="atlantis-native-builder", workernames=["worker1"], factory=atlantis_native_factory, project="atlantis-native")
]

scheduler_list = [
    schedulers.SingleBranchScheduler(
        name="atlantis-native-changes",
        change_filter=util.ChangeFilter(project='atlantis-native'),
        treeStableTimer=60,
        builderNames=["atlantis-native-builder"]),
    schedulers.ForceScheduler(
        name="atlantis-native-force",
        builderNames=["atlantis-native-builder"]),
    schedulers.ForceScheduler(
        name="atlantis-native-publish",
        builderNames=["atlantis-native-builder"])
]
