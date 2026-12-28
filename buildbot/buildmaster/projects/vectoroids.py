# Vectoroids

# Project where we build based off of release tags from the author's repo
# (vectoroids-v1.2.0 etc.; the older v1.1.1 tag is skipped). The version
# comes from the MSP_RELEASE_VERSION line the build prints.
#
# Upstream code as-is: the build script links common/msp_bundle_chdir.c in so
# the game finds its data in the bundle, and builds its own SDL3_mixer with
# module music support.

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

_vectoroids_release_re = re.compile(r'^vectoroids-v\d+\.\d+\.\d+$')

vectoroids_guard = VersionGuard(
    project_name="vectoroids",
    tag_property="vectoroids_latest_tag",
    tag_filter=lambda tag: bool(_vectoroids_release_re.match(tag)),
    force_scheduler_names={"vectoroids-force"},
    meta_url="https://www.macsourceports.com/meta.json",
    meta_stub="vectoroids",
)

vectoroids_publish_schedulers = {"vectoroids-changes", "vectoroids-publish"}

project_list = [
    util.Project(name="vectoroids",description="Vectoroids source port project")
]

change_source_list = [
    changes.GitPoller(
        repourl='https://github.com/billkendrick/vectoroids.git',
        workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/buildbot/workdirs/vectoroids"),
        project="vectoroids",
        only_tags=True,
        pollInterval=3600  # Poll every hour
    )
]

vectoroids_factory = util.BuildFactory()

vectoroids_factory.addStep(steps.Git(
    repourl='https://github.com/billkendrick/vectoroids.git',
    mode='full',  # Equivalent to 'git fetch' + 'git reset --hard'
    method='clobber',  # Remove untracked files
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/vectoroids"),
    name="Git Pull Latest vectoroids Code",
    haltOnFailure=True
))

vectoroids_factory.addStep(steps.SetPropertyFromCommand(
    command="git tag --list --sort=-v:refname | grep -E '^vectoroids-v[0-9]+[.][0-9]+[.][0-9]+$' | head -1",
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/vectoroids"),
    property="vectoroids_latest_tag",
    name="Fetch Latest vectoroids Tag",
    haltOnFailure=True
))

vectoroids_factory.addStep(steps.ShellCommand(
    command=["git", "checkout", util.Property('vectoroids_latest_tag')],
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/vectoroids"),
    name="Checkout Latest Tag",
    haltOnFailure=True,
    doStepIf=vectoroids_guard.should_build
))

vectoroids_factory.addStep(steps.SetPropertyFromCommand(
    command=["/bin/bash", os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/vectoroids/macsourceports_universal2.sh"), "notarize", util.Property('vectoroids_latest_tag')],
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/vectoroids"),
    name="Run Build Script",
    haltOnFailure=True,
    doStepIf=vectoroids_guard.should_build,
    timeout=3600,
    extract_fn=make_release_extractor("vectoroids_dmg_path", "vectoroids_version"),
))

vectoroids_factory.addStep(RequireProperty(
    "vectoroids_dmg_path",
    name="Verify Build Produced a DMG",
    doStepIf=vectoroids_guard.should_build,
    haltOnFailure=True,
))

vectoroids_factory.addStep(RequireProperty(
    "vectoroids_version",
    name="Verify Build Reported a Version",
    doStepIf=vectoroids_guard.should_build,
    haltOnFailure=True,
))

vectoroids_factory.addStep(steps.ShellCommand(
    command=[
        "python3",
        os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/common/publish_release.py"),
        "--project", "vectoroids",
        "--tag", util.Interpolate("vectoroids_%(prop:vectoroids_version)s"),
        "--version", util.Property('vectoroids_version'),
        "--dmg", util.Property('vectoroids_dmg_path')
    ],
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/vectoroids"),
    name="Publish Release",
    haltOnFailure=True,
    doStepIf=and_steps(
        lambda step: scheduler_in(step, vectoroids_publish_schedulers),
        vectoroids_guard.should_build,
        lambda step: is_publish_machine(),
    )
))

vectoroids_factory.addStep(RecordBuiltTag(vectoroids_guard, doStepIf=vectoroids_guard.should_build))

builder_configs = [
    util.BuilderConfig(name="vectoroids-builder", workernames=["worker1"], factory=vectoroids_factory, project="vectoroids")
]

scheduler_list = [
    schedulers.SingleBranchScheduler(
        name="vectoroids-changes",
        change_filter=util.ChangeFilter(project='vectoroids'),
        treeStableTimer=60,
        builderNames=["vectoroids-builder"]),
    schedulers.ForceScheduler(
        name="vectoroids-force",
        builderNames=["vectoroids-builder"]),
    schedulers.ForceScheduler(
        name="vectoroids-publish",
        builderNames=["vectoroids-builder"])
]
