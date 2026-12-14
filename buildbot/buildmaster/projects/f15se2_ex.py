# F-15 Strike Eagle II (f15se2-ex)

# Project where we build based off of release tags from the project
# (v0.9.8 etc.; our version drops the "v", and comes from the
# MSP_RELEASE_VERSION line the build prints). Pre-release tags are skipped.
#
# f15se2-ex is a C++/SDL3 port of the reconstructed source of F-15 Strike
# Eagle II v451.03 (with the Desert Storm scenario disk), rendering with
# OpenGL. Our macOS changes (game files and the HallFame roster in
# Application Support/F15StrikeEagle2, a clearer alert when they're missing,
# no -dirty version suffix) are applied by the build script from
# MSPBuildSystem/f15se2-ex/msp-macos.patch. SDL3 comes from /usr/local and is
# bundled; upstream's CMake fetches Nuked-OPL3. The game data isn't included.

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

_f15se2_ex_release_re = re.compile(r'^v\d+(\.\d+)+$')

f15se2_ex_guard = VersionGuard(
    project_name="f15se2-ex",
    tag_property="f15se2_ex_latest_tag",
    tag_filter=lambda tag: bool(_f15se2_ex_release_re.match(tag)),
    force_scheduler_names={"f15se2-ex-force"},
    meta_url="https://www.macsourceports.com/meta.json",
    meta_stub="f15se2-ex",
)

f15se2_ex_publish_schedulers = {"f15se2-ex-changes", "f15se2-ex-publish"}

project_list = [
    util.Project(name="f15se2-ex",description="F-15 Strike Eagle II (f15se2-ex) source port project")
]

change_source_list = [
    changes.GitPoller(
        repourl='https://github.com/neuviemeporte/f15se2-ex',
        workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/buildbot/workdirs/f15se2-ex"),
        project="f15se2-ex",
        only_tags=True,
        pollInterval=3600  # Poll every hour
    )
]

f15se2_ex_factory = util.BuildFactory()

f15se2_ex_factory.addStep(steps.Git(
    repourl='https://github.com/neuviemeporte/f15se2-ex',
    mode='full',  # Equivalent to 'git fetch' + 'git reset --hard'
    method='clobber',  # Remove untracked files
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/f15se2-ex"),
    name="Git Pull Latest f15se2-ex Code",
    haltOnFailure=True
))

f15se2_ex_factory.addStep(steps.SetPropertyFromCommand(
    command="git tag --list 'v*' --sort=-v:refname | grep -E '^v[0-9]+([.][0-9]+)+$' | head -1",
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/f15se2-ex"),
    property="f15se2_ex_latest_tag",
    name="Fetch Latest f15se2-ex Tag",
    haltOnFailure=True
))

f15se2_ex_factory.addStep(steps.ShellCommand(
    command=["git", "checkout", util.Property('f15se2_ex_latest_tag')],
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/f15se2-ex"),
    name="Checkout Latest Tag",
    haltOnFailure=True,
    doStepIf=f15se2_ex_guard.should_build
))

f15se2_ex_factory.addStep(steps.SetPropertyFromCommand(
    command=["/bin/bash", os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/f15se2-ex/macsourceports_universal2.sh"), "notarize", util.Property('f15se2_ex_latest_tag')],
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/f15se2-ex"),
    name="Run Build Script",
    haltOnFailure=True,
    doStepIf=f15se2_ex_guard.should_build,
    timeout=3600,
    extract_fn=make_release_extractor("f15se2_ex_dmg_path", "f15se2_ex_version"),
))

f15se2_ex_factory.addStep(RequireProperty(
    "f15se2_ex_dmg_path",
    name="Verify Build Produced a DMG",
    doStepIf=f15se2_ex_guard.should_build,
    haltOnFailure=True,
))

f15se2_ex_factory.addStep(RequireProperty(
    "f15se2_ex_version",
    name="Verify Build Reported a Version",
    doStepIf=f15se2_ex_guard.should_build,
    haltOnFailure=True,
))

f15se2_ex_factory.addStep(steps.ShellCommand(
    command=[
        "python3",
        os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/common/publish_release.py"),
        "--project", "f15se2-ex",
        "--tag", util.Interpolate("f15se2-ex_%(prop:f15se2_ex_version)s"),
        "--version", util.Property('f15se2_ex_version'),
        "--dmg", util.Property('f15se2_ex_dmg_path')
    ],
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/f15se2-ex"),
    name="Publish Release",
    haltOnFailure=True,
    doStepIf=and_steps(
        lambda step: scheduler_in(step, f15se2_ex_publish_schedulers),
        f15se2_ex_guard.should_build,
        lambda step: is_publish_machine(),
    )
))

f15se2_ex_factory.addStep(RecordBuiltTag(f15se2_ex_guard, doStepIf=f15se2_ex_guard.should_build))

builder_configs = [
    util.BuilderConfig(name="f15se2-ex-builder", workernames=["worker1"], factory=f15se2_ex_factory, project="f15se2-ex")
]

scheduler_list = [
    schedulers.SingleBranchScheduler(
        name="f15se2-ex-changes",
        change_filter=util.ChangeFilter(project='f15se2-ex'),
        treeStableTimer=60,
        builderNames=["f15se2-ex-builder"]),
    schedulers.ForceScheduler(
        name="f15se2-ex-force",
        builderNames=["f15se2-ex-builder"]),
    schedulers.ForceScheduler(
        name="f15se2-ex-publish",
        builderNames=["f15se2-ex-builder"])
]
