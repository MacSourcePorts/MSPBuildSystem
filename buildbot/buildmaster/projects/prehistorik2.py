# Prehistorik 2 Reboot

# Project where we build based off of release tags from the project
# (v0.4.1 etc.). The version comes from the MSP_RELEASE_VERSION line the build
# prints.
#
# Our macOS changes (Application Support/Prehistorik2, missing data alert, fixes)
# are applied by the build script from MSPBuildSystem/prehistorik2/msp-macos.patch.
# Universal clang build with /usr/local's SDL2 and libmodplug bundled. The
# player supplies the game data.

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

_prehistorik2_release_re = re.compile(r'^v\d+\.\d+(\.\d+)?$')

prehistorik2_guard = VersionGuard(
    project_name="prehistorik2",
    tag_property="prehistorik2_latest_tag",
    tag_filter=lambda tag: bool(_prehistorik2_release_re.match(tag)),
    force_scheduler_names={"prehistorik2-force"},
    meta_url="https://www.macsourceports.com/meta.json",
    meta_stub="prehistorik2",
)

prehistorik2_publish_schedulers = {"prehistorik2-changes", "prehistorik2-publish"}

project_list = [
    util.Project(name="prehistorik2",description="Prehistorik 2 Reboot source port project")
]

change_source_list = [
    changes.GitPoller(
        repourl='https://github.com/ZoliQua/Prehistorik-2-Reboot.git',
        workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/buildbot/workdirs/prehistorik2"),
        project="prehistorik2",
        only_tags=True,
        pollInterval=3600  # Poll every hour
    )
]

prehistorik2_factory = util.BuildFactory()

prehistorik2_factory.addStep(steps.Git(
    repourl='https://github.com/ZoliQua/Prehistorik-2-Reboot.git',
    mode='full',  # Equivalent to 'git fetch' + 'git reset --hard'
    method='clobber',  # Remove untracked files
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/Prehistorik-2-Reboot"),
    name="Git Pull Latest Prehistorik 2 Reboot Code",
    haltOnFailure=True
))

prehistorik2_factory.addStep(steps.SetPropertyFromCommand(
    command="git tag --list --sort=-v:refname | grep -E '^v[0-9]+[.][0-9]+([.][0-9]+)?$' | head -1",
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/Prehistorik-2-Reboot"),
    property="prehistorik2_latest_tag",
    name="Fetch Latest Prehistorik 2 Reboot Tag",
    haltOnFailure=True
))

prehistorik2_factory.addStep(steps.ShellCommand(
    command=["git", "checkout", util.Property('prehistorik2_latest_tag')],
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/Prehistorik-2-Reboot"),
    name="Checkout Latest Tag",
    haltOnFailure=True,
    doStepIf=prehistorik2_guard.should_build
))

prehistorik2_factory.addStep(steps.SetPropertyFromCommand(
    command=["/bin/bash", os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/prehistorik2/macsourceports_universal2.sh"), "notarize", util.Property('prehistorik2_latest_tag')],
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/prehistorik2"),
    name="Run Build Script",
    haltOnFailure=True,
    doStepIf=prehistorik2_guard.should_build,
    timeout=3600,
    extract_fn=make_release_extractor("prehistorik2_dmg_path", "prehistorik2_version"),
))

prehistorik2_factory.addStep(RequireProperty(
    "prehistorik2_dmg_path",
    name="Verify Build Produced a DMG",
    doStepIf=prehistorik2_guard.should_build,
    haltOnFailure=True,
))

prehistorik2_factory.addStep(RequireProperty(
    "prehistorik2_version",
    name="Verify Build Reported a Version",
    doStepIf=prehistorik2_guard.should_build,
    haltOnFailure=True,
))

prehistorik2_factory.addStep(steps.ShellCommand(
    command=[
        "python3",
        os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/common/publish_release.py"),
        "--project", "prehistorik2",
        "--tag", util.Interpolate("prehistorik2_%(prop:prehistorik2_version)s"),
        "--version", util.Property('prehistorik2_version'),
        "--dmg", util.Property('prehistorik2_dmg_path')
    ],
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/Prehistorik-2-Reboot"),
    name="Publish Release",
    haltOnFailure=True,
    doStepIf=and_steps(
        lambda step: scheduler_in(step, prehistorik2_publish_schedulers),
        prehistorik2_guard.should_build,
        lambda step: is_publish_machine(),
    )
))

prehistorik2_factory.addStep(RecordBuiltTag(prehistorik2_guard, doStepIf=prehistorik2_guard.should_build))

builder_configs = [
    util.BuilderConfig(name="prehistorik2-builder", workernames=["worker1"], factory=prehistorik2_factory, project="prehistorik2")
]

scheduler_list = [
    schedulers.SingleBranchScheduler(
        name="prehistorik2-changes",
        change_filter=util.ChangeFilter(project='prehistorik2'),
        treeStableTimer=60,
        builderNames=["prehistorik2-builder"]),
    schedulers.ForceScheduler(
        name="prehistorik2-force",
        builderNames=["prehistorik2-builder"]),
    schedulers.ForceScheduler(
        name="prehistorik2-publish",
        builderNames=["prehistorik2-builder"])
]
