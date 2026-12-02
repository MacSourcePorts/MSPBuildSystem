# GeneralsX (Command & Conquer: Generals and Zero Hour, EA/Westwood 2003)

# Project where we build based off of release tags from the project
# (1.0.9 etc.; X.Y.Z tags - the older GeneralsX-Beta-N tags are skipped).
# The version comes from the MSP_RELEASE_VERSION line the build prints.
#
# One build makes two apps and DMGs, GeneralsX (Generals) and GeneralsXZH
# (Zero Hour). Our macOS changes (the app sets up its own environment
# instead of upstream's run.sh; game data in Application Support/Generals and
# Application Support/GeneralsZeroHour) are applied by the build script from
# MSPBuildSystem/GeneralsX/msp-macos.patch. Universal CMake build against
# /usr/local's libraries, with DXVK's x86_64 half cross-built with meson.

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
from projects.latest_code import make_release_extractor, dmg_args

_generalsx_release_re = re.compile(r'^\d+\.\d+\.\d+$')

generalsx_guard = VersionGuard(
    project_name="GeneralsX",
    tag_property="generalsx_latest_tag",
    tag_filter=lambda tag: bool(_generalsx_release_re.match(tag)),
    force_scheduler_names={"GeneralsX-force"},
    meta_url="https://www.macsourceports.com/meta.json",
    meta_stub="generalsxzh",
)

generalsx_publish_schedulers = {"GeneralsX-changes", "GeneralsX-publish"}

project_list = [
    util.Project(name="GeneralsX",description="GeneralsX (Command & Conquer: Generals and Zero Hour) source port project")
]

change_source_list = [
    changes.GitPoller(
        repourl='https://github.com/fbraz3/GeneralsX.git',
        workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/buildbot/workdirs/GeneralsX"),
        project="GeneralsX",
        only_tags=True,
        pollInterval=3600  # Poll every hour
    )
]

generalsx_factory = util.BuildFactory()

generalsx_factory.addStep(steps.Git(
    repourl='https://github.com/fbraz3/GeneralsX.git',
    mode='full',  # Equivalent to 'git fetch' + 'git reset --hard'
    method='clobber',  # Remove untracked files
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/GeneralsX"),
    name="Git Pull Latest GeneralsX Code",
    haltOnFailure=True
))

generalsx_factory.addStep(steps.SetPropertyFromCommand(
    command="git tag --list --sort=-v:refname | grep -E '^[0-9]+[.][0-9]+[.][0-9]+$' | head -1",
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/GeneralsX"),
    property="generalsx_latest_tag",
    name="Fetch Latest GeneralsX Tag",
    haltOnFailure=True
))

generalsx_factory.addStep(steps.ShellCommand(
    command=["git", "checkout", util.Property('generalsx_latest_tag')],
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/GeneralsX"),
    name="Checkout Latest Tag",
    haltOnFailure=True,
    doStepIf=generalsx_guard.should_build
))

generalsx_factory.addStep(steps.SetPropertyFromCommand(
    command=["/bin/bash", os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/GeneralsX/macsourceports_universal2.sh"), "notarize", util.Property('generalsx_latest_tag')],
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/GeneralsX"),
    name="Run Build Script",
    haltOnFailure=True,
    doStepIf=generalsx_guard.should_build,
    timeout=3600,
    extract_fn=make_release_extractor("generalsx_dmg_paths", "generalsx_version", dmg_count=2),
))

generalsx_factory.addStep(RequireProperty(
    "generalsx_dmg_paths",
    name="Verify Build Produced Both DMGs",
    doStepIf=generalsx_guard.should_build,
    haltOnFailure=True,
))

generalsx_factory.addStep(RequireProperty(
    "generalsx_version",
    name="Verify Build Reported a Version",
    doStepIf=generalsx_guard.should_build,
    haltOnFailure=True,
))

generalsx_factory.addStep(steps.ShellCommand(
    command=[
        "python3",
        os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/common/publish_release.py"),
        "--project", "GeneralsX",
        "--tag", util.Interpolate("GeneralsX_%(prop:generalsx_version)s"),
        "--version", util.Property('generalsx_version'),
        dmg_args("generalsx_dmg_paths"),
    ],
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/GeneralsX"),
    name="Publish Release",
    haltOnFailure=True,
    doStepIf=and_steps(
        lambda step: scheduler_in(step, generalsx_publish_schedulers),
        generalsx_guard.should_build,
        lambda step: is_publish_machine(),
    )
))

generalsx_factory.addStep(RecordBuiltTag(generalsx_guard, doStepIf=generalsx_guard.should_build))

builder_configs = [
    util.BuilderConfig(name="GeneralsX-builder", workernames=["worker1"], factory=generalsx_factory, project="GeneralsX")
]

scheduler_list = [
    schedulers.SingleBranchScheduler(
        name="GeneralsX-changes",
        change_filter=util.ChangeFilter(project='GeneralsX'),
        treeStableTimer=60,
        builderNames=["GeneralsX-builder"]),
    schedulers.ForceScheduler(
        name="GeneralsX-force",
        builderNames=["GeneralsX-builder"]),
    schedulers.ForceScheduler(
        name="GeneralsX-publish",
        builderNames=["GeneralsX-builder"])
]
