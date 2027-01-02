# Rust Rally

# Project where we build based off of release tags from the project
# (v1.0.0 etc.). The version comes from the MSP_RELEASE_VERSION line the build
# prints.
#
# Our macOS changes (Application Support/DeathRally) are applied by the build
# script from MSPBuildSystem/rustrally/msp-macos.patch. Universal cargo build,
# nothing from /usr/local. Needs Rust 1.95 or newer. The player supplies the
# game data (the free Windows release or Death Rally Classic from Steam).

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

_rustrally_release_re = re.compile(r'^v\d+\.\d+(\.\d+)?$')

rustrally_guard = VersionGuard(
    project_name="rustrally",
    tag_property="rustrally_latest_tag",
    tag_filter=lambda tag: bool(_rustrally_release_re.match(tag)),
    force_scheduler_names={"rustrally-force"},
    meta_url="https://www.macsourceports.com/meta.json",
    meta_stub="rustrally",
)

rustrally_publish_schedulers = {"rustrally-changes", "rustrally-publish"}

project_list = [
    util.Project(name="rustrally",description="Rust Rally source port project")
]

change_source_list = [
    changes.GitPoller(
        repourl='https://github.com/karjonas/rustrally.git',
        workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/buildbot/workdirs/rustrally"),
        project="rustrally",
        only_tags=True,
        pollInterval=3600  # Poll every hour
    )
]

rustrally_factory = util.BuildFactory()

rustrally_factory.addStep(steps.Git(
    repourl='https://github.com/karjonas/rustrally.git',
    mode='full',  # Equivalent to 'git fetch' + 'git reset --hard'
    method='clobber',  # Remove untracked files
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/rustrally"),
    name="Git Pull Latest Rust Rally Code",
    haltOnFailure=True
))

rustrally_factory.addStep(steps.SetPropertyFromCommand(
    command="git tag --list --sort=-v:refname | grep -E '^v[0-9]+[.][0-9]+([.][0-9]+)?$' | head -1",
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/rustrally"),
    property="rustrally_latest_tag",
    name="Fetch Latest Rust Rally Tag",
    haltOnFailure=True
))

rustrally_factory.addStep(steps.ShellCommand(
    command=["git", "checkout", util.Property('rustrally_latest_tag')],
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/rustrally"),
    name="Checkout Latest Tag",
    haltOnFailure=True,
    doStepIf=rustrally_guard.should_build
))

rustrally_factory.addStep(steps.SetPropertyFromCommand(
    command=["/bin/bash", os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/rustrally/macsourceports_universal2.sh"), "notarize", util.Property('rustrally_latest_tag')],
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/rustrally"),
    name="Run Build Script",
    haltOnFailure=True,
    doStepIf=rustrally_guard.should_build,
    timeout=3600,
    extract_fn=make_release_extractor("rustrally_dmg_path", "rustrally_version"),
))

rustrally_factory.addStep(RequireProperty(
    "rustrally_dmg_path",
    name="Verify Build Produced a DMG",
    doStepIf=rustrally_guard.should_build,
    haltOnFailure=True,
))

rustrally_factory.addStep(RequireProperty(
    "rustrally_version",
    name="Verify Build Reported a Version",
    doStepIf=rustrally_guard.should_build,
    haltOnFailure=True,
))

rustrally_factory.addStep(steps.ShellCommand(
    command=[
        "python3",
        os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/common/publish_release.py"),
        "--project", "rustrally",
        "--tag", util.Interpolate("rustrally_%(prop:rustrally_version)s"),
        "--version", util.Property('rustrally_version'),
        "--dmg", util.Property('rustrally_dmg_path')
    ],
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/rustrally"),
    name="Publish Release",
    haltOnFailure=True,
    doStepIf=and_steps(
        lambda step: scheduler_in(step, rustrally_publish_schedulers),
        rustrally_guard.should_build,
        lambda step: is_publish_machine(),
    )
))

rustrally_factory.addStep(RecordBuiltTag(rustrally_guard, doStepIf=rustrally_guard.should_build))

builder_configs = [
    util.BuilderConfig(name="rustrally-builder", workernames=["worker1"], factory=rustrally_factory, project="rustrally")
]

scheduler_list = [
    schedulers.SingleBranchScheduler(
        name="rustrally-changes",
        change_filter=util.ChangeFilter(project='rustrally'),
        treeStableTimer=60,
        builderNames=["rustrally-builder"]),
    schedulers.ForceScheduler(
        name="rustrally-force",
        builderNames=["rustrally-builder"]),
    schedulers.ForceScheduler(
        name="rustrally-publish",
        builderNames=["rustrally-builder"])
]
