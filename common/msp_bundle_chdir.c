/*
 * msp_bundle_chdir.c
 *
 * Linked into games that open their data with paths relative to the working
 * directory (Vectoroids and Mad Bomber, built with DATA_PREFIX=data/). Before
 * main() runs, it moves to the app bundle's Contents/Resources, so the game
 * finds its data there without any change to its own source.
 */

#include <CoreFoundation/CoreFoundation.h>
#include <limits.h>
#include <stdio.h>
#include <unistd.h>

__attribute__((constructor)) static void msp_bundle_chdir(void)
{
    char path[PATH_MAX];
    CFBundleRef bundle = CFBundleGetMainBundle();
    CFURLRef url = bundle ? CFBundleCopyResourcesDirectoryURL(bundle) : NULL;

    if (url == NULL)
        return;

    if (!CFURLGetFileSystemRepresentation(url, true, (UInt8 *)path, sizeof(path)) ||
        chdir(path) != 0)
        fprintf(stderr, "Warning: could not switch to the app's Resources folder\n");

    CFRelease(url);
}
