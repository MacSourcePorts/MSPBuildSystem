# World of Padman (ioquake3-based freeware shooter, PadWorld Entertainment)

# Project where we build based off of release tags from the project (v1.7.0
# etc.; the -beta tags are skipped). The version comes from the
# MSP_RELEASE_VERSION line the build prints.
#
# Our macOS changes (pk3 files read from Contents/Resources, universal build)
# are applied by the build script from
# MSPBuildSystem/worldofpadman/msp-macos.patch. Universal CMake build with
# /usr/local's SDL2 bundled. The game data is in the repo with git-lfs
# (~2 GB), but the build script uses the pk3s of the matching upstream
# release instead, downloaded once per version into MacSourcePorts/wop-extern:
# pure servers only accept those. So the checkouts skip the git-lfs content.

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

_worldofpadman_release_re = re.compile(r'^v\d+\.\d+\.\d+$')

worldofpadman_guard = VersionGuard(
    project_name="worldofpadman",
    tag_property="worldofpadman_latest_tag",
    tag_filter=lambda tag: bool(_worldofpadman_release_re.match(tag)),
    force_scheduler_names={"worldofpadman-force"},
    meta_url="https://www.macsourceports.com/meta.json",
    meta_stub="worldofpadman",
)

worldofpadman_publish_schedulers = {"worldofpadman-changes", "worldofpadman-publish"}

project_list = [
    util.Project(name="worldofpadman",description="World of Padman source port project")
]

change_source_list = [
    changes.GitPoller(
        repourl='https://github.com/PadWorld-Entertainment/worldofpadman.git',
        workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/buildbot/workdirs/worldofpadman"),
        project="worldofpadman",
        only_tags=True,
        pollInterval=3600  # Poll every hour
    )
]

worldofpadman_factory = util.BuildFactory()

worldofpadman_factory.addStep(steps.Git(
    repourl='https://github.com/PadWorld-Entertainment/worldofpadman.git',
    mode='full',  # Equivalent to 'git fetch' + 'git reset --hard'
    method='clobber',  # Remove untracked files
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/worldofpadman"),
    env={"GIT_LFS_SKIP_SMUDGE": "1"},
    name="Git Pull Latest worldofpadman Code",
    haltOnFailure=True
))

worldofpadman_factory.addStep(steps.SetPropertyFromCommand(
    command="git tag --list --sort=-v:refname | grep -E '^v[0-9]+[.][0-9]+[.][0-9]+$' | head -1",
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/worldofpadman"),
    property="worldofpadman_latest_tag",
    name="Fetch Latest worldofpadman Tag",
    haltOnFailure=True
))

worldofpadman_factory.addStep(steps.ShellCommand(
    command=["git", "checkout", util.Property('worldofpadman_latest_tag')],
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/worldofpadman"),
    env={"GIT_LFS_SKIP_SMUDGE": "1"},
    name="Checkout Latest Tag",
    haltOnFailure=True,
    doStepIf=worldofpadman_guard.should_build
))

worldofpadman_factory.addStep(steps.SetPropertyFromCommand(
    command=["/bin/bash", os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/worldofpadman/macsourceports_universal2.sh"), "notarize", util.Property('worldofpadman_latest_tag')],
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/worldofpadman"),
    name="Run Build Script",
    haltOnFailure=True,
    doStepIf=worldofpadman_guard.should_build,
    timeout=3600,
    extract_fn=make_release_extractor("worldofpadman_dmg_path", "worldofpadman_version"),
))

worldofpadman_factory.addStep(RequireProperty(
    "worldofpadman_dmg_path",
    name="Verify Build Produced a DMG",
    doStepIf=worldofpadman_guard.should_build,
    haltOnFailure=True,
))

worldofpadman_factory.addStep(RequireProperty(
    "worldofpadman_version",
    name="Verify Build Reported a Version",
    doStepIf=worldofpadman_guard.should_build,
    haltOnFailure=True,
))

worldofpadman_factory.addStep(steps.ShellCommand(
    command=[
        "python3",
        os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/common/publish_release.py"),
        "--project", "worldofpadman",
        "--tag", util.Interpolate("worldofpadman_%(prop:worldofpadman_version)s"),
        "--version", util.Property('worldofpadman_version'),
        "--dmg", util.Property('worldofpadman_dmg_path')
    ],
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/worldofpadman"),
    name="Publish Release",
    haltOnFailure=True,
    doStepIf=and_steps(
        lambda step: scheduler_in(step, worldofpadman_publish_schedulers),
        worldofpadman_guard.should_build,
        lambda step: is_publish_machine(),
    )
))

worldofpadman_factory.addStep(RecordBuiltTag(worldofpadman_guard, doStepIf=worldofpadman_guard.should_build))

builder_configs = [
    util.BuilderConfig(name="worldofpadman-builder", workernames=["worker1"], factory=worldofpadman_factory, project="worldofpadman")
]

scheduler_list = [
    schedulers.SingleBranchScheduler(
        name="worldofpadman-changes",
        change_filter=util.ChangeFilter(project='worldofpadman'),
        treeStableTimer=60,
        builderNames=["worldofpadman-builder"]),
    schedulers.ForceScheduler(
        name="worldofpadman-force",
        builderNames=["worldofpadman-builder"]),
    schedulers.ForceScheduler(
        name="worldofpadman-publish",
        builderNames=["worldofpadman-builder"])
]
