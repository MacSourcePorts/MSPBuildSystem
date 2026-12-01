# Antares (Ares)

# Project where we build based on the latest code of arescentral/antares,
# whose last release (v0.9.1, 2018) is far behind main. Built and
# published at most once a day, versioned by the latest tag plus the date
# (0.9.1-20261129) -- see latest_code.py.
#
# Antares builds with GN: the build script builds the sfiera/gn version
# upstream uses, and MSPBuildSystem/antares/msp-macos.patch lets configure
# run without Homebrew and take our minimum macOS. Upstream's universal
# Antares.app is used as is (system frameworks only). The Ares scenario
# data is in the repo. Ares-1.2.0.zip, which the original sounds are
# extracted from on first run, is bundled (the patch copies it to where
# Antares looks) so nothing is downloaded.

import os
from buildbot.plugins import steps, util, changes, schedulers
from projects.version_guard import scheduler_in, and_steps, is_publish_machine, RequireProperty
from projects.latest_code import daily_scheduler, version_date_step, version_date_env, make_release_extractor, CommitGuard, last_commit_date_step

antares_publish_schedulers = {"antares-daily", "antares-publish"}

# skip the nightly build when the site already has one made since the
# last commit -- see CommitGuard in latest_code.py
antares_guard = CommitGuard("antares", force_scheduler_names={"antares-force", "antares-publish"})

project_list = [
    util.Project(name="antares",description="antares source port project")
]

change_source_list = [
    changes.GitPoller(
        repourl='https://github.com/arescentral/antares',
        workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/buildbot/workdirs/antares"),
        project="antares",
        branches=["main"],
        pollInterval=3600  # Poll every hour
    )
]

antares_factory = util.BuildFactory()

antares_factory.addStep(steps.Git(
    repourl='https://github.com/arescentral/antares',
    branch='main',
    mode='full',  # Equivalent to 'git fetch' + 'git reset --hard'
    method='clobber',  # Remove untracked files
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/antares"),
    name="Git Pull Latest antares Code",
    alwaysUseLatest=True,
    submodules=True,
    haltOnFailure=True
))

antares_factory.addStep(version_date_step())
antares_factory.addStep(last_commit_date_step("~/Documents/GitHub/MacSourcePorts/antares"))

antares_factory.addStep(steps.SetPropertyFromCommand(
    command=["/bin/bash", os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/antares/macsourceports_universal2.sh"), "notarize"],
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/antares"),
    env=version_date_env(),
    name="Run Build Script",
    haltOnFailure=True,
    doStepIf=antares_guard.should_build,
    timeout=3600,
    extract_fn=make_release_extractor("antares_dmg_path", "antares_version"),
))

antares_factory.addStep(RequireProperty(
    "antares_dmg_path",
    name="Verify Build Produced a DMG",
    haltOnFailure=True,
    doStepIf=antares_guard.should_build,
))

antares_factory.addStep(RequireProperty(
    "antares_version",
    name="Verify Build Reported a Version",
    haltOnFailure=True,
    doStepIf=antares_guard.should_build,
))

antares_factory.addStep(steps.ShellCommand(
    command=[
        "python3",
        os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/common/publish_release.py"),
        "--project", "antares",
        "--tag", util.Interpolate("antares_%(prop:antares_version)s"),
        "--version", util.Property('antares_version'),
        "--dmg", util.Property('antares_dmg_path')
    ],
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/antares"),
    name="Publish Release",
    haltOnFailure=True,
    doStepIf=and_steps(
        lambda step: scheduler_in(step, antares_publish_schedulers),
        antares_guard.should_build,
        lambda step: is_publish_machine(),
    )
))

builder_configs = [
    util.BuilderConfig(name="antares-builder", workernames=["worker1"], factory=antares_factory, project="antares")
]

scheduler_list = [
    daily_scheduler("antares", "antares-builder", branches=["main"]),
    schedulers.ForceScheduler(
        name="antares-force",
        builderNames=["antares-builder"]),
    schedulers.ForceScheduler(
        name="antares-publish",
        builderNames=["antares-builder"])
]
