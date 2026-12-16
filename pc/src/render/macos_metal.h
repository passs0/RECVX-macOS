/* macOS Metal presenter: MetalFX Spatial Upscaling, MetalFX Frame Interpolation (macOS 26+),
   and Extended Dynamic Range (EDR) HDR output via zero-copy IOSurface OpenGL-to-Metal bridge. */
#pragma once
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

struct SDL_Window;

int  macos_metal_available(void);
int  macos_metal_framegen_supported(void);
int  macos_metal_hdr_supported(struct SDL_Window* win);
void macos_metal_set_active(struct SDL_Window* win, int active, int hdr);
unsigned int macos_metal_game_fbo(int w, int h);
unsigned int macos_metal_ui_fbo(int w, int h);
void macos_metal_present(struct SDL_Window* win, int game_w, int game_h,
                         int vx, int vy, int vw, int vh, int ww, int wh,
                         int metalfx, int framegen, int hdr,
                         int paper_white, int highlights, int vsync);
void macos_metal_set_perf_hud(int enabled);
void macos_metal_shutdown(void);

#ifdef __cplusplus
}
#endif
