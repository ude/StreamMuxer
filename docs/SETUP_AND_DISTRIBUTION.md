# Setup and Distribution

## Local Development

```bash
swift build
swift run StreamMuxer
```

## Building a double-clickable app

```bash
scripts/make-app.sh
```

This builds the release binary and assembles `dist/StreamMuxer.app` (Info.plist + ad-hoc code signature). Launch it from Finder or with:

```bash
open dist/StreamMuxer.app
```

To also embed the local `ffmpeg`/`ffprobe` binaries inside the bundle:

```bash
scripts/make-app.sh --bundle-ffmpeg
```

Note: Homebrew ffmpeg links against Homebrew dylibs, so embedded copies only work on machines with those libraries installed. For a truly standalone `.app`, embed static ffmpeg builds instead.

The app is ad-hoc signed, which is enough to run it locally. Distributing it to other machines requires a Developer ID signature + notarization.

## Binary Dependencies

StreamMuxer expects `ffprobe` and `ffmpeg`.

Resolution order:

1. App bundle resources
2. Executable directory
3. Common Homebrew paths
4. `which ffprobe` / `which ffmpeg` with expanded PATH

## Recommended Packaging for end users

To avoid requiring Homebrew in production:

1. Bundle `ffprobe` and `ffmpeg` inside your app package.
2. Verify executable permission bits are preserved.
3. Test the final `.app` on a clean machine account.

## GitHub Repository Setup

After cloning:

```bash
swift build
```

If probe/export fails due to binaries, install ffmpeg:

```bash
brew install ffmpeg
```

Or embed binaries in the app bundle for a self-contained distribution.
