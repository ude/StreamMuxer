# StreamMuxer Architecture

## Overview

StreamMuxer follows a simple MVVM-like structure:

- **Views**: SwiftUI components for interaction and display
- **ViewModel**: UI state + orchestration of probe/export actions
- **Services**: process integration with `ffprobe` and `ffmpeg`
- **Models**: typed representation of files, streams, and export sessions

## Main Flow

1. User drops/selects media files.
2. `StreamMuxerViewModel` schedules probing with `ProbeService`.
3. `ProbeService` executes `ffprobe -show_format -show_streams -print_format json`.
4. Parsed streams are mapped into `MediaStream` models.
5. User selects streams in list UI.
6. `MuxService` builds ordered `-map` arguments and executes `ffmpeg` remux.
7. Progress lines from `ffmpeg` are parsed and pushed back to UI.

## Stream Ordering Policy

Before export, selected streams are sorted in fixed groups:

1. video
2. audio
3. subtitle
4. other

This ensures predictable output stream indexes regardless of selection order.

## Output Naming Policy

Default output URL suggestion is generated from the selected source file:

- Same directory as original file
- Filename suffix `_conf`
- Original extension preserved

Example:

- `episode01.mkv` -> `episode01_conf.mkv`

## Security Scope Handling

The app uses `startAccessingSecurityScopedResource()` where needed when reading input/output URLs via system file pickers.

## Error Handling

- Probe errors surface inline per file section in stream list.
- Export errors are shown via alert.
- Missing binaries (`ffprobe`/`ffmpeg`) produce explicit user-facing errors.
