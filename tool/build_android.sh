#!/usr/bin/env bash
set -euo pipefail

android_sdk=""
for wrapper in /nix/store/*-androidsdk; do
  candidate="$wrapper/libexec/android-sdk"
  if [[ -d "$candidate/platforms/android-36" &&
        -d "$candidate/build-tools/36.0.0" &&
        -d "$candidate/ndk/28.2.13676358" ]]; then
    android_sdk="$candidate"
    break
  fi
done

if [[ -z "$android_sdk" ]]; then
  echo "未在 /nix/store 中找到包含 API 36、Build Tools 36 和 NDK 28.2 的 Android SDK。" >&2
  exit 1
fi

android_cmake=""
for wrapper in /nix/store/*-android-sdk-cmake-3.22.1; do
  candidate="$wrapper/libexec/android-sdk/cmake"
  if [[ -x "$candidate/3.22.1/bin/cmake" ]]; then
    android_cmake="$candidate"
    break
  fi
done

if [[ -z "$android_cmake" ]]; then
  echo "未在 /nix/store 中找到 Android SDK CMake 3.22.1。" >&2
  exit 1
fi

java_home=""
for candidate in /nix/store/*-openjdk-21.*; do
  if [[ -x "$candidate/bin/java" ]]; then
    java_home="$candidate"
    break
  fi
done

if [[ -z "$java_home" ]]; then
  echo "未在 /nix/store 中找到可用的 JDK 21。" >&2
  exit 1
fi

build_cache="${ATWILL_LIST_BUILD_CACHE:-/tmp/atwill-list-android-build}"
mkdir -p "$build_cache"

android_home="$build_cache/android-sdk"
mkdir -p "$android_home/ndk"
ln -sfn "$android_sdk/platforms" "$android_home/platforms"
ln -sfn "$android_sdk/build-tools" "$android_home/build-tools"
ln -sfn "$android_sdk/platform-tools" "$android_home/platform-tools"
ln -sfn "$android_sdk/licenses" "$android_home/licenses"
ln -sfn "$android_cmake" "$android_home/cmake"
ln -sfn "$android_sdk/ndk/28.2.13676358" "$android_home/ndk/28.2.13676358"

export ANDROID_HOME="$android_home"
export ANDROID_SDK_ROOT="$android_home"
export ANDROID_NDK_HOME="$android_home/ndk/28.2.13676358"
export NIX_AAPT2_BINARY_PATH="$android_home/build-tools/36.0.0/aapt2"
export JAVA_HOME="$java_home"
export GRADLE_USER_HOME="$build_cache/gradle"
export ANDROID_USER_HOME="$build_cache/android"
export XDG_CACHE_HOME="$build_cache/xdg-cache"

if command -v flutter >/dev/null 2>&1 &&
   command -v gradle >/dev/null 2>&1; then
  flutter build apk --release
  cp build/app/outputs/flutter-apk/app-release.apk build/v3.1.apk
else
  exec nix-shell -p flutter gradle_9 --run "$0"
fi
