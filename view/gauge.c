/* gauge.c - what Lysview shows behind the wheel while there is no map of the iPhone: how far the fuel goes, what the car uses, and what is open.
 * It makes a picture; display.c draws that over the car's own map, and puts back what was there. Off until it is asked for, then remembered. */
#include "unit.h"
#include "gauge_font.h"

#define abs(x) __builtin_abs(x)
#define STB_IMAGE_IMPLEMENTATION
#define STB_IMAGE_STATIC
#define STBI_ONLY_PNG
#define STBI_NO_HDR
#define STBI_NO_LINEAR
#define STBI_NO_STDIO
#define STBI_NO_SIMD
#define STBI_NO_THREAD_LOCALS
#define STBI_NO_FAILURE_STRINGS
#define STBI_ASSERT(x) ((void)0)
#define STBI_MALLOC(n) ihu_alloc(n)
#define STBI_FREE(p) let_go(p)
#define STBI_REALLOC_SIZED(p, old, new) more(p, old, new)
static void let_go(void *p) { if (p) ihu_free(p); }
static inline void *more(void *p, size_t old, size_t new) { void *q = ihu_alloc(new); if (q && p) { memcpy(q, p, old < new ? old : new); ihu_free(p); } return q; }
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wunused-function"
#pragma clang diagnostic ignored "-Wunused-parameter"
#pragma clang diagnostic ignored "-Wsign-compare"
#pragma clang diagnostic ignored "-Wframe-larger-than"
#include "../web/stb/stb_image.h"
#pragma clang diagnostic pop

enum { W = GAUGE_W, H = GAUGE_H, LEFT = 96, RIGHT = 544, CAR_W = 240, CAR_X = (W - CAR_W) / 2, CAR_Y = 34 };      /* LEFT to RIGHT: what the dials leave free, as for the map (map.c) */
enum { NUMBER, NUMBER_SMALL, LARGE, SMALL };           /* of gauge_font.h */
enum { WHITE = 0xFFFFFF, GREY = 0xB4BBC5, AMBER = 0xFFB454 };

volatile int gauge_on;
static volatile int paused;
static u32 *base, *canvas;                             /* the room with the car in it; the same with what is written there now */
static u8 *letters;

/* ---- the pictures ---- */
static u8 *load(const wchar_t *name, int *w, int *h, int kinds)
{
  HANDLE f = CreateFileW(name, GENERIC_READ, FILE_SHARE_READ, 0, OPEN_EXISTING, FILE_ATTRIBUTE_NORMAL, 0);
  if (f == INVALID_HANDLE_VALUE) return 0;
  DWORD n = GetFileSize(f, 0), got = 0;
  u8 *file = n > 64 && n <= 4 << 20 ? ihu_alloc(n) : 0, *dots = 0;
  int any;
  if (file && ReadFile(f, file, n, &got, 0) && got == n && stbi_info_from_memory(file, (int)n, w, h, &any) && *w > 0 && *h > 0 && *w <= (2 << 20) / *h)
    dots = stbi_load_from_memory(file, (int)n, w, h, &any, kinds);
  let_go(file);
  CloseHandle(f);
  if (!dots) LOG("[gauge] %S cannot be read", name);
  return dots;
}

static void put_car(const u8 *s, int w, int h)         /* made smaller by the mean of the dots that fall into one */
{
  int high = CAR_W * h / w;
  for (int y = 0; y < high && CAR_Y + y < H; y++) for (int x = 0; x < CAR_W; x++) {
    int x0 = x * w / CAR_W, x1 = (x + 1) * w / CAR_W, y0 = y * h / high, y1 = (y + 1) * h / high, count = 0;
    u32 sum[4] = { 0 };
    if (x1 <= x0) x1 = x0 + 1;
    if (y1 <= y0) y1 = y0 + 1;
    if (x1 - x0 > 8) x1 = x0 + 8;                      /* so the sums stay within 32 bits */
    if (y1 - y0 > 8) y1 = y0 + 8;
    for (int j = y0; j < y1; j++) for (int i = x0; i < x1; i++, count++) {
      const u8 *d = s + (j * w + i) * 4;
      for (int k = 0; k < 3; k++) sum[k] += (u32)d[k] * d[3];
      sum[3] += d[3];
    }
    u32 *to = &base[(CAR_Y + y) * W + CAR_X + x], was = *to, out = 0, all = 255u * (u32)count;
    for (int k = 0; k < 3; k++) out = out << 8 | (sum[k] + (was >> (16 - 8 * k) & 255) * (all - sum[3])) / all;
    *to = out;
  }
}

static int begin(void)
{
  static int failed;
  static wchar_t name[340];
  int w = 0, h = 0;
  if (base) return 1;
  if (failed) return 0;
  failed = 1;
  u32 t = GetTickCount();
  wsprintfW(name, L"%sapp\\gauge.png", g_base);
  letters = load(name, &w, &h, 1);
  if (!letters || w != FONT_WIDE || h != FONT_HIGH) { LOGE("[gauge] the letters are not there"); return 0; }
  canvas = ihu_alloc(W * H * 4);
  u32 *room = ihu_alloc(W * H * 4);
  if (!canvas || !room) { LOGE("[gauge] no memory"); return 0; }
  base = room;
  memset(base, 0, W * H * 4);
  wsprintfW(name, L"%sapp\\qml\\wall.png", g_base);
  u8 *wall = load(name, &w, &h, 3);
  if (wall && w >= 220 + W && h >= 150 + H)            /* its light is behind the car */
    for (int y = 0; y < H; y++) for (int x = 0; x < W; x++) { const u8 *d = wall + ((150 + y) * w + 220 + x) * 3; base[y * W + x] = (u32)(d[0] << 16 | d[1] << 8 | d[2]); }
  let_go(wall);
  u8 *car = 0;
  for (int own = 1; own >= 0 && !car; own--) {
    if (own && !own_picture) continue;
    if (own) wsprintfW(name, L"%scar.png", g_data); else wsprintfW(name, L"%sapp\\qml\\car.png", g_base);
    car = load(name, &w, &h, 4);
  }
  if (car && h <= w) put_car(car, w, h);
  let_go(car);
  LOG("[gauge] made in %u ms", GetTickCount() - t);
  return 1;
}

/* ---- the words ---- */
static int cell_of(char c) { return c < 32 || c > 126 ? 0 : c - 32; }
static int wide(int size, const char *s) { int w = 0; while (*s) w += FONT[size].cell[cell_of(*s++)][2]; return w; }
static void write(int size, int x, int y, const char *s, u32 colour)
{
  for (; *s; s++) {
    const short *c = FONT[size].cell[cell_of(*s)];
    for (int j = 0; j < FONT[size].high; j++) for (int i = -2; i < c[2] + 2; i++) {      /* a letter may reach over its room */
      int px = x + i, py = y + j;
      if (px < 0 || px >= W || py < 0 || py >= H || !c[2]) continue;
      u32 a = letters[(c[1] + j) * FONT_WIDE + c[0] + 2 + i], was = canvas[py * W + px], out = 0;
      if (!a) continue;
      for (int k = 16; k >= 0; k -= 8) out |= ((colour >> k & 255) * a + (was >> k & 255) * (255 - a)) / 255 << k;
      canvas[py * W + px] = out;
    }
    x += c[2];
  }
}
static void dot(int x, int y, int r, u32 colour) { for (int j = -r; j <= r; j++) for (int i = -r; i <= r; i++) if (i * i + j * j <= r * r) canvas[(y + j) * W + x + i] = colour; }

typedef struct { char far[8], far_unit[16], now[12], now_unit[16], mean[60], warn[40]; int whole; } words;      /* whole: the warning takes the place of the numbers */

static int fits(int v) { return v > 0 && v < 10000; }
static void find(words *o)
{
  static const char *const FUEL[4] = { "l/100 km", "km/l", "mpg", "mpg (US)" }, *const SPEED[2] = { "km/h", "mph" };
  static const char *const OPEN[5] = { "Driver's door is open", "Passenger's door is open", "Door behind you is open", "Rear passenger's door is open", "Boot is open" };
  static const char *const TYRE[4] = { "Check the front left tyre", "Check the front right tyre", "Check the rear left tyre", "Check the rear right tyre" };
  static u32 tyre_since;
  static int tyre_was = -1;
  car_facts c = car_is;
  int tenth = c.value[0] > (c.unit[0] > 1 ? 100 : 30) ? 10 : 1, liquid = c.unit[0] >= 0 && c.unit[0] < 4, open = -1, count = 0, tyre = -1, miles = c.unit[2] == 1;      /* as in qml/Car.qml */
  memset(o, 0, sizeof *o);
  if (fits(c.value[3])) fmt(o->far, sizeof o->far, "%d", c.value[3]); else fmt(o->far, sizeof o->far, "-");
  fmt(o->far_unit, sizeof o->far_unit, miles ? "miles left" : "km left");
  if (!fits(c.value[2]) || !liquid) fmt(o->now, sizeof o->now, "-");
  else if (!c.unit[0] && tenth > 1) fmt(o->now, sizeof o->now, "%d.%d", c.value[2] / 10, c.value[2] % 10);
  else fmt(o->now, sizeof o->now, "%d", (c.value[2] + tenth / 2) / tenth);
  fmt(o->now_unit, sizeof o->now_unit, "%s", liquid ? c.unit[0] == 2 ? "mpg now" : FUEL[c.unit[0]] : "");
  if (fits(c.value[0]) && liquid) {
    int n = tenth > 1 ? fmt(o->mean, sizeof o->mean, "Average %d.%d %s", c.value[0] / 10, c.value[0] % 10, FUEL[c.unit[0]]) : fmt(o->mean, sizeof o->mean, "Average %d %s", c.value[0], FUEL[c.unit[0]]);
    if (fits(c.value[1]) && c.unit[1] >= 0 && c.unit[1] < 2) fmt(o->mean + n, (int)sizeof o->mean - n, " at %d %s", c.value[1], SPEED[c.unit[1]]);
  }
  int heard = 0;                                       /* all 0: nothing is known of them yet */
  for (int i = 0; i < 10; i++) heard |= c.now[i];
  if (c.known && heard) {
    for (int i = 4; i >= 0; i--) if (c.now[i] != c.normal[i]) { open = i; count++; }
    for (int i = 3; i >= 0; i--) if (c.now[10 + i] != c.normal[10 + i]) tyre = i;
  }
  if (tyre != tyre_was) { tyre_was = tyre; tyre_since = GetTickCount(); }
  if (open >= 0) {
    if (count == 1) fmt(o->warn, sizeof o->warn, "%s", OPEN[open]); else fmt(o->warn, sizeof o->warn, "%d doors are open", count);
    o->whole = 1;
  } else if (tyre >= 0) { fmt(o->warn, sizeof o->warn, "%s", TYRE[tyre]); o->whole = GetTickCount() - tyre_since < 10000; }      /* then the numbers come back, with a line below */
  else if (fits(c.value[3]) && c.value[3] < (miles ? 50 : 80)) fmt(o->warn, sizeof o->warn, "Low fuel");
}

const u32 *gauge_look(unsigned *number)                /* display.c's thread only. The number changes with the picture */
{
  static words was;
  static unsigned count;
  static u32 looked;
  u32 t = GetTickCount();
  words o;
  if (!count) touch_stack(6);
  if (!begin()) return 0;
  if (count && t - looked < 200) { *number = count; return canvas; }
  looked = t;
  find(&o);
  if (!count || memcmp(&o, &was, sizeof o)) {
    was = o; count++;
    copy_fast(canvas, base, W * H * 4);
    if (o.whole) {
      int w = wide(LARGE, o.warn), size = w + 32 > RIGHT - LEFT ? SMALL : LARGE;
      w = wide(size, o.warn);
      dot((W - w) / 2 - 8, 254 + FONT[size].high / 2, 7, AMBER);
      write(size, (W - w) / 2 + 12, 254, o.warn, WHITE);
      if (fits(car_is.value[3])) { char s[30]; fmt(s, sizeof s, "%s %s", o.far, o.far_unit); write(SMALL, (W - wide(SMALL, s)) / 2, 312, s, GREY); }
    } else {
      int size = strlen(o.far) > 3 || strlen(o.now) > 3 ? NUMBER_SMALL : NUMBER, y = size == NUMBER ? 58 : 76;
      write(size, LEFT, y, o.far, WHITE); write(SMALL, LEFT + 4, 166, o.far_unit, GREY);
      write(size, RIGHT - wide(size, o.now), y, o.now, WHITE); write(SMALL, RIGHT - 4 - wide(SMALL, o.now_unit), 166, o.now_unit, GREY);
      write(SMALL, (W - wide(SMALL, o.mean)) / 2, 262, o.mean, GREY);
      if (o.warn[0]) { int w = wide(SMALL, o.warn); dot((W - w) / 2 - 8, 304 + FONT[SMALL].high / 2, 5, AMBER); write(SMALL, (W - w) / 2 + 8, 304, o.warn, WHITE); }
    }
  }
  *number = count;
  return canvas;
}

/* ---- when it is there ---- */
void gauge_set(int what) { if (what > 1) { paused = what == 2; return; } gauge_on = what; keep_mark(L"gauge", what); }

void gauge_beat(void)                                  /* five times a second */
{
  static u32 tried;
  u32 now = GetTickCount();
  if (android_map()) { if (display_state > 0) display_show(0); return; }      /* Auto.exe has the place */
  if (mirror_beat()) return;
  if (!gauge_on || paused || !car_is.any || map_state == MAP_LIVE) { if (display_state == DISPLAY_GAUGE) display_show(0); return; }
  if (display_state > 0 || (display_state == DISPLAY_NONE && tried && now - tried < 10000)) return;
  tried = now | 1;
  display_show(3);
}
