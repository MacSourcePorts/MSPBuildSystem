# xu4 (Ultima IV)

# Project where we build based off of release tags from the project
# (v1.4.3 etc.). The version comes from the MSP_RELEASE_VERSION line the build
# prints.
#
# Our macOS changes (Application Support/xu4, missing data alert, CoreAudio
# for the Faun audio library) are applied by the build script from
# MSPBuildSystem/xu4/msp-macos.patch. The script checks out the Faun submodule
# and builds GLFW and Boron itself; vorbis and png come from /usr/local. The
# player supplies the Ultima IV data.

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

_xu4_release_re = re.compile(r'^v\d+\.\d+(\.\d+)?$')

xu4_guard = VersionGuard(
    project_name="xu4",
    tag_property="xu4_latest_tag",
    tag_filter=lambda tag: bool(_xu4_release_re.match(tag)),
    force_scheduler_names={"xu4-force"},
    meta_url="https://www.macsourceports.com/meta.json",
    meta_stub="xu4",
)

xu4_publish_schedulers = {"xu4-changes", "xu4-publish"}

project_list = [
    util.Project(name="xu4",description="xu4 (Ultima IV) source port project")
]

change_source_list = [
    changes.GitPoller(
        repourl='https://github.com/xu4-engine/u4.git',
        workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/buildbot/workdirs/xu4"),
        project="xu4",
        only_tags=True,
        pollInterval=3600  # Poll every hour
    )
]

xu4_factory = util.BuildFactory()

xu4_factory.addStep(steps.Git(
    repourl='https://github.com/xu4-engine/u4.git',
    mode='full',  # Equivalent to 'git fetch' + 'git reset --hard'
    method='clobber',  # Remove untracked files
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/xu4"),
    name="Git Pull Latest xu4 Code",
    haltOnFailure=True
))

xu4_factory.addStep(steps.SetPropertyFromCommand(
    command="git tag --list --sort=-v:refname | grep -E '^v[0-9]+[.][0-9]+([.][0-9]+)?$' | head -1",
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/xu4"),
    property="xu4_latest_tag",
    name="Fetch Latest xu4 Tag",
    haltOnFailure=True
))

xu4_factory.addStep(steps.ShellCommand(
    command=["git", "checkout", util.Property('xu4_latest_tag')],
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/xu4"),
    name="Checkout Latest Tag",
    haltOnFailure=True,
    doStepIf=xu4_guard.should_build
))

xu4_factory.addStep(steps.SetPropertyFromCommand(
    command=["/bin/bash", os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/xu4/macsourceports_universal2.sh"), "notarize", util.Property('xu4_latest_tag')],
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/xu4"),
    name="Run Build Script",
    haltOnFailure=True,
    doStepIf=xu4_guard.should_build,
    timeout=3600,
    extract_fn=make_release_extractor("xu4_dmg_path", "xu4_version"),
))

xu4_factory.addStep(RequireProperty(
    "xu4_dmg_path",
    name="Verify Build Produced a DMG",
    doStepIf=xu4_guard.should_build,
    haltOnFailure=True,
))

xu4_factory.addStep(RequireProperty(
    "xu4_version",
    name="Verify Build Reported a Version",
    doStepIf=xu4_guard.should_build,
    haltOnFailure=True,
))

xu4_factory.addStep(steps.ShellCommand(
    command=[
        "python3",
        os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/common/publish_release.py"),
        "--project", "xu4",
        "--tag", util.Interpolate("xu4_%(prop:xu4_version)s"),
        "--version", util.Property('xu4_version'),
        "--dmg", util.Property('xu4_dmg_path')
    ],
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/xu4"),
    name="Publish Release",
    haltOnFailure=True,
    doStepIf=and_steps(
        lambda step: scheduler_in(step, xu4_publish_schedulers),
        xu4_guard.should_build,
        lambda step: is_publish_machine(),
    )
))

xu4_factory.addStep(RecordBuiltTag(xu4_guard, doStepIf=xu4_guard.should_build))

builder_configs = [
    util.BuilderConfig(name="xu4-builder", workernames=["worker1"], factory=xu4_factory, project="xu4")
]

scheduler_list = [
    schedulers.SingleBranchScheduler(
        name="xu4-changes",
        change_filter=util.ChangeFilter(project='xu4'),
        treeStableTimer=60,
        builderNames=["xu4-builder"]),
    schedulers.ForceScheduler(
        name="xu4-force",
        builderNames=["xu4-builder"]),
    schedulers.ForceScheduler(
        name="xu4-publish",
        builderNames=["xu4-builder"])
]
