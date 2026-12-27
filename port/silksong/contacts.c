// Unity 6000.0.50f1 (arm64) loses 960 bytes for every 2D collision it reports to a script: the report copies the
// collision into a pool made for the moment, each copy has its own list of contacts, and at the end the pool is
// thrown away without freeing the lists of the copies still in it. 0.5 to 1 MB per room in Silksong, until the memory is gone.
// Here: free those lists first. Only in a libunity.so with exactly this code.
#include <sys/mman.h>

enum {
    THROW_AWAY = 0xd93404,      // the function that throws a pool away
    AFTER_REPORT = 0xd87194,    // where it returns to at the end of a report
    FREE_LIST = 0x6ab160,       // dynamic_array's own free
    ENTRY = 104, ENTRIES = 255, NEXT_CHUNK = 26520, FIRST_FREE = 26528, FREE_COUNT = 26529
};
static char *unity;

struct pool { char *first_chunk; };
struct pool_holder { uint64_t label; struct pool *pool; };

__attribute__((used, visibility("hidden"))) void free_contacts(struct pool_holder *holder, char *back)
{
    if (back != unity + AFTER_REPORT || !holder->pool) return;
    void (*free_list)(void *) = (void (*)(void *))(unity + FREE_LIST);
    for (unsigned char *chunk = (unsigned char *)holder->pool->first_chunk; chunk; chunk = *(unsigned char **)(chunk + NEXT_CHUNK)) {
        // the free entries are a chain of numbers, each in the first byte of the one before
        char is_free[256] = { 0 };
        int next = chunk[FIRST_FREE];
        for (int i = 0; i < chunk[FREE_COUNT] && next < ENTRIES; i++) { is_free[next] = 1; next = chunk[next * ENTRY]; }
        for (int i = 0; i < ENTRIES; i++) if (!is_free[i]) free_list(chunk + i * ENTRY);
    }
}

__attribute__((used, visibility("hidden"))) uintptr_t throw_away_rest;
__attribute__((visibility("hidden"))) void throw_away(void);
__asm__(".text\n.hidden throw_away\n.global throw_away\nthrow_away:\n"
    "stp x0, x30, [sp, #-16]!\n mov x1, x30\n bl free_contacts\n ldp x0, x30, [sp], #16\n"
    // the four instructions that the jump to here replaced
    "stp x30, x23, [sp, #-48]!\n stp x22, x21, [sp, #16]\n stp x20, x19, [sp, #32]\n ldr x20, [x0, #8]\n"
    "adrp x16, throw_away_rest\n ldr x16, [x16, :lo12:throw_away_rest]\n br x16\n");

// called at every picture until Unity's library is there
static void fix_contacts(void)
{
    if (unity) return;
    char line[512];
    FILE *maps = fopen("/proc/self/maps", "r");
    while (maps && fgets(line, sizeof line, maps))
        if (strstr(line, "libunity.so")) { unity = (char *)strtoul(line, NULL, 16); break; }
    if (maps) fclose(maps);
    if (!unity) return;
    static const uint32_t function[] = { 0xa9bd5ffe, 0xa90157f6, 0xa9024ff4, 0xf9400414 };
    static const uint32_t free_list[] = { 0xa9bf4ffe, 0xaa0003f3, 0xf9400000 };
    uint32_t call = *(uint32_t *)(unity + AFTER_REPORT - 4);
    char *at = unity + THROW_AWAY, *page = (char *)((uintptr_t)at & ~4095ul);
    if (memcmp(at, function, 16) || memcmp(unity + FREE_LIST, free_list, 12) || call != 0x94000000 + (THROW_AWAY - (AFTER_REPORT - 4)) / 4
        || mprotect(page, 8192, PROT_READ | PROT_WRITE | PROT_EXEC)) {
        fprintf(stderr, "[contacts] not the libunity.so this was made for: left alone\n");
        return;
    }
    throw_away_rest = (uintptr_t)at + 16;
    uint32_t jump[4] = { 0x58000050, 0xd61f0200 };      // ldr x16, the address after this; br x16
    uintptr_t to = (uintptr_t)throw_away;
    memcpy(jump + 2, &to, 8);
    memcpy(at, jump, 16);
    __builtin___clear_cache(at, at + 16);
    mprotect(page, 8192, PROT_READ | PROT_EXEC);
    fprintf(stderr, "[contacts] on\n");
}
