# OpenTS (Command & Conquer: Tiberian Sun)

# Project where we build based on the latest code of
# kanechen-bit/OpenTS_AppleSilicon's main branch, a macOS port of
# OpenTS-Developers/OpenTS (upstream builds only with MSVC for Windows, and
# has moved too far since the port was made to carry the port as a patch).
# The port has no release tags. Built and published at most once a day,
# versioned the CMake project version plus the date (0.2.0-20261202) -- see
# latest_code.py.
#
# Our macOS changes (x86_64 build fixes for a universal app; settings, saves
# and optionally the game files in Application Support/TiberianSun) are
# applied by the build script from MSPBuildSystem/OpenTS/msp-macos.patch.
# The engine links only system frameworks. The game files aren't included:
# the port's launcher uses Application Support/TiberianSun if they're there,
# and otherwise asks for the folder.

import os
from buildbot.plugins import steps, util, changes, schedulers
from projects.version_guard import scheduler_in, and_steps, is_publish_machine, RequireProperty
from projects.latest_code import daily_scheduler, version_date_step, version_date_env, make_release_extractor, CommitGuard, last_commit_date_step

opents_publish_schedulers = {"OpenTS-daily", "OpenTS-publish"}

# skip the nightly build when the site already has one made since the
# last commit -- see CommitGuard in latest_code.py
opents_guard = CommitGuard("OpenTS", force_scheduler_names={"OpenTS-force", "OpenTS-publish"})

project_list = [
    util.Project(name="OpenTS",description="OpenTS source port project")
]

change_source_list = [
    changes.GitPoller(
        repourl='https://github.com/kanechen-bit/OpenTS_AppleSilicon.git',
        workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/buildbot/workdirs/OpenTS"),
        project="OpenTS",
        branches=["main"],
        pollInterval=3600  # Poll every hour
    )
]

opents_factory = util.BuildFactory()

opents_factory.addStep(steps.Git(
    repourl='https://github.com/kanechen-bit/OpenTS_AppleSilicon.git',
    branch='main',
    mode='full',  # Equivalent to 'git fetch' + 'git reset --hard'
    method='clobber',  # Remove untracked files
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/OpenTS"),
    name="Git Pull Latest OpenTS Code",
    alwaysUseLatest=True,
    haltOnFailure=True,
    submodules=False
))

opents_factory.addStep(version_date_step())
opents_factory.addStep(last_commit_date_step("~/Documents/GitHub/MacSourcePorts/OpenTS"))

opents_factory.addStep(steps.SetPropertyFromCommand(
    command=["/bin/bash", os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/OpenTS/macsourceports_universal2.sh"), "notarize"],
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/OpenTS"),
    env=version_date_env(),
    name="Run Build Script",
    haltOnFailure=True,
    doStepIf=opents_guard.should_build,
    timeout=3600,
    extract_fn=make_release_extractor("opents_dmg_path", "opents_version"),
))

opents_factory.addStep(RequireProperty(
    "opents_dmg_path",
    name="Verify Build Produced a DMG",
    haltOnFailure=True,
    doStepIf=opents_guard.should_build,
))

opents_factory.addStep(RequireProperty(
    "opents_version",
    name="Verify Build Reported a Version",
    haltOnFailure=True,
    doStepIf=opents_guard.should_build,
))

opents_factory.addStep(steps.ShellCommand(
    command=[
        "python3",
        os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/common/publish_release.py"),
        "--project", "OpenTS",
        "--tag", util.Interpolate("OpenTS_%(prop:opents_version)s"),
        "--version", util.Property('opents_version'),
        "--dmg", util.Property('opents_dmg_path')
    ],
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/OpenTS"),
    name="Publish Release",
    haltOnFailure=True,
    doStepIf=and_steps(
        lambda step: scheduler_in(step, opents_publish_schedulers),
        opents_guard.should_build,
        lambda step: is_publish_machine(),
    )
))

builder_configs = [
    util.BuilderConfig(name="OpenTS-builder", workernames=["worker1"], factory=opents_factory, project="OpenTS")
]

scheduler_list = [
    daily_scheduler("OpenTS", "OpenTS-builder", branches=["main"]),
    schedulers.ForceScheduler(
        name="OpenTS-force",
        builderNames=["OpenTS-builder"]),
    schedulers.ForceScheduler(
        name="OpenTS-publish",
        builderNames=["OpenTS-builder"])
]
