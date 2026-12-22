#include <stdint.h>
#include <stddef.h>
int study_budget(double,double,double,const int*,long,double*,double*);
uint32_t shot_update(uint32_t,double,double);
int64_t shot_minutes(int64_t);
int64_t oats_offset(double,int64_t,double,int64_t);
float oats_rms(const int16_t*,size_t);
void oats_pcm(const float*,int16_t*,size_t);
size_t current_exam(double,const double*,size_t);
int panel_page(int,int);
int clip_accept(const char *);
int clip_info(const char*,int64_t,void*,void(*)(void*,const char*,int64_t,int64_t,int64_t));
int clip_save_from(const char*,const char*,const void*,size_t,int,const char*);
int clip_save(const char *,const char *,const void *,size_t,int);
int clip_match(const char *,const char *);
int clip_rows(const char*,void*,void(*)(void*,int64_t,const char*,int));
int clip_read(const char*,int64_t,void*,void(*)(void*,const void*,int));
int clip_pin(const char*,int64_t);
void spring_step(double*,double*,double,double,double,int);
typedef struct {double enter,exit,x,y;int expanded;} Hover;
int hover_step(Hover*,double,double,double,int);
int oats_echo(const char*,const char*);
int orb_hit(double,double,int);
int orb_dwell(int*,double*,int,int,double);
int focus_end(double,double,int);
typedef struct {double due,until,blink,started;int last,action,mode,double_blink;} BuddyCycle;
int buddy_step(BuddyCycle*,double,double,int,int,int,uint32_t);
