#!/usr/bin/env python3
"""Rewrite version, url and sha256 lines of Formula/kstep.rb for a new kSTEP release.

Usage (run with `python3 -I`):
    update-formula.py <version> <macos_sha256> <linux_sha256>
        [--macos-url URL] [--linux-url URL] [--formula PATH]
        [--desktop-sha256 SHA] [--desktop-url URL] [--cask PATH] [--allow-downgrade]

With --desktop-sha256 the cask Casks/kstep-desktop.rb is rewritten as well (version, sha256, and the
disable! line is removed). Without it the cask is not touched.
All inputs are validated, and both new file contents are computed, before anything is written. The
download URLs are built here from the version and the fixed repository kstep-lang/kSTEP; a URL passed
in must equal the built one exactly.
Exit codes: 0 updated or unchanged, 1 rejected input or unexpected formula/cask layout.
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


def expected_dmg_url(version):
    return f"https://github.com/{REPO}/releases/download/v{version}/kSTEP-{version}.dmg"


CASK_URL_LINE = '  url "https://github.com/kstep-lang/kSTEP/releases/download/v#{version}/kSTEP-#{version}.dmg"'


def rewrite_formula(text, version_str, new, shas, allow_downgrade):
    # Homebrew reads the version from the URL, so the formula has no version line; the current version is
    # the one in the macOS URL. A stray `version` line, if someone adds one, is kept in step.
    cur = re.search(r"download/v([0-9.]+)/kstep-[0-9.]+-macos-aarch64-native\.zip", text)
    if cur is None:
        die("formula has no macOS download URL")
    old = parse_version(cur.group(1))
    if new < old and not allow_downgrade:
        die(f"refusing to downgrade {cur.group(1)} -> {version_str} (use --allow-downgrade)")

    out, n = re.subn(r'^  version "[^"\n]+"$', lambda _m: f'  version "{version_str}"', text, flags=re.M)
    if n > 1:
        die("expected at most one version line")
    for platform in PLATFORMS:
        pattern = re.compile(
            r'(?P<ind>[ ]+)url "https://github\.com/' + re.escape(REPO) + r'/releases/download/v[0-9.]+/kstep-[0-9.]+-'
            + re.escape(platform) + r'-native\.zip"\n(?P=ind)sha256 "[0-9a-f]{64}"'
        )
        out, n = pattern.subn(
            lambda m, p=platform: f'{m.group("ind")}url "{expected_url(version_str, p)}"\n{m.group("ind")}sha256 "{shas[p]}"',
            out,
        )
        if n != 1:
            die(f"expected exactly one url/sha256 block for {platform}, found {n}")
    return out


def rewrite_cask(text, version_str, new, sha, allow_downgrade):
    versions = re.findall(r'^  version "([^"\n]+)"$', text, flags=re.M)
    if len(versions) != 1:
        die("cask: expected exactly one version line")
    old = parse_version(versions[0])
    if new < old and not allow_downgrade:
        die(f"refusing to downgrade cask {versions[0]} -> {version_str} (use --allow-downgrade)")
    if len(re.findall(r'^  sha256 "[0-9a-f]{64}"$', text, flags=re.M)) != 1:
        die("cask: expected exactly one sha256 line")
    if len(re.findall("^" + re.escape(CASK_URL_LINE) + "$", text, flags=re.M)) != 1:
        die("cask: url line is not the expected one")
    if len(re.findall(r"^  disable! [^\n]*$", text, flags=re.M)) > 1:
        die("cask: expected at most one disable! line")
    out = re.sub(r'^  version "[^"\n]+"$', lambda _m: f'  version "{version_str}"', text, flags=re.M)
    out = re.sub(r'^  sha256 "[0-9a-f]{64}"$', lambda _m: f'  sha256 "{sha}"', out, flags=re.M)
    out = re.sub(r"^  disable! [^\n]*\n(\n)?", "", out, flags=re.M)
    return out


def write_tmp(path, text):
    tmp = path + ".tmp"
    with open(tmp, "w", encoding="utf-8") as fh:
        fh.write(text)
    return tmp


def main(argv):
    ap = argparse.ArgumentParser(prog="update-formula.py")
    ap.add_argument("version")
    ap.add_argument("macos_sha256")
    ap.add_argument("linux_sha256")
    ap.add_argument("--macos-url")
    ap.add_argument("--linux-url")
    here = os.path.dirname(os.path.abspath(__file__))
    ap.add_argument("--formula", default=os.path.join(here, "..", "Formula", "kstep.rb"))
    ap.add_argument("--desktop-sha256")
    ap.add_argument("--desktop-url")
    ap.add_argument("--cask", default=os.path.join(here, "..", "Casks", "kstep-desktop.rb"))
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
    if args.desktop_url is not None and args.desktop_sha256 is None:
        die("--desktop-url requires --desktop-sha256")
    if args.desktop_sha256 is not None:
        if SHA.fullmatch(args.desktop_sha256) is None:
            die("invalid sha256 for the desktop dmg")
        if args.desktop_url is not None and args.desktop_url != expected_dmg_url(args.version):
            die("url for the desktop dmg does not match the expected release URL")

    with open(args.formula, encoding="utf-8") as fh:
        ftext = fh.read()
    ctext = None
    if args.desktop_sha256 is not None:
        try:
            with open(args.cask, encoding="utf-8") as fh:
                ctext = fh.read()
        except OSError:
            die("cask file not readable")

    fout = rewrite_formula(ftext, args.version, new, shas, args.allow_downgrade)
    cout = None
    if ctext is not None:
        cout = rewrite_cask(ctext, args.version, new, args.desktop_sha256, args.allow_downgrade)

    # Every rejection happened above; from here on only writes. Both temp files first, then both renames.
    pending = []
    if fout != ftext:
        pending.append((write_tmp(args.formula, fout), args.formula))
    if cout is not None and cout != ctext:
        pending.append((write_tmp(args.cask, cout), args.cask))
    for tmp, dest in pending:
        os.replace(tmp, dest)

    print("unchanged" if fout == ftext else f"updated to {args.version}")
    if cout is None:
        print("cask skipped (no desktop entry)")
    else:
        print("cask unchanged" if cout == ctext else f"cask updated to {args.version}")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
