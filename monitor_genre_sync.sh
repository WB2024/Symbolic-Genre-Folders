#!/bin/bash

# =============================================================================
# Configuration — update these to match your setup
# =============================================================================

# Path to the source music library
SOURCE_DIR="/path/to/Music/Sources/Clean"

# Path where the genre-based symlink view is maintained
DEST_DIR="/path/to/Music/Sources/Clean Genres"

# Path to the full-rebuild script (used on service start)
REBUILD_SCRIPT="/usr/local/bin/create_genre_symlinks.sh"

# Path to the log file
LOG_FILE="/var/log/genre-sync.log"

# Depth of library structure under SOURCE_DIR:
#   1 = Flat:     SOURCE_DIR/Artist/
#   2 = Lettered: SOURCE_DIR/Letter/Artist/  (default)
LIBRARY_DEPTH=2

# Number of audio files to sample per artist for genre voting
GENRE_SAMPLE_SIZE=5

# Folder name for artists whose audio files carry no genre tag
UNKNOWN_GENRE_FOLDER="Unknown"

# =============================================================================

# Derived — do not edit
SOURCE_NAME=$(basename "$SOURCE_DIR")

log_message() {
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] $1" | tee -a "$LOG_FILE"
}

# Find all supported audio files within a given directory
find_audio_files() {
    find "$1" -type f \( \
        -name "*.flac" -o -name "*.mp3" -o -name "*.m4a" -o -name "*.ogg" \
        -o -name "*.opus" -o -name "*.aac" -o -name "*.wma" -o -name "*.wav" \
        -o -name "*.aiff" -o -name "*.ape" -o -name "*.wv" \
    \) 2>/dev/null
}

# Extract genre tag from a single audio file
get_genre() {
    local file="$1"
    local genre
    genre=$(ffprobe -v quiet -show_entries format_tags=genre \
        -of default=noprint_wrappers=1:nokey=1 "$file" 2>/dev/null)

    if [ -z "$genre" ] && [[ "$file" == *.flac ]]; then
        genre=$(metaflac --show-tag=GENRE "$file" 2>/dev/null | cut -d= -f2)
    fi

    echo "$genre"
}

# Determine an artist's genre by majority vote across sampled files
get_artist_genre() {
    local artist_path="$1"

    find_audio_files "$artist_path" | head -n "$GENRE_SAMPLE_SIZE" | \
        while read -r file; do get_genre "$file"; done | \
        grep -v '^$' | sort | uniq -c | sort -rn | head -n 1 | \
        sed 's/^[[:space:]]*[0-9]*[[:space:]]*//'
}

# Update symlinks for a single artist
update_artist() {
    local artist_path="$1"  # absolute path to artist directory
    local artist
    artist=$(basename "$artist_path")

    # Derive path relative to SOURCE_DIR for use in the relative symlink target
    local rel_path="${artist_path#$SOURCE_DIR/}"

    log_message "  Updating artist: $artist"

    # Remove any existing symlinks for this artist (genre may have changed)
    find "$DEST_DIR" -type l -name "$artist" -delete

    if ! find_audio_files "$artist_path" | grep -q .; then
        log_message "    No audio files found, removing symlinks for $artist"
        return
    fi

    local genre
    genre=$(get_artist_genre "$artist_path")

    if [ -z "$genre" ]; then
        log_message "    No genre metadata found — placing in '$UNKNOWN_GENRE_FOLDER'"
        genre="$UNKNOWN_GENRE_FOLDER"
    fi

    log_message "    Genre: $genre"

    mkdir -p "$DEST_DIR/$genre"
    ln -sf "../../$SOURCE_NAME/$rel_path" "$DEST_DIR/$genre/$artist"
    log_message "    Updated: $DEST_DIR/$genre/$artist"
}

# =============================================================================

log_message "=== Genre Sync Monitor Starting ==="
log_message "Running initial full rebuild..."
"$REBUILD_SCRIPT" >> "$LOG_FILE" 2>&1
log_message "Initial rebuild complete"

log_message "Monitoring $SOURCE_DIR for changes (incremental mode)..."

inotifywait -m -r -e create -e delete -e moved_to -e moved_from -e attrib \
    --exclude '.*\.(jpg|jpeg|png|gif|txt|lrc|nfo|cue|log|m3u|m3u8|ini|db|pdf)$' \
    --format '%w %f %e' "$SOURCE_DIR" 2>/dev/null | while read -r dirpath filename event
do
    filepath="${dirpath}${filename}"

    if [ "$LIBRARY_DEPTH" -eq 1 ]; then
        # Flat structure: SOURCE_DIR/Artist/...
        if [[ "$filepath" =~ $SOURCE_DIR/([^/]+) ]]; then
            artist="${BASH_REMATCH[1]}"
            artist_path="$SOURCE_DIR/$artist"

            log_message "Change detected: $event - $artist"
            sleep 2

            if [ -d "$artist_path" ]; then
                update_artist "$artist_path"
            else
                log_message "  Artist folder deleted: $artist"
                find "$DEST_DIR" -type l -name "$artist" -delete
            fi
        fi
    else
        # Lettered structure: SOURCE_DIR/Letter/Artist/...
        if [[ "$filepath" =~ $SOURCE_DIR/([^/]+)/([^/]+) ]]; then
            letter="${BASH_REMATCH[1]}"
            artist="${BASH_REMATCH[2]}"
            artist_path="$SOURCE_DIR/$letter/$artist"

            log_message "Change detected: $event - $letter/$artist"
            sleep 2

            if [ -d "$artist_path" ]; then
                update_artist "$artist_path"
            else
                log_message "  Artist folder deleted: $artist"
                find "$DEST_DIR" -type l -name "$artist" -delete
            fi
        fi
    fi
done
