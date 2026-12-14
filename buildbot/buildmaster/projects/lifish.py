# BOOM Remake (silverweed/lifish, boom branch) -- remake of BOOM
# (Factor Software, 1993)

# Project where we build based off of release tags from the project
# (1.9.0 etc.; the older BOOM_1.x tags are skipped). The version comes from
# the MSP_RELEASE_VERSION line the build prints.
#
# Upstream code as-is (it already reads assets from Contents/Resources and
# saves to Application Support/BOOM Remake). Universal CMake build with
# /usr/local's SFML 2.6 bundled; the game's assets are in the repo and
# bundled.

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

_lifish_release_re = re.compile(r'^\d+\.\d+\.\d+$')

lifish_guard = VersionGuard(
    project_name="lifish",
    tag_property="lifish_latest_tag",
    tag_filter=lambda tag: bool(_lifish_release_re.match(tag)),
    force_scheduler_names={"lifish-force"},
    meta_url="https://www.macsourceports.com/meta.json",
    meta_stub="boomremake",
)

lifish_publish_schedulers = {"lifish-changes", "lifish-publish"}

project_list = [
    util.Project(name="lifish",description="BOOM Remake source port project")
]

change_source_list = [
    changes.GitPoller(
        repourl='https://github.com/silverweed/lifish.git',
        workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/buildbot/workdirs/lifish"),
        project="lifish",
        only_tags=True,
        pollInterval=3600  # Poll every hour
    )
]

lifish_factory = util.BuildFactory()

lifish_factory.addStep(steps.Git(
    repourl='https://github.com/silverweed/lifish.git',
    mode='full',  # Equivalent to 'git fetch' + 'git reset --hard'
    method='clobber',  # Remove untracked files
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/lifish"),
    name="Git Pull Latest lifish Code",
    haltOnFailure=True
))

lifish_factory.addStep(steps.SetPropertyFromCommand(
    command="git tag --list --sort=-v:refname | grep -E '^[0-9]+[.][0-9]+[.][0-9]+$' | head -1",
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/lifish"),
    property="lifish_latest_tag",
    name="Fetch Latest lifish Tag",
    haltOnFailure=True
))

lifish_factory.addStep(steps.ShellCommand(
    command=["git", "checkout", util.Property('lifish_latest_tag')],
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/lifish"),
    name="Checkout Latest Tag",
    haltOnFailure=True,
    doStepIf=lifish_guard.should_build
))

lifish_factory.addStep(steps.SetPropertyFromCommand(
    command=["/bin/bash", os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/lifish/macsourceports_universal2.sh"), "notarize", util.Property('lifish_latest_tag')],
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/lifish"),
    name="Run Build Script",
    haltOnFailure=True,
    doStepIf=lifish_guard.should_build,
    timeout=3600,
    extract_fn=make_release_extractor("lifish_dmg_path", "lifish_version"),
))

lifish_factory.addStep(RequireProperty(
    "lifish_dmg_path",
    name="Verify Build Produced a DMG",
    doStepIf=lifish_guard.should_build,
    haltOnFailure=True,
))

lifish_factory.addStep(RequireProperty(
    "lifish_version",
    name="Verify Build Reported a Version",
    doStepIf=lifish_guard.should_build,
    haltOnFailure=True,
))

lifish_factory.addStep(steps.ShellCommand(
    command=[
        "python3",
        os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/common/publish_release.py"),
        "--project", "lifish",
        "--tag", util.Interpolate("lifish_%(prop:lifish_version)s"),
        "--version", util.Property('lifish_version'),
        "--dmg", util.Property('lifish_dmg_path')
    ],
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/lifish"),
    name="Publish Release",
    haltOnFailure=True,
    doStepIf=and_steps(
        lambda step: scheduler_in(step, lifish_publish_schedulers),
        lifish_guard.should_build,
        lambda step: is_publish_machine(),
    )
))

lifish_factory.addStep(RecordBuiltTag(lifish_guard, doStepIf=lifish_guard.should_build))

builder_configs = [
    util.BuilderConfig(name="lifish-builder", workernames=["worker1"], factory=lifish_factory, project="lifish")
]

scheduler_list = [
    schedulers.SingleBranchScheduler(
        name="lifish-changes",
        change_filter=util.ChangeFilter(project='lifish'),
        treeStableTimer=60,
        builderNames=["lifish-builder"]),
    schedulers.ForceScheduler(
        name="lifish-force",
        builderNames=["lifish-builder"]),
    schedulers.ForceScheduler(
        name="lifish-publish",
        builderNames=["lifish-builder"])
]
