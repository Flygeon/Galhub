#ifndef AIR_PLAYER_H
#define AIR_PLAYER_H
#include <stdint.h>
#include <stddef.h>

typedef struct Air Air;
enum { AIR_ERROR=-1, AIR_END=0, AIR_TEXT=1, AIR_CHOICE=2, AIR_MOVIE=3, AIR_CARD=4 };
/* IDs refer to the installed archives. The visual coordinates are 1280 x 720. */
typedef struct {
    int kind, scene, offset, voice, music, effect, loop, bg, sprite[2], x[2], y[2], frames, choices;
    char text[4096];
} AirFrame;
typedef struct { int width,height,left,top,anchorX,anchorY; unsigned char *rgba; } AirImage;
Air *air_open(const char *root);
void air_close(Air *game);
int air_start(Air *game, int chapter, int lang);
int air_step(Air *game, int choice);
int air_language(Air *game, int lang);
int air_lang(Air *game);
const AirFrame *air_frame(Air *game);
int air_chapters(Air *game);
int air_scene_name(Air *game, int index);
int air_image(Air *game,int id,AirImage *image);
unsigned char *air_sound(Air *game,int id,size_t *bytes);
unsigned char *air_wave(Air *game,int id,size_t *bytes);
size_t air_save_size(void);
int air_save(Air *game,void *buffer,size_t length);
int air_load(Air *game,const void *buffer,size_t length);
int air_audit(Air *game,int counts[6]);
#endif
