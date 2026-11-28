#!/usr/bin/env python3
"""Rewrite version, url and sha256 lines of Formula/kstep.rb for a new kSTEP release.

Usage (run with `python3 -I`):
    update-formula.py <version> <macos_sha256> <linux_sha256>
        [--macos-url URL] [--linux-url URL] [--formula PATH] [--allow-downgrade]

All inputs are validated before anything is written. The download URLs are built here from the
version and the fixed repository kstep-lang/kSTEP; a URL passed in must equal the built one exactly.
Exit codes: 0 updated or unchanged, 1 rejected input or unexpected formula layout.
"""
import argparse
import os
import re
import sys

REPO = "kstep-lang/kSTEP"
SEMVER = re.compile(r"^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$")
SHA = re.compile(r"^[0-9a-f]{64}$")
PLATFORMS = ("macos-aarch64", "linux-x86-64")


def die(msg):
    print("error: " + msg, file=sys.stderr)
    sys.exit(1)


def parse_version(text):
    m = SEMVER.fullmatch(text)
    if m is None:
        die("invalid version")
    return tuple(int(g) for g in m.groups())


def expected_url(version, platform):
    return f"https://github.com/{REPO}/releases/download/v{version}/kstep-{version}-{platform}-native.zip"


def main(argv):
    ap = argparse.ArgumentParser(prog="update-formula.py")
    ap.add_argument("version")
    ap.add_argument("macos_sha256")
    ap.add_argument("linux_sha256")
    ap.add_argument("--macos-url")
    ap.add_argument("--linux-url")
    ap.add_argument("--formula", default=os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "Formula", "kstep.rb"))
    ap.add_argument("--allow-downgrade", action="store_true")
    args = ap.parse_args(argv)

    new = parse_version(args.version)
    shas = {"macos-aarch64": args.macos_sha256, "linux-x86-64": args.linux_sha256}
    given_urls = {"macos-aarch64": args.macos_url, "linux-x86-64": args.linux_url}
    for platform in PLATFORMS:
        if SHA.fullmatch(shas[platform]) is None:
            die(f"invalid sha256 for {platform}")
        if given_urls[platform] is not None and given_urls[platform] != expected_url(args.version, platform):
            die(f"url for {platform} does not match the expected release URL")

    with open(args.formula, encoding="utf-8") as fh:
        text = fh.read()

    # Homebrew reads the version from the URL, so the formula has no version line; the current version is
    # the one in the macOS URL. A stray `version` line, if someone adds one, is kept in step.
    cur = re.search(r"download/v([0-9.]+)/kstep-[0-9.]+-macos-aarch64-native\.zip", text)
    if cur is None:
        die("formula has no macOS download URL")
    old = parse_version(cur.group(1))
    if new < old and not args.allow_downgrade:
        die(f"refusing to downgrade {cur.group(1)} -> {args.version} (use --allow-downgrade)")

    out, n = re.subn(r'^  version "[^"\n]+"$', lambda _m: f'  version "{args.version}"', text, flags=re.M)
    if n > 1:
        die("expected at most one version line")
    for platform in PLATFORMS:
        pattern = re.compile(
            r'(?P<ind>[ ]+)url "https://github\.com/' + re.escape(REPO) + r'/releases/download/v[0-9.]+/kstep-[0-9.]+-'
            + re.escape(platform) + r'-native\.zip"\n(?P=ind)sha256 "[0-9a-f]{64}"'
        )
        out, n = pattern.subn(
            lambda m, p=platform: f'{m.group("ind")}url "{expected_url(args.version, p)}"\n{m.group("ind")}sha256 "{shas[p]}"',
            out,
        )
        if n != 1:
            die(f"expected exactly one url/sha256 block for {platform}, found {n}")

    if out == text:
        print("unchanged")
        return 0
    tmp = args.formula + ".tmp"
    with open(tmp, "w", encoding="utf-8") as fh:
        fh.write(out)
    os.replace(tmp, args.formula)
    print(f"updated to {args.version}")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
