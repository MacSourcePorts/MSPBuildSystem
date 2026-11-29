# DrCreep (The Castles of Dr. Creep)

# Project where we build based on the latest code of segrax/DrCreep, which
# is ahead of its last tag (1.3). Built and published at most once a day,
# versioned by the game's own version plus the date (1.3-20261128) -- see
# latest_code.py.
#
# Our macOS changes (CMake build, Application Support folder, Steam data
# lookup) are applied by the build script from
# MSPBuildSystem/DrCreep/msp-macos.patch. The game data isn't included:
# a .d64 disk image goes in Application Support/DrCreep, or the Steam
# release's data is used. Needs SDL2 in /usr/local.

import os
from buildbot.plugins import steps, util, changes, schedulers
from projects.version_guard import scheduler_in, and_steps, is_publish_machine, RequireProperty
from projects.latest_code import daily_scheduler, version_date_step, version_date_env, make_release_extractor, CommitGuard, last_commit_date_step

DrCreep_publish_schedulers = {"DrCreep-daily", "DrCreep-publish"}

# skip the nightly build when the site already has one made since the
# last commit -- see CommitGuard in latest_code.py
DrCreep_guard = CommitGuard("DrCreep", force_scheduler_names={"DrCreep-force", "DrCreep-publish"})

project_list = [
    util.Project(name="DrCreep",description="The Castles of Dr. Creep source port project")
]

change_source_list = [
    changes.GitPoller(
        repourl='https://github.com/segrax/DrCreep',
        workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/buildbot/workdirs/DrCreep"),
        project="DrCreep",
        branches=["master"],
        pollInterval=3600  # Poll every hour
    )
]

DrCreep_factory = util.BuildFactory()

DrCreep_factory.addStep(steps.Git(
    repourl='https://github.com/segrax/DrCreep',
    branch='master',
    mode='full',  # Equivalent to 'git fetch' + 'git reset --hard'
    method='clobber',  # Remove untracked files
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/DrCreep"),
    name="Git Pull Latest DrCreep Code",
    alwaysUseLatest=True,
    haltOnFailure=True
))

DrCreep_factory.addStep(version_date_step())
DrCreep_factory.addStep(last_commit_date_step("~/Documents/GitHub/MacSourcePorts/DrCreep"))

DrCreep_factory.addStep(steps.SetPropertyFromCommand(
    command=["/bin/bash", os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/DrCreep/macsourceports_universal2.sh"), "notarize"],
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/DrCreep"),
    env=version_date_env(),
    name="Run Build Script",
    haltOnFailure=True,
    doStepIf=DrCreep_guard.should_build,
    timeout=3600,
    extract_fn=make_release_extractor("DrCreep_dmg_path", "DrCreep_version"),
))

DrCreep_factory.addStep(RequireProperty(
    "DrCreep_dmg_path",
    name="Verify Build Produced a DMG",
    haltOnFailure=True,
    doStepIf=DrCreep_guard.should_build,
))

DrCreep_factory.addStep(RequireProperty(
    "DrCreep_version",
    name="Verify Build Reported a Version",
    haltOnFailure=True,
    doStepIf=DrCreep_guard.should_build,
))

DrCreep_factory.addStep(steps.ShellCommand(
    command=[
        "python3",
        os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/common/publish_release.py"),
        "--project", "DrCreep",
        "--tag", util.Interpolate("DrCreep_%(prop:DrCreep_version)s"),
        "--version", util.Property('DrCreep_version'),
        "--dmg", util.Property('DrCreep_dmg_path')
    ],
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/DrCreep"),
    name="Publish Release",
    haltOnFailure=True,
    doStepIf=and_steps(
        lambda step: scheduler_in(step, DrCreep_publish_schedulers),
        DrCreep_guard.should_build,
        lambda step: is_publish_machine(),
    )
))

builder_configs = [
    util.BuilderConfig(name="DrCreep-builder", workernames=["worker1"], factory=DrCreep_factory, project="DrCreep")
]

scheduler_list = [
    daily_scheduler("DrCreep", "DrCreep-builder", branches=["master"]),
    schedulers.ForceScheduler(
        name="DrCreep-force",
        builderNames=["DrCreep-builder"]),
    schedulers.ForceScheduler(
        name="DrCreep-publish",
        builderNames=["DrCreep-builder"])
]
