# NXEngine-evo (Cave Story)

# Project where we build based on the latest code of nxengine/nxengine-evo's
# master branch: the newest release, v2.6.5-1, is from 2021. Built and
# published at most once a day, versioned the build script's version plus the
# date (2.6.5-20261130) -- see latest_code.py.
#
# Our macOS change (Cave Story data in Application Support/CaveStory/data,
# shared with doukutsu-rs, ahead of the bundled data) is applied by the build
# script from MSPBuildSystem/nxengine-evo/msp-macos.patch. Like upstream's own
# macOS build, the app includes the freeware Cave Story data (extracted with
# nxextract) and the NXEngine translations, downloaded and checksummed by the
# build script. SDL2, SDL2_mixer, SDL2_image, libpng and libjpeg come from
# /usr/local.

import os
from buildbot.plugins import steps, util, changes, schedulers
from projects.version_guard import scheduler_in, and_steps, is_publish_machine, RequireProperty
from projects.latest_code import daily_scheduler, version_date_step, version_date_env, make_release_extractor, CommitGuard, last_commit_date_step

nxengine_evo_publish_schedulers = {"nxengine-evo-daily", "nxengine-evo-publish"}

# skip the nightly build when the site already has one made since the
# last commit -- see CommitGuard in latest_code.py
nxengine_evo_guard = CommitGuard("nxengine-evo", force_scheduler_names={"nxengine-evo-force", "nxengine-evo-publish"})

project_list = [
    util.Project(name="nxengine-evo",description="NXEngine-evo source port project")
]

change_source_list = [
    changes.GitPoller(
        repourl='https://github.com/nxengine/nxengine-evo',
        workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/buildbot/workdirs/nxengine-evo"),
        project="nxengine-evo",
        branches=["master"],
        pollInterval=3600  # Poll every hour
    )
]

nxengine_evo_factory = util.BuildFactory()

nxengine_evo_factory.addStep(steps.Git(
    repourl='https://github.com/nxengine/nxengine-evo',
    branch='master',
    mode='full',  # Equivalent to 'git fetch' + 'git reset --hard'
    method='clobber',  # Remove untracked files
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/nxengine-evo"),
    name="Git Pull Latest NXEngine-evo Code",
    alwaysUseLatest=True,
    haltOnFailure=True,
    submodules=False
))

nxengine_evo_factory.addStep(version_date_step())
nxengine_evo_factory.addStep(last_commit_date_step("~/Documents/GitHub/MacSourcePorts/nxengine-evo"))

nxengine_evo_factory.addStep(steps.SetPropertyFromCommand(
    command=["/bin/bash", os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/nxengine-evo/macsourceports_universal2.sh"), "notarize"],
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/nxengine-evo"),
    env=version_date_env(),
    name="Run Build Script",
    haltOnFailure=True,
    doStepIf=nxengine_evo_guard.should_build,
    timeout=3600,
    extract_fn=make_release_extractor("nxengine_evo_dmg_path", "nxengine_evo_version"),
))

nxengine_evo_factory.addStep(RequireProperty(
    "nxengine_evo_dmg_path",
    name="Verify Build Produced a DMG",
    haltOnFailure=True,
    doStepIf=nxengine_evo_guard.should_build,
))

nxengine_evo_factory.addStep(RequireProperty(
    "nxengine_evo_version",
    name="Verify Build Reported a Version",
    haltOnFailure=True,
    doStepIf=nxengine_evo_guard.should_build,
))

nxengine_evo_factory.addStep(steps.ShellCommand(
    command=[
        "python3",
        os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/common/publish_release.py"),
        "--project", "nxengine-evo",
        "--tag", util.Interpolate("nxengine-evo_%(prop:nxengine_evo_version)s"),
        "--version", util.Property('nxengine_evo_version'),
        "--dmg", util.Property('nxengine_evo_dmg_path')
    ],
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/nxengine-evo"),
    name="Publish Release",
    haltOnFailure=True,
    doStepIf=and_steps(
        lambda step: scheduler_in(step, nxengine_evo_publish_schedulers),
        nxengine_evo_guard.should_build,
        lambda step: is_publish_machine(),
    )
))

builder_configs = [
    util.BuilderConfig(name="nxengine-evo-builder", workernames=["worker1"], factory=nxengine_evo_factory, project="nxengine-evo")
]

scheduler_list = [
    daily_scheduler("nxengine-evo", "nxengine-evo-builder", branches=["master"]),
    schedulers.ForceScheduler(
        name="nxengine-evo-force",
        builderNames=["nxengine-evo-builder"]),
    schedulers.ForceScheduler(
        name="nxengine-evo-publish",
        builderNames=["nxengine-evo-builder"])
]
