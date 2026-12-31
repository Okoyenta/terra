#!/usr/bin/env python3
"""The image versions pons's version files protect from the registry clean-up (pons contract
`specs/006-release-pipeline/contracts/registry-cleanup.md`; docs/pons/image-registry.md "What pons relies on").

usage: scripts/pons-protected.py <pons checkout> [ref]     ref defaults to origin/main, else main

For each of pons's environments/staging/versions.yml and environments/prod/versions.yml on <ref>: every
images.<image>.digest now, and per image the digest the entry held immediately before its current value, read
from the file's first-parent history. An entry that never changed has none. Prints one line each:

    fabrica/<image> <digest> <environment> current|previous

And for environments/prod/sites.yml, the hosted sites (docs/pons/hosted-sites.md P5): the digest of every entry whose
image is one of ours, and what the site held before its last change; for a removed site what it held last:

    fabrica/sites <digest> prod current|previous

The same sets as pons's `scripts/versions.py --protected` and `scripts/sites.py --protected`. Reads a public repository; needs git and PyYAML (which
the OCI CLI brings). Exit 0: printed (nothing when no file names an image). 1: the files could not be read: the
clean-up must then delete nothing that run (contract "Failure rule"). 2: wrong usage.
"""

import re
import subprocess
import sys
from pathlib import Path

import yaml

FILES = {"staging": "environments/staging/versions.yml", "prod": "environments/prod/versions.yml"}
DIGEST = re.compile(r"sha256:[0-9a-f]{64}")
IMAGE = re.compile(r"[a-z0-9][a-z0-9-]*")
PREFIX = "fabrica/"
SITES_FILE = "environments/prod/sites.yml"
SITE_IMAGE = re.compile(r"fabrica/sites@(sha256:[0-9a-f]{64})")


class Unreadable(Exception):
    """The message names a file, ref or entry; never anything else."""


def git(checkout, *arguments):
    done = subprocess.run(["git", *arguments], cwd=checkout, capture_output=True, text=True, check=False)  # noqa: S603, S607
    if done.returncode != 0:
        raise Unreadable(f"git {arguments[0]} failed")
    return done.stdout


def ref_of(checkout, ref=None):
    for candidate in [ref] if ref else ["origin/main", "main"]:
        try:
            git(checkout, "rev-parse", "--verify", "--quiet", f"{candidate}^{{commit}}")
        except Unreadable:
            continue
        return candidate
    raise Unreadable(f"{ref or 'origin/main or main'} is not in the checkout")


def digests_at(checkout, commit, name, strict=False):
    """{image: digest} of a version file at a commit. strict: the file must be there and valid (the current one)."""
    exists = git(checkout, "ls-tree", "--name-only", commit, "--", name).strip()
    if not exists:
        if strict:
            raise Unreadable(f"{name} is missing on {commit}")
        return {}
    try:
        data = yaml.safe_load(git(checkout, "show", f"{commit}:{name}"))
    except yaml.YAMLError:
        if strict:
            raise Unreadable(f"{name} is not YAML on {commit}") from None
        return {}
    images = data.get("images") if isinstance(data, dict) else None
    if images is None and isinstance(data, dict) and "images" in data:
        images = {}
    if not isinstance(images, dict):
        if strict:
            raise Unreadable(f"{name} has no images map on {commit}")
        return {}
    found = {}
    for image, entry in images.items():
        digest = entry.get("digest") if isinstance(entry, dict) else None
        if not (isinstance(image, str) and IMAGE.fullmatch(image) and isinstance(digest, str) and DIGEST.fullmatch(digest)):
            if strict:
                raise Unreadable(f"{name}: images.{image} has no valid digest on {commit}")
            continue
        found[image] = digest
    return found


def sites_at(checkout, commit, strict=False):
    """{site: digest} of the sites file at a commit, for images of ours. strict: the file must be there and valid."""
    try:
        data = yaml.safe_load(git(checkout, "show", f"{commit}:{SITES_FILE}"))
        entries = data["sites"]
        found = {name: SITE_IMAGE.fullmatch(str(entry.get("image", ""))) for name, entry in entries.items()}
        # One of ours, but not in the form we know: it may run, so nothing may be deleted.
        if strict and any(m is None and str(entries[n].get("image", "")).startswith(PREFIX) for n, m in found.items()):
            raise Unreadable(f"{SITES_FILE} names an image of ours without a valid digest on {commit}")
    except (yaml.YAMLError, TypeError, KeyError, AttributeError, Unreadable):
        if strict:
            raise Unreadable(f"{SITES_FILE} could not be read on {commit}") from None
        return {}
    return {name: match.group(1) for name, match in found.items() if match}


def protected_sites(checkout, ref):
    commits = git(checkout, "rev-list", "--first-parent", ref, "--", SITES_FILE).split()
    current = sites_at(checkout, ref, strict=True)
    history = [sites_at(checkout, commit) for commit in commits]
    found = {(PREFIX + "sites", digest, "prod", "current") for digest in current.values()}
    for site in {site for held in history for site in held}:
        # Newest first: the first other image is the one before the last change.
        before = next((held[site] for held in history if held.get(site) not in (None, current.get(site))), None)
        if before:
            found.add((PREFIX + "sites", before, "prod", "previous"))
    return found


def protected(checkout, ref=None):
    """[(repository, digest, environment, 'current' | 'previous')], sorted."""
    ref = ref_of(checkout, ref)
    found = []
    for environment, name in FILES.items():
        current = digests_at(checkout, ref, name, strict=True)
        commits = git(checkout, "rev-list", "--first-parent", ref, "--", name).split()
        for image, digest in current.items():
            found.append((PREFIX + image, digest, environment, "current"))
            # Newest first: the first commit holding another value is the one before the entry's last change.
            for commit in commits:
                held = digests_at(checkout, commit, name).get(image)
                if held != digest:
                    if held:
                        found.append((PREFIX + image, held, environment, "previous"))
                    break
    return sorted([*found, *sorted(protected_sites(checkout, ref))], key=lambda line: (line[0], line[2], line[3]))


def main(arguments):
    if len(arguments) not in (1, 2) or not Path(arguments[0]).is_dir():
        print(__doc__, file=sys.stderr)
        return 2
    try:
        lines = protected(Path(arguments[0]), arguments[1] if len(arguments) == 2 else None)
    except Unreadable as error:
        print(f"pons-protected: {error}", file=sys.stderr)
        return 1
    for line in lines:
        print(*line)
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
