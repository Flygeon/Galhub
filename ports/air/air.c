#include "air.h"
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <math.h>
#include <limits.h>

typedef unsigned char Byte;
static unsigned u16(const Byte *p){ return p[0] | ((unsigned)p[1]<<8); }
static uint32_t u32(const Byte *p){ return u16(p) | ((uint32_t)u16(p+2)<<16); }
static int s16(const Byte *p){return (int16_t)u16(p);}
static int coord(const Byte *p){float x; memcpy(&x,p,4); return isfinite(x)&&fabsf(x)<8192?(int)roundf(x):0;}
static void put32(Byte *p,uint32_t x){for(int i=0;i<4;i++)p[i]=(Byte)(x>>(8*i));}
static uint32_t checksum(const Byte *p,size_t n){uint32_t v=2166136261u;while(n--)v=(v^*p++)*16777619u;return v;}

typedef struct { char *path; Byte *head; unsigned table, base, count, align, names, size; } Pak;
static int entry(const Pak *pak,unsigned id,unsigned *start,unsigned *size){
    if(!pak->head || id<pak->base || id-pak->base>=pak->count)return 0;
    const Byte *row=pak->head+pak->table+8*(id-pak->base);
    uint64_t pos=(uint64_t)u32(row)*pak->align;unsigned n=u32(row+4);
    if(pos<u32(pak->head)||!n||n>32*1024*1024||pos+n>pak->size)return 0;
    *start=(unsigned)pos;*size=n;return 1;
}
static int index_pak(Pak *pak,const char *root,const char *path){
    size_t n=strlen(root)+strlen(path)+8;pak->path=malloc(n);if(!pak->path)return 0;
    snprintf(pak->path,n,"%s/files/%s",root,path);
    FILE *f=fopen(pak->path,"rb");if(!f)return 0;
    Byte b[36];int ok=0;
    if(fread(b,1,sizeof b,f)!=sizeof b||fseek(f,0,SEEK_END))goto done;
    long size=ftell(f);if(size<=0||(unsigned long)size>INT_MAX)goto done;
    pak->size=(unsigned)size; unsigned h=u32(b);pak->count=u32(b+4);pak->base=u32(b+8);pak->align=u32(b+12);
    pak->table=((34+6*b[32]+3u)&~3u)+4;
    if(h>pak->size||h>4*1024*1024||!pak->count||pak->count>100000||pak->table+pak->count*8>h||
       !(pak->align==4||pak->align==2048))goto done;
    pak->head=malloc(h);if(!pak->head||fseek(f,0,SEEK_SET)||fread(pak->head,1,h,f)!=h)goto done;
    pak->names=u32(pak->head+pak->table-4);if(pak->names>=h)goto done;
    ok=1;
done:fclose(f);return ok;
}
static Byte *read_entry(const Pak *pak,unsigned id,size_t *size){
    unsigned pos,n;if(!entry(pak,id,&pos,&n))return NULL;
    FILE *fp=fopen(pak->path,"rb");if(!fp)return NULL;
    Byte *b=malloc(n);if(!b||fseek(fp,(long)pos,SEEK_SET)||fread(b,1,n,fp)!=n){free(b);b=NULL;}
    fclose(fp);if(b)*size=n;return b;
}

enum {SCRIPT,BG,EVENT,CHARACTER,OTHER,VOICE,EXTRA,MUSIC,EFFECT,PAK_COUNT};
static const char *const bank[PAK_COUNT]={"SCRIPT.PAK","image/BGCG.PAK","image/EVENTCG.PAK","image/CHARCG.PAK","image/OTHCG.PAK",
    "voice/VOICE.PAK","voice/VOICE1.PAK","music/MUSIC.PAK","se/SE.PAK"};
typedef struct { const Byte *p; unsigned len; int number; Byte *boundaries; } Scene;
typedef struct {
    int32_t scene,pc,language,flags[128],persistent[128],selection,extra,bg,actors[2],x[2],y[2],music,loop;
} State;
struct Air { Pak banks[PAK_COUNT];Scene scenes[26];State state;AirFrame current;Byte *script;uint32_t version;Byte card[421]; };
/* Pre-rendered title cards use adjacent base, _en, _zc entries. Keep the base ID in saves. */
static int card_index(Air *g){
    const Pak *p=g->banks+OTHER;
    if(p->base!=25001||p->count!=sizeof g->card)return 0;
    const Byte *at=p->head+p->names,*end=p->head+u32(p->head);
    for(unsigned i=0;i<p->count;i++){
        const Byte *nul=memchr(at,0,(size_t)(end-at));if(!nul)return 0;
        size_t n=(size_t)(nul-at);const Byte *en=nul+1;
        if(n&&i+2<p->count&&(size_t)(end-en)>=2*(n+4)&&!memcmp(at,en,n)&&!memcmp(en+n,"_en",4)){
            const Byte *zc=en+n+4;
            g->card[i]=!memcmp(at,zc,n)&&!memcmp(zc+n,"_zc",4);
        }
        at=en;
    }
    return 1;
}
static int scene_index(Air *game,int number){for(int i=0;i<26;i++)if(game->scenes[i].number==number)return i;return -1;}
int air_chapters(Air *g){return g?26:0;}
int air_scene_name(Air *g,int index){return g&&index>=0&&index<26?g->scenes[index].number:0;}
void air_close(Air *g){
    if(!g)return;
    for(int i=0;i<PAK_COUNT;i++){free(g->banks[i].head);free(g->banks[i].path);}
    for(int i=0;i<26;i++)free(g->scenes[i].boundaries);
    free(g->script);free(g);
}
Air *air_open(const char *root){
    if(!root)return NULL;Air *g=calloc(1,sizeof *g);if(!g)return NULL;
    for(int i=0;i<PAK_COUNT;i++)if(!index_pak(g->banks+i,root,bank[i]))goto fail;
    if(!card_index(g))goto fail;
    Pak *pak=g->banks+SCRIPT;
    if(pak->count!=35||pak->base!=1||pak->size>12000000)goto fail;
    FILE *f=fopen(pak->path,"rb");if(!f)goto fail;
    g->script=malloc(pak->size);size_t n=g->script?fread(g->script,1,pak->size,f):0;fclose(f);
    if(n!=pak->size)goto fail;
    g->version=checksum(g->script,n);unsigned name=pak->names;
    for(int i=0;i<26;i++){
        Scene *s=g->scenes+i;unsigned pos;
        if(!entry(pak,i+1,&pos,&s->len)||name+8>u32(pak->head)||memcmp(pak->head+name,"seen",4)||pak->head[name+7])goto fail;
        s->number=atoi((const char *)pak->head+name+4);name+=8;
        s->p=g->script+pos;s->boundaries=calloc(s->len/2+1,1);if(!s->boundaries)goto fail;
        for(unsigned k=0;k<s->len;){
            if(s->len-k<4)goto fail;
            unsigned len=u16(s->p+k);if(len<4||len+(len&1)>s->len-k)goto fail;
            s->boundaries[k/2]=1;k+=len+(len&1);
        }
    }
    return g;
fail:air_close(g);return NULL;
}

/* Signed string lengths select UTF-16LE or a byte string. Empty fields have no terminator. */
static int field(const Byte **cursor,const Byte *end,char *out,size_t cap){
    const Byte *p=*cursor;if(end-p<2)return 0;int m=s16(p);p+=2;
    size_t n=m<0?(size_t)-m:(size_t)m*2,term=m<0?1:m?2:0;
    if((size_t)(end-p)<n+term || (term&&p[n]) || (term==2&&p[n+1]))return 0;
    *cursor=p+n+term;if(!out)return 1;
    size_t w=0;if(m<=0){if(n>=cap)return 0;memcpy(out,p,n);w=n;}
    for(int i=0;i<m;i++){
        unsigned cp=u16(p+2*i);if(cp>=0xd800&&cp<0xdc00){
            if(++i>=m)return 0;unsigned lo=u16(p+2*i);if(lo<0xdc00||lo>=0xe000)return 0;
            cp=0x10000+((cp-0xd800)<<10)+lo-0xdc00;
        }else if(cp>=0xdc00&&cp<0xe000)return 0;
        if(w+4>=cap)return 0;
        if(cp<128)out[w++]=(char)cp;
        else{
            if(cp<2048)out[w++]=(char)(192|(cp>>6));
            else{
                if(cp<65536)out[w++]=(char)(224|(cp>>12));
                else{out[w++]=(char)(240|(cp>>18));out[w++]=(char)(128|((cp>>12)&63));}
                out[w++]=(char)(128|((cp>>6)&63));
            }
            out[w++]=(char)(128|(cp&63));
        }
    }
    out[w]=0;return 1;
}
static int lines(AirFrame *fr,int lang,unsigned op,const Byte *p,const Byte *end){
    unsigned prefix=op==0x128?8:op==0x32b?5:4;
    if(end-p<prefix||lang<0||lang>2)return 0;
    fr->voice=op==0x324?u16(p+2):0;p+=prefix;
    for(int i=0;i<3;i++)if(!field(&p,end,i==lang?fr->text:NULL,sizeof fr->text))return 0;
    if(op==0x128){
        if(end-p!=4)return 0;fr->choices=u16(p+2);int count=1;
        for(char *q=fr->text;(q=strstr(q,"$d"));q+=2)count++;
        if(count!=fr->choices||count<2||count>3)return 0;
    }else if(end-p!=(op==0x32b?1:5))return 0;
    return 1;
}
static int32_t *variable(State *s,int id){
    if(id>=0&&id<128)return &s->flags[id];
    if(id>=12000&&id<12128)return &s->persistent[id-12000];
    if(id==6001)return &s->selection;
    if(id==24003)return &s->extra;
    return NULL;
}
static int jump_ok(const Scene *s,unsigned pc){return pc<s->len&&!(pc&1)&&s->boundaries[pc/2];}
static int condition(State *s,const Byte *r,const Byte *end,int *ok){
    char expr[64],op[3]={0};int key,val,n=0;
    if(!field(&r,end,expr,sizeof expr)||end-r!=4||sscanf(expr,"(#%d%2[!=]%d)%n",&key,op,&val,&n)!=3||!n||expr[n])return 0;
    int32_t *v=variable(s,key);if(!v|| (strcmp(op,"==")&&strcmp(op,"!=")))return 0;
    *ok=(*v==val)^(op[0]=='!');return 1;
}
static int fail(Air *g,unsigned op){
    g->current.kind=AIR_ERROR;
    snprintf(g->current.text,sizeof g->current.text,"Script error: seen%d +%x, op %04x",g->current.scene,g->current.offset,op);
    return AIR_ERROR;
}
static int run(Air *g){
    State *s=&g->state; AirFrame *fr=&g->current;memset(fr,0,sizeof *fr);
    for(int fuel=0;fuel<50000;fuel++){
        if(s->scene<0||s->scene>=26)return fail(g,0xffff);
        const Scene *sc=g->scenes+s->scene;fr->scene=sc->number;fr->offset=s->pc;
        if(!jump_ok(sc,s->pc))return fail(g,0xfffe);
        const Byte *rec=sc->p+s->pc,*end=rec+u16(rec);unsigned op=u16(rec+2);
        const Byte *r=rec+((op&0x100)?6:4);if(r>end)return fail(g,op);
        int len=(int)(end-r),next=s->pc+(int)((u16(rec)+1)&~1u);
        switch(op){
        case 0x324: case 0x32b: case 0x128:
            if(!lines(fr,s->language,op,r,end))return fail(g,op);
            if(!fr->text[0]&&!fr->voice)break;
            fr->kind=op==0x128?AIR_CHOICE:op==0x32b?AIR_CARD:AIR_TEXT;break;
        case 0x377:
            if(len<6)return fail(g,op);r+=2;
            if(!field(&r,end,fr->text,sizeof fr->text)||(strcmp(fr->text,"AIR_OP_A")&&strcmp(fr->text,"AIR_OP_B")))return fail(g,op);
            fr->kind=AIR_MOVIE;break;
        case 0x1:case 0x101:{
            if(len!=4)return fail(g,op);int32_t *v=variable(s,u16(r));if(v)*v=s16(r+2);break;}
        case 0x100:{
            if(len<5)return fail(g,op);int32_t *dst=variable(s,u16(r));char ref[32];r+=2;
            if(!dst||!field(&r,end,ref,sizeof ref)||*ref!='#')return fail(g,op);
            int32_t *src=variable(s,atoi(ref+1));if(!src)return fail(g,op);*dst=*src;break;}
        case 0x113:{
            int ok;if(!condition(s,r,end,&ok))return fail(g,op);
            if(!ok)next=(int)u32(end-4);break;}
        case 0xf:case 0x10f:
            if(len!=4)return fail(g,op);next=(int)u32(r);break;
        case 0x115:{
            char target[24];if(!field(&r,end,target,sizeof target)||strncmp(target,"seen",4))return fail(g,op);
            int idx=scene_index(g,atoi(target+4));if(idx<0)return fail(g,op);s->scene=idx;next=0;break;}
        case 0x19:case 0x119:case 0x319:
            return fr->kind=AIR_END;
        case 0x35:case 0x135:
            if(len==2&&r[0]==2&&r[1]==255)s->actors[0]=s->actors[1]=0;
            break;
        case 0x37:case 0x137:
            if(len<4)return fail(g,op);
            if(!r[0])s->bg=u16(r+2);
            else if(r[0]==2&&r[1]<2&&len==14){int k=r[1];s->actors[k]=u16(r+2);s->x[k]=coord(r+6);s->y[k]=coord(r+10);}
            else return fail(g,op);
            break;
        case 0x16b:case 0x17b:
            if(len&&len<4)return fail(g,op);s->music=len?u32(r):0;break;
        case 0x171:case 0x71:
            if(len<5)return fail(g,op);
            if(len==6&&r[5]==2)s->loop=u32(r+1);
            else if(!u32(r+1))s->loop=0;
            else fr->effect=u32(r+1);break;
        case 0x4a:case 0x14a:case 0x148:
            if(len>=2)fr->frames=u16(r);break;
        /* Known presentation / system commands not yet rendered with full fidelity.
           Their scope is reported separately from the branch interpreter. */
        case 0x1a:case 0x1b:case 0x29:case 0x36:case 0x41:case 0x48:case 0x7c:case 0x89:
        case 0x10b:case 0x129:case 0x12d:case 0x130:case 0x134:case 0x136:case 0x13a:case 0x13e:
        case 0x141:case 0x16d:case 0x17a:case 0x17c:case 0x318:case 0x37c:break;
        default:return fail(g,op);
        }
        if(fr->kind){
            fr->bg=s->bg;fr->music=s->music;fr->loop=s->loop;
            if(fr->kind==AIR_CARD){
                if(s->bg<25001||s->bg>25421||!g->card[s->bg-25001])return fail(g,op);
                fr->bg+=s->language;
            }
            for(int k=0;k<2;k++){fr->sprite[k]=s->actors[k];fr->x[k]=s->x[k];fr->y[k]=s->y[k];}
            return fr->kind;
        }
        s->pc=next;
    }
    return fail(g,0xfffd);
}
int air_start(Air *g,int chapter,int lang){
    if(!g||lang<0||lang>2)return AIR_ERROR;int idx=scene_index(g,chapter);if(idx<0)return AIR_ERROR;
    memset(&g->state,0,sizeof g->state);g->state.scene=idx;g->state.language=lang;return run(g);
}
int air_language(Air *g,int lang){if(!g||lang<0||lang>2)return AIR_ERROR;g->state.language=lang;return run(g);}
int air_step(Air *g,int choice){
    if(!g||g->current.kind<=0)return AIR_ERROR;
    if(g->current.kind==AIR_CHOICE){if(choice<0||choice>=g->current.choices)return AIR_ERROR;g->state.selection=choice;}
    else if(choice!=-1)return AIR_ERROR;
    State *s=&g->state;const Scene *sc=g->scenes+s->scene;
    if(!jump_ok(sc,s->pc))return fail(g,0xfffe);s->pc+=(int)((u16(sc->p+s->pc)+1)&~1u);return run(g);
}
const AirFrame *air_frame(Air *g){return g?&g->current:NULL;}
int air_lang(Air *g){return g?g->state.language:2;}
/* This edition targets little-endian ARM64 and x64. State contains fixed-width words, never pointers. */
_Static_assert(sizeof(State)==(3+256+2+1+6+2)*4,"save layout drift");
size_t air_save_size(void){return 16+sizeof(State);}
int air_save(Air *g,void *buffer,size_t n){
    if(!g||!buffer||n!=air_save_size()||g->current.kind<=0)return 0;
    Byte *b=buffer;memcpy(b,"AIR1SAVE",8);put32(b+8,g->version);
    memcpy(b+16,&g->state,sizeof(State));put32(b+12,checksum(b+16,n-16));return 1;
}
int air_load(Air *g,const void *buffer,size_t n){
    const Byte *b=buffer;if(!b||!g||n!=air_save_size()||memcmp(b,"AIR1SAVE",8)||u32(b+8)!=g->version||u32(b+12)!=checksum(b+16,n-16))return 0;
    State value;memcpy(&value,b+16,sizeof value);
    if(value.scene<0||value.scene>=26||value.language<0||value.language>2)return 0;
    Scene *sc=g->scenes+value.scene;if(!jump_ok(sc,value.pc))return 0;
    unsigned op=u16(sc->p+value.pc+2);if(op!=0x324&&op!=0x128&&op!=0x32b&&op!=0x377)return 0;
    State old=g->state;AirFrame prev=g->current;g->state=value;
    if(run(g)<=0){g->state=old;g->current=prev;return 0;}return 1;
}

/* CZ streams use independent 16-bit LZW blocks. Index 256 is reserved, first phrase is 257. */
static int expand_block(const Byte *input,unsigned count,Byte *out,unsigned size,uint32_t *offsets){
    if(!count||count>65280)return 0;
    unsigned used=0;
    for(unsigned i=0;i<count;i++){
        unsigned code=u16(input+2*i);offsets[i]=used;
        if(code<256){if(used==size)return 0;out[used++]=(Byte)code;}
        else{
            if(code<257||code-257>=i)return 0;
            unsigned idx=code-257,start=offsets[idx],len=offsets[idx+1]-start+1;
            if(len>size-used)return 0;
            /* The final byte may come from the phrase being emitted (KwKwK). */
            for(unsigned k=0;k<len;k++)out[used+k]=out[start+k];
            used+=len;
        }
    }
    return used==size;
}
static void delta(Byte *buf,unsigned pitch,unsigned height){
    unsigned group=(height+2)/3;
    for(unsigned y=1;y<height;y++)if(y%group){
        Byte *line=buf+(size_t)y*pitch;
        for(unsigned x=0;x<pitch;x++)line[x]=(Byte)(line[x]+(line-pitch)[x]);
    }
}
static int unpack_cz(const Byte *b,size_t n,AirImage *im){
    if(n<32||b[0]!='C'||b[1]!='Z'||(b[2]!='4'&&b[2]!='3')||b[3]||b[12]!=32)return 0;
    unsigned h=u32(b+4),w=u16(b+8),height=u16(b+10);
    if(h<28||h>n-4||!w||!height||w>4096||height>8192||w*height>8388608)return 0;
    unsigned blocks=u32(b+h);if(!blocks||blocks>512||h+4+blocks*8>n)return 0;
    unsigned pixels=w*height,bytes=4*pixels;Byte *raw=malloc(bytes);uint32_t *offs=malloc(65536*sizeof *offs);
    int ok=0;unsigned pos=h+4+8*blocks,written=0;
    if(!raw||!offs)goto done;
    for(unsigned i=0;i<blocks;i++){
        unsigned count=u32(b+h+4+8*i),size=u32(b+h+8+8*i);
        if(count>(n-pos)/2||size>bytes-written||!expand_block(b+pos,count,raw+written,size,offs))goto done;
        written+=size;pos+=count*2;
    }
    if(written!=bytes||pos!=n)goto done;
    if(b[2]=='4'){
        delta(raw,w*3,height);delta(raw+3*pixels,w,height);
        im->rgba=malloc(bytes);if(!im->rgba)goto done;
        for(unsigned i=0;i<pixels;i++){
            memcpy(im->rgba+i*4,raw+i*3,3);im->rgba[i*4+3]=raw[3*pixels+i];
        }
    }else{delta(raw,w*4,height);im->rgba=raw;raw=NULL;}
    im->width=w;im->height=height;im->left=s16(b+16);im->top=s16(b+18);
    im->anchorX=h>=32?s16(b+28):s16(b+24)/2;im->anchorY=h>=32?s16(b+30):s16(b+26);
    ok=1;
done:free(offs);free(raw);return ok;
}
static int image_layer(Air *g,int id,AirImage *im,int nested){
    if(!g||!im||id<=0)return 0;
    *im=(AirImage){0};
    int bankIndex=id<1001?BG:id<10001?EVENT:id<25001?CHARACTER:OTHER;
    size_t n;Byte *b=read_entry(g->banks+bankIndex,(unsigned)id,&n);
    if(!b)return 0;int ok=unpack_cz(b,n,im);free(b);if(!ok)return 0;
    const Pak *pak=g->banks+bankIndex;
    for(int i=0;i<pak->head[32];i++){
        const Byte *section=pak->head+34+6*i;
        if(u16(section)!=0x0201)continue;
        uint64_t at=(uint64_t)u32(section+2)+2*(id-pak->base);
        if(at+2>u32(pak->head))goto invalid;
        int base=u16(pak->head+at);if(!base)break;
        AirImage body;
        if(nested||!image_layer(g,base,&body,1))goto invalid;
        int x=im->left-body.left,y=im->top-body.top;
        if(x<0||y<0||x+im->width>body.width||y+im->height>body.height){free(body.rgba);goto invalid;}
        for(int row=0;row<im->height;row++){
            Byte *dst=body.rgba+4*((row+y)*body.width+x),*src=im->rgba+4*row*im->width;
            for(int col=0;col<im->width;col++,src+=4,dst+=4){
                unsigned a=src[3];if(!a)continue;
                if(a==255||!dst[3]){memcpy(dst,src,4);continue;}
                unsigned da=(255-a)*dst[3],total=255*a+da;
                for(int k=0;k<3;k++)dst[k]=(Byte)((src[k]*a*255+dst[k]*da+total/2)/total);
                dst[3]=(Byte)((total+127)/255);
            }
        }
        free(im->rgba);*im=body;break;
    }
    return 1;
invalid: free(im->rgba);im->rgba=NULL;return 0;
}
int air_image(Air *g,int id,AirImage *im){return image_layer(g,id,im,0);}
unsigned char *air_sound(Air *g,int id,size_t *bytes){
    if(!g||!bytes||id<=0)return NULL;
    int bankIndex=id>=200001?EFFECT:id>=100001?MUSIC:id>=55001?EXTRA:VOICE;
    Byte *b=read_entry(g->banks+bankIndex,(unsigned)id,bytes);
    if(!b||*bytes<44||memcmp(b,"OggS",4)||memcmp(b+29,"vorbis",6)){free(b);return NULL;}
    return b;
}
extern int stb_vorbis_decode_memory(const unsigned char *,int,int *,int *,short **);
Byte *air_wave(Air *g,int id,size_t *bytes){
    size_t n;Byte *ogg=air_sound(g,id,&n);if(!ogg)return NULL;
    short *data=NULL;int channels=0,rate=0;
    int frames=stb_vorbis_decode_memory(ogg,(int)n,&channels,&rate,&data);free(ogg);
    if(frames<=0||!data||(channels!=1&&channels!=2)||rate!=48000||frames>rate*900){free(data);return NULL;}
    unsigned length=(unsigned)frames*channels*2;Byte *w=malloc(length+44);
    if(w){memcpy(w,"RIFF\0\0\0\0WAVEfmt ",16);put32(w+4,length+36);put32(w+16,16);
        put32(w+20,1u|((unsigned)channels<<16));put32(w+24,rate);put32(w+28,rate*channels*2);
        put32(w+32,(16u<<16)|channels*2u);memcpy(w+36,"data",4);put32(w+40,length);
        memcpy(w+44,data,length);*bytes=length+44;}
    free(data);return w;
}
int air_audit(Air *g,int counts[6]){
    if(!g)return 0;memset(counts,0,6*sizeof(int));
    for(int i=0;i<26;i++){
        Scene *s=g->scenes+i;
        for(unsigned pc=0;pc<s->len;){
            const Byte *b=s->p+pc;unsigned n=u16(b),op=u16(b+2);const Byte *end=b+n,*r=b+((op&256)?6:4);
            if(r>end)return 0;counts[0]++;
            if(op==0x324||op==0x128||op==0x32b){
                AirFrame fr={0};for(int lang=0;lang<3;lang++)if(!lines(&fr,lang,op,r,end))return 0;
                counts[op==0x324?1:op==0x128?2:3]++;
                if(fr.voice){unsigned start,size;if(!entry(g->banks+(fr.voice>55000?EXTRA:VOICE),fr.voice,&start,&size))return 0;counts[4]++;}
            }else if(op==0x113||op==0x10f||op==0x0f){
                int result;if(end-r<4||!jump_ok(s,u32(end-4))||(op==0x113&&!condition(&g->state,r,end,&result)))return 0;
                counts[5]++;
            }
            pc+=n+(n&1);
        }
    }
    return 1;
}
