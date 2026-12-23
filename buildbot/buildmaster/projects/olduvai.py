# Olduvai (Prehistorik)

# Project where we build based off of release tags from the project
# (v0.9.12 etc.). The version comes from the MSP_RELEASE_VERSION line the build
# prints.
#
# Built from unmodified source: the project's LEGAL.md only lets unmodified
# builds that point back to it keep the Olduvai name and logo. Universal CMake
# build with /usr/local's SDL2 bundled. The player supplies the game data.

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

_olduvai_release_re = re.compile(r'^v\d+\.\d+(\.\d+)?$')

olduvai_guard = VersionGuard(
    project_name="olduvai",
    tag_property="olduvai_latest_tag",
    tag_filter=lambda tag: bool(_olduvai_release_re.match(tag)),
    force_scheduler_names={"olduvai-force"},
    meta_url="https://www.macsourceports.com/meta.json",
    meta_stub="olduvai",
)

olduvai_publish_schedulers = {"olduvai-changes", "olduvai-publish"}

project_list = [
    util.Project(name="olduvai",description="Olduvai source port project")
]

change_source_list = [
    changes.GitPoller(
        repourl='https://github.com/ksokolowski/olduvai.git',
        workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/buildbot/workdirs/olduvai"),
        project="olduvai",
        only_tags=True,
        pollInterval=3600  # Poll every hour
    )
]

olduvai_factory = util.BuildFactory()

olduvai_factory.addStep(steps.Git(
    repourl='https://github.com/ksokolowski/olduvai.git',
    mode='full',  # Equivalent to 'git fetch' + 'git reset --hard'
    method='clobber',  # Remove untracked files
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/olduvai"),
    name="Git Pull Latest Olduvai Code",
    haltOnFailure=True
))

olduvai_factory.addStep(steps.SetPropertyFromCommand(
    command="git tag --list --sort=-v:refname | grep -E '^v[0-9]+[.][0-9]+([.][0-9]+)?$' | head -1",
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/olduvai"),
    property="olduvai_latest_tag",
    name="Fetch Latest Olduvai Tag",
    haltOnFailure=True
))

olduvai_factory.addStep(steps.ShellCommand(
    command=["git", "checkout", util.Property('olduvai_latest_tag')],
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/olduvai"),
    name="Checkout Latest Tag",
    haltOnFailure=True,
    doStepIf=olduvai_guard.should_build
))

olduvai_factory.addStep(steps.SetPropertyFromCommand(
    command=["/bin/bash", os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/olduvai/macsourceports_universal2.sh"), "notarize", util.Property('olduvai_latest_tag')],
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/olduvai"),
    name="Run Build Script",
    haltOnFailure=True,
    doStepIf=olduvai_guard.should_build,
    timeout=3600,
    extract_fn=make_release_extractor("olduvai_dmg_path", "olduvai_version"),
))

olduvai_factory.addStep(RequireProperty(
    "olduvai_dmg_path",
    name="Verify Build Produced a DMG",
    doStepIf=olduvai_guard.should_build,
    haltOnFailure=True,
))

olduvai_factory.addStep(RequireProperty(
    "olduvai_version",
    name="Verify Build Reported a Version",
    doStepIf=olduvai_guard.should_build,
    haltOnFailure=True,
))

olduvai_factory.addStep(steps.ShellCommand(
    command=[
        "python3",
        os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/common/publish_release.py"),
        "--project", "olduvai",
        "--tag", util.Interpolate("olduvai_%(prop:olduvai_version)s"),
        "--version", util.Property('olduvai_version'),
        "--dmg", util.Property('olduvai_dmg_path')
    ],
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/olduvai"),
    name="Publish Release",
    haltOnFailure=True,
    doStepIf=and_steps(
        lambda step: scheduler_in(step, olduvai_publish_schedulers),
        olduvai_guard.should_build,
        lambda step: is_publish_machine(),
    )
))

olduvai_factory.addStep(RecordBuiltTag(olduvai_guard, doStepIf=olduvai_guard.should_build))

builder_configs = [
    util.BuilderConfig(name="olduvai-builder", workernames=["worker1"], factory=olduvai_factory, project="olduvai")
]

scheduler_list = [
    schedulers.SingleBranchScheduler(
        name="olduvai-changes",
        change_filter=util.ChangeFilter(project='olduvai'),
        treeStableTimer=60,
        builderNames=["olduvai-builder"]),
    schedulers.ForceScheduler(
        name="olduvai-force",
        builderNames=["olduvai-builder"]),
    schedulers.ForceScheduler(
        name="olduvai-publish",
        builderNames=["olduvai-builder"])
]
