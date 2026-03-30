#!/bin/bash

# Define paths — update these to match your library location
SOURCE_DIR="/path/to/Music/Sources/Clean"
DEST_DIR="/path/to/Music/Sources/Clean Genres"

# Remove old structure if it exists
echo "Removing old genre structure..."
rm -rf "$DEST_DIR"

# Create destination directory
mkdir -p "$DEST_DIR"

# Function to get genre from audio file using ffprobe (from ffmpeg)
get_genre() {
    local file="$1"
    # Try to extract genre metadata using ffprobe
    genre=$(ffprobe -v quiet -show_entries format_tags=genre -of default=noprint_wrappers=1:nokey=1 "$file" 2>/dev/null)

    # If ffprobe doesn't work, try metaflac for FLAC files
    if [ -z "$genre" ] && [[ "$file" == *.flac ]]; then
        genre=$(metaflac --show-tag=GENRE "$file" 2>/dev/null | cut -d= -f2)
    fi

    echo "$genre"
}

# Iterate through all letter directories in Clean
cd "$SOURCE_DIR" || exit 1

for letter_dir in */; do
    # Remove trailing slash
    letter="${letter_dir%/}"

    # Skip if it's not a directory
    [ ! -d "$letter" ] && continue

    echo "Processing letter folder: $letter"

    # Now iterate through each artist within this letter folder
    for artist_dir in "$letter"/*/; do
        # Remove trailing slash and get just the artist name
        artist_path="${artist_dir%/}"
        artist=$(basename "$artist_path")

        # Skip if it's not a directory
        [ ! -d "$artist_path" ] && continue

        echo "  Processing artist: $artist"

        # Find first audio file in artist directory (recursively)
        sample_file=$(find "$artist_path" -type f \( -name "*.flac" -o -name "*.mp3" -o -name "*.m4a" -o -name "*.ogg" \) 2>/dev/null | head -n 1)

        if [ -z "$sample_file" ]; then
            echo "    No audio files found for $artist, skipping..."
            continue
        fi

        # Get genre from the sample file
        genre=$(get_genre "$sample_file")

        if [ -z "$genre" ]; then
            echo "    No genre metadata found for $artist, skipping..."
            continue
        fi

        echo "    Genre: $genre"

        # Create genre directory if it doesn't exist
        mkdir -p "$DEST_DIR/$genre"

        # Create symbolic link with RELATIVE PATH (for Docker compatibility)
        ln -sf "../../Clean/$artist_path" "$DEST_DIR/$genre/$artist"

        echo "    Created symlink: $DEST_DIR/$genre/$artist -> ../../Clean/$artist_path"
    done
done

echo ""
echo "Genre-based symbolic link structure created successfully!"
echo "Location: $DEST_DIR"
