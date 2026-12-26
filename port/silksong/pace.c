// pace.so (LD_PRELOAD, ua_host's SDL_GL_SwapWindow): every picture stays on the screen for UA_PACE refreshes (2: 30 fps).
// Without it a frame is shown as soon as it is ready: a fast frame after a slow one is on the screen for one
// refresh, the slow one for three, and 30 fps on average looks uneven. Here the game may work ahead (the present
// thread holds finished frames), so a slow frame is covered by the ones before it.
#define _GNU_SOURCE
#include <dlfcn.h>
#include <fcntl.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/ioctl.h>
#include <time.h>
#include <unistd.h>

// drm.h's DRM_IOCTL_WAIT_VBLANK
struct vblank_request { uint32_t type, sequence; unsigned long signal; };
struct vblank_reply { uint32_t type, sequence; long seconds, microseconds; };
union vblank { struct vblank_request request; struct vblank_reply reply; };
#define WAIT_VBLANK _IOWR('d', 0x3a, union vblank)
enum { ABSOLUTE = 0, RELATIVE = 1 };

#include "contacts.c"

static int card = -1, screen = -1, refreshes;
static struct timespec shown;       // when the last picture was shown, where there is no refresh counter

// the refresh counter of a screen, or -1 when it is off or cannot tell
static int64_t count(int s)
{
    union vblank v;
    memset(&v, 0, sizeof v);
    v.request.type = RELATIVE | (uint32_t)s << 1;       // bits 1 to 5: the screen
    return ioctl(card, WAIT_VBLANK, &v) == 0 ? (int64_t)v.reply.sequence : -1;
}

static void start(void)
{
    const char *e = getenv("UA_PACE");
    refreshes = e ? atoi(e) : 0;
    if (refreshes < 2) return;
    card = open("/dev/dri/card0", O_RDWR | O_CLOEXEC);
    // the screen in use is the one whose counter runs (one that is off answers too)
    int64_t before[4];
    for (int s = 0; s < 4; s++) before[s] = count(s);
    usleep(50000);
    for (int s = 0; s < 4 && screen < 0; s++)
        if (before[s] >= 0 && count(s) > before[s]) screen = s;
    if (screen < 0) fprintf(stderr, "[pace] no refresh counter: every picture for %d/60 of a second by the clock\n", refreshes);
    else fprintf(stderr, "[pace] every picture for %d refreshes (screen %d)\n", refreshes, screen);
}

// No refresh counter: wait until the last picture was there long enough. Without this the game would run at 60.
static void wait_by_clock(void)
{
    struct timespec now;
    shown.tv_nsec += refreshes * 1000000000L / 60;
    if (shown.tv_nsec >= 1000000000L) { shown.tv_nsec -= 1000000000L; shown.tv_sec++; }
    clock_gettime(CLOCK_MONOTONIC, &now);
    if (now.tv_sec > shown.tv_sec || (now.tv_sec == shown.tv_sec && now.tv_nsec >= shown.tv_nsec)) shown = now;   // late: start again from here
    else clock_nanosleep(CLOCK_MONOTONIC, TIMER_ABSTIME, &shown, NULL);
}

void SDL_GL_SwapWindow(void *window)
{
    static void (*real)(void *);
    if (!real) { real = (void (*)(void *))dlsym(RTLD_NEXT, "SDL_GL_SwapWindow"); start(); }
    fix_contacts();
    real(window);                           // the picture appears at the next refresh
    if (refreshes < 2) return;
    int64_t now = screen < 0 ? -1 : count(screen);
    if (now < 0) { wait_by_clock(); return; }
    // Wait here, not before the call above: the present thread copies the next frame only after this,
    // so a button press reaches the screen a frame sooner.
    union vblank v;
    memset(&v, 0, sizeof v);
    v.request.type = ABSOLUTE | (uint32_t)screen << 1;
    v.request.sequence = (uint32_t)now + (uint32_t)refreshes;
    ioctl(card, WAIT_VBLANK, &v);
}

// Mono's collector returns a free block to the system only when it stayed free for 6 collections. The game collects
// a few times in an hour, so one very large room kept 90 MB for good. For the game's code to call after a collection:
// let every free block look 6 collections older for a moment, and return them all. Under the collector's own lock.
static size_t *collections;
static void (*return_old_blocks)(void);

static void *return_all_blocks(void *unused)
{
    *collections += 7;
    return_old_blocks();
    *collections -= 7;
    return unused;
}

void return_free_blocks(void)
{
    // the name inside libmonobdwgc-2.0.so
    void *mono = dlopen("libmonoboehm-2.0.so.1", RTLD_NOW | RTLD_NOLOAD);
    if (!mono) { fprintf(stderr, "[pace] Mono not found: its free memory stays\n"); return; }
    void *(*with_lock)(void *(*)(void *), void *) = (void *(*)(void *(*)(void *), void *))dlsym(mono, "GC_call_with_alloc_lock");
    collections = (size_t *)dlsym(mono, "GC_gc_no");
    return_old_blocks = (void (*)(void))dlsym(mono, "GC_unmap_old");
    if (with_lock && collections && return_old_blocks) with_lock(return_all_blocks, NULL);
}
