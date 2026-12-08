# cache-cleaner

Routinely clears old caches to free disk space, with safety guards so you never
accidentally delete something you still need.

## Why

Caches (`.cache`, `.local/share`, `target/`, `node_modules/.cache`, …) grow
silently and can consume tens of gigabytes. This script removes only files
older than a threshold you choose, skips protected folders, and defaults to a
dry-run so you can review before anything is deleted.

## Features

* **Age threshold** — only removes files older than N days (default 30)
* **Dry-run by default** — shows what *would* be removed without deleting
* **Exclusion list** — `work`, `Meta`, and `pipx` are never touched
* **Contents-only cleanup** — empties cache folders but keeps the folders so apps can regenerate them
* **Human-readable report** — total bytes that would be / were freed

## Installation

```bash
git clone https://github.com/teycir/cache-cleaner.git
cd cache-cleaner
chmod +x cache-cleaner.sh
```

## Usage

```bash
# Dry-run (safe — nothing is deleted)
./cache-cleaner.sh

# Actually delete files older than 30 days
./cache-cleaner.sh --execute

# Delete files older than 7 days
./cache-cleaner.sh --execute --days 7

# Custom scan root
./cache-cleaner.sh --root /home/teycir --execute
```

### Options

| Option | Description |
|--------|-------------|
| `--execute` | Actually delete files (default is dry-run) |
| `--days N` | Only consider files older than N days (default: 30) |
| `--root PATH` | Root directory to scan (default: `$HOME`) |
| `-v` | Verbose output |
| `-h` | Show help |

## Routine cleanup (cron)

Run weekly to keep disk usage in check:

```bash
# Every Sunday at 3 AM, delete caches older than 30 days
0 3 * * 0 /home/teycir/Repos/cache-cleaner/cache-cleaner.sh --execute --days 30 >> /home/teycir/Repos/cache-cleaner/cache-cleaner.log 2>&1
```

## Safety

The following paths are **never** deleted (exclusion list):

* `$HOME/work`
* `$HOME/Meta`
* `$HOME/.local/share/pipx`

You can edit the `EXCLUDE` array in `cache-cleaner.sh` to protect more folders.

## License

MIT