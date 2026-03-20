# StreamMuxer

A native macOS desktop app to inspect streams from MKV/MP4 files and remux selected streams into a new output file.

## Project Home

StreamMuxer is designed for quick, practical media stream operations:

- Drag and drop one or more files (`.mkv`, `.mp4`, `.mov`)
- Inspect all streams grouped by source file
- Expand stream rows to see quality/technical metadata
- Select streams and remux into a new container
- Keep output ordering as: **video -> audio -> subtitles -> other**

## Features

- Native SwiftUI macOS app (`macOS 13+`)
- Stream probing with `ffprobe`
- Remuxing with `ffmpeg` (`-c copy`)
- Export progress bar with live percentage
- Per-row expandable stream details
- Better quality hints for video (bitrate, profile/level, color metadata, SAR/DAR, refs, B-frames, and more)
- Default output suggestion based on source file:
  - same folder
  - `<original_name>_conf.<original_extension>`

## Requirements

- macOS 13+
- `ffprobe` and `ffmpeg` available either:
  - embedded in app bundle, or
  - installed in system (Homebrew supported)

The app checks common Homebrew paths automatically (`/opt/homebrew/bin`, `/usr/local/bin`, etc).

## Quick Start

```bash
cd StreamMuxer
swift build
swift run StreamMuxer
```

You can also open the folder in Xcode and run the `StreamMuxer` target.

## Usage

1. Add files via drag-and-drop or the file picker.
2. Wait for stream analysis to complete.
3. Select desired streams.
4. Review output path (auto-suggested, editable).
5. Export to remux streams into a new file.

## Output Mapping Rules

During export, selected streams are always reordered before muxing:

1. Video streams
2. Audio streams
3. Subtitle streams
4. Other streams

This guarantees deterministic output stream layout.

## Bundling ffmpeg/ffprobe in the app

To distribute StreamMuxer without external runtime dependencies:

1. Provide `ffmpeg` and `ffprobe` binaries.
2. Embed them in app resources (for example under `Resources/bin`).
3. Ensure they are copied to the final `.app` bundle during build.

If not embedded, the app falls back to system paths.

## Project Structure

```text
StreamMuxer/
  Sources/StreamMuxer/
    App/        # app entry + main views/view model
    Models/     # media file/stream/export models
    Services/   # ffprobe + ffmpeg integration
    Views/      # UI components
    Resources/  # runtime resources
```

## Documentation

Additional technical docs:

- [Architecture](docs/ARCHITECTURE.md)
- [Setup and Distribution](docs/SETUP_AND_DISTRIBUTION.md)

## License

No license file has been added yet. Add one before public/commercial redistribution.
