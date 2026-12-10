"""Add directories to this Mac's Spotlight exclusion list.

nix-darwin production activation runs this as root:

  macos-spotlight-exclusions [--plist PLIST] PATH...

PLIST is the boot volume's Spotlight configuration,
/System/Volumes/Data/.Spotlight-V100/VolumeConfiguration.plist. Paths in its
`Exclusions` array leave the index, and with it every search result. The
array is merged, never replaced, so entries added in System Settings >
Spotlight > Search Privacy stay; only the paths that are missing get added,
each announced with one line, and a run that finds them all prints nothing.

Spotlight reads the file when mds starts, so a changed list restarts mds once
to apply it without waiting for a reboot. A missing or unreadable plist, a
write macOS refuses, or a failed restart prints one warning and exits 0, so
the switch goes on.
"""
import argparse
import os
import plistlib
import shutil
import subprocess
import sys

NAME = 'macos-spotlight-exclusions'
PLIST = '/System/Volumes/Data/.Spotlight-V100/VolumeConfiguration.plist'
BINARY_MAGIC = b'bplist00'
TIMEOUT = 30


def say(message):
    print(f'{NAME}: {message}', file=sys.stderr)


def excluded_paths(exclusions):
    """Yield the path each entry names.

    System Settings writes a plain string; some macOS releases wrote a
    dictionary with `path` and `pathType`. Both forms are read, so a merge
    never duplicates an entry and never drops one it does not own.
    """
    for entry in exclusions:
        if isinstance(entry, str):
            yield entry
        elif isinstance(entry, dict) and isinstance(entry.get('path'), str):
            yield entry['path']


def add(paths, plist):
    """Merge paths into the plist and return the ones that were missing."""
    with open(plist, 'rb') as handle:
        raw = handle.read()
    document = plistlib.loads(raw)
    exclusions = document.setdefault('Exclusions', [])
    if not isinstance(exclusions, list):
        raise ValueError('Exclusions is not an array')
    known = set(excluded_paths(exclusions))
    added = [path for path in paths if path not in known]
    if not added:
        return []
    exclusions.extend(added)
    fmt = plistlib.FMT_BINARY if raw.startswith(BINARY_MAGIC) else plistlib.FMT_XML
    before = os.stat(plist)
    temporary = f'{plist}.new'
    with open(temporary, 'wb') as handle:
        handle.write(plistlib.dumps(document, fmt=fmt, sort_keys=False))
    os.chmod(temporary, before.st_mode & 0o7777)
    try:
        os.chown(temporary, before.st_uid, before.st_gid)
    except OSError:
        # Only root can give the file back to mds's account, which is how the
        # file arrives; the switch's own root can read it either way.
        pass
    os.replace(temporary, plist)
    return added


def restart():
    killall = shutil.which('killall')
    if killall is None:
        say('warning: killall is not on PATH; the exclusions apply when macOS next mounts the volume')
        return
    try:
        subprocess.run(
            [killall, 'mds'],
            check=True,
            timeout=TIMEOUT,
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
        )
    except (subprocess.SubprocessError, OSError):
        say('warning: could not restart mds; the exclusions apply when macOS next mounts the volume')


def main(argv):
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument('--plist', default=PLIST)
    parser.add_argument('paths', nargs='+')
    options = parser.parse_args(argv)
    for path in options.paths:
        if not os.path.isabs(path):
            parser.error(f'not an absolute path: {path}')
    try:
        added = add(options.paths, options.plist)
    except FileNotFoundError:
        say(f'warning: {options.plist} is missing; nothing to exclude')
        return 0
    except (OSError, ValueError, plistlib.InvalidFileException) as problem:
        say(f'warning: cannot update {options.plist}: {problem}')
        return 0
    if added:
        for path in added:
            say(f'excluded {path}')
        restart()
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
