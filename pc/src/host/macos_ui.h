#ifndef RECVX_MACOS_UI_H
#define RECVX_MACOS_UI_H
#ifdef __cplusplus
extern "C" {
#endif

void macos_ui_toggle_settings(void);
void macos_ui_show_settings(int show);
void macos_ui_toggle_cheats(void);
void macos_ui_show_cheats(int show);
void macos_ui_close_all(void);
int  macos_ui_is_open(void);

#ifdef __cplusplus
}
#endif
#endif
