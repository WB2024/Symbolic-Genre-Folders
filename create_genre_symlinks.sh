#!/bin/bash

# =============================================================================
# Configuration — update these to match your setup
# =============================================================================

# Path to the source music library
SOURCE_DIR="/path/to/Music/Sources/Clean"

# Path where the genre-based symlink view will be created
DEST_DIR="/path/to/Music/Sources/Clean Genres"

# Depth of library structure under SOURCE_DIR:
#   1 = Flat:     SOURCE_DIR/Artist/
#   2 = Lettered: SOURCE_DIR/Letter/Artist/  (default)
LIBRARY_DEPTH=2

# Number of audio files to sample per artist for genre voting
# Higher = more accurate but slower for large libraries
GENRE_SAMPLE_SIZE=5

# Folder name for artists whose audio files carry no genre tag
UNKNOWN_GENRE_FOLDER="Unknown"

# =============================================================================

# Derived — do not edit
SOURCE_NAME=$(basename "$SOURCE_DIR")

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

    # Fallback: use metaflac for FLAC files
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

# Process a single artist: determine genre and create symlink
# artist_path must be relative to SOURCE_DIR (script cds there before calling)
process_artist() {
    local artist_path="$1"
    local artist
    artist=$(basename "$artist_path")

    echo "  Processing artist: $artist"

    if ! find_audio_files "$artist_path" | grep -q .; then
        echo "    No audio files found, skipping..."
        return
    fi

    local genre
    genre=$(get_artist_genre "$artist_path")

    if [ -z "$genre" ]; then
        echo "    No genre metadata found — placing in '$UNKNOWN_GENRE_FOLDER'"
        genre="$UNKNOWN_GENRE_FOLDER"
    fi

    echo "    Genre: $genre"

    mkdir -p "$DEST_DIR/$genre"
    ln -sf "../../$SOURCE_NAME/$artist_path" "$DEST_DIR/$genre/$artist"
    echo "    Created symlink: $DEST_DIR/$genre/$artist -> ../../$SOURCE_NAME/$artist_path"
}

# =============================================================================

echo "Removing old genre structure..."
rm -rf "$DEST_DIR"
mkdir -p "$DEST_DIR"

cd "$SOURCE_DIR" || exit 1

if [ "$LIBRARY_DEPTH" -eq 1 ]; then
    # Flat structure: SOURCE_DIR/Artist/
    for artist_dir in */; do
        artist_path="${artist_dir%/}"
        [ ! -d "$artist_path" ] && continue
        process_artist "$artist_path"
    done
else
    # Lettered structure: SOURCE_DIR/Letter/Artist/
    for letter_dir in */; do
        letter="${letter_dir%/}"
        [ ! -d "$letter" ] && continue
        echo "Processing letter folder: $letter"
        for artist_dir in "$letter"/*/; do
            artist_path="${artist_dir%/}"
            [ ! -d "$artist_path" ] && continue
            process_artist "$artist_path"
        done
    done
fi

echo ""
echo "Genre-based symbolic link structure created successfully!"
echo "Location: $DEST_DIR"
