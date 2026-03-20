# Setup and Distribution

## Local Development

```bash
swift build
swift run StreamMuxer
```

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
