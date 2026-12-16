#include <cstdlib>
#include <map>
#include <vector>
#include <algorithm>
static std::map<unsigned long, long> cnt, hist;
static int lastfr = -1;
static const bool iotr = getenv("IOTRACE") != nullptr; static const int iofrom = getenv("IOFROM") ? atoi(getenv("IOFROM")) : 100;
// sim_sys frames outdir [pad@from-to ...] : runs the sms_sys netlist
// (netlist.h), writes every frame as PPM (last 3 only) and checks the raster.
#include <cstdio>
#include <cstring>
#include <cstdlib>
#include <string>
#include <vector>
#include "netlist.h"
// PSRAM: the access starts when t changes; the word shows up 5 clk later
static uint8_t ps[2][1 << 22];
struct Die { unsigned t = 0; int wait = 0; unsigned a = 0, q = 0xDEAD; long lost = 0; } die[2];
static void psram(int k, unsigned t, unsigned we, unsigned a, unsigned d) {
  Die &x = die[k];
  if (x.wait && !--x.wait) x.q = ps[k][a & ~1u] | ps[k][a | 1] << 8;
  if (t != x.t) {
    if (x.wait) x.lost++;
    x.t = t;
    if (we) ps[k][a] = d; else { x.q = 0xDEAD; x.wait = 5; }
  }
}
// SD card (SPI mode 0, SDHC) on the image file $SDIMG
struct Sd {
  FILE *f = nullptr; unsigned sck = 0, in = 0, out = 0xFF; int n = 0;
  std::vector<uint8_t> cmd, q; size_t qi = 0; bool idle = true, app = false; long reads = 0;
  int wst = 0; unsigned wa = 0, wn = 0; uint8_t wb[514]; long writes = 0;
  void byte(unsigned b) {
    if (wst == 1) { if (b == 0xFE) { wst = 2; wn = 0; } return; }
    if (wst == 2) {
      wb[wn++] = b;
      if (wn == 514) {
        fseek(f, (long)wa * 512, SEEK_SET); fwrite(wb, 1, 512, f); fflush(f); writes++; wst = 0;
        q.clear(); qi = 0; for (int x : {0xE5, 0, 0, 0, 0xFF}) q.push_back(x);
      }
      return;
    }
    if (cmd.empty() && (b & 0xC0) != 0x40) return;
    cmd.push_back(b);
    if (cmd.size() < 6) return;
    unsigned c = cmd[0] & 63, a = cmd[1] << 24 | cmd[2] << 16 | cmd[3] << 8 | cmd[4];
    cmd.clear(); q.clear(); qi = 0; q.push_back(0xFF);
    bool ap = app; app = false;
    if (c == 0) { idle = true; q.push_back(1); }
    else if (c == 8) { for (int x : {1, 0, 0, 1, 0xAA}) q.push_back(x); }
    else if (c == 55) { app = true; q.push_back(idle); }
    else if (c == 41 && ap) { idle = false; q.push_back(0); }
    else if (c == 58) { for (int x : {0, 0xC0, 0xFF, 0x80, 0}) q.push_back(x); }
    else if (c == 17) {
      uint8_t t[512] = {0}; fseek(f, (long)a * 512, SEEK_SET); (void)!fread(t, 1, 512, f); reads++;
      for (int x : {0, 0xFF, 0xFF, 0xFE}) q.push_back(x);
      q.insert(q.end(), t, t + 512); q.push_back(0x12); q.push_back(0x34);
    } else if (c == 24) { q.push_back(0); wst = 1; wa = a; }
    else q.push_back(4);
  }
  unsigned step(unsigned cs, unsigned ck, unsigned mosi) {
    if (cs || !f) { n = 0; out = 0xFF; cmd.clear(); q.clear(); qi = 0; wst = 0; sck = ck; return 1; }
    if (ck && !sck) { in = in << 1 | mosi; n++; }
    if (!ck && sck) {
      if (n == 8) { n = 0; byte(in & 255); out = qi < q.size() ? q[qi++] : 0xFF; }
      else out = out << 1 | 1;
    }
    sck = ck;
    return out >> 7 & 1;
  }
} sd;
// SHOT="15,40,60": also save these frames
static bool shot(int f) {
  const char *e = getenv("SHOT");
  if (!e) return false;
  for (const char *p = e; *p; ) { if (atoi(p) == f) return true; while (*p && *p != ',') p++; if (*p) p++; }
  return false;
}
int main(int argc, char **argv) {
  int frames = atoi(argv[1]);
  std::string out = argv[2];
  struct P { unsigned pad; int a, b; };
  std::vector<P> ev;
  for (int i = 3; i < argc; i++) { P p; if (sscanf(argv[i], "%x@%d-%d", &p.pad, &p.a, &p.b) == 3) ev.push_back(p); }
  if (getenv("SDIMG")) sd.f = fopen(getenv("SDIMG"), "rb+");
  sim_init();
  const uint8_t PAL[16][3] = {{0,0,0},{0,0,0},{33,200,66},{94,220,120},{84,85,237},{125,118,252},{212,82,77},{66,235,245},{252,85,84},{255,121,120},{212,193,84},{230,206,128},{33,176,59},{201,91,186},{204,204,204},{255,255,255}};
  static uint8_t img[240][256];
  set_reset_in(1); set_key1(15); set_key2(15); set_to_menu(0); set_sd_dat0(1); set_pad1(0); set_pad2(0);
  long t = 0, last = -1, px = 0, badlen = 0;
  for (int i = 0; i < 64; i++) { eval(); tick(); t++; }
  set_reset_in(0);
  unsigned ft = get_frame_t(); int f = 0, line = -1; unsigned prevx = 999;
  setvbuf(stdout, nullptr, _IONBF, 0);
  unsigned smin = 65535, smax = 0;
  while (f < frames) {
    unsigned pad = 0;
    for (auto &e : ev) if (f >= e.a && f <= e.b) pad |= e.pad;
    { unsigned k = 15; const char *ke = getenv("KEY1");   // "D@100-110,D@200-210"
      while (ke && *ke) { unsigned kv, ka, kb; if (sscanf(ke, "%x@%u-%u", &kv, &ka, &kb) == 3 && (unsigned)f >= ka && (unsigned)f <= kb) k = kv; ke = strchr(ke, ','); if (ke) ke++; }
      set_key1(k); }
    set_pad1(pad & 63); set_to_menu((pad >> 9 & 1) && t - last < 1000);
    eval();
    // raster: 27 MHz / 21.6 MHz = 5 / 4 pixels per clk
    static long hp = 0; static unsigned lt = 0, lf = 0;
    long p = t * 5 / 4 % (858L * 525), ln = p / 858;
    if (ln != hp) { if (!(ln & 1) && ln != 524) { lt ^= 1; lf = ln == 522; } hp = ln; }
    set_line_t(lt); set_line_f(lf);
    psram(0, get_t0(), get_we0(), get_a0(), get_d0()); psram(1, get_t1(), get_we1(), get_a1(), get_d1());
    set_w0(die[0].q); set_w1(die[1].q); set_sd_dat0(sd.step(get_sd_cs(), get_sd_sck(), get_sd_cmd())); eval();
    unsigned s = get_sample(); if (s < smin) smin = s; if (s > smax) smax = s;
    if (get_frame_t() != ft) {
      ft = !ft;
      if (f > 0) {
        if (t - last > 360360 + 4 || t - last < 360360 - 4) { badlen++; printf("frame %d: %ld clk\n", f, t - last); }
        if (px != 61440) printf("frame %d: %ld pixels\n", f, px);
      }
      if (f >= frames - 3) printf("frame %d sample %u..%u\n", f, smin, smax);
      if (f >= frames - 3 || shot(f)) {
        char n[300]; snprintf(n, 300, "%s/f%03d.ppm", out.c_str(), f);
        FILE *o = fopen(n, "wb"); fprintf(o, "P6\n256 240\n255\n");
        for (auto &r : img) for (uint8_t c : r) { fwrite(PAL[c & 15], 1, 3, o); }
        fclose(o);
      }
      if (iotr && f >= iofrom) printf("f%d int_n=%u\n", f, (get_dbg_st() >> 5) & 1);
      if (f % 20 == 0) printf("frame %d, SD %ld r %ld w\n", f, sd.reads, sd.writes);
      f++; last = t; px = 0; line = -1; prevx = 999; smin = 65535; smax = 0;
    }
    { static long lastF = -100000, nF = 0, nR = 0; static unsigned prev = 1;
      unsigned st = get_dbg_st(), q = get_dbg_q(); unsigned rd = !(st & 0x10);
      if (rd && !prev) { nR++; if (q & 0x80) { nF++; if (t - lastF > 1000) printf("F read at t=%ld (frame %d) after %ld reads\n", t, f, nR); lastF = t; } }
      if (rd && !prev && f >= 23 && nR % 3000 == 0) printf("read q=%02X st=%02X f=%d nR=%ld\n", q, st, f, nR);
      prev = rd; }
    if (iotr) {   // counts of I/O accesses per (rd/wr, port, phase)
      static unsigned pst = 0xFF; unsigned st = get_dbg_st();
      bool io = !(st & 4), rd = io && !(st & 2), wr = io && !(st & 1);
      bool prd = !(pst & 4) && !(pst & 2), pwr = !(pst & 4) && !(pst & 1);
      unsigned long ph = f < 120 ? 0 : f <= 135 ? 1 : 2;
      if (f >= iofrom && ((rd && !prd) || (wr && !pwr))) cnt[(unsigned long)(ph << 20 | (wr ? 1 << 16 : 0) | (get_dbg_a() & 0xFF))]++;
      if (f >= iofrom && (pst & 0x20) && !(st & 0x20)) { static long nint = 0; nint++; if (nint <= 5 || nint % 20 == 0) printf("INT falls: #%ld at frame %d\n", nint, f); }
      if (f >= iofrom && !(st & 2) && (st & 4)) hist[get_dbg_a() >> 4]++;
      { static long mn = 9999, mx = -1, nw = 0, intln = -1;
        unsigned pa = get_dbg_a() & 0xFF;
        if (f >= iofrom && wr && !pwr && (pa == 0xBE || pa == 0xBF)) { if (ln < mn) mn = ln; if (ln > mx) mx = ln; nw++; }
        if (f >= iofrom && (pst & 0x20) && !(st & 0x20)) intln = ln;
        if (getenv("LNRESET") == nullptr && f != lastfr) { if (f > iofrom) printf("LN f%d int@%ld vdpwr %ld..%ld n=%ld\n", f - 1, intln, mn, mx, nw); mn = 9999; mx = -1; nw = 0; lastfr = f; } }
      pst = st;
    }
    if (get_pix_we()) {
      unsigned a = get_pix_addr(), x = a & 255;
      if (x == 0) line++;
      if (line >= 0 && line < 240) img[line][x] = get_pix_color();
      px++; prevx = x;
    }
    tick(); t++;
  }
  for (auto &kv : cnt) printf("IO phase %lu %s port %02lX : %ld\n", kv.first >> 20, (kv.first >> 16 & 1) ? "WR" : "RD", kv.first & 255, kv.second);
  { std::vector<std::pair<long,unsigned long>> v; for (auto &kv : hist) v.push_back({kv.second, kv.first}); std::sort(v.begin(), v.end()); std::reverse(v.begin(), v.end()); for (size_t i = 0; i < v.size() && i < 12; i++) printf("MEMRD %04lX0: %ld\n", v[i].second, v[i].first); }
  printf("PSRAM overlaps: %ld %ld\n", die[0].lost, die[1].lost);
  printf("SD sectors: %ld read, %ld written\n", sd.reads, sd.writes);
  printf("bad frame lengths: %ld\n", badlen);
}
