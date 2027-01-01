# Quiver Launcher

Use the macOS Universal release from [MacRecomp_Rolling_Thunder](https://github.com/ProfDrLuigi/MacRecomp_Rolling_Thunder/releases/latest). The release ZIP contains `Rolling Thunder.app` and `recomplauncher.json` at its root.

1. Select the macOS build in Quiver.
2. Supply your complete arcade revision 3 set (`rthunder.zip`, `rthunder.7z` or the unpacked folder).
3. Run setup and start the game. Quiver can set the window mode, aspect ratio and CRT filter.

Setup verifies the 28 chip sizes and CRC-32 values, writes them to a staging directory and checks the result before installing it under `{data}/roms`. A failed import leaves the existing set intact. The game uses these files directly, including after Quiver frees its copy of the input archive. Each launch verifies the installed set again.

The launcher stores preferences in `{data}/settings.ini` and screenshots in `{data}/screenshots`. In-game settings are accessible with Esc, F1 or Start + Select. To use the full AppKit launcher with Quiver's settings, run the app executable with just `--data-root=/absolute/path/to/data`.

## Command line

These examples assume a working directory containing the app bundle.

```sh
exe="./Rolling Thunder.app/Contents/MacOS/RollingThunder"
data="$HOME/Library/Application Support/Rolling Thunder Quiver Test"
"$exe" --check "/path/to/rthunder.7z"
"$exe" --prepare --prepare-only="/path/to/rthunder.7z" --data-root="$data"
"$exe" --prepare --data-root="$data"
"$exe" --play --data-root="$data" --windowed --arcade --crt=0
```

The second setup command checks the managed copy without a source archive. A successful command exits with 0. Exit code 2 reports a missing or invalid ROM set, and 1 reports a setup or runtime error. The manifest has been checked against the Quiver schema and the setup and launch commands tested with isolated data directories.
