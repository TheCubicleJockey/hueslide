#!/bin/bash
# Builds and signs the release APKs so that F-Droid can reproduce them.
#
#   tool/release_build.sh v0.1.0 [OUTDIR]
#
# Dart's AOT output embeds the build path, so this maps the paths used by
# F-Droid's buildserver (/home/vagrant/build/...) onto a work folder with
# bubblewrap (no root needed) and runs the same commands as the recipe in
# fdroid/. One APK per ABI. The tag must already be pushed.
#
# Needs: bwrap, ~/flutter at the version in the recipe, ~/Android/Sdk,
# ~/Android/jdk, and the release key in ~/Android/keys.
set -euo pipefail
TAG=$1
APP=io.github.thecubiclejockey.hueslide
W=${XDG_CACHE_HOME:-$HOME/.cache}/hueslide-fdroid/$TAG
OUT=${2:-$W/out}
KEYS=$HOME/Android/keys
BT=$HOME/Android/Sdk/build-tools/36.0.0

rm -rf "$W/home/build"
mkdir -p "$W/home/build/srclib/flutter" "$W/home/.gradle" "$OUT"
echo "org.gradle.daemon=false" > "$W/home/.gradle/gradle.properties"
git -c advice.detachedHead=false clone -q --branch "$TAG" \
  https://github.com/TheCubicleJockey/hueslide.git "$W/home/build/$APP"

for pair in armeabi-v7a:android-arm arm64-v8a:android-arm64 x86_64:android-x64; do
  abi=${pair%%:*} platform=${pair##*:}
  bwrap --dev-bind / / --unshare-pid --proc /proc --die-with-parent \
    --tmpfs /home --tmpfs /opt \
    --bind "$HOME" "$HOME" --bind "$W/home" /home/vagrant \
    --bind "$HOME/flutter" /home/vagrant/build/srclib/flutter \
    --bind "$HOME/Android/Sdk" /opt/android-sdk \
    --setenv HOME /home/vagrant --setenv GRADLE_USER_HOME /home/vagrant/.gradle \
    --setenv JAVA_TOOL_OPTIONS -Duser.home=/home/vagrant \
    --setenv ANDROID_HOME /opt/android-sdk --setenv ANDROID_SDK_ROOT /opt/android-sdk \
    --setenv JAVA_HOME "$HOME/Android/jdk" --setenv PATH "$HOME/Android/jdk/bin:/usr/bin:/bin" \
    --chdir "/home/vagrant/build/$APP" \
    bash -c '
      set -euo pipefail
      F=/home/vagrant/build/srclib/flutter/bin/flutter
      git checkout -q -f; git clean -qfdx
      sed -i -e "/signingConfig = /d" android/app/build.gradle.kts
      export PUB_CACHE=$(pwd)/.pub-cache
      $F config --no-analytics --no-enable-hcpp
      $F pub get --enforce-lockfile
      $F build apk --release --split-per-abi --target-platform="$1"
    ' _ "$platform"
  cp "$W/home/build/$APP/build/app/outputs/flutter-apk/app-$abi-release.apk" "$OUT/unsigned-$abi.apk"
  # --alignment-preserved: otherwise apksigner re-aligns the native libraries
  # and the signature no longer fits F-Droid's unsigned build.
  PATH=$HOME/Android/jdk/bin:$PATH "$BT/apksigner" sign --alignment-preserved true \
    --ks "$KEYS/hueslide-release.jks" --ks-pass "file:$KEYS/hueslide-release.pass" \
    --ks-key-alias hueslide --out "$OUT/hueslide-$TAG-$abi.apk" "$OUT/unsigned-$abi.apk"
done
rm -f "$OUT"/*.idsig
(cd "$OUT" && sha256sum hueslide-*.apk)
