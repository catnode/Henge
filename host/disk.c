#include <fcntl.h>
#include <errno.h>
#include "../core/machine.h"
#include "disk.h"

#include <fcntl.h>
#include <sys/stat.h>
#include <stdlib.h>
#include <unistd.h>
#include <stdio.h>
#include <string.h>

#define DISK_IO_CHUNK (128u << 20)
#define HOLE_BLOCK 4096u /* APFS's block: a hole starts and ends on one */

/* Give [at, at + len) of the file back to the host's disk; both must be on HOLE_BLOCK. Reads then see zeros. */
static int punch(HvDisk *d, uint64_t at, uint64_t len) {
    if (!len) return 0;
#ifdef F_PUNCHHOLE
    struct fpunchhole ph = {.fp_flags = 0, .reserved = 0, .fp_offset = (off_t)at, .fp_length = (off_t)len};
    if (fcntl(d->fd, F_PUNCHHOLE, &ph) == 0) {
        uint64_t before = __atomic_fetch_add(&d->holed, len, __ATOMIC_RELAXED);
        /* Each time another gigabyte has gone back, say so. */
        if ((before >> 30) != ((before + len) >> 30))
            fprintf(stderr, "hengevm: disk: %llu MB given back to the device so far\n", (unsigned long long)((before + len) >> 20));
        return 0;
    }
    static int told;
    if (told++ < 4) fprintf(stderr, "hengevm: disk: making a hole of %llu KB at %llu failed: %s\n",
                            (unsigned long long)(len >> 10), (unsigned long long)at, strerror(errno));
#endif
    return -1;
}

static int all_zero(const void *buf, uint64_t len) {
    const uint64_t *w = buf;
    for (uint64_t i = 0; i < len / 8; i++)
        if (w[i]) return 0;
    return 1;
}

int hv_disk_open(HvDisk *d, const char *path, uint64_t offset, int readonly) {
    d->wfd = -1;
    d->fd = open(path, readonly ? O_RDONLY : O_RDWR);
    if (d->fd < 0) return -1;
    struct stat st;
    if (fstat(d->fd, &st) != 0 || (uint64_t)st.st_size < offset) {
        close(d->fd);
        d->fd = -1;
        return -1;
    }
    d->offset = offset;
    d->size = (uint64_t)st.st_size - offset;
    d->readonly = readonly;
    d->holed = 0;
    const char *zh = getenv("HV_ZERO_HOLES");
    d->zero_holes = !readonly && !(zh && !atoi(zh));
    /* HV_WRITE_CACHE=0: writes skip the host's cache (F_NOCACHE), so a long run of them cannot pile up
       gigabytes of dirty pages; reads stay cached, and the kernel keeps the two coherent. Off by default:
       on the Mac bench big writes took 2-3x as long that way (2 GB + sync 4-6 s -> 9-17 s) and everyday
       work was no faster. The phone's installer turns it on for the restore, which writes ~15 GB at once. */
    const char *wc = getenv("HV_WRITE_CACHE");
    if (!readonly && wc && !atoi(wc)) {
        d->wfd = open(path, O_RDWR);
        if (d->wfd >= 0 && fcntl(d->wfd, F_NOCACHE, 1) == -1) {
            close(d->wfd);
            d->wfd = -1;
        }
    }
    return 0;
}

void hv_disk_close(HvDisk *d) {
    if (d->fd >= 0) close(d->fd);
    if (d->wfd >= 0) close(d->wfd);
    d->fd = d->wfd = -1;
}

int hv_disk_read(HvDisk *d, uint64_t off, void *buf, uint64_t len) {
    if (off > d->size || len > d->size - off) return -1;
    uint8_t *p = buf;
    while (len) {
        size_t count = len > DISK_IO_CHUNK ? DISK_IO_CHUNK : (size_t)len;
        ssize_t n = pread(d->fd, p, count, (off_t)(d->offset + off));
        if (n < 0 && errno == EINTR) continue;
        if (n <= 0) return -1;
        p += n;
        off += (uint64_t)n;
        len -= (uint64_t)n;
    }
    return 0;
}

int hv_disk_write(HvDisk *d, uint64_t off, const void *buf, uint64_t len) {
    if (d->readonly || off > d->size || len > d->size - off) return -1;
    /* Zeros over whole blocks: a hole reads back the same, and what was there goes back to the host. This is
       how space the Mac has freed can be reclaimed when it does not say so itself: fill its free space with
       a file of zeros and delete it. */
    uint64_t at = d->offset + off;
    if (d->zero_holes && len >= HOLE_BLOCK && !(at % HOLE_BLOCK) && !(len % HOLE_BLOCK) &&
        !((uintptr_t)buf & 7) && all_zero(buf, len) && punch(d, at, len) == 0)
        return 0;
    const uint8_t *p = buf;
    while (len) {
        size_t count = len > DISK_IO_CHUNK ? DISK_IO_CHUNK : (size_t)len;
        ssize_t n = pwrite(d->wfd >= 0 ? d->wfd : d->fd, p, count, (off_t)(d->offset + off));
        if (n < 0 && errno == EINTR) continue;
        if (n <= 0) return -1;
        p += n;
        off += (uint64_t)n;
        len -= (uint64_t)n;
    }
    return 0;
}

int hv_disk_release(HvDisk *d, uint64_t off, uint64_t len, int zero) {
    if (d->readonly || off > d->size || len > d->size - off) return -1;
    uint64_t at = d->offset + off, end = at + len;
    uint64_t first = (at + HOLE_BLOCK - 1) / HOLE_BLOCK * HOLE_BLOCK, last = end / HOLE_BLOCK * HOLE_BLOCK;
    if (first >= last) first = last = end; /* no whole block inside: only the edge below */
    if (punch(d, first, last - first) != 0 && zero) first = last = end; /* could not: zeros all the way */
    if (zero) {
        static const uint8_t zeros[HOLE_BLOCK];
        for (uint64_t p = at; p < first;) { /* the edges, and whatever could not be a hole */
            uint64_t n = first - p < HOLE_BLOCK ? first - p : HOLE_BLOCK;
            if (pwrite(d->wfd >= 0 ? d->wfd : d->fd, zeros, (size_t)n, (off_t)p) != (ssize_t)n) return -1;
            p += n;
        }
        for (uint64_t p = last; p < end;) {
            uint64_t n = end - p < HOLE_BLOCK ? end - p : HOLE_BLOCK;
            if (pwrite(d->wfd >= 0 ? d->wfd : d->fd, zeros, (size_t)n, (off_t)p) != (ssize_t)n) return -1;
            p += n;
        }
    }
    return 0;
}

/* HV_FLUSH: 0 fsync; 1 nothing here, what was written is safe in the host's cache as long as the
   host runs; 2 fcntl(F_BARRIERFSYNC). */
int hv_disk_flush(HvDisk *d) {
    if (d->readonly) return 0;
    switch (hv_knob[HV_K_FLUSH]) {
    case 1: return 0;
    case 2: return fcntl(d->fd, F_BARRIERFSYNC) == -1 ? -1 : 0;
    default: return fsync(d->fd);
    }
}
