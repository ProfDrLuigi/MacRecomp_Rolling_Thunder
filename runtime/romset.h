/* romset.h - finds the 28 ROM chips of Rolling Thunder (rev 3) in a folder or an archive */
#ifndef ROMSET_H
#define ROMSET_H
#include <stddef.h>
#include <stdint.h>
enum { ROMSET_COUNT = 28 };
/* path (UTF-8): a folder, an archive (such as MAME's rthunder.zip) or any one of the ROM files.
 * Chips are recognised by their contents. The Mac build requires the original CRCs.
 * Returns 1 when the set is complete.
 * msg always gets a sentence for the player. */
int romset_open(const char *path, char *msg, size_t n);
const uint8_t *romset_get(const char *name, size_t size);   /* after a successful romset_open; NULL = no such chip */
void romset_free(void);
#ifdef __APPLE__
/* Only validated chips, written under their canonical names in a new directory. */
int romset_export(const char *folder);
#endif
#endif
