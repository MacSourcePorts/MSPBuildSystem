# CWR (Arma: Cold War Assault Remastered source)

# Project where we build based off of releases. Upstream has no git tags:
# each release is one commit on main whose title is the version (3.01, 3.03,
# 3.05...), so the newest commit titled like that is checked out and its
# title used as the "tag" (the version comes from the MSP_RELEASE_VERSION
# line the build prints). Other commits on main (issue templates etc.) don't
# change that version, so the guard skips them.
#
# BohemiaInteractive/CWR is the released engine source (codename Poseidon),
# with macOS support (SDL3, OpenGL 4.1, OpenAL Soft) merged from CWR-CE. The
# dependencies come from vcpkg, per architecture, cloned at
# ~/Documents/GitHub/MacSourcePorts/vcpkg (packages cached in
# ~/.cache/vcpkg); the two builds are lipo'd. Our macOS changes (game data in
# Application Support/ColdWarAssault, an alert if it's missing) are applied
# by the build script from MSPBuildSystem/cwr/msp-macos.patch. The app is
# named CWR: the license's added terms forbid distributing modified builds
# under the ARMA or Operation Flashpoint names. The game data isn't included
# (the Steam Remaster's "Remastered" folder, or the free Remaster Demo).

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

_cwr_release_re = re.compile(r'^\d+(\.\d+)+$')

cwr_guard = VersionGuard(
    project_name="cwr",
    tag_property="cwr_latest_tag",
    tag_filter=lambda tag: bool(_cwr_release_re.match(tag)),
    force_scheduler_names={"cwr-force"},
    meta_url="https://www.macsourceports.com/meta.json",
    meta_stub="cwr",
)

cwr_publish_schedulers = {"cwr-changes", "cwr-publish"}

project_list = [
    util.Project(name="cwr",description="CWR (Cold War Assault Remastered) source port project")
]

change_source_list = [
    changes.GitPoller(
        repourl='https://github.com/BohemiaInteractive/CWR',
        workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/buildbot/workdirs/cwr"),
        project="cwr",
        branches=["main"],
        pollInterval=3600  # Poll every hour
    )
]

cwr_factory = util.BuildFactory()

cwr_factory.addStep(steps.Git(
    repourl='https://github.com/BohemiaInteractive/CWR',
    mode='full',  # Equivalent to 'git fetch' + 'git reset --hard'
    method='clobber',  # Remove untracked files
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/cwr"),
    name="Git Pull Latest cwr Code",
    haltOnFailure=True
))

cwr_factory.addStep(steps.SetPropertyFromCommand(
    command="git log --format=%s | grep -E '^[0-9]+([.][0-9]+)+$' | head -1",
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/cwr"),
    property="cwr_latest_tag",
    name="Fetch Latest cwr Release",
    haltOnFailure=True
))

cwr_factory.addStep(steps.ShellCommand(
    # the newest release commit (main may have newer non-release commits)
    command="git checkout \"$(git log --format='%H %s' | awk '$2 ~ /^[0-9]+([.][0-9]+)+$/ {print $1; exit}')\"",
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/cwr"),
    name="Checkout Latest Release",
    haltOnFailure=True,
    doStepIf=cwr_guard.should_build
))

cwr_factory.addStep(steps.SetPropertyFromCommand(
    command=["/bin/bash", os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/cwr/macsourceports_universal2.sh"), "notarize", util.Property('cwr_latest_tag')],
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/cwr"),
    name="Run Build Script",
    haltOnFailure=True,
    doStepIf=cwr_guard.should_build,
    timeout=7200,
    extract_fn=make_release_extractor("cwr_dmg_path", "cwr_version"),
))

cwr_factory.addStep(RequireProperty(
    "cwr_dmg_path",
    name="Verify Build Produced a DMG",
    doStepIf=cwr_guard.should_build,
    haltOnFailure=True,
))

cwr_factory.addStep(RequireProperty(
    "cwr_version",
    name="Verify Build Reported a Version",
    doStepIf=cwr_guard.should_build,
    haltOnFailure=True,
))

cwr_factory.addStep(steps.ShellCommand(
    command=[
        "python3",
        os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/common/publish_release.py"),
        "--project", "cwr",
        "--tag", util.Interpolate("cwr_%(prop:cwr_version)s"),
        "--version", util.Property('cwr_version'),
        "--dmg", util.Property('cwr_dmg_path')
    ],
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/cwr"),
    name="Publish Release",
    haltOnFailure=True,
    doStepIf=and_steps(
        lambda step: scheduler_in(step, cwr_publish_schedulers),
        cwr_guard.should_build,
        lambda step: is_publish_machine(),
    )
))

cwr_factory.addStep(RecordBuiltTag(cwr_guard, doStepIf=cwr_guard.should_build))

builder_configs = [
    util.BuilderConfig(name="cwr-builder", workernames=["worker1"], factory=cwr_factory, project="cwr")
]

scheduler_list = [
    schedulers.SingleBranchScheduler(
        name="cwr-changes",
        change_filter=util.ChangeFilter(project='cwr'),
        treeStableTimer=60,
        builderNames=["cwr-builder"]),
    schedulers.ForceScheduler(
        name="cwr-force",
        builderNames=["cwr-builder"]),
    schedulers.ForceScheduler(
        name="cwr-publish",
        builderNames=["cwr-builder"])
]
