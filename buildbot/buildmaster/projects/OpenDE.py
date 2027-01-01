# OpenDE (Deus Ex)

# Project where we build based off of release tags from the project (1.0.7
# etc., no "v"; our version comes from the MSP_RELEASE_VERSION line the build
# prints).
#
# OpenDE is a new C++ engine (SDL2, OpenGL 3.3) that runs the original Deus Ex
# scripts from the player's own copy of the game. Our macOS changes (game data
# found in Application Support/DeusEx, settings and saves in OpenDE inside it,
# an alert when the data is missing, full screen and Retina defaults) are
# applied by the build script from MSPBuildSystem/OpenDE/msp-macos.patch.
# OpenSSL comes from /usr/local and is bundled; the other libraries are the
# project's own copies. Upstream doesn't accept AI-assisted contributions.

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

_opende_release_re = re.compile(r'^\d+(\.\d+)+$')

opende_guard = VersionGuard(
    project_name="OpenDE",
    tag_property="opende_latest_tag",
    tag_filter=lambda tag: bool(_opende_release_re.match(tag)),
    force_scheduler_names={"OpenDE-force"},
    meta_url="https://www.macsourceports.com/meta.json",
    meta_stub="opende",
)

opende_publish_schedulers = {"OpenDE-changes", "OpenDE-publish"}

project_list = [
    util.Project(name="OpenDE",description="OpenDE (Deus Ex) source port project")
]

change_source_list = [
    changes.GitPoller(
        repourl='https://github.com/jarmitage99/OpenDE',
        workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/buildbot/workdirs/OpenDE"),
        project="OpenDE",
        only_tags=True,
        pollInterval=3600  # Poll every hour
    )
]

opende_factory = util.BuildFactory()

opende_factory.addStep(steps.Git(
    repourl='https://github.com/jarmitage99/OpenDE',
    mode='full',  # Equivalent to 'git fetch' + 'git reset --hard'
    method='clobber',  # Remove untracked files
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/OpenDE"),
    name="Git Pull Latest OpenDE Code",
    haltOnFailure=True
))

opende_factory.addStep(steps.SetPropertyFromCommand(
    command="git tag --list --sort=-v:refname | grep -E '^[0-9]+([.][0-9]+)+$' | head -1",
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/OpenDE"),
    property="opende_latest_tag",
    name="Fetch Latest OpenDE Tag",
    haltOnFailure=True
))

opende_factory.addStep(steps.ShellCommand(
    command=["git", "checkout", util.Property('opende_latest_tag')],
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/OpenDE"),
    name="Checkout Latest Tag",
    haltOnFailure=True,
    doStepIf=opende_guard.should_build
))

opende_factory.addStep(steps.SetPropertyFromCommand(
    command=["/bin/bash", os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/OpenDE/macsourceports_universal2.sh"), "notarize", util.Property('opende_latest_tag')],
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/OpenDE"),
    name="Run Build Script",
    haltOnFailure=True,
    doStepIf=opende_guard.should_build,
    timeout=3600,
    extract_fn=make_release_extractor("opende_dmg_path", "opende_version"),
))

opende_factory.addStep(RequireProperty(
    "opende_dmg_path",
    name="Verify Build Produced a DMG",
    doStepIf=opende_guard.should_build,
    haltOnFailure=True,
))

opende_factory.addStep(RequireProperty(
    "opende_version",
    name="Verify Build Reported a Version",
    doStepIf=opende_guard.should_build,
    haltOnFailure=True,
))

opende_factory.addStep(steps.ShellCommand(
    command=[
        "python3",
        os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/common/publish_release.py"),
        "--project", "OpenDE",
        "--tag", util.Interpolate("OpenDE_%(prop:opende_version)s"),
        "--version", util.Property('opende_version'),
        "--dmg", util.Property('opende_dmg_path')
    ],
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/OpenDE"),
    name="Publish Release",
    haltOnFailure=True,
    doStepIf=and_steps(
        lambda step: scheduler_in(step, opende_publish_schedulers),
        opende_guard.should_build,
        lambda step: is_publish_machine(),
    )
))

opende_factory.addStep(RecordBuiltTag(opende_guard, doStepIf=opende_guard.should_build))

builder_configs = [
    util.BuilderConfig(name="OpenDE-builder", workernames=["worker1"], factory=opende_factory, project="OpenDE")
]

scheduler_list = [
    schedulers.SingleBranchScheduler(
        name="OpenDE-changes",
        change_filter=util.ChangeFilter(project='OpenDE'),
        treeStableTimer=60,
        builderNames=["OpenDE-builder"]),
    schedulers.ForceScheduler(
        name="OpenDE-force",
        builderNames=["OpenDE-builder"]),
    schedulers.ForceScheduler(
        name="OpenDE-publish",
        builderNames=["OpenDE-builder"])
]
