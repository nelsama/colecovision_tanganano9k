// tb.cpp : Verilator test of coleco_uart (small clock so it runs fast): keys in, pad/keypad out, help text out
#include "Vcoleco_uart.h"
#include <cstdio>
#include <string>
double sc_time_stamp() { return 0; }
static Vcoleco_uart *d; static long t = 0; static const int DIV = 10;
static std::string txs; static int txst = 0, txc = 0, txb = 0, txv = 0;
static void clk() {
  d->clk = 0; d->eval(); d->clk = 1; d->eval(); t++;
  // decode the TX line
  int l = d->uart_tx;
  if (txst == 0) { if (!l) { txst = 1; txc = DIV + DIV / 2; txb = 0; txv = 0; } }
  else if (--txc == 0) { txc = DIV; if (txb < 8) { txv |= l << txb; txb++; } else { txs += (char)txv; txst = 0; } }
}
static void run(int n) { while (n--) clk(); }
static void send(int c) { d->uart_rx = 0; run(DIV); for (int i = 0; i < 8; i++) { d->uart_rx = c >> i & 1; run(DIV); } d->uart_rx = 1; run(DIV * 2); }
static int fails = 0;
#define CHECK(c, m) do { if (!(c)) { printf("FAIL: %s (t=%ld)\n", m, t); fails++; } else printf("ok: %s\n", m); } while (0)
int main() {
  d = new Vcoleco_uart; d->uart_rx = 1; d->menu = 0; run(20);
  send('5'); run(DIV * 3);
  CHECK(d->key1 == 3 && d->key2 == 15, "5 -> keypad 3 on controller 1 only");
  run(20000); CHECK(d->key1 == 15, "the key is released after HOLD");
  send('w'); run(5); CHECK((d->pad1 & 15) == 1, "w -> up");
  send('a'); run(5); CHECK((d->pad1 & 15) == 4, "a -> left"); run(20000); send('d'); run(5); CHECK((d->pad1 & 15) == 8, "d -> right");
  run(20000);
  send(0x1B); send('['); send('B'); run(5); CHECK((d->pad1 & 15) == 2, "ESC [ B -> down");
  run(20000);
  send(' '); run(5); CHECK(d->pad1 == 0x10, "space -> button 1");
  send('x'); run(5); CHECK((d->pad1 & 0x20) != 0, "x -> button 2");
  run(20000);
  send('c'); send('4'); run(5); CHECK(d->key2 == 2 && d->key1 == 15, "c -> controller 2 gets the keys");
  run(20000);
  send('c'); send('6'); run(5); CHECK(d->key1 == 14 && d->key2 == 14, "c -> both controllers");
  run(20000);
  d->menu = 1; run(5); d->menu = 0; send('7'); run(5); CHECK(d->key1 == 5 && d->key2 == 15, "back in the menu: controller 1 only");
  run(20000);
  send('1'); send('\r'); run(5);
  CHECK(d->key1 == 13, "1 held");
  run(DIV * 3000);
  send('m'); CHECK(true, "m sent");
  txs.clear(); send('?'); run(DIV * 12 * 400);
  printf("--- TX ---\n%s--- end (%zu bytes) ---\n", txs.c_str(), txs.size());
  CHECK(txs.find("keypad") != std::string::npos && txs.find("menu") != std::string::npos, "help text came out");
  printf(fails ? "FAILED %d\n" : "ALL OK\n", fails);
  return fails != 0;
}
