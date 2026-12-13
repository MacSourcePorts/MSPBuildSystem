# Pinball Fantasies: Encore! (Pinball Fantasies, Digital Illusions 1994)

# Project where we build based off of release tags from the project
# (v1.1.0 etc.). The version comes from the MSP_RELEASE_VERSION line the
# build prints.
#
# Upstream code as-is (game files, settings, high scores and recordings in
# upstream's Application Support/Encore/Pinball Fantasies). Universal CMake
# build with /usr/local's SDL3 bundled. The original game files are not
# included: on first run the game offers to download them.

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

_pfe_release_re = re.compile(r'^v\d+\.\d+\.\d+$')

pfe_guard = VersionGuard(
    project_name="pinball-fantasies-encore",
    tag_property="pfe_latest_tag",
    tag_filter=lambda tag: bool(_pfe_release_re.match(tag)),
    force_scheduler_names={"pinball-fantasies-encore-force"},
    meta_url="https://www.macsourceports.com/meta.json",
    meta_stub="pinball-fantasies-encore",
)

pfe_publish_schedulers = {"pinball-fantasies-encore-changes", "pinball-fantasies-encore-publish"}

project_list = [
    util.Project(name="pinball-fantasies-encore",description="Pinball Fantasies: Encore! source port project")
]

change_source_list = [
    changes.GitPoller(
        repourl='https://github.com/pedrocatalao/pinball-fantasies-encore.git',
        workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/buildbot/workdirs/pinball-fantasies-encore"),
        project="pinball-fantasies-encore",
        only_tags=True,
        pollInterval=3600  # Poll every hour
    )
]

pfe_factory = util.BuildFactory()

pfe_factory.addStep(steps.Git(
    repourl='https://github.com/pedrocatalao/pinball-fantasies-encore.git',
    mode='full',  # Equivalent to 'git fetch' + 'git reset --hard'
    method='clobber',  # Remove untracked files
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/pinball-fantasies-encore"),
    name="Git Pull Latest pinball-fantasies-encore Code",
    haltOnFailure=True
))

pfe_factory.addStep(steps.SetPropertyFromCommand(
    command="git tag --list --sort=-v:refname | grep -E '^v[0-9]+[.][0-9]+[.][0-9]+$' | head -1",
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/pinball-fantasies-encore"),
    property="pfe_latest_tag",
    name="Fetch Latest pinball-fantasies-encore Tag",
    haltOnFailure=True
))

pfe_factory.addStep(steps.ShellCommand(
    command=["git", "checkout", util.Property('pfe_latest_tag')],
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/pinball-fantasies-encore"),
    name="Checkout Latest Tag",
    haltOnFailure=True,
    doStepIf=pfe_guard.should_build
))

pfe_factory.addStep(steps.SetPropertyFromCommand(
    command=["/bin/bash", os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/pinball-fantasies-encore/macsourceports_universal2.sh"), "notarize", util.Property('pfe_latest_tag')],
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/pinball-fantasies-encore"),
    name="Run Build Script",
    haltOnFailure=True,
    doStepIf=pfe_guard.should_build,
    timeout=3600,
    extract_fn=make_release_extractor("pfe_dmg_path", "pfe_version"),
))

pfe_factory.addStep(RequireProperty(
    "pfe_dmg_path",
    name="Verify Build Produced a DMG",
    doStepIf=pfe_guard.should_build,
    haltOnFailure=True,
))

pfe_factory.addStep(RequireProperty(
    "pfe_version",
    name="Verify Build Reported a Version",
    doStepIf=pfe_guard.should_build,
    haltOnFailure=True,
))

pfe_factory.addStep(steps.ShellCommand(
    command=[
        "python3",
        os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/common/publish_release.py"),
        "--project", "pinball-fantasies-encore",
        "--tag", util.Interpolate("pinball-fantasies-encore_%(prop:pfe_version)s"),
        "--version", util.Property('pfe_version'),
        "--dmg", util.Property('pfe_dmg_path')
    ],
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/pinball-fantasies-encore"),
    name="Publish Release",
    haltOnFailure=True,
    doStepIf=and_steps(
        lambda step: scheduler_in(step, pfe_publish_schedulers),
        pfe_guard.should_build,
        lambda step: is_publish_machine(),
    )
))

pfe_factory.addStep(RecordBuiltTag(pfe_guard, doStepIf=pfe_guard.should_build))

builder_configs = [
    util.BuilderConfig(name="pinball-fantasies-encore-builder", workernames=["worker1"], factory=pfe_factory, project="pinball-fantasies-encore")
]

scheduler_list = [
    schedulers.SingleBranchScheduler(
        name="pinball-fantasies-encore-changes",
        change_filter=util.ChangeFilter(project='pinball-fantasies-encore'),
        treeStableTimer=60,
        builderNames=["pinball-fantasies-encore-builder"]),
    schedulers.ForceScheduler(
        name="pinball-fantasies-encore-force",
        builderNames=["pinball-fantasies-encore-builder"]),
    schedulers.ForceScheduler(
        name="pinball-fantasies-encore-publish",
        builderNames=["pinball-fantasies-encore-builder"])
]
