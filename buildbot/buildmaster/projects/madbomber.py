# Mad Bomber

# Project where we build based off of release tags from the author's repo
# (madbomber-0_2_5 etc.). The version (0.2.5) comes from the
# MSP_RELEASE_VERSION line the build prints.
#
# Upstream code as-is: the build script links common/msp_bundle_chdir.c in so
# the game finds its data in the bundle. The build is for SDL 1.2; the script
# needs updating when upstream tags 0.3.0 (SDL3).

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

_madbomber_release_re = re.compile(r'^madbomber-\d+_\d+_\d+$')

madbomber_guard = VersionGuard(
    project_name="madbomber",
    tag_property="madbomber_latest_tag",
    tag_filter=lambda tag: bool(_madbomber_release_re.match(tag)),
    force_scheduler_names={"madbomber-force"},
    meta_url="https://www.macsourceports.com/meta.json",
    meta_stub="madbomber",
)

madbomber_publish_schedulers = {"madbomber-changes", "madbomber-publish"}

project_list = [
    util.Project(name="madbomber",description="Mad Bomber source port project")
]

change_source_list = [
    changes.GitPoller(
        repourl='https://github.com/billkendrick/madbomber.git',
        workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/buildbot/workdirs/madbomber"),
        project="madbomber",
        only_tags=True,
        pollInterval=3600  # Poll every hour
    )
]

madbomber_factory = util.BuildFactory()

madbomber_factory.addStep(steps.Git(
    repourl='https://github.com/billkendrick/madbomber.git',
    mode='full',  # Equivalent to 'git fetch' + 'git reset --hard'
    method='clobber',  # Remove untracked files
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/madbomber"),
    name="Git Pull Latest madbomber Code",
    haltOnFailure=True
))

madbomber_factory.addStep(steps.SetPropertyFromCommand(
    command="git tag --list --sort=-v:refname | grep -E '^madbomber-[0-9]+_[0-9]+_[0-9]+$' | head -1",
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/madbomber"),
    property="madbomber_latest_tag",
    name="Fetch Latest madbomber Tag",
    haltOnFailure=True
))

madbomber_factory.addStep(steps.ShellCommand(
    command=["git", "checkout", util.Property('madbomber_latest_tag')],
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/madbomber"),
    name="Checkout Latest Tag",
    haltOnFailure=True,
    doStepIf=madbomber_guard.should_build
))

madbomber_factory.addStep(steps.SetPropertyFromCommand(
    command=["/bin/bash", os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/madbomber/macsourceports_universal2.sh"), "notarize", util.Property('madbomber_latest_tag')],
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/madbomber"),
    name="Run Build Script",
    haltOnFailure=True,
    doStepIf=madbomber_guard.should_build,
    timeout=3600,
    extract_fn=make_release_extractor("madbomber_dmg_path", "madbomber_version"),
))

madbomber_factory.addStep(RequireProperty(
    "madbomber_dmg_path",
    name="Verify Build Produced a DMG",
    doStepIf=madbomber_guard.should_build,
    haltOnFailure=True,
))

madbomber_factory.addStep(RequireProperty(
    "madbomber_version",
    name="Verify Build Reported a Version",
    doStepIf=madbomber_guard.should_build,
    haltOnFailure=True,
))

madbomber_factory.addStep(steps.ShellCommand(
    command=[
        "python3",
        os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/common/publish_release.py"),
        "--project", "madbomber",
        "--tag", util.Interpolate("madbomber_%(prop:madbomber_version)s"),
        "--version", util.Property('madbomber_version'),
        "--dmg", util.Property('madbomber_dmg_path')
    ],
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/madbomber"),
    name="Publish Release",
    haltOnFailure=True,
    doStepIf=and_steps(
        lambda step: scheduler_in(step, madbomber_publish_schedulers),
        madbomber_guard.should_build,
        lambda step: is_publish_machine(),
    )
))

madbomber_factory.addStep(RecordBuiltTag(madbomber_guard, doStepIf=madbomber_guard.should_build))

builder_configs = [
    util.BuilderConfig(name="madbomber-builder", workernames=["worker1"], factory=madbomber_factory, project="madbomber")
]

scheduler_list = [
    schedulers.SingleBranchScheduler(
        name="madbomber-changes",
        change_filter=util.ChangeFilter(project='madbomber'),
        treeStableTimer=60,
        builderNames=["madbomber-builder"]),
    schedulers.ForceScheduler(
        name="madbomber-force",
        builderNames=["madbomber-builder"]),
    schedulers.ForceScheduler(
        name="madbomber-publish",
        builderNames=["madbomber-builder"])
]
