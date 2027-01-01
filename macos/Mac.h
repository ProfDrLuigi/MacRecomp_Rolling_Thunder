#ifndef THUNDER_MAC_H
#define THUNDER_MAC_H
#include "menu.h"
#include <stdbool.h>

bool settings_use_folder(const char *folder);
int mac_startup(int argc, char **argv);
bool mac_show_launcher(void);
void mac_error(const char *message);
void mac_game_window(SDL_Window *window);
bool mac_metal_present(SDL_Renderer *renderer, const uint32_t *pixels, int width, int height, SDL_FRect target);
void mac_metal_close(void);
void mac_rumble(SDL_Gamepad *pad, unsigned event);
#endif
