/* DualSense / DualSense Edge input report -> buttons and sticks. */
#include <stdint.h>
enum { B_A=1<<0, B_B=1<<1, B_X=1<<2, B_Y=1<<3, B_LB=1<<4, B_RB=1<<5, B_LT=1<<6, B_RT=1<<7,
       B_BACK=1<<8, B_START=1<<9, B_LS=1<<10, B_RS=1<<11, B_PS=1<<12, B_TOUCH=1<<13,
       B_UP=1<<14, B_RIGHT=1<<15, B_DOWN=1<<16, B_LEFT=1<<17 };
typedef struct { uint32_t b; uint8_t lx, ly, rx, ry, lt, rt; } pad_t;
/* len: the HID caps' input report length (64 over USB). Returns 0 for reports it does not know. */
static int parse(const uint8_t *r, unsigned got, unsigned len, pad_t *p) {
    const uint8_t *s, *bt; uint8_t lt, rt;
    if (got >= 12 && r[0] == 0x31)                   { s = r + 2; bt = s + 7; lt = s[4]; rt = s[5]; }  /* Bluetooth, full */
    else if (got >= 11 && r[0] == 0x01 && len == 64) { s = r + 1; bt = s + 7; lt = s[4]; rt = s[5]; }  /* USB */
    else if (got >= 10 && r[0] == 0x01)              { s = r + 1; bt = s + 4; lt = s[7]; rt = s[8]; }  /* Bluetooth, simple */
    else return 0;
    uint32_t b = 0; unsigned hat = bt[0] & 15;
    if (bt[0] & 0x10) b |= B_X;  if (bt[0] & 0x20) b |= B_A;  if (bt[0] & 0x40) b |= B_B;  if (bt[0] & 0x80) b |= B_Y;
    if (bt[1] & 0x01) b |= B_LB; if (bt[1] & 0x02) b |= B_RB; if (bt[1] & 0x10) b |= B_BACK; if (bt[1] & 0x20) b |= B_START;
    if (bt[1] & 0x40) b |= B_LS; if (bt[1] & 0x80) b |= B_RS; if (bt[2] & 0x01) b |= B_PS; if (bt[2] & 0x02) b |= B_TOUCH;
    if (lt > 30) b |= B_LT;      if (rt > 30) b |= B_RT;
    if (hat == 7 || hat == 0 || hat == 1) b |= B_UP;
    if (hat >= 1 && hat <= 3) b |= B_RIGHT;
    if (hat >= 3 && hat <= 5) b |= B_DOWN;
    if (hat >= 5 && hat <= 7) b |= B_LEFT;
    p->b = b; p->lx = s[0]; p->ly = s[1]; p->rx = s[2]; p->ry = s[3]; p->lt = lt; p->rt = rt;
    return 1;
}
/* stick byte -> -1..1 with a dead zone; flip makes up positive */
static double axis(uint8_t v, int flip) {
    double a = ((int)v - 128) / 127.0, m; if (a < -1) a = -1; if (flip) a = -a;
    m = a < 0 ? -a : a; if (m < 0.12) return 0;
    m = (m - 0.12) / 0.88; return a < 0 ? -m : m;
}
