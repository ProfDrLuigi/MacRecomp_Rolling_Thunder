#!/bin/bash
# Build the universal Mac wrapper. Running the build requires no game files.
set -euo pipefail
cd "$(dirname "$0")/.."
root=$PWD
build=${THUNDER_BUILD:-"$root/build"}
mkdir -p "$build"
build=$(cd "$build" && pwd)
deps=${THUNDER_DEPS:-"$build/deps"}
mkdir -p "$deps"
deps=$(cd "$deps" && pwd)
export MACOSX_DEPLOYMENT_TARGET=11.0
fetch() {
    local name=$1 url=$2 revision=$3
    if [[ ! -d "$deps/$name/.git" ]]; then
        git clone -q --no-checkout "$url" "$deps/$name"
        git -C "$deps/$name" checkout --detach -q "$revision"
    fi
    if [[ $(git -C "$deps/$name" rev-parse HEAD) != "$revision" ]]; then
        echo "Unexpected dependency revision in $deps/$name" >&2
        exit 1
    fi
}
fetch SDL https://github.com/libsdl-org/SDL.git 4efb4a0d95e8187a77f2574d197e6843e483c5bf
fetch ymfm https://github.com/aaronsgiles/ymfm.git 52955dc5d1f6cd709569d3493bfea954a8addb05
fetch tinycc https://github.com/TinyCC/tinycc.git ec246b34fea6d0ff5851f954194a9cfa392067ce

# Use Apple's libarchive at runtime. Only the public headers are needed to build.
headers=${ARCHIVE_HEADERS:-}
if [[ -z "$headers" ]]; then
    for candidate in /opt/homebrew/opt/libarchive/include /usr/local/opt/libarchive/include; do
        if [[ -f "$candidate/archive.h" ]]; then headers=$candidate; break; fi
    done
fi
if [[ ! -f "$headers/archive.h" ]]; then
    echo "Install libarchive headers or set ARCHIVE_HEADERS to their directory." >&2
    exit 1
fi

cmake -S "$deps/SDL" -B "$build/sdl" -G Ninja -DCMAKE_OSX_ARCHITECTURES='arm64;x86_64' \
    -DCMAKE_OSX_DEPLOYMENT_TARGET=11.0 -DCMAKE_BUILD_TYPE=Release -DSDL_STATIC=ON -DSDL_SHARED=OFF \
    -DSDL_TEST_LIBRARY=OFF -DSDL_TESTS=OFF -DSDL_EXAMPLES=OFF -DSDL_VULKAN=OFF -DSDL_OPENGL=OFF \
    -DSDL_OPENGLES=OFF -DSDL_GPU=OFF -DSDL_RENDER_METAL=ON -DSDL_METAL=ON -DSDL_INSTALL=OFF
cmake --build "$build/sdl" --parallel 8

app="$build/Rolling Thunder.app"
contents="$app/Contents"
mkdir -p "$contents"/{MacOS,Resources,Frameworks}
cp macos/Info.plist "$contents/Info.plist"
cp macos/launcher_art.png "$contents/Resources/"
# Render all Finder and Dock sizes from the same transparent source artwork.
iconset="$build/RollingThunder.iconset"
icon="$build/RollingThunder.icns"
if [[ ! -f "$icon" || macos/Artwork.png -nt "$icon" ]]; then
    mkdir -p "$iconset"
    for side in 16 32 128 256 512; do
        sips -z "$side" "$side" macos/Artwork.png --out "$iconset/icon_${side}x${side}.png" >/dev/null
        sips -z "$((side * 2))" "$((side * 2))" macos/Artwork.png --out "$iconset/icon_${side}x${side}@2x.png" >/dev/null
    done
    iconutil -c icns "$iconset" -o "$icon"
fi
cp "$icon" "$contents/Resources/"
xcrun -sdk macosx metal -std=metal4.0 -mmacosx-version-min=26.0 macos/screen.metal \
    -o "$contents/Resources/screen.metallib"

frameworks=()
for name in AppKit CoreVideo CoreMedia IOKit ForceFeedback Carbon CoreAudio AudioToolbox \
            AVFoundation CoreBluetooth CoreMotion Foundation GameController Metal QuartzCore; do
    frameworks+=(-framework "$name")
done
for arch in arm64 x86_64; do
    tcc="$build/tcc-$arch"
    obj="$build/obj-$arch"
    mkdir -p "$tcc" "$obj"
    (
        cd "$tcc"
        if [[ ! -f config.h ]]; then
            "$deps/tinycc/configure" --cpu="$arch" --cc=clang --config-backtrace=no --config-bcheck=no \
                --extra-cflags="-arch $arch -mmacosx-version-min=11.0 -O2" \
                --extra-ldflags="-arch $arch -mmacosx-version-min=11.0"
        fi
        make -j4 libtcc.a
    )
    flags=(-arch "$arch" -O2 -mmacosx-version-min=11.0 -I"$root/runtime" -I"$root/macos" \
           -I"$deps/SDL/include" -I"$headers" -Werror=unguarded-availability)
    (
        cd "$obj"
        clang -arch "$arch" -mmacosx-version-min=11.0 -dynamiclib -Wl,-force_load,"$tcc/libtcc.a" \
            -install_name @rpath/libtcc.dylib -o libtcc.dylib
        clang "${flags[@]}" -I"$deps/tinycc" -c "$root"/runtime/{main_sdl,menu,crt,upload,romset,machine,video,gamecode,helpers6301,headless}.c
        clang "${flags[@]}" -fobjc-arc -c "$root"/macos/{Launcher,MetalDisplay}.m
        clang++ "${flags[@]}" -std=c++17 -I"$deps/ymfm/src" -c "$root/runtime/sound.cpp" "$deps/ymfm/src/ymfm_opm.cpp"
        core=(romset.o machine.o video.o gamecode.o helpers6301.o sound.o ymfm_opm.o libtcc.dylib -larchive)
        clang++ "${flags[@]}" -o headless headless.o "${core[@]}" -Wl,-rpath,@loader_path
        clang++ "${flags[@]}" -o RollingThunder main_sdl.o menu.o crt.o upload.o Launcher.o MetalDisplay.o \
            "${core[@]}" "$build/sdl/libSDL3.a" -Wl,-rpath,@executable_path/../Frameworks \
            "${frameworks[@]}" -weak_framework CoreHaptics -weak_framework UniformTypeIdentifiers
    )
done
lipo -create "$build"/obj-{arm64,x86_64}/libtcc.dylib -output "$contents/Frameworks/libtcc.dylib"
lipo -create "$build"/obj-{arm64,x86_64}/RollingThunder -output "$contents/MacOS/RollingThunder"
codesign --force --sign - "$contents/Frameworks/libtcc.dylib"
codesign --force --sign - "$app"
codesign --verify --deep --strict "$app"
printf 'Built %s\n' "$app"
