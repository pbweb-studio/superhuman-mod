#include <assert.h>
#include <stdio.h>
#include "parse.h"
int main(void){ pad_t p;
 uint8_t bt[78]={0x31,0, 255,0,128,128, 200,0, 7, 0x08|0x20, 0x41, 0};
 /* s=bt+2: lx255 ly0 rx128 ry128 lt200 rt0 seq7 b0=0x28 b1=0x41 */
 assert(parse(bt,78,547,&p)); assert(p.b==(B_A|B_LB|B_LS|B_LT));
 assert(axis(p.lx,0)>0.99 && axis(p.ly,1)>0.99 && axis(p.rx,0)==0);
 uint8_t usb[64]={0x01, 128,128,0,255, 0,255, 1, 0x80|2, 0x02, 0x01};
 assert(parse(usb,64,64,&p)); assert(p.b==(B_Y|B_RIGHT|B_RB|B_RT|B_PS)); assert(axis(p.rx,0)<-0.99);
 uint8_t s[78]={0x01, 128,128,128,128, 0x18|0, 0x80, 0x02, 0,0};
 assert(parse(s,10,78,&p)); assert(p.b==(B_X|B_RS|B_TOUCH) || (printf("%x\n",p.b),0));
 puts("parser ok"); return 0; }
