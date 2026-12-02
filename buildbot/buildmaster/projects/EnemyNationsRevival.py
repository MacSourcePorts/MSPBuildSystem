# Enemy Nations Revival (Enemy Nations, Windward Studios 1996)

# Project where we build based off of release tags from the project
# (3.00.016 etc.; X.YY.ZZZ tags - "Retail" and the untagged-* tags are
# skipped). The version comes from the MSP_RELEASE_VERSION line the build
# prints.
#
# Our macOS changes (game data read from Contents/Resources; saves, settings
# and vdmplay.ini in Application Support/EnemyNations) are applied by the
# build script from MSPBuildSystem/EnemyNationsRevival/msp-macos.patch.
# Universal CMake build with /usr/local's SDL2 bundled. The game data (the
# extracted ENATIONS.DAT) isn't in the repo: the build script takes it from
# the matching upstream release's macOS zip, downloaded once per version
# into MacSourcePorts/enations-extern.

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

_enemynations_release_re = re.compile(r'^\d+\.\d+\.\d+$')

enemynations_guard = VersionGuard(
    project_name="EnemyNationsRevival",
    tag_property="enemynations_latest_tag",
    tag_filter=lambda tag: bool(_enemynations_release_re.match(tag)),
    force_scheduler_names={"EnemyNationsRevival-force"},
    meta_url="https://www.macsourceports.com/meta.json",
    meta_stub="EnemyNationsRevival",
)

enemynations_publish_schedulers = {"EnemyNationsRevival-changes", "EnemyNationsRevival-publish"}

project_list = [
    util.Project(name="EnemyNationsRevival",description="Enemy Nations Revival source port project")
]

change_source_list = [
    changes.GitPoller(
        repourl='https://github.com/EnemyV/EnemyNationsRevival.git',
        workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/buildbot/workdirs/EnemyNationsRevival"),
        project="EnemyNationsRevival",
        only_tags=True,
        pollInterval=3600  # Poll every hour
    )
]

enemynations_factory = util.BuildFactory()

enemynations_factory.addStep(steps.Git(
    repourl='https://github.com/EnemyV/EnemyNationsRevival.git',
    mode='full',  # Equivalent to 'git fetch' + 'git reset --hard'
    method='clobber',  # Remove untracked files
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/EnemyNationsRevival"),
    name="Git Pull Latest EnemyNationsRevival Code",
    haltOnFailure=True
))

enemynations_factory.addStep(steps.SetPropertyFromCommand(
    command="git tag --list --sort=-v:refname | grep -E '^[0-9]+[.][0-9]+[.][0-9]+$' | head -1",
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/EnemyNationsRevival"),
    property="enemynations_latest_tag",
    name="Fetch Latest EnemyNationsRevival Tag",
    haltOnFailure=True
))

enemynations_factory.addStep(steps.ShellCommand(
    command=["git", "checkout", util.Property('enemynations_latest_tag')],
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/EnemyNationsRevival"),
    name="Checkout Latest Tag",
    haltOnFailure=True,
    doStepIf=enemynations_guard.should_build
))

enemynations_factory.addStep(steps.SetPropertyFromCommand(
    command=["/bin/bash", os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/EnemyNationsRevival/macsourceports_universal2.sh"), "notarize", util.Property('enemynations_latest_tag')],
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/EnemyNationsRevival"),
    name="Run Build Script",
    haltOnFailure=True,
    doStepIf=enemynations_guard.should_build,
    timeout=3600,
    extract_fn=make_release_extractor("enemynations_dmg_path", "enemynations_version"),
))

enemynations_factory.addStep(RequireProperty(
    "enemynations_dmg_path",
    name="Verify Build Produced a DMG",
    doStepIf=enemynations_guard.should_build,
    haltOnFailure=True,
))

enemynations_factory.addStep(RequireProperty(
    "enemynations_version",
    name="Verify Build Reported a Version",
    doStepIf=enemynations_guard.should_build,
    haltOnFailure=True,
))

enemynations_factory.addStep(steps.ShellCommand(
    command=[
        "python3",
        os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/common/publish_release.py"),
        "--project", "EnemyNationsRevival",
        "--tag", util.Interpolate("EnemyNationsRevival_%(prop:enemynations_version)s"),
        "--version", util.Property('enemynations_version'),
        "--dmg", util.Property('enemynations_dmg_path')
    ],
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/EnemyNationsRevival"),
    name="Publish Release",
    haltOnFailure=True,
    doStepIf=and_steps(
        lambda step: scheduler_in(step, enemynations_publish_schedulers),
        enemynations_guard.should_build,
        lambda step: is_publish_machine(),
    )
))

enemynations_factory.addStep(RecordBuiltTag(enemynations_guard, doStepIf=enemynations_guard.should_build))

builder_configs = [
    util.BuilderConfig(name="EnemyNationsRevival-builder", workernames=["worker1"], factory=enemynations_factory, project="EnemyNationsRevival")
]

scheduler_list = [
    schedulers.SingleBranchScheduler(
        name="EnemyNationsRevival-changes",
        change_filter=util.ChangeFilter(project='EnemyNationsRevival'),
        treeStableTimer=60,
        builderNames=["EnemyNationsRevival-builder"]),
    schedulers.ForceScheduler(
        name="EnemyNationsRevival-force",
        builderNames=["EnemyNationsRevival-builder"]),
    schedulers.ForceScheduler(
        name="EnemyNationsRevival-publish",
        builderNames=["EnemyNationsRevival-builder"])
]
