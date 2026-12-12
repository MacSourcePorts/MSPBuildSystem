# Cytadela

# Project with no repository and no new releases: 1.1.0 (2013) is the last.
# The build script downloads the SourceForge tarball itself (checked against
# a known hash) into ~/Documents/GitHub/MacSourcePorts/cytadela, so there's
# no Git step and nothing to poll -- builds are forced by hand.
#
# Cytadela is the GPL conversion of the 1995 Amiga FPS, SDL 1.2
# (sdl12-compat) + SDL_mixer 1.2 + OpenGL. Our macOS changes (the intro and
# outro videos played with libvpx/libvorbis instead of libVLC, config and
# saves in Application Support/Cytadela) are applied by the build script
# from MSPBuildSystem/cytadela/msp-macos.patch. The game data is in the
# tarball and is bundled.

import os
from buildbot.plugins import steps, util, schedulers
from projects.version_guard import scheduler_in, and_steps, is_publish_machine, RequireProperty
from projects.latest_code import make_release_extractor

cytadela_publish_schedulers = {"cytadela-publish"}

project_list = [
    util.Project(name="cytadela", description="Cytadela source port project")
]

change_source_list = []

cytadela_factory = util.BuildFactory()

cytadela_factory.addStep(steps.SetPropertyFromCommand(
    command=["/bin/bash", os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/cytadela/macsourceports_universal2.sh"), "notarize"],
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/cytadela"),
    name="Run Build Script",
    haltOnFailure=True,
    timeout=3600,
    extract_fn=make_release_extractor("cytadela_dmg_path", "cytadela_version"),
))

cytadela_factory.addStep(RequireProperty(
    "cytadela_dmg_path",
    name="Verify Build Produced a DMG",
    haltOnFailure=True,
))

cytadela_factory.addStep(RequireProperty(
    "cytadela_version",
    name="Verify Build Reported a Version",
    haltOnFailure=True,
))

cytadela_factory.addStep(steps.ShellCommand(
    command=[
        "python3",
        os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/common/publish_release.py"),
        "--project", "cytadela",
        "--tag", util.Interpolate("cytadela_%(prop:cytadela_version)s"),
        "--version", util.Property('cytadela_version'),
        "--dmg", util.Property('cytadela_dmg_path')
    ],
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/cytadela"),
    name="Publish Release",
    haltOnFailure=True,
    doStepIf=and_steps(
        lambda step: scheduler_in(step, cytadela_publish_schedulers),
        lambda step: is_publish_machine(),
    )
))

builder_configs = [
    util.BuilderConfig(name="cytadela-builder", workernames=["worker1"], factory=cytadela_factory, project="cytadela")
]

scheduler_list = [
    schedulers.ForceScheduler(
        name="cytadela-force",
        builderNames=["cytadela-builder"]),
    schedulers.ForceScheduler(
        name="cytadela-publish",
        builderNames=["cytadela-builder"])
]
