# Orion2 Redone (orion2re, Master of Orion II)

# Project where we build based off of release tags from the project
# (v2.0.2 etc.; plain vX.Y.Z tags). The version comes from the
# MSP_RELEASE_VERSION line the build prints.
#
# Our macOS change (upstream's Linux user-paths mode turned on, with the
# original game files, saves, settings, user mods and logs all in
# Application Support/MasterOfOrion2; the runtime data read from the bundle)
# is applied by the build script from MSPBuildSystem/orion2re/msp-macos.patch.
# Universal CMake build; SDL3 and the other dependencies are vendored
# submodules linked statically, so nothing from /usr/local is bundled. The
# game data isn't included (GOG or Steam Master of Orion II, version 1.31).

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

_orion2re_release_re = re.compile(r'^v\d+\.\d+\.\d+$')

orion2re_guard = VersionGuard(
    project_name="orion2re",
    tag_property="orion2re_latest_tag",
    tag_filter=lambda tag: bool(_orion2re_release_re.match(tag)),
    force_scheduler_names={"orion2re-force"},
    meta_url="https://www.macsourceports.com/meta.json",
    meta_stub="orion2re",
)

orion2re_publish_schedulers = {"orion2re-changes", "orion2re-publish"}

project_list = [
    util.Project(name="orion2re",description="Orion2 Redone source port project")
]

change_source_list = [
    changes.GitPoller(
        repourl='https://github.com/orion2re/orion2re.git',
        workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/buildbot/workdirs/orion2re"),
        project="orion2re",
        only_tags=True,
        pollInterval=3600  # Poll every hour
    )
]

orion2re_factory = util.BuildFactory()

orion2re_factory.addStep(steps.Git(
    repourl='https://github.com/orion2re/orion2re.git',
    mode='full',  # Equivalent to 'git fetch' + 'git reset --hard'
    method='clobber',  # Remove untracked files
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/orion2re"),
    name="Git Pull Latest orion2re Code",
    haltOnFailure=True,
    submodules=True
))

orion2re_factory.addStep(steps.SetPropertyFromCommand(
    command="git tag --list --sort=-v:refname | grep -E '^v[0-9]+[.][0-9]+[.][0-9]+$' | head -1",
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/orion2re"),
    property="orion2re_latest_tag",
    name="Fetch Latest orion2re Tag",
    haltOnFailure=True
))

orion2re_factory.addStep(steps.ShellCommand(
    command=["git", "checkout", util.Property('orion2re_latest_tag')],
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/orion2re"),
    name="Checkout Latest Tag",
    haltOnFailure=True,
    doStepIf=orion2re_guard.should_build
))

orion2re_factory.addStep(steps.SetPropertyFromCommand(
    command=["/bin/bash", os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/orion2re/macsourceports_universal2.sh"), "notarize", util.Property('orion2re_latest_tag')],
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/orion2re"),
    name="Run Build Script",
    haltOnFailure=True,
    doStepIf=orion2re_guard.should_build,
    timeout=3600,
    extract_fn=make_release_extractor("orion2re_dmg_path", "orion2re_version"),
))

orion2re_factory.addStep(RequireProperty(
    "orion2re_dmg_path",
    name="Verify Build Produced a DMG",
    doStepIf=orion2re_guard.should_build,
    haltOnFailure=True,
))

orion2re_factory.addStep(RequireProperty(
    "orion2re_version",
    name="Verify Build Reported a Version",
    doStepIf=orion2re_guard.should_build,
    haltOnFailure=True,
))

orion2re_factory.addStep(steps.ShellCommand(
    command=[
        "python3",
        os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/common/publish_release.py"),
        "--project", "orion2re",
        "--tag", util.Interpolate("orion2re_%(prop:orion2re_version)s"),
        "--version", util.Property('orion2re_version'),
        "--dmg", util.Property('orion2re_dmg_path')
    ],
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/orion2re"),
    name="Publish Release",
    haltOnFailure=True,
    doStepIf=and_steps(
        lambda step: scheduler_in(step, orion2re_publish_schedulers),
        orion2re_guard.should_build,
        lambda step: is_publish_machine(),
    )
))

orion2re_factory.addStep(RecordBuiltTag(orion2re_guard, doStepIf=orion2re_guard.should_build))

builder_configs = [
    util.BuilderConfig(name="orion2re-builder", workernames=["worker1"], factory=orion2re_factory, project="orion2re")
]

scheduler_list = [
    schedulers.SingleBranchScheduler(
        name="orion2re-changes",
        change_filter=util.ChangeFilter(project='orion2re'),
        treeStableTimer=60,
        builderNames=["orion2re-builder"]),
    schedulers.ForceScheduler(
        name="orion2re-force",
        builderNames=["orion2re-builder"]),
    schedulers.ForceScheduler(
        name="orion2re-publish",
        builderNames=["orion2re-builder"])
]
