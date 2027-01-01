#import <AppKit/AppKit.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>
#import "Mac.h"
#import "machine.h"
#import "romset.h"
#include <stdio.h>
#include <sys/stat.h>

static bool direct, console, portable;
static BOOL german;
static NSString *localized(NSString *de, NSString *en) { return german ? de : en; }
static NSString *stringOf(const char *text) {
    return [NSString stringWithUTF8String:text] ?: @"";
}

static void centerWindow(NSWindow *window) {
    NSPoint location = NSEvent.mouseLocation;
    NSScreen *screen = NSScreen.mainScreen;
    for (NSScreen *candidate in NSScreen.screens) {
        if (NSPointInRect(location, candidate.frame)) { screen = candidate; break; }
    }
    NSRect visible = screen.visibleFrame;
    NSSize size = window.frame.size;
    [window setFrameOrigin:NSMakePoint(round(NSMidX(visible) - size.width / 2),
                                       round(NSMidY(visible) - size.height / 2))];
}

void mac_game_window(SDL_Window *window) {
    NSWindow *native = (__bridge NSWindow *)SDL_GetPointerProperty(
        SDL_GetWindowProperties(window), SDL_PROP_WINDOW_COCOA_WINDOW_POINTER, NULL);
    if (!native) return;
    NSScreen *display = NSScreen.mainScreen;
    for (NSScreen *screen in NSScreen.screens) {
        if (NSPointInRect(NSEvent.mouseLocation, screen.frame)) display = screen;
    }
    NSRect area = display.visibleFrame;
    CGFloat scale = MIN(1, MIN((area.size.width - 30) / 960, (area.size.height - 65) / 720));
    SDL_SetWindowSize(window, round(960 * scale), round(720 * scale));
    centerWindow(native);
    [native makeKeyAndOrderFront:nil];
}

void mac_error(const char *message) {
    fprintf(stderr, "%s\n", message);
    if (console) return;
    NSAlert *alert = [NSAlert new];
    alert.messageText = @"Rolling Thunder";
    alert.informativeText = stringOf(message);
    [alert runModal];
}

static bool selectROM(NSString *source, char *message, size_t length) {
    if (!source.length) {
        snprintf(message, length, "No ROMs selected.");
        return false;
    }
    const char *path = source.fileSystemRepresentation;
    if (!path || strlen(path) >= sizeof settings.rom_path || [source containsString:@"\n"]) {
        snprintf(message, length, "Invalid ROM path.");
        return false;
    }
    bool ok = romset_open(path, message, length);
    if (ok) SDL_strlcpy(settings.rom_path, path, sizeof settings.rom_path);
    romset_free();
    return ok;
}

// Quiver invokes this without a window. Only successful, complete imports
// can replace the existing managed copy. The source remains in place.
static int prepare(NSString *source, NSString *root) {
    char message[512] = "Choose a ROM set.";
    puts("progress 0.1 Checking the 28 arcade ROMs");
    if (!source.length || !romset_open(source.fileSystemRepresentation, message, sizeof message)) {
        romset_free();
        printf("wrong-input game %s\n", message);
        return 2;
    }
    NSFileManager *fm = NSFileManager.defaultManager;
    NSString *destination = [root stringByAppendingPathComponent:@"roms"];
    NSString *stage = [root stringByAppendingPathComponent:
                       [@".import-" stringByAppendingString:NSUUID.UUID.UUIDString]];
    if (![fm createDirectoryAtPath:stage withIntermediateDirectories:NO attributes:nil error:nil]) {
        romset_free();
        fprintf(stderr, "Cannot create the import directory.\n");
        return 1;
    }
    puts("progress 0.6 Installing verified ROMs");
    bool ok = romset_export(stage.fileSystemRepresentation);
    romset_free();
    if (ok) ok = romset_open(stage.fileSystemRepresentation, message, sizeof message);
    romset_free();
    if (ok && [fm fileExistsAtPath:destination]) {
        // Only exchange a previously installed set, never another folder.
        NSArray *items = [fm contentsOfDirectoryAtPath:destination error:nil];
        NSArray *expected = [fm contentsOfDirectoryAtPath:stage error:nil];
        NSDictionary *attributes = [fm attributesOfItemAtPath:destination error:nil];
        ok = [attributes[NSFileType] isEqual:NSFileTypeDirectory] &&
             [[NSSet setWithArray:items] isEqualToSet:[NSSet setWithArray:expected]];
        if (ok) ok = renamex_np(stage.fileSystemRepresentation, destination.fileSystemRepresentation, RENAME_SWAP) == 0;
    } else if (ok) {
        ok = renamex_np(stage.fileSystemRepresentation, destination.fileSystemRepresentation, RENAME_EXCL) == 0;
    }
    if ([fm fileExistsAtPath:stage]) [fm removeItemAtPath:stage error:nil];
    if (!ok) {
        fprintf(stderr, "Could not install the verified ROMs. Check the data folder.\n");
        return 1;
    }
    puts("progress 1 Ready to play");
    return 0;
}

int mac_startup(int argc, char **argv) {
    @autoreleasepool {
        german = [NSLocale.preferredLanguages.firstObject hasPrefix:@"de"];
        NSString *root = [NSHomeDirectory() stringByAppendingPathComponent:@"Library/Application Support/Rolling Thunder"];
        NSString *input = nil;
        bool install = false, check = false;
        int display = -1, wide = -1, filter = -1;
        for (int i = 1; i < argc; ++i) {
            NSString *arg = stringOf(argv[i]);
            if ([arg hasPrefix:@"-psn_"]) continue;
            if ([arg isEqual:@"--play"]) direct = true;
            else if ([arg isEqual:@"--prepare"]) install = true;
            else if ([arg hasPrefix:@"--prepare-only="]) { install = true; input = [arg substringFromIndex:15]; }
            else if ([arg isEqual:@"--prepare-only"] && i + 1 < argc) { install = true; input = stringOf(argv[++i]); }
            else if ([arg isEqual:@"--check"] && i + 1 < argc) { check = true; input = stringOf(argv[++i]); }
            else if ([arg hasPrefix:@"--data-root="]) { root = [arg substringFromIndex:12]; portable = true; }
            else if ([arg isEqual:@"--data-root"] && i + 1 < argc) { root = stringOf(argv[++i]); portable = true; }
            else if ([arg isEqual:@"--windowed"]) display = 0;
            else if ([arg isEqual:@"--fullscreen"]) display = 1;
            else if ([arg isEqual:@"--wide"]) wide = 1;
            else if ([arg isEqual:@"--arcade"]) wide = 0;
            else if ([arg hasPrefix:@"--crt="] && arg.length == 7 && [@"0123" containsString:[arg substringFromIndex:6]]) {
                filter = [arg substringFromIndex:6].intValue;
            } else if ([arg isEqual:@"--"]) continue;
            else if (![arg hasPrefix:@"-"] && !input) { direct = true; input = arg; }
            else { fprintf(stderr, "Unknown or incomplete option.\n"); return 64; }
        }
        console = direct || install || check;
        if (check) {
            char message[512];
            bool ok = selectROM(input, message, sizeof message);
            puts(message);
            return ok ? 0 : 2;
        }
        if (!root.length || !root.isAbsolutePath || !settings_use_folder(root.fileSystemRepresentation)) {
            fprintf(stderr, "Cannot open the data directory.\n");
            return 1;
        }
        NSString *installed = [root stringByAppendingPathComponent:@"roms"];
        if (install) {
            if (input) return prepare(input, root);
            // Quiver can discard the source copy after a complete import.
            char message[512];
            bool ok = selectROM(installed, message, sizeof message);
            if (!ok) fprintf(stderr, "%s\n", message);
            return ok ? 0 : 2;
        }
        settings_load();
        if (settings.launcher_language) german = settings.launcher_language == 2;
        if (display >= 0) settings.fullscreen = display;
        if (wide >= 0) settings.widescreen = wide;
        if (filter >= 0) settings.crt = filter;
        if (!input && portable && direct) input = installed;
        if (!direct && !settings.rom_path[0] && [NSFileManager.defaultManager fileExistsAtPath:installed])
            SDL_strlcpy(settings.rom_path, installed.fileSystemRepresentation, sizeof settings.rom_path);
        if (input || direct) {
            char message[512];
            if (!selectROM(input ?: stringOf(settings.rom_path), message, sizeof message)) {
                fprintf(stderr, "%s\n", message);
                return 2;
            }
        }
        return -1;
    }
}

void mac_rumble(SDL_Gamepad *pad, unsigned event) {
    if (!pad || !settings.rumble) return;
    if (!SDL_GetBooleanProperty(SDL_GetGamepadProperties(pad), SDL_PROP_GAMEPAD_CAP_RUMBLE_BOOLEAN, false)) return;
    bool impact = event == RT_HIT;
    SDL_RumbleGamepad(pad, (impact ? 48000 : 4500) * settings.rumble / 100,
                      (impact ? 26000 : 21000) * settings.rumble / 100, impact ? 185 : 52);
}

static NSColor *ink(void) { return [NSColor colorWithSRGBRed:1 green:.96 blue:.89 alpha:1]; }
static NSColor *gold(void) { return [NSColor colorWithSRGBRed:1 green:.77 blue:.20 alpha:1]; }
static NSColor *muted(void) { return [NSColor colorWithSRGBRed:.79 green:.76 blue:.74 alpha:1]; }
static NSColor *dark(void) { return [NSColor colorWithSRGBRed:.012 green:.105 blue:.132 alpha:1]; }

@interface ThunderPanel : NSView
@property(nonatomic, copy) void (^onDrop)(NSURL *);
@end
@implementation ThunderPanel
- (NSDragOperation)draggingEntered:(id<NSDraggingInfo>)sender {
    return NSDragOperationCopy;
}
- (BOOL)performDragOperation:(id<NSDraggingInfo>)sender {
    NSArray *urls = [sender.draggingPasteboard readObjectsForClasses:@[NSURL.class]
                                                            options:@{NSPasteboardURLReadingFileURLsOnlyKey:@YES}];
    if (urls.count != 1) return NO;
    self.onDrop(urls.firstObject);
    return YES;
}
@end

@interface ThunderLauncher : NSObject <NSWindowDelegate>
@end

@implementation ThunderLauncher {
    NSWindow *window;
    ThunderPanel *panel;
    NSView *page;
    NSButton *play, *close, *test;
    NSSegmentedControl *tabs;
    NSTextField *version, *status, *sourceName, *controller, *preview;
    NSPopUpButton *profile;
    NSMutableArray<NSPopUpButton *> *bindings;
    NSTimer *timer;
    SDL_Gamepad *pad;
    bool ready, accepted, held;
    Settings initial;
}

- (NSTextField *)label:(NSString *)value x:(int)x y:(int)y width:(int)width size:(int)size
                 color:(NSColor *)color weight:(NSFontWeight)weight in:(NSView *)parent {
    NSTextField *label = [NSTextField labelWithString:value];
    label.frame = NSMakeRect(x, y, width, size + 8);
    label.font = [NSFont systemFontOfSize:size weight:weight];
    label.textColor = color;
    label.lineBreakMode = NSLineBreakByTruncatingTail;
    [parent addSubview:label];
    return label;
}

- (NSButton *)button:(NSString *)name action:(SEL)action x:(int)x y:(int)y width:(int)width in:(NSView *)parent {
    NSButton *button = [NSButton buttonWithTitle:name target:self action:action];
    button.frame = NSMakeRect(x, y, width, 32);
    button.bezelStyle = NSBezelStyleRounded;
    button.font = [NSFont systemFontOfSize:13 weight:NSFontWeightMedium];
    [parent addSubview:button];
    return button;
}

- (NSPopUpButton *)choice:(NSArray<NSString *> *)names selected:(int)selected x:(int)x y:(int)y width:(int)width action:(SEL)action {
    NSPopUpButton *menu = [[NSPopUpButton alloc] initWithFrame:NSMakeRect(x, y, width, 28) pullsDown:NO];
    [menu addItemsWithTitles:names];
    [menu selectItemAtIndex:selected];
    menu.target = self;
    menu.action = action;
    [page addSubview:menu];
    return menu;
}

- (void)inspect:(NSString *)source {
    char message[512];
    bool ok = selectROM(source, message, sizeof message);
    ready = ok;
    sourceName.stringValue = source.length ? source.lastPathComponent :
                                     localized(@"Keine Spieldateien ausgewählt", @"No game files selected");
    sourceName.toolTip = source;
    status.toolTip = nil;
    status.textColor = ok ? [NSColor colorWithSRGBRed:.53 green:.88 blue:.63 alpha:1] :
                            [NSColor colorWithSRGBRed:1 green:.59 blue:.46 alpha:1];
    if (ok) status.stringValue = localized(@"Alle 28 ROMs geprüft · Revision 3", @"All 28 ROMs verified · Revision 3");
    else if (!source.length) {
        status.textColor = muted();
        status.stringValue = localized(@"Wähle deinen eigenen Arcade-ROM-Satz.", @"Choose your own arcade ROM set.");
    } else {
        status.stringValue = localized(@"Ungültiger ROM-Satz. Benötigt wird rthunder, Revision 3.", @"Invalid set. Use rthunder, revision 3.");
        status.toolTip = stringOf(message);
    }
    play.enabled = ready;
}

- (void)choose:(id)sender {
    NSOpenPanel *picker = NSOpenPanel.openPanel;
    picker.canChooseFiles = YES;
    picker.canChooseDirectories = YES;
    picker.allowsMultipleSelection = NO;
    picker.allowedContentTypes = @[[UTType typeWithFilenameExtension:@"zip"], [UTType typeWithFilenameExtension:@"7z"]];
    picker.message = localized(@"Wähle rthunder.zip, rthunder.7z oder den Ordner mit den 28 ROMs.",
                               @"Choose rthunder.zip, rthunder.7z or the folder containing the 28 ROMs.");
    if ([picker runModal] == NSModalResponseOK) [self inspect:picker.URL.path];
}

- (void)openFolder:(id)sender {
    [NSWorkspace.sharedWorkspace openURL:[NSURL fileURLWithPath:stringOf(settings_folder()) isDirectory:YES]];
}

- (void)gamePage {
    [self label:localized(@"Arcade-ROMs · Revision 3", @"Arcade ROMs · Revision 3")
              x:0 y:191 width:415 size:18 color:ink() weight:NSFontWeightSemibold in:page];
    sourceName = [self label:@"" x:0 y:154 width:405 size:15 color:gold() weight:NSFontWeightMedium in:page];
    status = [self label:@"" x:0 y:128 width:405 size:13 color:muted() weight:NSFontWeightRegular in:page];
    [self button:localized(@"Archiv oder Ordner wählen …", @"Choose archive or folder …")
          action:@selector(choose:) x:-5 y:79 width:234 in:page];
    [self button:localized(@"Datenordner", @"Data folder") action:@selector(openFolder:) x:240 y:79 width:142 in:page];
    [self label:localized(@"ZIP, 7z oder Ordner hierher ziehen.", @"Drop a ZIP, 7z or folder here.")
              x:0 y:45 width:415 size:13 color:muted() weight:NSFontWeightRegular in:page];
    [self label:localized(@"5  Münze     1  Start     Esc  Spielmenü", @"5  Coin     1  Start     Esc  Game menu")
              x:0 y:1 width:415 size:14 color:ink() weight:NSFontWeightMedium in:page];
    [self inspect:stringOf(settings.rom_path)];
}
- (void)displayChanged:(id)sender {
    NSPopUpButton *choice = sender;
    if (choice.tag == 1) settings.widescreen = (int)choice.indexOfSelectedItem;
    if (choice.tag == 2) settings.fullscreen = (int)choice.indexOfSelectedItem;
    if (choice.tag == 3) settings.crt = (int)choice.indexOfSelectedItem;
    if (choice.tag == 4) settings.square_pixels = (int)choice.indexOfSelectedItem;
}

- (void)displayPage {
    NSArray *rows = @[
        @[localized(@"Bildformat", @"Aspect ratio"), @"4:3", @"16:9"],
        @[localized(@"Anzeige", @"Display"), localized(@"Fenster", @"Window"), localized(@"Vollbild", @"Fullscreen")],
        @[localized(@"CRT-Filter", @"CRT filter"), localized(@"Aus", @"Off"), localized(@"Abtastzeilen", @"Scanlines"),
          localized(@"Arcade-Monitor", @"Arcade monitor"), localized(@"Gewölbt", @"Curved")],
        @[localized(@"Pixelform", @"Pixel shape"), @"Arcade", localized(@"Quadratisch", @"Square")]
    ];
    int selection[] = {settings.widescreen, settings.fullscreen, settings.crt, settings.square_pixels};
    for (int i = 0; i < 4; ++i) {
        NSArray *row = rows[i];
        int y = 188 - 45 * i;
        [self label:row[0] x:0 y:y width:150 size:15 color:ink() weight:NSFontWeightMedium in:page];
        [self choice:[row subarrayWithRange:NSMakeRange(1, row.count - 1)] selected:selection[i]
                  x:150 y:y-2 width:233 action:@selector(displayChanged:)].tag = i + 1;
    }
    [self label:localized(@"F4  Pixel     F5  Format     F6  CRT     F11  Vollbild", @"F4  Pixels     F5  Aspect     F6  CRT     F11  Fullscreen")
              x:0 y:1 width:420 size:13 color:muted() weight:NSFontWeightRegular in:page];
}

- (void)adjust:(NSSlider *)slider {
    int value = slider.intValue;
    if (slider.tag == 1) settings.dead_zone = value;
    if (slider.tag == 2) settings.sensitivity = value;
    if (slider.tag == 3) settings.rumble = value;
    NSTextField *field = [page viewWithTag:100 + slider.tag];
    field.stringValue = [NSString stringWithFormat:@"%d%%", value];
    test.enabled = pad && settings.rumble > 0 &&
        SDL_GetBooleanProperty(SDL_GetGamepadProperties(pad), SDL_PROP_GAMEPAD_CAP_RUMBLE_BOOLEAN, false);
}

- (void)slider:(NSString *)title value:(int)value min:(int)minimum max:(int)maximum y:(int)y tag:(int)tag {
    [self label:title x:0 y:y width:143 size:13 color:ink() weight:NSFontWeightMedium in:page];
    NSSlider *slider = [NSSlider sliderWithValue:value minValue:minimum maxValue:maximum target:self action:@selector(adjust:)];
    slider.frame = NSMakeRect(142, y, 179, 20);
    slider.tag = tag;
    [page addSubview:slider];
    NSTextField *amount = [self label:@"" x:332 y:y width:60 size:13 color:gold() weight:NSFontWeightSemibold in:page];
    amount.tag = 100 + tag;
    amount.alignment = NSTextAlignmentRight;
    [self adjust:slider];
}

- (void)rumbleTest:(id)sender {
    mac_rumble(pad, RT_HIT);
}

- (void)profileChanged:(id)sender {
    settings.profile = (int)profile.indexOfSelectedItem;
    if (sender == profile) {
        int reset[] = {SDL_GAMEPAD_BUTTON_WEST, SDL_GAMEPAD_BUTTON_SOUTH, SDL_GAMEPAD_BUTTON_BACK, SDL_GAMEPAD_BUTTON_START};
        if (settings.profile == 3) {
            reset[0] = SDL_GAMEPAD_BUTTON_EAST;
            reset[1] = SDL_GAMEPAD_BUTTON_SOUTH;
        }
        for (int i = 0; i < 4; i++) {
            settings.pad[A_SHOOT + i][0] = reset[i];
            settings.pad[A_SHOOT + i][1] = PAD_NONE;
        }
        if (!settings.profile) settings.pad[A_SHOOT][1] = SDL_GAMEPAD_BUTTON_EAST;
    }
    [self changeTab:nil];
}

- (void)bind:(NSPopUpButton *)menu {
    int assigned = (int)menu.selectedItem.tag;
    int action = (int)menu.tag;
    if (assigned == settings.pad[action][0]) return;
    for (int a = 0; a < A_COUNT; a++) {
        for (int slot = 0; slot < 2; ++slot) {
            if (settings.pad[a][slot] == assigned) {
                settings.pad[a][slot] = assigned != PAD_NONE && slot == 0 ? settings.pad[action][0] : PAD_NONE;
            }
        }
    }
    settings.pad[action][0] = assigned;
    settings.pad[action][1] = PAD_NONE;
    for (NSPopUpButton *choice in bindings) {
        NSInteger index = [choice indexOfItemWithTag:settings.pad[choice.tag][0]];
        if (index >= 0) [choice selectItemAtIndex:index];
    }
}

- (void)inputPage {
    NSArray *profiles = @[localized(@"Standard", @"Default"), @"Xbox", @"PlayStation", @"Nintendo"];
    profile = [self choice:profiles selected:settings.profile x:0 y:192 width:152 action:@selector(profileChanged:)];
    controller = [self label:@"" x:161 y:195 width:239 size:13 color:muted() weight:NSFontWeightMedium in:page];
    NSArray *names = @[
        @[@"A", @"B", @"X", @"Y", @"LB", @"RB", @"LT", @"RT", @"View", @"Menu"],
        @[@"A", @"B", @"X", @"Y", @"LB", @"RB", @"LT", @"RT", @"View", @"Menu"],
        @[@"✕", @"○", @"□", @"△", @"L1", @"R1", @"L2", @"R2", @"Share", @"Options"],
        @[@"B", @"A", @"Y", @"X", @"L", @"R", @"ZL", @"ZR", @"−", @"+"]
    ];
    int codes[] = {SDL_GAMEPAD_BUTTON_SOUTH, SDL_GAMEPAD_BUTTON_EAST, SDL_GAMEPAD_BUTTON_WEST,
                   SDL_GAMEPAD_BUTTON_NORTH, SDL_GAMEPAD_BUTTON_LEFT_SHOULDER, SDL_GAMEPAD_BUTTON_RIGHT_SHOULDER,
                   PAD_LT, PAD_RT, SDL_GAMEPAD_BUTTON_BACK, SDL_GAMEPAD_BUTTON_START};
    NSArray *actions = @[localized(@"Schuss", @"Shoot"), localized(@"Sprung", @"Jump"), localized(@"Münze", @"Coin"), @"Start"];
    bindings = [NSMutableArray array];
    for (int i = 0; i < 4; i++) {
        int x = (i % 2) * 202, y = 153 - (i / 2) * 34;
        [self label:actions[i] x:x y:y+3 width:74 size:13 color:ink() weight:NSFontWeightMedium in:page];
        NSPopUpButton *choice = [self choice:names[settings.profile] selected:0 x:x+74 y:y width:111 action:@selector(bind:)];
        choice.tag = i + A_SHOOT;
        for (int j = 0; j < 10; j++) [choice itemAtIndex:j].tag = codes[j];
        [choice addItemWithTitle:@"–"];
        choice.lastItem.tag = PAD_NONE;
        NSInteger index = [choice indexOfItemWithTag:settings.pad[i + A_SHOOT][0]];
        [choice selectItemAtIndex:index >= 0 ? index : 10];
        [bindings addObject:choice];
    }
    [self slider:localized(@"Totzone", @"Dead zone") value:settings.dead_zone min:0 max:60 y:86 tag:1];
    [self slider:localized(@"Empfindlichkeit", @"Sensitivity") value:settings.sensitivity min:50 max:200 y:58 tag:2];
    [self slider:localized(@"Vibration", @"Rumble") value:settings.rumble min:0 max:100 y:30 tag:3];
    test = [self button:localized(@"Vibration testen", @"Test rumble") action:@selector(rumbleTest:) x:-5 y:-7 width:146 in:page];
    preview = [self label:@"" x:147 y:0 width:251 size:12 color:muted() weight:NSFontWeightRegular in:page];
    [self pollController:nil];
}

- (void)changeLanguage:(NSPopUpButton *)choice {
    german = choice.indexOfSelectedItem == 1;
    settings.launcher_language = german ? 2 : 1;
    version.stringValue = localized(@"Mac-App 1.0.0", @"Mac app 1.0.0");
    [tabs setLabel:localized(@"Spiel", @"Game") forSegment:0];
    [tabs setLabel:localized(@"Grafik", @"Graphics") forSegment:1];
    [tabs setLabel:localized(@"Steuerung", @"Input") forSegment:2];
    play.title = localized(@"Spielen", @"Play");
    close.title = localized(@"Beenden", @"Quit");
    [self changeTab:nil];
}

- (void)changeTab:(id)sender {
    [page removeFromSuperview];
    controller = nil;
    test = nil;
    preview = nil;
    page = [[NSView alloc] initWithFrame:NSMakeRect(35, 75, 414, 222)];
    [panel addSubview:page];
    if (tabs.selectedSegment == 0) [self gamePage];
    else if (tabs.selectedSegment == 1) [self displayPage];
    else [self inputPage];
}

- (void)pollController:(NSTimer *)tick {
    SDL_UpdateJoysticks();
    if (pad && !SDL_GamepadConnected(pad)) { SDL_CloseGamepad(pad); pad = NULL; }
    if (!pad) {
        int count = 0;
        SDL_JoystickID *devices = SDL_GetGamepads(&count);
        if (devices && count > 0) pad = SDL_OpenGamepad(devices[0]);
        SDL_free(devices);
    }
    if (!pad) {
        controller.stringValue = localized(@"Kein Controller", @"No controller");
        preview.stringValue = localized(@"Tastatur aktiv", @"Keyboard active");
        test.enabled = NO;
        held = true;
        return;
    }
    const char *name = SDL_GetGamepadName(pad);
    controller.stringValue = name ? stringOf(name) : @"Controller";
    bool canRumble = SDL_GetBooleanProperty(SDL_GetGamepadProperties(pad), SDL_PROP_GAMEPAD_CAP_RUMBLE_BOOLEAN, false);
    test.enabled = canRumble && settings.rumble > 0;
    int x = SDL_GetGamepadAxis(pad, SDL_GAMEPAD_AXIS_LEFTX) * 100 / 32767;
    int y = SDL_GetGamepadAxis(pad, SDL_GAMEPAD_AXIS_LEFTY) * 100 / 32767;
    preview.stringValue = [NSString stringWithFormat:@"X %+d%%    Y %+d%%    %@", x, y,
        canRumble ? localized(@"Vibration", @"Rumble") : localized(@"Ohne Vibration", @"No rumble")];
    bool pressed = pad_action(pad, A_START);
    if (!held && pressed && ready && window.isKeyWindow) [self start:nil];
    held = pressed;
}

- (void)start:(id)sender {
    if (!ready) return;
    char message[512];
    if (!selectROM(stringOf(settings.rom_path), message, sizeof message)) {
        ready = false;
        play.enabled = NO;
        tabs.selectedSegment = 0;
        [self changeTab:nil];
        return;
    }
    settings_save();
    accepted = true;
    [NSApp stopModal];
}

- (void)cancel:(id)sender {
    // A language choice takes effect immediately, even when quitting the launcher.
    int language = settings.launcher_language;
    settings = initial;
    if (language != initial.launcher_language) {
        settings.launcher_language = language;
        settings_save();
    }
    [NSApp stopModal];
}

- (BOOL)windowShouldClose:(NSWindow *)sender {
    [self cancel:nil];
    return NO;
}

- (BOOL)run {
    initial = settings;
    window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 884, 484)
        styleMask:NSWindowStyleMaskTitled | NSWindowStyleMaskClosable backing:NSBackingStoreBuffered defer:NO];
    window.releasedWhenClosed = NO;
    window.title = @"Rolling Thunder";
    window.appearance = [NSAppearance appearanceNamed:NSAppearanceNameDarkAqua];
    window.delegate = self;
    window.backgroundColor = dark();
    panel = [[ThunderPanel alloc] initWithFrame:window.contentView.bounds];
    window.contentView = panel;
    [panel registerForDraggedTypes:@[NSPasteboardTypeFileURL]];
    __weak ThunderLauncher *weak = self;
    panel.onDrop = ^(NSURL *url) { [weak drop:url]; };

    NSImageView *art = [[NSImageView alloc] initWithFrame:panel.bounds];
    art.image = [[NSImage alloc] initWithContentsOfURL:[NSBundle.mainBundle URLForResource:@"launcher_art" withExtension:@"png"]];
    art.imageScaling = NSImageScaleProportionallyUpOrDown;
    [panel addSubview:art];

    [self label:@"ROLLING THUNDER" x:32 y:408 width:468 size:39 color:ink() weight:NSFontWeightHeavy in:panel];
    [self label:@"Arcade · Revision 3  /  Recomp Thunder 1.0.1"
              x:35 y:372 width:432 size:14 color:gold() weight:NSFontWeightSemibold in:panel];
    version = [self label:localized(@"Mac-App 1.0.0", @"Mac app 1.0.0")
                      x:35 y:351 width:240 size:12 color:muted() weight:NSFontWeightRegular in:panel];
    NSPopUpButton *language = [[NSPopUpButton alloc] initWithFrame:NSMakeRect(309, 345, 118, 28) pullsDown:NO];
    [language addItemsWithTitles:@[@"English", @"Deutsch"]];
    [language selectItemAtIndex:german ? 1 : 0];
    language.target = self;
    language.action = @selector(changeLanguage:);
    [panel addSubview:language];
    tabs = [NSSegmentedControl segmentedControlWithLabels:@[localized(@"Spiel", @"Game"), localized(@"Grafik", @"Graphics"),
            localized(@"Steuerung", @"Input")] trackingMode:NSSegmentSwitchTrackingSelectOne target:self action:@selector(changeTab:)];
    tabs.frame = NSMakeRect(33, 308, 393, 29);
    for (int i = 0; i < 3; i++) [tabs setWidth:127 forSegment:i];
    tabs.selectedSegment = 0;
    [panel addSubview:tabs];
    play = [self button:localized(@"Spielen", @"Play") action:@selector(start:) x:29 y:20 width:209 in:panel];
    play.bezelColor = [NSColor colorWithSRGBRed:.92 green:.26 blue:.12 alpha:1];
    window.defaultButtonCell = (NSButtonCell *)play.cell;
    play.keyEquivalent = @"\r";
    close = [self button:localized(@"Beenden", @"Quit") action:@selector(cancel:) x:249 y:20 width:137 in:panel];
    close.keyEquivalent = @"\e";
    [self changeTab:nil];
    centerWindow(window);
    [window makeKeyAndOrderFront:nil];
    [NSApp activateIgnoringOtherApps:YES];
    held = true;
    timer = [NSTimer timerWithTimeInterval:0.05 target:self selector:@selector(pollController:) userInfo:nil repeats:YES];
    [NSRunLoop.currentRunLoop addTimer:timer forMode:NSModalPanelRunLoopMode];
    [NSApp runModalForWindow:window];
    [timer invalidate];
    if (pad) SDL_CloseGamepad(pad);
    [window orderOut:nil];
    return accepted;
}

- (void)drop:(NSURL *)url {
    tabs.selectedSegment = 0;
    [self changeTab:nil];
    [self inspect:url.path];
}
@end

bool mac_show_launcher(void) {
    if (direct) return true;
    @autoreleasepool {
        if (!settings.launcher && settings.rom_path[0]) {
            char message[512];
            if (selectROM(stringOf(settings.rom_path), message, sizeof message)) return true;
        }
        return [[ThunderLauncher new] run];
    }
}
