// FTEQW.app's launcher: lists the games whose files it can find and starts the
// engine with the one you pick. This is MacOS/fteqw; the engine is
// MacOS/fteqw-engine beside it. Any command-line arguments skip the window and
// go straight to the engine.

#import <Cocoa/Cocoa.h>
#include <unistd.h>

typedef struct {
	const char *title;
	const char *args;      // what the engine needs to run it
	const char *files[3];  // all have to be in one folder; a|b means either
	const char *section;
} Game;

static const Game games[] = {
	{"Quake",                                "-quake",                {"id1/pak0.pak"}, "Quake"},
	{"Quake: Scourge of Armagon",            "-hipnotic",             {"id1/pak0.pak", "hipnotic/pak0.pak"}, "Quake"},
	{"Quake: Dissolution of Eternity",       "-rogue",                {"id1/pak0.pak", "rogue/pak0.pak"}, "Quake"},
	{"Quake: Dimension of the Past",         "-dopa",                 {"id1/pak0.pak", "dopa/pak0.pak"}, "Quake"},
	{"Quake II",                             "-quake2",               {"baseq2/pak0.pak"}, "Quake2"},
	{"Quake II: The Reckoning",              "-quake2 -game xatrix",  {"baseq2/pak0.pak", "xatrix/pak0.pak"}, "Quake2"},
	{"Quake II: Ground Zero",                "-quake2 -game rogue",   {"baseq2/pak0.pak", "rogue/pak0.pak"}, "Quake2"},
	{"Quake III Arena",                      "-quake3",               {"baseq3/pak0.pk3"}, "Quake3"},
	{"Quake III: Team Arena",                "-quake3 -game missionpack", {"baseq3/pak0.pk3", "missionpack/pak0.pk3"}, "Quake3"},
	{"Hexen II",                             "-hexen2",               {"data1/pak0.pak"}, "Hexen2"},
	{"Hexen II: Portal of Praevus",          "-portals",              {"data1/pak0.pak", "portals/hexen.rc|portals/pak3.pak"}, "Hexen2"},
};
#define NUM_GAMES (sizeof(games) / sizeof(games[0]))

static NSString *EnginePath(void)
{
	return [[NSBundle.mainBundle.executablePath stringByDeletingLastPathComponent]
		stringByAppendingPathComponent:@"fteqw-engine"];
}

static NSString *AppSupport(void)
{
	return [NSHomeDirectory() stringByAppendingPathComponent:@"Library/Application Support"];
}

// where a game's folder could be, best first: beside the app, Application
// Support, Yamagi Quake II's folder, Steam
static NSArray<NSString *> *SearchFolders(const Game *game)
{
	NSMutableArray *dirs = [NSMutableArray array];
	NSString *name = @(game->section);
	[dirs addObject:[NSBundle.mainBundle.bundlePath stringByDeletingLastPathComponent]];
	[dirs addObject:[AppSupport() stringByAppendingPathComponent:name]];
	if ([name isEqual:@"Quake2"])
		[dirs addObject:[NSHomeDirectory() stringByAppendingPathComponent:@".yq2"]];

	NSString *steam = [AppSupport() stringByAppendingPathComponent:@"Steam"];
	NSMutableOrderedSet *libraries = [NSMutableOrderedSet orderedSetWithObject:steam];
	NSString *vdf = [NSString stringWithContentsOfFile:[steam stringByAppendingPathComponent:@"steamapps/libraryfolders.vdf"]
		encoding:NSUTF8StringEncoding error:nil];
	if (vdf) {
		NSRegularExpression *path = [NSRegularExpression regularExpressionWithPattern:@"\"path\"\\s*\"([^\"]+)\"" options:0 error:nil];
		for (NSTextCheckingResult *m in [path matchesInString:vdf options:0 range:NSMakeRange(0, vdf.length)])
			[libraries addObject:[vdf substringWithRange:[m rangeAtIndex:1]]];
	}
	NSDictionary *steamNames = @{@"Quake": @"Quake", @"Quake2": @"Quake 2", @"Quake3": @"Quake 3 Arena", @"Hexen2": @"Hexen 2"};
	for (NSString *library in libraries)
		[dirs addObject:[[library stringByAppendingPathComponent:@"steamapps/common"] stringByAppendingPathComponent:steamNames[name]]];
	return dirs;
}

// the folder a game can run from, or nil
static NSString *FindGame(const Game *game)
{
	for (NSString *dir in SearchFolders(game)) {
		BOOL all = YES;
		for (int i = 0; i < 3 && game->files[i]; i++) {
			BOOL any = NO;
			for (NSString *file in [@(game->files[i]) componentsSeparatedByString:@"|"])
				any |= [NSFileManager.defaultManager isReadableFileAtPath:[dir stringByAppendingPathComponent:file]];
			all &= any;
		}
		if (all)
			return dir;
	}
	return nil;
}

@interface Launcher : NSObject <NSApplicationDelegate>
@end

@implementation Launcher {
	NSWindow *_window;
	NSArray<NSString *> *_folders;  // per game: where it is, or "" if it's nowhere
	BOOL _starting;
}

- (void)applicationDidFinishLaunching:(NSNotification *)note
{
	_window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 340, 200)
		styleMask:NSWindowStyleMaskTitled | NSWindowStyleMaskClosable | NSWindowStyleMaskMiniaturizable
		backing:NSBackingStoreBuffered defer:NO];
	_window.title = @"FTEQW";
	_window.releasedWhenClosed = NO;
	[self refresh];
	[_window center];
	[_window makeKeyAndOrderFront:nil];
	[NSApp activateIgnoringOtherApps:YES];
	// so a game shows up once its files are copied in
	[NSTimer scheduledTimerWithTimeInterval:2 target:self selector:@selector(refresh) userInfo:nil repeats:YES];
}

- (BOOL)applicationShouldTerminateAfterLastWindowClosed:(NSApplication *)app
{
	return YES;
}

- (void)refresh
{
	NSMutableArray *folders = [NSMutableArray array];
	for (size_t i = 0; i < NUM_GAMES; i++)
		[folders addObject:FindGame(&games[i]) ?: @""];
	if ([folders isEqual:_folders])
		return;
	_folders = folders;

	NSStackView *stack = [[NSStackView alloc] init];
	stack.orientation = NSUserInterfaceLayoutOrientationVertical;
	stack.alignment = NSLayoutAttributeCenterX;
	stack.spacing = 8;
	stack.edgeInsets = NSEdgeInsetsMake(16, 20, 20, 20);
	[stack.widthAnchor constraintEqualToConstant:340].active = YES;

	NSImageView *icon = [NSImageView imageViewWithImage:[NSApp applicationIconImage]];
	[icon.widthAnchor constraintEqualToConstant:72].active = YES;
	[icon.heightAnchor constraintEqualToConstant:72].active = YES;
	[stack addArrangedSubview:icon];

	// Return starts whatever was played last
	NSString *last = [NSUserDefaults.standardUserDefaults stringForKey:@"MSPLastGame"];
	NSButton *first = nil, *chosen = nil;
	for (size_t i = 0; i < NUM_GAMES; i++) {
		if (![_folders[i] length])
			continue;
		NSButton *button = [NSButton buttonWithTitle:@(games[i].title) target:self action:@selector(play:)];
		button.tag = i;
		button.controlSize = NSControlSizeLarge;
		button.toolTip = [_folders[i] stringByAbbreviatingWithTildeInPath];
		[button.widthAnchor constraintEqualToConstant:300].active = YES;
		[stack addArrangedSubview:button];
		first = first ?: button;
		if ([last isEqual:@(games[i].args)])
			chosen = button;
	}
	(chosen ?: first).keyEquivalent = @"\r";

	NSString *text = first
		? @"To add a game, put its folder (such as id1, baseq2, baseq3 or data1) in the right game folder."
		: @"No games found.\n\nPut Quake’s id1 folder, Quake II’s baseq2, Quake III’s baseq3 or Hexen II’s data1 in the matching game folder.";
	NSTextField *label = [NSTextField wrappingLabelWithString:text];
	label.alignment = NSTextAlignmentCenter;
	label.selectable = NO;
	label.preferredMaxLayoutWidth = 300;
	if (first) {
		label.font = [NSFont systemFontOfSize:NSFont.smallSystemFontSize];
		label.textColor = NSColor.secondaryLabelColor;
	}
	[stack setCustomSpacing:16 afterView:stack.arrangedSubviews.lastObject];
	[stack addArrangedSubview:label];
	NSButton *show = [NSButton buttonWithTitle:@"Show Game Folders" target:self action:@selector(showFolders:)];
	[stack addArrangedSubview:show];

	NSRect old = _window.frame;
	_window.contentView = stack;
	[_window setContentSize:stack.fittingSize];
	// grow downwards
	[_window setFrameTopLeftPoint:NSMakePoint(NSMinX(old), NSMaxY(old))];
}

- (void)showFolders:(id)sender
{
	NSMutableArray *urls = [NSMutableArray array];
	for (NSString *name in @[@"Quake", @"Quake2", @"Quake3", @"Hexen2"]) {
		NSURL *url = [NSURL fileURLWithPath:[AppSupport() stringByAppendingPathComponent:name] isDirectory:YES];
		[NSFileManager.defaultManager createDirectoryAtURL:url withIntermediateDirectories:YES attributes:nil error:nil];
		[urls addObject:url];
	}
	[NSWorkspace.sharedWorkspace activateFileViewerSelectingURLs:urls];
}

// Opens this app again with arguments, which hands over to the engine before
// any Cocoa is set up (see main). Turning this process into the engine would
// leave the Dock and menu bar with a half-dead app.
- (void)play:(NSButton *)button
{
	if (_starting)
		return;
	_starting = YES;
	const Game *game = &games[button.tag];
	[NSUserDefaults.standardUserDefaults setObject:@(game->args) forKey:@"MSPLastGame"];

	NSWorkspaceOpenConfiguration *config = [NSWorkspaceOpenConfiguration configuration];
	config.createsNewApplicationInstance = YES;
	config.arguments = [@[@"-basedir", _folders[button.tag]]
		arrayByAddingObjectsFromArray:[@(game->args) componentsSeparatedByString:@" "]];
	[NSWorkspace.sharedWorkspace openApplicationAtURL:NSBundle.mainBundle.bundleURL configuration:config
		completionHandler:^(NSRunningApplication *app, NSError *error) {
			dispatch_async(dispatch_get_main_queue(), ^{
				self->_starting = NO;
				if (!error)
					[NSApp terminate:nil];
				else
					[[NSAlert alertWithError:error] beginSheetModalForWindow:self->_window completionHandler:nil];
			});
		}];
}

@end

static void MakeMenu(void)
{
	NSMenu *bar = [[NSMenu alloc] init], *app = [[NSMenu alloc] init], *window = [[NSMenu alloc] initWithTitle:@"Window"];
	[app addItemWithTitle:@"About FTEQW" action:@selector(orderFrontStandardAboutPanel:) keyEquivalent:@""];
	[app addItem:NSMenuItem.separatorItem];
	[app addItemWithTitle:@"Hide FTEQW" action:@selector(hide:) keyEquivalent:@"h"];
	[app addItemWithTitle:@"Quit FTEQW" action:@selector(terminate:) keyEquivalent:@"q"];
	[window addItemWithTitle:@"Close" action:@selector(performClose:) keyEquivalent:@"w"];
	[window addItemWithTitle:@"Minimize" action:@selector(performMiniaturize:) keyEquivalent:@"m"];
	[bar addItemWithTitle:@"" action:nil keyEquivalent:@""].submenu = app;
	[bar addItemWithTitle:@"Window" action:nil keyEquivalent:@""].submenu = window;
	NSApp.mainMenu = bar;
}

int main(int argc, char **argv)
{
	@autoreleasepool {
		if (argc > 1) {
			const char *engine = EnginePath().fileSystemRepresentation;
			argv[0] = (char *)engine;
			execv(engine, argv);
			perror(engine);
			return 1;
		}
		[NSApplication sharedApplication];
		NSApp.activationPolicy = NSApplicationActivationPolicyRegular;
		MakeMenu();
		Launcher *launcher = [[Launcher alloc] init];
		NSApp.delegate = launcher;
		[NSApp run];
	}
	return 0;
}
