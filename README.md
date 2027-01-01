# Rolling Thunder for macOS

[Download the Universal app for macOS](https://github.com/ProfDrLuigi/MacRecomp_Rolling_Thunder/releases/latest) · [Quiver setup](QUIVER.md) · [Build from source](docs/BUILD-macos.md)

A native Mac port of [Recomp Thunder by mistajista](https://github.com/mistajista/Recomp-Thunder), based on [upstream 1.0.1](https://github.com/mistajista/Recomp-Thunder/tree/1a43f1945fb82a1828d50f3d16046a9992001666). The Mac app is version **1.0.0**. The launcher shows both versions and the arcade revision.

![English launcher with a verified rthunder.7z archive](docs/screenshots/Game.png)

## First launch

1. Download `Rolling-Thunder-macOS-universal-1.0.0.zip` and extract it. Open **Rolling Thunder.app**. The Universal app targets macOS 11 Big Sur and later on Apple silicon and Intel Macs with Metal support. The release includes the runtime libraries.
2. Select your own **Rolling Thunder arcade revision 3** ROM set (MAME `rthunder`). Drop a ZIP, 7z archive or folder into the launcher, or use **Choose archive or folder**. The app verifies the size and CRC-32 of all 28 ROMs. The release contains no game files.
3. Click **Play**. Press **5** for a coin and **1** to start a one-player game.

The launcher follows your macOS language on first launch. Choose **Deutsch** or **English** in the menu beside the app version to switch immediately. The setting is remembered. The in-game menu uses English.

The app is locally signed (ad hoc). If macOS asks for confirmation, check the release checksum and use the app-specific **Open Anyway** option in Privacy & Security.

## Controls

| Action | Keyboard | Default controller |
| --- | --- | --- |
| Move, aim up, crouch | Arrow keys | D-pad or left stick |
| Shoot | Z or Left Control | West or East face button |
| Jump | X or Left Option | South face button |
| Insert coin | 5 | Back / Select |
| Start | 1 | Start |
| Player 2 coin and start | 6 and 2 | Second controller |
| In-game settings | Esc or F1 | Start + Select |
| Pause / reset | P / F3 | |

**Input** offers Default, Xbox, PlayStation and Nintendo layouts. Choose the buttons for shooting, jumping, inserting a coin and starting. Adjust the stick dead zone and sensitivity, and use **Test rumble** with a compatible controller. Shots give a short pulse and hits a stronger one. Set rumble to 0% to disable both. The in-game menu also supports secondary bindings.

![English Input tab showing controller profiles and rumble settings](docs/screenshots/Input.png)

## Display

The default is the original 4:3 view. The optional 16:9 mode uses the upstream widescreen logic. **F5** changes the aspect ratio and restarts the game. **F4** switches pixel shape, **F6** cycles the CRT effects, **F11** toggles fullscreen and **F12** saves a screenshot.

The app uses Metal 4 for direct presentation on supported macOS 26 and later systems. SDL's Metal renderer handles the CRT filters and earlier Macs.

![English Graphics tab with the default arcade display options](docs/screenshots/Graphics.png)

## Local data and Quiver

Standalone settings and screenshots live in `~/Library/Application Support/Rolling Thunder/`. The standalone launcher remembers the selected ROM path. **Data folder** opens the settings location in Finder. To restore the launcher after disabling it in the game menu, set `launcher=1` in `settings.ini`.

<img width="1072" height="864" alt="image" src="https://github.com/user-attachments/assets/d05ccfca-2693-4336-a50c-b43100c2dbe2" />

[Quiver](QUIVER.md) uses its own data directory and verifies a managed copy of your ROMs. The manifest is at the top level of the release archive.

## Credits and licensing

The original recompiler, hardware implementation and gameplay features come from [mistajista's Recomp Thunder](https://github.com/mistajista/Recomp-Thunder). See the [original README](docs/UPSTREAM.md) and [porting guide](docs/PORTING_GUIDE.md) for the upstream credits and technical background. The game programs are translated and compiled in memory from your own files on each launch.

The Mac port adds the AppKit launcher, new arcade artwork and icon, Metal 4 presentation, controller profiles and vibration, archive import and Quiver support. The project is distributed under the [BSD 3-Clause license](LICENSE). [Third-party notices](third_party/) cover MAME, SDL3, ymfm and TinyCC. The corresponding source for the separate TinyCC library is included in the release.

Rolling Thunder belongs to Namco / Bandai Namco. This is an independent fan project.
