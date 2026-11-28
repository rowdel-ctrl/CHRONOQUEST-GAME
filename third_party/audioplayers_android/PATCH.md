# Patch to audioplayers_android 5.3.0

Copied from pub.dev unchanged, then two changes in
`android/src/main/kotlin/xyz/luan/audioplayers/player/MediaPlayerWrapper.kt`:

- `prepare()` ignores an IllegalStateException from `prepareAsync()`.
- `isLiveStream()` ignores an IllegalStateException while reading the length.

Why: on 2026-11-28 the game closed by itself four times on one phone (Redmi 24069PC21G). Every crash
was the same: a sound effect finished, `WrappedPlayer.onCompletion()` -> `stop()` -> `prepare()`
-> `MediaPlayer.prepareAsync()` threw on the main thread, which Android treats as a crash.

To go back to the pub.dev copy, remove `dependency_overrides` from pubspec.yaml and run `flutter pub get`.
