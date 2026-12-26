# f2bgl (Fade to Black)

# Project whose repository is archived on GitHub: nothing will change, so
# there's nothing to poll and builds are forced by hand. Built from the last
# code on master, which is a few commits after the last tag (0.3.1) and says
# it's that version.
#
# Our macOS changes (Application Support/FadeToBlack, disc images read
# directly, no FluidSynth, fullscreen and music fixes) are applied by the build
# script from MSPBuildSystem/f2bgl/msp-macos.patch. SDL2 and WildMidi come from
# /usr/local. The player supplies the game data.

import os
from buildbot.plugins import steps, util, schedulers
from projects.version_guard import scheduler_in, and_steps, is_publish_machine, RequireProperty
from projects.latest_code import make_release_extractor

f2bgl_publish_schedulers = {"f2bgl-publish"}

project_list = [
    util.Project(name="f2bgl", description="f2bgl (Fade to Black) source port project")
]

change_source_list = []

f2bgl_factory = util.BuildFactory()

f2bgl_factory.addStep(steps.Git(
    repourl='https://github.com/cyxx/f2bgl.git',
    branch='master',
    mode='full',  # Equivalent to 'git fetch' + 'git reset --hard'
    method='clobber',  # Remove untracked files
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/f2bgl"),
    name="Git Pull Latest f2bgl Code",
    alwaysUseLatest=True,
    haltOnFailure=True
))

f2bgl_factory.addStep(steps.SetPropertyFromCommand(
    command=["/bin/bash", os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/f2bgl/macsourceports_universal2.sh"), "notarize"],
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/f2bgl"),
    name="Run Build Script",
    haltOnFailure=True,
    timeout=3600,
    extract_fn=make_release_extractor("f2bgl_dmg_path", "f2bgl_version"),
))

f2bgl_factory.addStep(RequireProperty(
    "f2bgl_dmg_path",
    name="Verify Build Produced a DMG",
    haltOnFailure=True,
))

f2bgl_factory.addStep(RequireProperty(
    "f2bgl_version",
    name="Verify Build Reported a Version",
    haltOnFailure=True,
))

f2bgl_factory.addStep(steps.ShellCommand(
    command=[
        "python3",
        os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/common/publish_release.py"),
        "--project", "f2bgl",
        "--tag", util.Interpolate("f2bgl_%(prop:f2bgl_version)s"),
        "--version", util.Property('f2bgl_version'),
        "--dmg", util.Property('f2bgl_dmg_path')
    ],
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/f2bgl"),
    name="Publish Release",
    haltOnFailure=True,
    doStepIf=and_steps(
        lambda step: scheduler_in(step, f2bgl_publish_schedulers),
        lambda step: is_publish_machine(),
    )
))

builder_configs = [
    util.BuilderConfig(name="f2bgl-builder", workernames=["worker1"], factory=f2bgl_factory, project="f2bgl")
]

scheduler_list = [
    schedulers.ForceScheduler(
        name="f2bgl-force",
        builderNames=["f2bgl-builder"]),
    schedulers.ForceScheduler(
        name="f2bgl-publish",
        builderNames=["f2bgl-builder"])
]
