# doukutsu-rs (Cave Story)

# Project where we build based off of release tags from the project
# (1.0.0 etc.; plain x.y.z tags only, not the -beta or android/horizon
# ones). The version comes from the MSP_RELEASE_VERSION line the build prints.
#
# Our macOS changes (game data in Application Support/CaveStory, or a Steam
# Cave Story+ install with the classic data/base layout; the deployment
# target taken from MACOSX_DEPLOYMENT_TARGET instead of a hard-coded 10.15)
# are applied by the build script from
# MSPBuildSystem/doukutsu-rs/msp-macos.patch. Built with cargo for arm64 and
# x86_64 and lipo'd; SDL2 is built and linked statically by the sdl2 crate,
# so nothing from /usr/local is bundled. The game data isn't included
# (freeware Cave Story, NXEngine-evo data, or Cave Story+).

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

_doukutsu_rs_release_re = re.compile(r'^\d+\.\d+\.\d+$')

doukutsu_rs_guard = VersionGuard(
    project_name="doukutsu-rs",
    tag_property="doukutsu_rs_latest_tag",
    tag_filter=lambda tag: bool(_doukutsu_rs_release_re.match(tag)),
    force_scheduler_names={"doukutsu-rs-force"},
    meta_url="https://www.macsourceports.com/meta.json",
    meta_stub="doukutsu-rs",
)

doukutsu_rs_publish_schedulers = {"doukutsu-rs-changes", "doukutsu-rs-publish"}

project_list = [
    util.Project(name="doukutsu-rs",description="doukutsu-rs source port project")
]

change_source_list = [
    changes.GitPoller(
        repourl='https://github.com/doukutsu-rs/doukutsu-rs',
        workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/buildbot/workdirs/doukutsu-rs"),
        project="doukutsu-rs",
        only_tags=True,
        pollInterval=3600  # Poll every hour
    )
]

doukutsu_rs_factory = util.BuildFactory()

doukutsu_rs_factory.addStep(steps.Git(
    repourl='https://github.com/doukutsu-rs/doukutsu-rs',
    mode='full',  # Equivalent to 'git fetch' + 'git reset --hard'
    method='clobber',  # Remove untracked files
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/doukutsu-rs"),
    name="Git Pull Latest doukutsu-rs Code",
    haltOnFailure=True
))

doukutsu_rs_factory.addStep(steps.SetPropertyFromCommand(
    command="git tag --list --sort=-v:refname | grep -E '^[0-9]+[.][0-9]+[.][0-9]+$' | head -1",
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/doukutsu-rs"),
    property="doukutsu_rs_latest_tag",
    name="Fetch Latest doukutsu-rs Tag",
    haltOnFailure=True
))

doukutsu_rs_factory.addStep(steps.ShellCommand(
    command=["git", "checkout", util.Property('doukutsu_rs_latest_tag')],
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/doukutsu-rs"),
    name="Checkout Latest Tag",
    haltOnFailure=True,
    doStepIf=doukutsu_rs_guard.should_build
))

doukutsu_rs_factory.addStep(steps.SetPropertyFromCommand(
    command=["/bin/bash", os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/doukutsu-rs/macsourceports_universal2.sh"), "notarize", util.Property('doukutsu_rs_latest_tag')],
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/doukutsu-rs"),
    name="Run Build Script",
    haltOnFailure=True,
    doStepIf=doukutsu_rs_guard.should_build,
    timeout=3600,
    extract_fn=make_release_extractor("doukutsu_rs_dmg_path", "doukutsu_rs_version"),
))

doukutsu_rs_factory.addStep(RequireProperty(
    "doukutsu_rs_dmg_path",
    name="Verify Build Produced a DMG",
    doStepIf=doukutsu_rs_guard.should_build,
    haltOnFailure=True,
))

doukutsu_rs_factory.addStep(RequireProperty(
    "doukutsu_rs_version",
    name="Verify Build Reported a Version",
    doStepIf=doukutsu_rs_guard.should_build,
    haltOnFailure=True,
))

doukutsu_rs_factory.addStep(steps.ShellCommand(
    command=[
        "python3",
        os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/common/publish_release.py"),
        "--project", "doukutsu-rs",
        "--tag", util.Interpolate("doukutsu-rs_%(prop:doukutsu_rs_version)s"),
        "--version", util.Property('doukutsu_rs_version'),
        "--dmg", util.Property('doukutsu_rs_dmg_path')
    ],
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/doukutsu-rs"),
    name="Publish Release",
    haltOnFailure=True,
    doStepIf=and_steps(
        lambda step: scheduler_in(step, doukutsu_rs_publish_schedulers),
        doukutsu_rs_guard.should_build,
        lambda step: is_publish_machine(),
    )
))

doukutsu_rs_factory.addStep(RecordBuiltTag(doukutsu_rs_guard, doStepIf=doukutsu_rs_guard.should_build))

builder_configs = [
    util.BuilderConfig(name="doukutsu-rs-builder", workernames=["worker1"], factory=doukutsu_rs_factory, project="doukutsu-rs")
]

scheduler_list = [
    schedulers.SingleBranchScheduler(
        name="doukutsu-rs-changes",
        change_filter=util.ChangeFilter(project='doukutsu-rs'),
        treeStableTimer=60,
        builderNames=["doukutsu-rs-builder"]),
    schedulers.ForceScheduler(
        name="doukutsu-rs-force",
        builderNames=["doukutsu-rs-builder"]),
    schedulers.ForceScheduler(
        name="doukutsu-rs-publish",
        builderNames=["doukutsu-rs-builder"])
]
