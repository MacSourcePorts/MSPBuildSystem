# Stratagus engine games: Wargus (Warcraft II) and War1gus (Warcraft: Orcs
# and Humans)

# Project where we build based on the latest code of three repositories,
# all on master: Wargus/stratagus (the engine), Wargus/wargus and
# Wargus/war1gus. Their last release tags (v3.3.2) are from 2022 and far
# behind. Built and published at most once a day, versioned with the
# engine's version plus the date (3.3.3-20261216) -- see latest_code.py.
#
# One build makes two apps and DMGs, Wargus and War1gus. Our macOS changes
# (the original game files are found in Application Support/Warcraft2 and
# Application Support/Warcraft and converted on first launch by the bundled
# extractor and a minimal ffmpeg; the engine builds its own static
# libraries) are applied by the build script from the patches in
# MSPBuildSystem/stratagus. The game files aren't included.

import os
from buildbot.plugins import steps, util, changes, schedulers
from projects.version_guard import scheduler_in, and_steps, is_publish_machine, RequireProperty
from projects.latest_code import daily_scheduler, version_date_step, version_date_env, make_release_extractor, dmg_args, CommitGuard, last_commit_date_step

stratagus_publish_schedulers = {"Stratagus-daily", "Stratagus-publish"}

# skip the nightly build when the site already has one made since the
# last commit to any of the three repositories -- see CommitGuard in
# latest_code.py
stratagus_guard = CommitGuard("stratagus", force_scheduler_names={"Stratagus-force", "Stratagus-publish"})

# the engine and the two games, cloned side by side; all three have a
# third-party submodule with the libraries they build
stratagus_repos = [
    ("stratagus", "Stratagus"),
    ("wargus", "Wargus"),
    ("war1gus", "War1gus"),
]

project_list = [
    util.Project(name="Stratagus", description="Stratagus engine games (Wargus and War1gus: Warcraft II and Warcraft) source port project")
]

change_source_list = [
    changes.GitPoller(
        repourl=f"https://github.com/Wargus/{repo}.git",
        workdir=os.path.expanduser(f"~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/buildbot/workdirs/Stratagus-{repo}"),
        project="Stratagus",
        branches=["master"],
        pollInterval=3600  # Poll every hour
    )
    for repo, _ in stratagus_repos
]

stratagus_factory = util.BuildFactory()

for repo, name in stratagus_repos:
    stratagus_factory.addStep(steps.Git(
        repourl=f"https://github.com/Wargus/{repo}.git",
        branch='master',
        mode='full',  # Equivalent to 'git fetch' + 'git reset --hard'
        method='clobber',  # Remove untracked files
        workdir=os.path.expanduser(f"~/Documents/GitHub/MacSourcePorts/{repo}"),
        name=f"Git Pull Latest {name} Code",
        alwaysUseLatest=True,
        haltOnFailure=True,
        submodules=True
    ))

stratagus_factory.addStep(version_date_step())
stratagus_factory.addStep(last_commit_date_step(
    *[f"~/Documents/GitHub/MacSourcePorts/{repo}" for repo, _ in stratagus_repos]))

stratagus_factory.addStep(steps.SetPropertyFromCommand(
    command=["/bin/bash", os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/stratagus/macsourceports_universal2.sh"), "notarize"],
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/stratagus"),
    env=version_date_env(),
    name="Run Build Script",
    haltOnFailure=True,
    doStepIf=stratagus_guard.should_build,
    timeout=3600,
    extract_fn=make_release_extractor("stratagus_dmg_paths", "stratagus_version", dmg_count=2),
))

stratagus_factory.addStep(RequireProperty(
    "stratagus_dmg_paths",
    name="Verify Build Produced Both DMGs",
    haltOnFailure=True,
    doStepIf=stratagus_guard.should_build,
))

stratagus_factory.addStep(RequireProperty(
    "stratagus_version",
    name="Verify Build Reported a Version",
    haltOnFailure=True,
    doStepIf=stratagus_guard.should_build,
))

stratagus_factory.addStep(steps.ShellCommand(
    command=[
        "python3",
        os.path.expanduser("~/Documents/GitHub/MacSourcePorts/MSPBuildSystem/common/publish_release.py"),
        "--project", "stratagus",
        "--tag", util.Interpolate("Stratagus_%(prop:stratagus_version)s"),
        "--version", util.Property('stratagus_version'),
        dmg_args("stratagus_dmg_paths"),
    ],
    workdir=os.path.expanduser("~/Documents/GitHub/MacSourcePorts/stratagus"),
    name="Publish Release",
    haltOnFailure=True,
    doStepIf=and_steps(
        lambda step: scheduler_in(step, stratagus_publish_schedulers),
        stratagus_guard.should_build,
        lambda step: is_publish_machine(),
    )
))

builder_configs = [
    util.BuilderConfig(name="Stratagus-builder", workernames=["worker1"], factory=stratagus_factory, project="Stratagus")
]

scheduler_list = [
    daily_scheduler("Stratagus", "Stratagus-builder", branches=["master"]),
    schedulers.ForceScheduler(
        name="Stratagus-force",
        builderNames=["Stratagus-builder"]),
    schedulers.ForceScheduler(
        name="Stratagus-publish",
        builderNames=["Stratagus-builder"])
]
