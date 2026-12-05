#!/usr/bin/env python3
"""
nexus-delete-dupes.py — Delete duplicate files from czkawka JSON output.

Usage:
  python3 nexus-delete-dupes.py <json_file> [--dry-run] [--only-in <path>]

Options:
  --dry-run         Print what would be deleted, don't delete anything (DEFAULT)
  --delete          Actually delete files
  --only-in <path>  Only delete duplicates whose path starts with <path>
                    e.g. --only-in /home/user/NeXuS/mnt/backup

Examples:
  # See what would be deleted (safe preview):
  python3 nexus-delete-dupes.py ~/results_duplicates_compact.json

  # Only delete dupes on the backup drive (dry-run):
  python3 nexus-delete-dupes.py ~/results_duplicates_compact.json --only-in /home/user/NeXuS/mnt/backup

  # Actually delete dupes on the backup drive:
  python3 nexus-delete-dupes.py ~/results_duplicates_compact.json --only-in /home/user/NeXuS/mnt/backup --delete
"""

import json
import os
import sys
from pathlib import Path

def human_size(n):
    for unit in ('B','KB','MB','GB','TB'):
        if n < 1024:
            return f"{n:.1f} {unit}"
        n /= 1024
    return f"{n:.1f} PB"

def main():
    args = sys.argv[1:]
    if not args or args[0] in ('-h', '--help'):
        print(__doc__)
        sys.exit(0)

    json_file = args[0]
    dry_run   = '--delete' not in args
    only_in   = None
    if '--only-in' in args:
        idx = args.index('--only-in')
        only_in = os.path.expanduser(args[idx + 1])

    if dry_run:
        print("DRY RUN — nothing will be deleted (pass --delete to actually remove files)\n")
    else:
        print("LIVE DELETE MODE\n")

    with open(os.path.expanduser(json_file)) as f:
        data = json.load(f)

    to_delete = []
    total_size = 0

    for size_key, groups in data.items():
        for group in groups:
            # group = [primary_file, [dup1, dup2, ...]]
            if len(group) < 2:
                continue
            primary   = group[0] if isinstance(group[0], dict) else {}
            dupes_raw = group[1] if isinstance(group[1], list) else []

            # Collect all files in this group (primary + duplicates)
            all_files = []
            if primary.get('path'):
                all_files.append(primary)
            all_files.extend(dupes_raw)

            if only_in:
                on_target  = [f for f in all_files if f.get('path','').startswith(only_in)]
                off_target = [f for f in all_files if not f.get('path','').startswith(only_in)]

                if not on_target:
                    continue  # nothing on target drive

                if off_target:
                    # Safe: copies exist outside target — delete ALL copies on target
                    for f in on_target:
                        to_delete.append((f['path'], f.get('size', 0)))
                        total_size += f.get('size', 0)
                else:
                    # All copies are on target — keep oldest, delete rest
                    sorted_files = sorted(on_target, key=lambda f: f.get('modified_date', 0))
                    for f in sorted_files[1:]:
                        to_delete.append((f['path'], f.get('size', 0)))
                        total_size += f.get('size', 0)
            else:
                # No filter — delete all duplicates (not the primary)
                for dup in dupes_raw:
                    path = dup.get('path', '')
                    size = dup.get('size', 0)
                    to_delete.append((path, size))
                    total_size += size

    if not to_delete:
        print("No duplicates found matching criteria.")
        return

    print(f"Found {len(to_delete):,} duplicate files to delete")
    print(f"Space to recover: {human_size(total_size)}\n")

    SAFE_PREFIX = only_in or ""

    deleted = 0
    errors  = 0
    skipped = 0
    for path, size in to_delete:
        # Resolve symlinks — never delete outside the target drive
        real = os.path.realpath(path)
        if SAFE_PREFIX and not real.startswith(SAFE_PREFIX):
            print(f"  SKIP (symlink escape): {path} -> {real}")
            skipped += 1
            continue
        if dry_run:
            print(f"  WOULD DELETE: {path}  ({human_size(size)})")
        else:
            try:
                os.remove(path)
                print(f"  DELETED: {path}  ({human_size(size)})")
                deleted += 1
            except Exception as e:
                print(f"  ERROR: {path}: {e}")
                errors += 1

    print()
    if dry_run:
        print(f"Dry run complete. Run with --delete to remove {len(to_delete):,} files ({human_size(total_size)}).")
        if skipped:
            print(f"WARNING: {skipped} files skipped (symlink escape — would have touched files outside target).")
    else:
        print(f"Done. Deleted: {deleted:,}  Skipped: {skipped:,}  Errors: {errors:,}  Space freed: {human_size(total_size)}")

if __name__ == '__main__':
    main()
