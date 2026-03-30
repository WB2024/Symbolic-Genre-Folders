#!/bin/bash

# Define paths — update these to match your library location
SOURCE_DIR="/path/to/Music/Sources/Clean"
DEST_DIR="/path/to/Music/Sources/Clean Genres"
REBUILD_SCRIPT="/usr/local/bin/create_genre_symlinks.sh"
LOG_FILE="/var/log/genre-sync.log"

# Function to log with timestamp
log_message() {
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] $1" | tee -a "$LOG_FILE"
}

# Function to get genre from audio file
get_genre() {
    local file="$1"
    genre=$(ffprobe -v quiet -show_entries format_tags=genre -of default=noprint_wrappers=1:nokey=1 "$file" 2>/dev/null)

    if [ -z "$genre" ] && [[ "$file" == *.flac ]]; then
        genre=$(metaflac --show-tag=GENRE "$file" 2>/dev/null | cut -d= -f2)
    fi

    echo "$genre"
}

# Function to update a single artist
update_artist() {
    local artist_path="$1"
    local artist=$(basename "$artist_path")

    log_message "  Updating artist: $artist"

    # Find first audio file
    local sample_file=$(find "$artist_path" -type f \( -name "*.flac" -o -name "*.mp3" -o -name "*.m4a" -o -name "*.ogg" \) 2>/dev/null | head -n 1)

    if [ -z "$sample_file" ]; then
        log_message "    No audio files found, removing symlinks for $artist"
        # Remove any existing symlinks for this artist
        find "$DEST_DIR" -type l -name "$artist" -delete
        return
    fi

    # Get genre
    local genre=$(get_genre "$sample_file")

    if [ -z "$genre" ]; then
        log_message "    No genre metadata found for $artist"
        return
    fi

    log_message "    Genre: $genre"

    # Remove old symlinks for this artist (in case genre changed)
    find "$DEST_DIR" -type l -name "$artist" -delete

    # Create genre directory if needed
    mkdir -p "$DEST_DIR/$genre"

    # Create new symlink with RELATIVE PATH (for Docker compatibility)
    ln -sf "../../Clean/$artist_path" "$DEST_DIR/$genre/$artist"

    log_message "    Updated: $DEST_DIR/$genre/$artist"
}

# Initial full build on startup
log_message "=== Genre Sync Monitor Starting ==="
log_message "Running initial full rebuild..."
"$REBUILD_SCRIPT" >> "$LOG_FILE" 2>&1
log_message "Initial rebuild complete"

# Monitor for changes (incremental updates only)
log_message "Monitoring $SOURCE_DIR for changes (incremental mode)..."

inotifywait -m -r -e create -e delete -e moved_to -e moved_from -e attrib \
    --exclude '.*\.(jpg|png|txt|lrc|nfo|cue|log|m3u|m3u8|ini|db)$' \
    --format '%w %f %e' "$SOURCE_DIR" 2>/dev/null | while read -r dirpath filename event
do
    # Reconstruct full path
    filepath="${dirpath}${filename}"

    # Determine which artist folder was affected
    # Extract the artist path (format: Clean/Letter/Artist/...)

    if [[ "$filepath" =~ $SOURCE_DIR/([^/]+)/([^/]+) ]]; then
        letter="${BASH_REMATCH[1]}"
        artist="${BASH_REMATCH[2]}"
        artist_path="$SOURCE_DIR/$letter/$artist"

        log_message "Change detected: $event - $letter/$artist"

        # Small delay to batch rapid changes
        sleep 2

        # Update only this artist
        if [ -d "$artist_path" ]; then
            update_artist "$artist_path"
        else
            # Artist folder was deleted
            log_message "  Artist folder deleted: $artist"
            find "$DEST_DIR" -type l -name "$artist" -delete
        fi
    fi
done
