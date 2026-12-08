# AMCDuke32 (The AMC Squad)

# Project where we build based off of release tags from the project
# (5.1.0 etc., no "v"; our version comes from the MSP_RELEASE_VERSION line
# the build prints). Pre-release tags (5.0.0-pre) are skipped.
#
# AMCDuke32 is the EDuke32 fork that runs The AMC Squad, a free standalone
# Build engine game. The engine's tags don't follow the game's releases
# (engine 5.1.0 runs AMC Squad 5.2.2). Our macOS change (game data, settings
# and saves in Application Support/AMCSquad, an alert if the data is missing)
# is applied by the build script from MSPBuildSystem/amcduke32/msp-macos.patch.
# SDL2, libvpx and libFLAC come from /usr/local. The game data (~2.3 GB,
# from itch.io/IndieDB) isn't included.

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

_AMCDuke32_release_re = re.compile(r'^\d+(\.\d+)+$')

AMCDuke32_guard = VersionGuard(
    project_name="AMCDuke32",
    tag_property="AMCDuke32_latest_tag",
    tag_filter=lambda tag: bool(_AMCDuke32_release_re.match(tag)),
    force_scheduler_names={"AMCDuke32-force"},
    meta_url="https://www.macsourceports.com/meta.json",
    meta_stub="amcduke32",
)

AMCDuke32_publish_schedulers = {"AMCDuke32-changes", "AMCDuke32-publish"}

project_list = [
    util.Project(name="AMCDuke32", description="AMCDuke32 (The AMC Squad) source port project")
]

change_source_list = [
    changes.GitPoller(
        repourl='https://github.com/dibollinger/amcduke32',
        workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/buildbot/workdirs/AMCDuke32"),
        project="AMCDuke32",
        only_tags=True,
        pollInterval=3600  # Poll every hour
    )
]

AMCDuke32_factory = util.BuildFactory()

AMCDuke32_factory.addStep(steps.Git(
    repourl='https://github.com/dibollinger/amcduke32',
    mode='full',  # Equivalent to 'git fetch' + 'git reset --hard'
    method='clobber',  # Remove untracked files
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/amcduke32"),
    name="Git Pull Latest AMCDuke32 Code",
    haltOnFailure=True
))

AMCDuke32_factory.addStep(steps.SetPropertyFromCommand(
    command="git tag --sort=-v:refname | grep -E '^[0-9]+([.][0-9]+)+$' | head -1",
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/amcduke32"),
    property="AMCDuke32_latest_tag",
    name="Fetch Latest AMCDuke32 Tag",
    haltOnFailure=True
))

AMCDuke32_factory.addStep(steps.ShellCommand(
    command=["git", "checkout", util.Property('AMCDuke32_latest_tag')],
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/amcduke32"),
    name="Checkout Latest Tag",
    haltOnFailure=True,
    doStepIf=AMCDuke32_guard.should_build
))

AMCDuke32_factory.addStep(steps.SetPropertyFromCommand(
    command=["/bin/bash", os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/amcduke32/macsourceports_universal2.sh"), "notarize", util.Property('AMCDuke32_latest_tag')],
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/amcduke32"),
    name="Run Build Script",
    haltOnFailure=True,
    doStepIf=AMCDuke32_guard.should_build,
    timeout=3600,
    extract_fn=make_release_extractor("AMCDuke32_dmg_path", "AMCDuke32_version"),
))

AMCDuke32_factory.addStep(RequireProperty(
    "AMCDuke32_dmg_path",
    name="Verify Build Produced a DMG",
    doStepIf=AMCDuke32_guard.should_build,
    haltOnFailure=True,
))

AMCDuke32_factory.addStep(RequireProperty(
    "AMCDuke32_version",
    name="Verify Build Reported a Version",
    doStepIf=AMCDuke32_guard.should_build,
    haltOnFailure=True,
))

AMCDuke32_factory.addStep(steps.ShellCommand(
    command=[
        "python3",
        os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/common/publish_release.py"),
        "--project", "AMCDuke32",
        "--tag", util.Interpolate("AMCDuke32_%(prop:AMCDuke32_version)s"),
        "--version", util.Property('AMCDuke32_version'),
        "--dmg", util.Property('AMCDuke32_dmg_path')
    ],
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/amcduke32"),
    name="Publish Release",
    haltOnFailure=True,
    doStepIf=and_steps(
        lambda step: scheduler_in(step, AMCDuke32_publish_schedulers),
        AMCDuke32_guard.should_build,
        lambda step: is_publish_machine(),
    )
))

AMCDuke32_factory.addStep(RecordBuiltTag(AMCDuke32_guard, doStepIf=AMCDuke32_guard.should_build))

builder_configs = [
    util.BuilderConfig(name="AMCDuke32-builder", workernames=["worker1"], factory=AMCDuke32_factory, project="AMCDuke32")
]

scheduler_list = [
    schedulers.SingleBranchScheduler(
        name="AMCDuke32-changes",
        change_filter=util.ChangeFilter(project='AMCDuke32'),
        treeStableTimer=60,
        builderNames=["AMCDuke32-builder"]),
    schedulers.ForceScheduler(
        name="AMCDuke32-force",
        builderNames=["AMCDuke32-builder"]),
    schedulers.ForceScheduler(
        name="AMCDuke32-publish",
        builderNames=["AMCDuke32-builder"])
]
