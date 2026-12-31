# hode (Heart of Darkness)

# Project whose repository is archived on GitHub: nothing will change, so
# there's nothing to poll and builds are forced by hand. Built from the last
# code on main, which is the last release (0.2.9g).
#
# Our macOS changes (Application Support/HeartOfDarkness, the installer and disc
# images read directly, window and fullscreen fixes) are applied by the build
# script from MSPBuildSystem/hode/msp-macos.patch. SDL2 comes from /usr/local.
# The player supplies the game data.

import os
from buildbot.plugins import steps, util, schedulers
from projects.version_guard import scheduler_in, and_steps, is_publish_machine, RequireProperty
from projects.latest_code import make_release_extractor

hode_publish_schedulers = {"hode-publish"}

project_list = [
    util.Project(name="hode", description="hode (Heart of Darkness) source port project")
]

change_source_list = []

hode_factory = util.BuildFactory()

hode_factory.addStep(steps.Git(
    repourl='https://github.com/cyxx/hode.git',
    branch='main',
    mode='full',  # Equivalent to 'git fetch' + 'git reset --hard'
    method='clobber',  # Remove untracked files
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/hode"),
    name="Git Pull Latest hode Code",
    alwaysUseLatest=True,
    haltOnFailure=True
))

hode_factory.addStep(steps.SetPropertyFromCommand(
    command=["/bin/bash", os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/hode/macsourceports_universal2.sh"), "notarize"],
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/hode"),
    name="Run Build Script",
    haltOnFailure=True,
    timeout=3600,
    extract_fn=make_release_extractor("hode_dmg_path", "hode_version"),
))

hode_factory.addStep(RequireProperty(
    "hode_dmg_path",
    name="Verify Build Produced a DMG",
    haltOnFailure=True,
))

hode_factory.addStep(RequireProperty(
    "hode_version",
    name="Verify Build Reported a Version",
    haltOnFailure=True,
))

hode_factory.addStep(steps.ShellCommand(
    command=[
        "python3",
        os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/common/publish_release.py"),
        "--project", "hode",
        "--tag", util.Interpolate("hode_%(prop:hode_version)s"),
        "--version", util.Property('hode_version'),
        "--dmg", util.Property('hode_dmg_path')
    ],
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/hode"),
    name="Publish Release",
    haltOnFailure=True,
    doStepIf=and_steps(
        lambda step: scheduler_in(step, hode_publish_schedulers),
        lambda step: is_publish_machine(),
    )
))

builder_configs = [
    util.BuilderConfig(name="hode-builder", workernames=["worker1"], factory=hode_factory, project="hode")
]

scheduler_list = [
    schedulers.ForceScheduler(
        name="hode-force",
        builderNames=["hode-builder"]),
    schedulers.ForceScheduler(
        name="hode-publish",
        builderNames=["hode-builder"])
]
