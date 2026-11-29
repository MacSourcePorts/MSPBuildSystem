# Caesar II port (second-impressions/caesar2-port)

# Project where we build based off of release tags from the project
# (v1.0.3 etc.; pre-release tags like v1.1.0-rc1 are skipped). Upstream
# publishes its own macOS DMG, but it's only ad-hoc signed; this one is
# signed and notarized.
#
# Our macOS changes (game data looked up in Application Support/Caesar2)
# are applied by the build script from
# MSPBuildSystem/caesar2-port/msp-macos.patch.

import os
from buildbot.plugins import steps, util, changes, schedulers
from projects.version_guard import (
    VersionGuard,
    RecordBuiltTag,
    scheduler_in,
    and_steps,
    is_publish_machine,
    RequireProperty,
)

caesar2_port_guard = VersionGuard(
    project_name="caesar2-port",
    tag_property="caesar2_port_latest_tag",
    force_scheduler_names={"caesar2-port-force"},
    meta_url="https://www.macsourceports.com/meta.json",
    meta_stub="caesar2-port",
)

caesar2_port_publish_schedulers = {"caesar2-port-changes", "caesar2-port-publish"}

project_list = [
    util.Project(name="caesar2-port",description="Caesar II port source port project")
]

change_source_list = [
    changes.GitPoller(
        repourl='https://github.com/second-impressions/caesar2-port',
        workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/buildbot/workdirs/caesar2-port"),
        project="caesar2-port",
        only_tags=True,
        pollInterval=3600  # Poll every hour
    )
]

caesar2_port_factory = util.BuildFactory()

caesar2_port_factory.addStep(steps.Git(
    repourl='https://github.com/second-impressions/caesar2-port',
    mode='full',  # Equivalent to 'git fetch' + 'git reset --hard'
    method='clobber',  # Remove untracked files
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/caesar2-port"),
    name="Git Pull Latest caesar2-port Code",
    haltOnFailure=True,
))

# the newest vX.Y.Z release tag (no pre-release suffix)
caesar2_port_factory.addStep(steps.SetPropertyFromCommand(
    command=["bash", "-c", "git tag -l 'v*' --sort=-v:refname | grep -E '^v[0-9]+\\.[0-9]+\\.[0-9]+$' | head -n 1"],
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/caesar2-port"),
    property="caesar2_port_latest_tag",
    name="Fetch Latest caesar2-port Tag",
    haltOnFailure=True
))

caesar2_port_factory.addStep(steps.ShellCommand(
    command=["git", "checkout", util.Property('caesar2_port_latest_tag')],
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/caesar2-port"),
    name="Checkout Latest Tag",
    haltOnFailure=True,
    doStepIf=caesar2_port_guard.should_build
))

caesar2_port_factory.addStep(steps.SetPropertyFromCommand(
    command=["/bin/bash", os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/caesar2-port/macsourceports_universal2.sh"), "notarize", util.Property('caesar2_port_latest_tag')],
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/caesar2-port"),
    name="Run Build Script",
    haltOnFailure=True,
    doStepIf=caesar2_port_guard.should_build,
    timeout=3600,
    extract_fn=lambda rc, stdout, stderr: {
        "caesar2_port_dmg_path": next(
            (line.split("=", 1)[1].strip() for line in stdout.splitlines() if line.startswith("MSP_RELEASE_DMG=")),
            None,
        )
    },
))

caesar2_port_factory.addStep(RequireProperty(
    "caesar2_port_dmg_path",
    name="Verify Build Produced a DMG",
    doStepIf=caesar2_port_guard.should_build,
    haltOnFailure=True,
))

caesar2_port_factory.addStep(steps.ShellCommand(
    command=[
        "python3",
        os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/common/publish_release.py"),
        "--project", "caesar2-port",
        "--tag", util.Interpolate("caesar2-port_%(prop:caesar2_port_latest_tag)s"),
        "--version", util.Transform(lambda tag: tag.lstrip("v"), util.Property('caesar2_port_latest_tag')),
        "--dmg", util.Property('caesar2_port_dmg_path'),
    ],
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/caesar2-port"),
    name="Publish Release",
    haltOnFailure=True,
    doStepIf=and_steps(
        lambda step: scheduler_in(step, caesar2_port_publish_schedulers),
        caesar2_port_guard.should_build,
        lambda step: is_publish_machine(),
    )
))

caesar2_port_factory.addStep(RecordBuiltTag(caesar2_port_guard, doStepIf=caesar2_port_guard.should_build))

builder_configs = [
    util.BuilderConfig(name="caesar2-port-builder", workernames=["worker1"], factory=caesar2_port_factory, project="caesar2-port")
]

scheduler_list = [
    schedulers.SingleBranchScheduler(
        name="caesar2-port-changes",
        change_filter=util.ChangeFilter(project='caesar2-port'),
        treeStableTimer=60,
        builderNames=["caesar2-port-builder"]),
    schedulers.ForceScheduler(
        name="caesar2-port-force",
        builderNames=["caesar2-port-builder"]),
    schedulers.ForceScheduler(
        name="caesar2-port-publish",
        builderNames=["caesar2-port-builder"])
]
