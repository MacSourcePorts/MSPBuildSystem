# OpenUA (Urban Assault)

# Project where we build based on the latest code of kumikumi/UA_source's
# master branch, a fork of Marisa-Chan/UA_source with SDL3 and a Metal
# renderer: it has no tags or releases of its own. Built and published at most
# once a day, versioned by date (20261223) -- see latest_code.py.
#
# Our macOS changes (game files in Application Support/UrbanAssault) are
# applied by the build script from MSPBuildSystem/OpenUA/msp-macos.patch. No
# game data is bundled. The build needs slangc, from the Vulkan SDK.

import os
from buildbot.plugins import steps, util, changes, schedulers
from projects.version_guard import scheduler_in, and_steps, is_publish_machine, RequireProperty
from projects.latest_code import daily_scheduler, version_date_step, version_date_env, make_release_extractor, CommitGuard, last_commit_date_step

OpenUA_publish_schedulers = {"OpenUA-daily", "OpenUA-publish"}

# skip the nightly build when the site already has one made since the
# last commit -- see CommitGuard in latest_code.py
OpenUA_guard = CommitGuard("OpenUA", force_scheduler_names={"OpenUA-force", "OpenUA-publish"})

project_list = [
    util.Project(name="OpenUA",description="OpenUA source port project")
]

change_source_list = [
    changes.GitPoller(
        repourl='https://github.com/kumikumi/UA_source',
        workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/buildbot/workdirs/OpenUA"),
        project="OpenUA",
        branches=["master"],
        pollInterval=3600  # Poll every hour
    )
]

OpenUA_factory = util.BuildFactory()

OpenUA_factory.addStep(steps.Git(
    repourl='https://github.com/kumikumi/UA_source',
    branch='master',
    mode='full',  # Equivalent to 'git fetch' + 'git reset --hard'
    method='clobber',  # Remove untracked files
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/UA_source"),
    name="Git Pull Latest OpenUA Code",
    alwaysUseLatest=True,
    haltOnFailure=True,
))

OpenUA_factory.addStep(version_date_step())
OpenUA_factory.addStep(last_commit_date_step("~/Documents/GitHub/MacSourcePorts/UA_source"))

OpenUA_factory.addStep(steps.SetPropertyFromCommand(
    command=["/bin/bash", os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/OpenUA/macsourceports_universal2.sh"), "notarize"],
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/OpenUA"),
    env=version_date_env(),
    name="Run Build Script",
    haltOnFailure=True,
    doStepIf=OpenUA_guard.should_build,
    timeout=3600,
    extract_fn=make_release_extractor("OpenUA_dmg_path", "OpenUA_version"),
))

OpenUA_factory.addStep(RequireProperty(
    "OpenUA_dmg_path",
    name="Verify Build Produced a DMG",
    haltOnFailure=True,
    doStepIf=OpenUA_guard.should_build,
))

OpenUA_factory.addStep(RequireProperty(
    "OpenUA_version",
    name="Verify Build Reported a Version",
    haltOnFailure=True,
    doStepIf=OpenUA_guard.should_build,
))

OpenUA_factory.addStep(steps.ShellCommand(
    command=[
        "python3",
        os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/common/publish_release.py"),
        "--project", "OpenUA",
        "--tag", util.Interpolate("OpenUA_%(prop:OpenUA_version)s"),
        "--version", util.Property('OpenUA_version'),
        "--dmg", util.Property('OpenUA_dmg_path')
    ],
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/UA_source"),
    name="Publish Release",
    haltOnFailure=True,
    doStepIf=and_steps(
        lambda step: scheduler_in(step, OpenUA_publish_schedulers),
        OpenUA_guard.should_build,
        lambda step: is_publish_machine(),
    )
))

builder_configs = [
    util.BuilderConfig(name="OpenUA-builder", workernames=["worker1"], factory=OpenUA_factory, project="OpenUA")
]

scheduler_list = [
    daily_scheduler("OpenUA", "OpenUA-builder", branches=["master"]),
    schedulers.ForceScheduler(
        name="OpenUA-force",
        builderNames=["OpenUA-builder"]),
    schedulers.ForceScheduler(
        name="OpenUA-publish",
        builderNames=["OpenUA-builder"])
]
