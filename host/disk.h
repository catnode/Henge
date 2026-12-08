#ifndef HENGEVM_DISK_H
#define HENGEVM_DISK_H

#include <stdint.h>

/* A raw disk image file, optionally starting `offset` bytes in (QEMU's vmapple
   notes say the first 16 KB of auxiliary.bin is metadata the guest never sees). */
typedef struct HvDisk {
    int fd;
    int wfd;         /* writes, past the host's cache (F_NOCACHE); -1: through fd */
    uint64_t offset;
    uint64_t size;   /* bytes visible to the guest */
    int readonly;
    int zero_holes;  /* an aligned write of nothing but zeros becomes a hole (HV_ZERO_HOLES, on by default) */
    uint64_t holed;  /* bytes given back to the host so far (atomic) */
} HvDisk;

int hv_disk_open(HvDisk *d, const char *path, uint64_t offset, int readonly);
void hv_disk_close(HvDisk *d);
/* Return 0, or -1 on an I/O error or an access past the end. */
int hv_disk_read(HvDisk *d, uint64_t off, void *buf, uint64_t len);
int hv_disk_write(HvDisk *d, uint64_t off, const void *buf, uint64_t len);
int hv_disk_flush(HvDisk *d);
/* The guest no longer needs [off, off + len): the whole host blocks in it go back to the host's disk.
   With `zero`, what is left at the edges is written with zeros, so all of it reads back as zeros. */
int hv_disk_release(HvDisk *d, uint64_t off, uint64_t len, int zero);

#endif
