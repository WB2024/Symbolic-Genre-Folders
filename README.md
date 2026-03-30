# 🎵 Symbolic Genre Folders

Automatically organise a music library into a **genre-based directory structure** using symbolic links — with zero additional disk space usage.

Designed for Linux-based media servers (tested on Debian 12), with full compatibility for:
- **SMB/Windows shares**
- **Docker containers** (e.g. Nicotine+, Navidrome)
- **Low-spec hardware** (event-driven, not polling)

---

## 📖 Overview

If your music library is organised alphabetically by artist (e.g. `Clean/M/Morrissey/[1988] Viva Hate`), this tool creates a **parallel genre-based view** of the same files using symlinks:

```
Clean Genres/
├── Hip-Hop/
│   ├── 2Pac/
│   ├── Eminem/
│   └── Public Enemy/
├── Rock - Indie/
│   ├── Morrissey/
│   ├── Smiths, The/
│   └── Pixies/
└── Folk - Classic/
    ├── Dylan, Bob/
    └── Drake, Nick/
```

No files are duplicated — every artist folder is a symlink back to your original library. Genre tags are read directly from the audio file metadata.

---

## 📁 Library Structure

The scripts work with **any folder names and any location** — just set `SOURCE_DIR` and `DEST_DIR` in the configuration block.

The only structural requirement is that `DEST_DIR` must be a **sibling** of `SOURCE_DIR` (i.e. share the same parent directory). This is what keeps the relative symlinks correct inside Docker containers.

Example (folder names are just illustrative):

```
Music/
├── MyLibrary/          ← SOURCE_DIR (original library, unchanged)
└── MyLibrary Genres/   ← DEST_DIR (symlink view, created by these scripts)
```

Within `SOURCE_DIR`, the layout is controlled by `LIBRARY_DEPTH`:

```
# LIBRARY_DEPTH=2 (default) — Letter/Artist/
MyLibrary/
├── #/
│   └── 2Pac/
├── A/
│   └── Aphex Twin/
└── M/
    └── Morrissey/

# LIBRARY_DEPTH=1 — Artist/ (flat)
MyLibrary/
├── 2Pac/
├── Aphex Twin/
└── Morrissey/
```

---

## 🗂️ Files

| File | Description |
|------|-------------|
| `create_genre_symlinks.sh` | Full rebuild script — scans entire library and creates genre symlinks |
| `monitor_genre_sync.sh` | Monitoring service — watches for changes and incrementally updates symlinks |
| `genre-sync.service` | Systemd service unit — runs the monitor automatically on boot |

---

## ⚙️ Requirements

```bash
apt-get install ffmpeg flac inotify-tools
```

| Tool | Purpose |
|------|---------|
| `ffprobe` (from `ffmpeg`) | Reads genre metadata from audio files |
| `metaflac` (from `flac`) | Fallback genre reader for FLAC files |
| `inotifywait` (from `inotify-tools`) | Watches filesystem for changes |

---

## ⚙️ Configuration

Each script has a configuration block at the top. Edit these variables before deploying:

| Variable | Default | Description |
|----------|---------|-------------|
| `SOURCE_DIR` | — | Path to your source music library |
| `DEST_DIR` | — | Path where the genre symlink view will be created |
| `LIBRARY_DEPTH` | `2` | `1` = flat (`Artist/`), `2` = lettered (`Letter/Artist/`) |
| `GENRE_SAMPLE_SIZE` | `5` | Files sampled per artist for genre voting |
| `UNKNOWN_GENRE_FOLDER` | `"Unknown"` | Folder for artists with no genre tags |

---

## 🚀 Installation

### 1. Copy scripts to `/usr/local/bin`

```bash
cp create_genre_symlinks.sh /usr/local/bin/
cp monitor_genre_sync.sh /usr/local/bin/
chmod +x /usr/local/bin/create_genre_symlinks.sh
chmod +x /usr/local/bin/monitor_genre_sync.sh
```

### 2. Edit the configuration block in both scripts

Open each script and update the variables at the top to match your setup:

```bash
nano /usr/local/bin/create_genre_symlinks.sh
nano /usr/local/bin/monitor_genre_sync.sh
```

```bash
SOURCE_DIR="/your/path/to/Music/Sources/Clean"
DEST_DIR="/your/path/to/Music/Sources/Clean Genres"
LIBRARY_DEPTH=2          # 1 = flat Artist/, 2 = Letter/Artist/
GENRE_SAMPLE_SIZE=5      # files sampled per artist for genre voting
UNKNOWN_GENRE_FOLDER="Unknown"  # folder for artists with no genre tags
```

### 3. Install the systemd service

```bash
cp genre-sync.service /etc/systemd/system/
systemctl daemon-reload
systemctl enable genre-sync.service
systemctl start genre-sync.service
```

### 4. Verify it's running

```bash
systemctl status genre-sync.service
tail -f /var/log/genre-sync.log
```

---

## 🔄 Manual Rebuild

If you ever need to manually trigger a full rebuild:

```bash
# Option 1: Run the script directly
/usr/local/bin/create_genre_symlinks.sh

# Option 2: Restart the service (rebuilds on start)
systemctl restart genre-sync.service
```

---

## 🐳 Docker Compatibility

Symlinks are created as **relative paths**, derived from the source folder name automatically — no hardcoding required.

For example, if `SOURCE_DIR` ends in `MyLibrary`:
```
MyLibrary Genres/Rock - Indie/Morrissey → ../../MyLibrary/M/Morrissey
```

To use the genre library inside a Docker container, mount the **parent directory** (the one containing both `SOURCE_DIR` and `DEST_DIR`) rather than either subdirectory individually:

```yaml
volumes:
  - "/your/path/to/Music:/music:ro"
```

This ensures both the source library and the genre view are accessible under the same mount point, allowing the relative symlinks to resolve correctly.

---

## 📋 How It Works

### `create_genre_symlinks.sh`
1. Deletes the existing `Clean Genres` directory
2. Loops through artist folders (depth controlled by `LIBRARY_DEPTH`)
3. For each artist, samples up to `GENRE_SAMPLE_SIZE` audio files and picks the genre by majority vote
4. Artists with no genre tags are placed in `UNKNOWN_GENRE_FOLDER` rather than skipped
5. Creates `Clean Genres/{Genre}/{Artist}` as a relative symlink to the original artist folder

### `monitor_genre_sync.sh`
1. Runs a full rebuild on service start
2. Uses `inotifywait` to watch the `Clean` directory for filesystem events
3. On detecting a change, identifies the affected artist folder
4. Incrementally updates only that artist's symlink (no full rescan needed)
5. Handles artist deletion by removing the corresponding symlink

### `genre-sync.service`
- Systemd unit that runs `monitor_genre_sync.sh` as a persistent background service
- Automatically restarts on failure
- Starts on boot via `multi-user.target`

---

## 📊 Resource Usage

The service is extremely lightweight when idle:

| Metric | Value |
|--------|-------|
| CPU usage (idle) | ~0.0% |
| RAM usage | ~3–5 MB |
| Disk I/O (idle) | None |

`inotifywait` is **event-driven**, not polling — it uses the Linux kernel's `inotify` subsystem and consumes no CPU until a filesystem change occurs.

---

## 📝 Logging

All activity is logged to `/var/log/genre-sync.log`:

```
[2026-03-30 09:51:30] === Genre Sync Monitor Starting ===
[2026-03-30 09:51:30] Running initial full rebuild...
[2026-03-30 09:51:30] Initial rebuild complete
[2026-03-30 09:51:30] Monitoring /your/path/Sources/Clean for changes (incremental mode)...
[2026-03-30 10:15:22] Change detected: CREATE - M/Morrissey
[2026-03-30 10:15:22]   Updating artist: Morrissey
[2026-03-30 10:15:22]     Genre: Rock - Indie
[2026-03-30 10:15:22]     Updated: .../Clean Genres/Rock - Indie/Morrissey
```

---

## ⚠️ Assumptions & Limitations

- **Majority genre per artist** — genre is determined by the most common tag across up to `GENRE_SAMPLE_SIZE` sampled files. Artists with very mixed catalogues may not sort perfectly.
- **Supported formats** — `.flac`, `.mp3`, `.m4a`, `.ogg`, `.opus`, `.aac`, `.wma`, `.wav`, `.aiff`, `.ape`, `.wv`
- **Genre tags missing** — artists with no genre metadata are placed in the `Unknown` folder (configurable via `UNKNOWN_GENRE_FOLDER`) rather than skipped
- **Configurable structure depth** — set `LIBRARY_DEPTH=1` for a flat `Artist/` layout or `LIBRARY_DEPTH=2` (default) for a `Letter/Artist/` layout

---

## 📄 Licence

MIT — see [`LICENSE`](LICENSE)
