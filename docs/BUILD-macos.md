# Building the Mac app

The Universal binary targets macOS 11.0 on arm64 and x86_64. The build host needs Xcode 26 or newer with the Metal toolchain, Git, CMake, Ninja and the public libarchive headers. The runtime links to the macOS system libarchive. No ROMs are needed to compile the wrapper.

```sh
brew install cmake ninja libarchive
bash tools/build_macos.sh
```

The script checks out pinned revisions of SDL3, TinyCC and ymfm. It builds both architectures, compiles the Metal 4 shader, generates the Dock icon from `macos/Artwork.png` and signs the app ad hoc. The default output is `build/Rolling Thunder.app`. Set `THUNDER_BUILD` and `THUNDER_DEPS` to use separate build and dependency directories. Use `ARCHIVE_HEADERS` for a custom libarchive header path.

```sh
app="build/Rolling Thunder.app"
codesign --verify --deep --strict "$app"
lipo -archs "$app/Contents/MacOS/RollingThunder"
"$app/Contents/MacOS/RollingThunder" --check "/path/to/rthunder.7z"
```

The two headless executables in `build/obj-arm64` and `build/obj-x86_64` accept a ROM path, frame count and dump interval. Run them in a separate scratch directory. See the [upstream notes](UPSTREAM.md) for replay details.

The release includes the corresponding TinyCC source for the separately linked library. To reproduce it, archive the pinned TinyCC checkout using `git archive` and keep the build script with the source.
