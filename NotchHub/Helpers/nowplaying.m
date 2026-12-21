// Tiny bridge to macOS's Now Playing system (MediaRemote).
// Since macOS 15.4, ordinary apps can't talk to MediaRemote, but the system Perl still can,
// so Notch Hub runs:  NP_MODE=playing|cmd [NP_CMD=n] /usr/bin/perl -e '<load this dylib>'
//   playing → prints 1 or 0 (is the Now Playing app playing?)
//   cmd     → sends MediaRemote command NP_CMD (0 play, 1 pause, 2 toggle, 4 next, 5 previous)
// This lets Notch Hub show and control players like the Spotify web player in Chrome.
#import <Foundation/Foundation.h>
#include <dlfcn.h>
#include <stdlib.h>

typedef void (*GetPlaying)(dispatch_queue_t, void (^)(Boolean));
typedef Boolean (*SendCommand)(int, NSDictionary *);

__attribute__((constructor)) static void run(void) {
    const char *mode = getenv("NP_MODE");
    if (!mode) return;
    void *h = dlopen("/System/Library/PrivateFrameworks/MediaRemote.framework/MediaRemote", RTLD_NOW);
    if (!h) { printf("error\n"); fflush(stdout); return; }

    if (strcmp(mode, "cmd") == 0) {
        SendCommand send = (SendCommand)dlsym(h, "MRMediaRemoteSendCommand");
        const char *c = getenv("NP_CMD");
        printf("%d\n", send && c ? send(atoi(c), nil) : 0);
        fflush(stdout);
        return;
    }
    if (strcmp(mode, "playing") == 0) {
        GetPlaying playing = (GetPlaying)dlsym(h, "MRMediaRemoteGetNowPlayingApplicationIsPlaying");
        if (!playing) return;
        __block int done = 0;
        playing(dispatch_get_main_queue(), ^(Boolean p) { printf("%d\n", p ? 1 : 0); fflush(stdout); done = 1; });
        NSDate *end = [NSDate dateWithTimeIntervalSinceNow:2];
        while (!done && [end timeIntervalSinceNow] > 0) CFRunLoopRunInMode(kCFRunLoopDefaultMode, 0.05, true);
    }
}
