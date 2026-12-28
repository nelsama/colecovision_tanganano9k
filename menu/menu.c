// menu.c : file browser of the SD cartridge loader (runs on the ColecoVision Z80, SDCC).
// Screen: TMS9918A Graphics I, 32 x 24 characters. Characters 32..127 are the font,
// 128..223 the same inverted (the selected line).
#include "fat.h"
__sfr __at 0xBE VD;
__sfr __at 0xBF VC;
__sfr __at 0xFC PADIN;
__sfr __at 0x80 KEYPAD_MODE;
__sfr __at 0xC0 JOY_MODE;
__sfr __at 0x10 SPI;
__sfr __at 0x11 SPI_ST;
__sfr __at 0x12 ADR0;
__sfr __at 0x13 ADR1;
__sfr __at 0x14 ADR2;
__sfr __at 0x15 DMA;

extern const u8 font[];
void launch(void);              // crt0.s
void read512(u8 *p);            // crt0.s: 512 bytes from the SD card
static u8 sdhc;

// --- SD card ------------------------------------------------------------------
static u8 xfer(u8 b) {
  SPI = b;
  while (SPI_ST & 0x80) ;
  return SPI;
}
static u8 speed;          // 0 slow, 2 fast
static void deselect(void) { SPI_ST = speed | 1; xfer(0xFF); }
static u8 command(u8 c, u32 arg, u8 crc) {
  u8 i, r;
  deselect();
  SPI_ST = speed;
  xfer(0xFF);
  xfer(c | 0x40);
  xfer((u8)(arg >> 24)); xfer((u8)(arg >> 16)); xfer((u8)(arg >> 8)); xfer((u8)arg);
  xfer(crc);
  for (i = 0; i < 10; ++i) {
    r = xfer(0xFF);
    if (!(r & 0x80)) break;
  }
  return r;
}
static u8 sd_init(void) {
  u8 i, r, v2;
  u16 n;
  speed = 0;
  SPI_ST = 1;
  for (i = 0; i < 12; ++i) xfer(0xFF);
  for (n = 0; n < 50; ++n) if (command(0, 0, 0x95) == 1) break;
  if (n == 50) return 0;
  v2 = 0;
  if (command(8, 0x1AA, 0x87) == 1) {
    xfer(0xFF); xfer(0xFF); xfer(0xFF);
    if (xfer(0xFF) != 0xAA) return 0;
    v2 = 1;
  }
  r = 1;
  for (n = 0; n < 2000; ++n) {
    command(55, 0, 0xFF);
    r = command(41, v2 ? 0x40000000UL : 0, 0xFF);
    if (r == 0) break;
  }
  if (r) return 0;
  sdhc = 0;
  if (v2) {
    if (command(58, 0, 0xFF)) return 0;
    if (xfer(0xFF) & 0x40) sdhc = 1;
    xfer(0xFF); xfer(0xFF); xfer(0xFF);
  }
  if (!sdhc && command(16, 512, 0xFF)) return 0;
  speed = 2;
  deselect();
  return 1;
}
static u8 start_read(u32 lba) {
  u16 n;
  u8 r;
  if (!sdhc) lba <<= 9;
  if (command(17, lba, 0xFF)) return 0;
  for (n = 0; n < 20000; ++n) {
    r = xfer(0xFF);
    if (r == 0xFE) return 1;
    if (r != 0xFF) return 0;
  }
  return 0;
}
u8 sd_dma(u32 lba, u8 die, u32 addr) {
  if (!start_read(lba)) { deselect(); return 0; }
  ADR0 = (u8)addr;
  ADR1 = (u8)(addr >> 8);
  ADR2 = (u8)(addr >> 16);
  DMA = die;
  while (SPI_ST & 0x80) ;
  xfer(0xFF); xfer(0xFF);
  deselect();
  return 1;
}
u8 sd_read(u32 lba) {
  if (!start_read(lba)) { deselect(); return 0; }
  read512(buf);                 // leaves the first CRC byte on its way
  while (SPI_ST & 0x80) ;
  xfer(0xFF);
  deselect();
  return 1;
}

// --- screen -------------------------------------------------------------------
static void vblank(void) { while (!(VC & 0x80)) ; }
static void reg(u8 n, u8 v) { VC = v; VC = n | 0x80; }
static void vaddr(u16 a) { VC = (u8)a; VC = (u8)(a >> 8) | 0x40; }
static void cell(u8 x, u8 y) { vaddr(0x3800 + ((u16)y << 5) + x); }
static void put(u8 c, u8 at) { VD = at ? c + 96 : c; }
static void at(u8 x, u8 y, const char *s) {
  cell(x, y);
  while (*s) put(*s++, 0);
}
static void cls(void) {
  u16 i;
  vaddr(0x3800);
  for (i = 0; i < 768; ++i) put(' ', 0);
}
static void mark(u8 row, u8 pal) {          // highlight a line of the list
  u8 i;
  const char *s = list[row].name;
  cell(1, row + 4);
  put(list[row].isdir ? '/' : ' ', pal);
  for (i = 0; i < 29; ++i) {
    put(*s ? *s : ' ', pal);
    if (*s) ++s;
  }
}
void progress(u16 k, u16 total) {
  static u8 done;
  u8 n = (u8)(((u32)k * 24) / total);
  if (k == 0) done = 0;
  while (done < n) { cell(4 + done, 14); put(' ', 8); ++done; }
}
static const char *const msgs[] = {"", "NO SD CARD", "SD READ ERROR", "NOT FAT32", "BAD SIZE", "SD FULL", "FOLDER FULL"};

static u8 pad_now, pad_new;
static void readpad(void) {                 // bits: U D L R 1 2 = 0x01 0x02 0x04 0x08 0x10 0x20
  u8 old = pad_now, v, n;
  JOY_MODE = 0;
  v = ~PADIN;                               // joystick mode: 0 up, 1 right, 2 down, 3 left, 6 button 1
  n = (v & 1) | ((v & 4) >> 1) | ((v & 8) >> 1) | ((v & 2) << 2) | ((v & 0x40) >> 2);
  KEYPAD_MODE = 0;
  if (!(PADIN & 0x40)) n |= 0x20;           // keypad mode: bit 6 = button 2
  JOY_MODE = 0;
  pad_now = n;
  pad_new = pad_now & ~old;
}
static u32 dir_stack[6];
static u16 page_stack[6];
static u8 depth, sel;
static u32 dir;
static u16 page;

// Subirla en cada release (etiqueta de git).
#define VERSION "1.0.0"

static void title(void) {
  at(2, 1, "TANG NANO 9K  COLECOVISION");
  at(2, 2, "VERSION " VERSION);
}

static void fail(void) {
  cls();
  title();
  at(4, 10, msgs[fat_err]);
  at(4, 13, "PRESS B");
  do { vblank(); readpad(); } while (!(pad_new & 0x10));
}

static void draw(void) {
  u8 i;
  vblank();
  reg(1, 0x80);
  cls();
  title();
  if (!list_len) at(4, 10, "NO COL FILES HERE");
  for (i = 0; i < list_len; ++i) mark(i, i == sel ? 8 : 0);
  if (page) at(2, 21, "< LEFT");
  if (list_more) at(23, 21, "RIGHT >");
  // ayuda del mando Genesis (src/board/coleco_pad.v)
  at(2, 20, "B OPEN   C BACK");
  at(2, 22, "B,C=FIRE  A=KEYPAD  START=1");
  at(2, 23, "X=MENU   Y+Z 2S=EXIT");
  reg(1, 0xC0);
}
static void move(u8 n) {
  mark(sel, 0);
  sel = n;
  mark(sel, 8);
}

static u8 rep;
#ifdef DEBUG
static u8 dbg;
#endif
static void browse(void) {
  u8 redraw;
  entry_t *e;
  depth = 0; dir = 0; page = 0; sel = 0;
  for (;;) {
    if (!fat_list(dir, page)) return;
    page = list_page;
    if (sel >= list_len) sel = list_len ? list_len - 1 : 0;
    draw();
    redraw = 0;
    while (!redraw) {
      vblank();
      readpad();
#ifdef DEBUG
      cell(28, 0); put("0123456789ABCDEF"[pad_now >> 4], 0); put("0123456789ABCDEF"[pad_now & 15], 0);
      cell(28, 1); put("0123456789ABCDEF"[++dbg >> 4 & 15], 0); put("0123456789ABCDEF"[dbg & 15], 0);
#endif
      if (pad_now & 0x0F) {                    // auto repeat
        if (++rep >= 14) { rep = 11; pad_new |= pad_now & 0x0F; }
      } else rep = 0;
      if ((pad_new & 0x02) && list_len) {
        if (sel + 1 < list_len) move(sel + 1);
        else if (list_more) { ++page; sel = 0; redraw = 1; }
        else if (page) { page = 0; sel = 0; redraw = 1; }
        else move(0);
      } else if ((pad_new & 0x01) && list_len) {
        if (sel) move(sel - 1);
        else if (page) { --page; sel = LIST_N - 1; redraw = 1; }
        else move(list_len - 1);
      } else if ((pad_new & 0x08) && list_more) { ++page; sel = 0; redraw = 1; }
      else if ((pad_new & 0x04) && page) { --page; sel = 0; redraw = 1; }
      else if ((pad_new & 0x20) && depth) {
        --depth; dir = dir_stack[depth]; page = page_stack[depth]; sel = 0; redraw = 1;
      } else if ((pad_new & 0x10) && list_len) {
        e = &list[sel];
        redraw = 1;
        if (e->isdir) {
          if (e->name[0] == '.' && e->name[1] == '.') {
            if (depth) { --depth; dir = dir_stack[depth]; page = page_stack[depth]; }
          } else if (depth < 6) {
            dir_stack[depth] = dir; page_stack[depth] = page; ++depth;
            dir = e->cl; page = 0;
          }
          sel = 0;
        } else {
          cls();
          title();
          at(4, 10, e->name);
          at(4, 12, "LOADING");
          if (fat_load(e->cl, e->size)) launch();
          fail();
          fat_err = 0;
        }
      }
    }
  }
}

void main(void) {
  static const u8 regs[8] = {0x00, 0x80, 0x0E, 0x80, 0x00, 0x76, 0x03, 0x04};
  u16 i;
  u8 j;
  for (j = 0; j < 8; ++j) reg(j, regs[j]);
  vaddr(0x2000);                              // colour table: white on dark blue
  for (j = 0; j < 32; ++j) VD = 0xF4;
  vaddr(0x0100);                              // font: characters 32..127
  for (i = 0; i < 768; ++i) VD = font[i];
  vaddr(0x0400);                              // and inverted: 128..223
  for (i = 0; i < 768; ++i) VD = ~font[i];
  vaddr(0x3B00);
  VD = 0xD0;                                  // no sprites
  cls();
  title();
  reg(1, 0xC0);
  for (;;) {
    fat_err = E_SD;
    if (sd_init() && fat_mount()) browse();
    fail();
  }
}
