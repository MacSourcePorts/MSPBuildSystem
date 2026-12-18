# GNU FreeDink
# FreeDink's last release is 109.6 (2019) and its repository hasn't changed
# since, so the build script works from the release tarball: it downloads
# the source, the freedink-data game files (the full Dink Smallwood game,
# freeware) and the GeneralUser GS soundfont, all checked against known
# hashes, into MSPBuildSystem/freedink/download-cache, and extracts the
# source into ~/Documents/GitHub/MacSourcePorts/freedink. SDL2_gfx comes
# from /usr/local (libraries/sdl2_gfx.sh).
# There's no Git step and nothing to poll -- builds are forced by hand.
#
# Our macOS changes (data, font and translations read from the bundle's
# Resources, saves in Application Support/DinkSmallwood, the bundled
# soundfont for the MIDI music, two fixes for newer SDL2/SDL2_ttf) are
# applied by the build script from MSPBuildSystem/freedink/msp-macos.patch.
# arm64 and x86_64 are configured and built separately and lipo'd.
import os
from buildbot.plugins import steps, util, schedulers
from projects.version_guard import scheduler_in, and_steps, is_publish_machine, RequireProperty
from projects.latest_code import make_release_extractor

freedink_publish_schedulers = {"freedink-publish"}

project_list = [
    util.Project(name="freedink", description="FreeDink source port project")
]

change_source_list = []

freedink_factory = util.BuildFactory()

freedink_factory.addStep(steps.SetPropertyFromCommand(
    command=["/bin/bash", os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/freedink/macsourceports_universal2.sh"), "notarize"],
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/freedink"),
    name="Run Build Script",
    haltOnFailure=True,
    timeout=3600,
    extract_fn=make_release_extractor("freedink_dmg_path", "freedink_version"),
))

freedink_factory.addStep(RequireProperty(
    "freedink_dmg_path",
    name="Verify Build Produced a DMG",
    haltOnFailure=True,
))

freedink_factory.addStep(RequireProperty(
    "freedink_version",
    name="Verify Build Reported a Version",
    haltOnFailure=True,
))

freedink_factory.addStep(steps.ShellCommand(
    command=[
        "python3",
        os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/common/publish_release.py"),
        "--project", "freedink",
        "--tag", util.Interpolate("freedink_%(prop:freedink_version)s"),
        "--version", util.Property('freedink_version'),
        "--dmg", util.Property('freedink_dmg_path')
    ],
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/freedink"),
    name="Publish Release",
    haltOnFailure=True,
    doStepIf=and_steps(
        lambda step: scheduler_in(step, freedink_publish_schedulers),
        lambda step: is_publish_machine(),
    )
))

builder_configs = [
    util.BuilderConfig(name="freedink-builder", workernames=["worker1"], factory=freedink_factory, project="freedink")
]

scheduler_list = [
    schedulers.ForceScheduler(
        name="freedink-force",
        builderNames=["freedink-builder"]),
    schedulers.ForceScheduler(
        name="freedink-publish",
        builderNames=["freedink-builder"])
]
