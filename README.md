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

## 📁 Source Library Structure Assumption

The scripts assume your source library follows this structure:

```
Sources/
└── Clean/
    ├── #/
    │   └── 2Pac/
    ├── A/
    │   └── Aphex Twin/
    ├── M/
    │   └── Morrissey/
    └── Various Artists/
```

The genre view is created as a sibling directory:

```
Sources/
├── Clean/          ← Original library (unchanged)
└── Clean Genres/   ← Symlink-based genre view (created by these scripts)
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

## 🚀 Installation

### 1. Copy scripts to `/usr/local/bin`

```bash
cp create_genre_symlinks.sh /usr/local/bin/
cp monitor_genre_sync.sh /usr/local/bin/
chmod +x /usr/local/bin/create_genre_symlinks.sh
chmod +x /usr/local/bin/monitor_genre_sync.sh
```

### 2. Edit paths in both scripts

Open each script and update the `SOURCE_DIR` and `DEST_DIR` variables to match your library paths:

```bash
nano /usr/local/bin/create_genre_symlinks.sh
nano /usr/local/bin/monitor_genre_sync.sh
```

```bash
SOURCE_DIR="/your/path/to/Music/Sources/Clean"
DEST_DIR="/your/path/to/Music/Sources/Clean Genres"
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

Symlinks are created as **relative paths** to ensure they resolve correctly inside Docker containers.

For example:
```
Clean Genres/Rock - Indie/Morrissey → ../../Clean/M/Morrissey
```

To use the genre library inside a Docker container, mount the **parent `Sources` directory** rather than individual subdirectories:

```yaml
volumes:
  - "/your/path/to/Music/Sources:/shared/Music:ro"
```

This ensures both `Clean/` and `Clean Genres/` are accessible under the same mount point, allowing the relative symlinks to resolve correctly.

---

## 📋 How It Works

### `create_genre_symlinks.sh`
1. Deletes the existing `Clean Genres` directory
2. Loops through every letter folder (`A`, `B`, `C`, `#`, `Various Artists`, etc.)
3. For each artist, finds one audio file and reads its `GENRE` metadata tag via `ffprobe`
4. Creates `Clean Genres/{Genre}/{Artist}` as a relative symlink to the original artist folder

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

- **One genre per artist** — the genre tag is read from the first audio file found in the artist folder. All files within an artist folder are assumed to share the same genre tag.
- **Supported formats** — `.flac`, `.mp3`, `.m4a`, `.ogg`
- **Genre tags must exist** — artists without genre metadata are skipped
- **Two-level structure** — the source library must follow `Letter/Artist/` nesting

---

## 📄 Licence

MIT — see [`LICENSE`](LICENSE)
