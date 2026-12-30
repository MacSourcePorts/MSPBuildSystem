# Open Death Rally

# Project where we build based off of release tags from the project
# (v1.0.0 etc.). The version comes from the MSP_RELEASE_VERSION line the build
# prints.
#
# Our macOS changes (Application Support/DeathRally) are applied by the build
# script from MSPBuildSystem/open-death-rally/msp-macos.patch. Universal CMake
# build with /usr/local's SDL2 and SDL2_mixer bundled. The player supplies the
# game data (Death Rally Classic is free on Steam).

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

_opendeathrally_release_re = re.compile(r'^v\d+\.\d+(\.\d+)?$')

opendeathrally_guard = VersionGuard(
    project_name="opendeathrally",
    tag_property="opendeathrally_latest_tag",
    tag_filter=lambda tag: bool(_opendeathrally_release_re.match(tag)),
    force_scheduler_names={"opendeathrally-force"},
    meta_url="https://www.macsourceports.com/meta.json",
    meta_stub="opendeathrally",
)

# The project has no license yet, so new tags are built but only published by
# opendeathrally-publish. Once the author has agreed, add "opendeathrally-changes".
opendeathrally_publish_schedulers = {"opendeathrally-publish"}

project_list = [
    util.Project(name="opendeathrally",description="Open Death Rally source port project")
]

change_source_list = [
    changes.GitPoller(
        repourl='https://github.com/sergiou87/open-death-rally.git',
        workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/buildbot/workdirs/opendeathrally"),
        project="opendeathrally",
        only_tags=True,
        pollInterval=3600  # Poll every hour
    )
]

opendeathrally_factory = util.BuildFactory()

opendeathrally_factory.addStep(steps.Git(
    repourl='https://github.com/sergiou87/open-death-rally.git',
    mode='full',  # Equivalent to 'git fetch' + 'git reset --hard'
    method='clobber',  # Remove untracked files
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/open-death-rally"),
    name="Git Pull Latest Open Death Rally Code",
    haltOnFailure=True
))

opendeathrally_factory.addStep(steps.SetPropertyFromCommand(
    command="git tag --list --sort=-v:refname | grep -E '^v[0-9]+[.][0-9]+([.][0-9]+)?$' | head -1",
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/open-death-rally"),
    property="opendeathrally_latest_tag",
    name="Fetch Latest Open Death Rally Tag",
    haltOnFailure=True
))

opendeathrally_factory.addStep(steps.ShellCommand(
    command=["git", "checkout", util.Property('opendeathrally_latest_tag')],
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/open-death-rally"),
    name="Checkout Latest Tag",
    haltOnFailure=True,
    doStepIf=opendeathrally_guard.should_build
))

opendeathrally_factory.addStep(steps.SetPropertyFromCommand(
    command=["/bin/bash", os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/open-death-rally/macsourceports_universal2.sh"), "notarize", util.Property('opendeathrally_latest_tag')],
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/open-death-rally"),
    name="Run Build Script",
    haltOnFailure=True,
    doStepIf=opendeathrally_guard.should_build,
    timeout=3600,
    extract_fn=make_release_extractor("opendeathrally_dmg_path", "opendeathrally_version"),
))

opendeathrally_factory.addStep(RequireProperty(
    "opendeathrally_dmg_path",
    name="Verify Build Produced a DMG",
    doStepIf=opendeathrally_guard.should_build,
    haltOnFailure=True,
))

opendeathrally_factory.addStep(RequireProperty(
    "opendeathrally_version",
    name="Verify Build Reported a Version",
    doStepIf=opendeathrally_guard.should_build,
    haltOnFailure=True,
))

opendeathrally_factory.addStep(steps.ShellCommand(
    command=[
        "python3",
        os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/common/publish_release.py"),
        "--project", "open-death-rally",
        "--tag", util.Interpolate("opendeathrally_%(prop:opendeathrally_version)s"),
        "--version", util.Property('opendeathrally_version'),
        "--dmg", util.Property('opendeathrally_dmg_path')
    ],
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/open-death-rally"),
    name="Publish Release",
    haltOnFailure=True,
    doStepIf=and_steps(
        lambda step: scheduler_in(step, opendeathrally_publish_schedulers),
        opendeathrally_guard.should_build,
        lambda step: is_publish_machine(),
    )
))

opendeathrally_factory.addStep(RecordBuiltTag(opendeathrally_guard, doStepIf=opendeathrally_guard.should_build))

builder_configs = [
    util.BuilderConfig(name="opendeathrally-builder", workernames=["worker1"], factory=opendeathrally_factory, project="opendeathrally")
]

scheduler_list = [
    schedulers.SingleBranchScheduler(
        name="opendeathrally-changes",
        change_filter=util.ChangeFilter(project='opendeathrally'),
        treeStableTimer=60,
        builderNames=["opendeathrally-builder"]),
    schedulers.ForceScheduler(
        name="opendeathrally-force",
        builderNames=["opendeathrally-builder"]),
    schedulers.ForceScheduler(
        name="opendeathrally-publish",
        builderNames=["opendeathrally-builder"])
]
