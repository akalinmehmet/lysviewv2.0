/* mirror_unit.c - runs the real display.c, mirror.c and convert.c on an emulated processor (tests/mirror.py). The display chip and the unit's memory are
 * plain memory there, and the threads of Lysview are one: Sleep lets the time pass and does what the others would. */
#include "../view/unit.h"

volatile int carplay_live, carplay_busy, video_failed, map_kind;
volatile unsigned video_pictures, map_pictures;
static int map_on, map_off_calls, marks, inside;
enum { PICTURE = 0x50000000, REG_ORDER = 0xFEB11024, REG_AT = 0xFEB00220 };
#define WORD(a) (*(volatile u32 *)(a))

static void say(const char *f, ...)
{
  static char s[200]; static wchar_t w[200];
  va_list ap; va_start(ap, f); fmt_v(s, sizeof s, f, ap); va_end(ap);
  int i = 0; for (; s[i]; i++) w[i] = (u8)s[i];
  w[i] = 0; OutputDebugStringW(w);
}
static void check(const char *what, int ok) { say("%s %s", ok ? "ok" : "FAIL", what); }

static void *plain_copy(void *d, const void *s, size_t n) { return memcpy(d, s, n); }
void *(*copy_fast)(void *, const void *, size_t) = plain_copy;
void copy_large(u8 *to, const u8 *from, u32 n) { memcpy(to, from, n); }
int has_mark(const wchar_t *n) { return n[0] == 'm' && n[1] == 'i' && marks == n[7] - '0'; }
void keep_mark(const wchar_t *n, int on) { if (n[0] != 'm' || n[1] != 'i') return; if (on) marks = n[7] - '0'; else if (marks == n[7] - '0') marks = 0; }
int map_wanted(void) { return map_on; }
void map_set(int on, int kind) { (void)kind; map_on = on; if (!on) map_off_calls++; }
int android_map(void) { return 0; }
const u32 *gauge_look(unsigned *n) { (void)n; return 0; }
const u8 *map_look(const u8 **uv, int *w, int *h) { (void)uv; (void)w; (void)h; return 0; }
const u8 *video_look(const u8 **uv, int *w, int *h) { *w = 748; *h = (int)WORD(PICTURE - 16); *uv = (u8 *)PICTURE + 748 * *h; return (u8 *)PICTURE; }
void touch_stack(int n) { (void)n; }
static BOOL library(HANDLE h, DWORD what, void *in, DWORD n, void *out, DWORD m, DWORD *got) { (void)h; (void)n; (void)m; (void)got; if (what == 1) *(u32 *)out = *(u32 *)in; return 1; }
static HANDLE load(const wchar_t *n) { (void)n; return (HANDLE)5; }
HANDLE dll_load(const char *n) { return str_eq(n, "GraphicsLib.dll") ? 0 : (HANDLE)5; }
void *dll_function(HANDLE h, const char *n) { (void)h; return str_eq(n, "LoadKernelLibrary") ? (void *)load : str_eq(n, "KernelLibIoControl") ? (void *)library : 0; }
HANDLE thread_start(const char *name, DWORD (*fn)(void *), void *arg, DWORD stack, int priority) { (void)name; (void)stack; (void)priority; inside++; fn(arg); inside--; return (HANDLE)7; }

static u32 began;
static int step;
static int cars(void) { return WORD(REG_AT) == 0x80200000 && WORD(REG_AT + 4) == 0x80400000; }
static void others(void)                               /* what happens around the driver display, by the clock */
{
  static u32 beat, came;
  u32 t = GetTickCount() - began;
  if (t - came >= 33) { came = t; video_pictures++; }
  if (t - beat >= 200) { beat = t; mirror_beat(); }
#define AT(ms, n) if (t >= ms && step == n && ++step)
  AT(1000, 0) { check("CarPlay's picture is behind the wheel", display_state == DISPLAY_MIRROR && !cars()); say("shot all"); mirror_set(MIRROR_UPPER); }
  AT(1500, 1) { say("shot upper"); mirror_set(MIRROR_LOWER); }
  AT(2000, 2) { say("shot lower"); mirror_set(MIRROR_CLOSE); check("only the last choice is remembered", marks == 4); }
  AT(2500, 3) { say("shot close"); carplay_busy = 1; }
  AT(3000, 4) { check("the reversing camera or a call: the car's own map is back within half a second", cars() && display_state == DISPLAY_OFF); carplay_busy = 0; }
  AT(3600, 5) { check("after it the mirror comes back", !cars() && display_state == DISPLAY_MIRROR); carplay_live = LIVE_ASKED; }
  AT(4100, 6) { check("CarPlay's picture ended: the car's own map", cars() && display_state == DISPLAY_OFF); carplay_live = LIVE_YES; WORD(REG_ORDER) = 0; }
  AT(4700, 7) { check("the car had hidden its map: shown for the mirror", WORD(REG_ORDER) == 0x20 && !cars()); WORD(PICTURE - 16) = 480; }
  AT(5200, 8) { say("shot small"); WORD(PICTURE - 16) = 856; mirror_set(0); }
  AT(5700, 9) { check("turned off: the car's own map, nothing remembered", cars() && display_state == DISPLAY_OFF && !marks); map_on = 1; mirror_set(MIRROR_WHOLE); }
  AT(6200, 10) { check("turned on, it turns the iPhone's map off", !map_on && map_off_calls == 1 && display_state == DISPLAY_MIRROR); mirror_set(9); mirror_set(-1); check("a wrong number changes nothing", mirror_view == 1 && marks == 1); mirror_set(0); }
}
void test_sleep(DWORD ms) { Sleep(ms); others(); }

int ihu_main(void)
{
  began = GetTickCount(); marks = 1; mirror_remembered();
  check("the choice of the last start is taken", mirror_view == 1);
  carplay_live = LIVE_YES;
  while (step < 11) test_sleep(50);
  while (display_state > 0) test_sleep(5);
  say("time"); (void)mirror_picture((u8 *)PICTURE, (u8 *)PICTURE, 0, 0); mirror_set(MIRROR_CLOSE);
  const u8 *uv; int w, h; const u8 *y = video_look(&uv, &w, &h);
  say("count"); mirror_picture(y, uv, w, h); say("counted");
  check("all steps were done", step == 11 && cars());
  say("end");
  return 0;
}
