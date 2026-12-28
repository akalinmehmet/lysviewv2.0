/* mirror.c - CarPlay's own picture behind the wheel, for navigation apps that send no map of their own for the driver display (TomTom GO). The
 * iPhone is asked for nothing: what is there is a smaller copy of what the middle screen shows, so it is there only while Lysview shows CarPlay in
 * full view. While the menu shows the camera or a call, and when CarPlay's picture ends, the car's own map comes back.
 * display.c draws it. */
#include "unit.h"

volatile int mirror_view;                              /* 0: off, or MIRROR_... */
static const wchar_t *const MARK[MIRROR_VIEWS] = { 0, L"mirror-1", L"mirror-2", L"mirror-3", L"mirror-4" };

void mirror_remembered(void) { for (int i = 1; i < MIRROR_VIEWS; i++) if (has_mark(MARK[i])) mirror_view = i; }
void mirror_set(int view)
{
  if (view < 0 || view >= MIRROR_VIEWS || view == mirror_view) return;
  for (int i = 1; i < MIRROR_VIEWS; i++) keep_mark(MARK[i], i == view);
  mirror_view = view;
  if (view && map_wanted()) map_set(0, map_kind);      /* one of them has the place */
}

int mirror_beat(void)                                  /* five times a second. 1: the place behind the wheel is taken */
{
  static u32 tried;
  u32 now = GetTickCount();
  int state = display_state;
  if (!mirror_view || carplay_live != LIVE_YES || carplay_busy) { if (state == DISPLAY_MIRROR) display_show(0); return 0; }
  if (state == DISPLAY_MIRROR) return 1;
  if (state > 0) { display_show(0); return 1; }        /* what is there ends first; this comes with the next beat */
  if (state == DISPLAY_NONE && tried && now - tried < 10000) return 1;
  tried = now | 1;
  display_show(DISPLAY_MIRROR);
  return 1;
}

/* The picture for the driver display: GAUGE_W x GAUGE_H dots. Between the dials 448 of the 640 can be seen everywhere (map.c), so all views but the
 * close one fit in there. Each dot is the mean of four of a square as large as itself. */
enum { BETWEEN = 448 };
const u32 *mirror_picture(const u8 *y, const u8 *uv, int w, int h)
{
  static u32 *canvas;
  static u8 line[GAUGE_W], pairs[GAUGE_W];
  static u16 left[GAUGE_W], right[GAUGE_W];
  int view = mirror_view, wide = view == MIRROR_CLOSE ? GAUGE_W : BETWEEN, step, high, x0, y0;      /* step: dots of the picture for one of ours, in 1/65536 */
  if (w < 64 || h < 64 || w > 2048 || h > 2048) return 0;
  if (!canvas && !(canvas = ihu_alloc(GAUGE_W * GAUGE_H * 4))) return 0;
  step = (w << 16) / wide;
  if (view == MIRROR_WHOLE && (h << 16) / GAUGE_H > step) step = (h << 16) / GAUGE_H;
  while ((w << 16) / step < wide) wide -= 16;          /* row_colours does sixteen at a time */
  high = (h << 16) / step;
  if (high > GAUGE_H) high = GAUGE_H;
  x0 = ((w << 16) - wide * step) / 2;
  y0 = (h << 16) - high * step;                        /* what is left out above, if it is the lower part */
  y0 = view == MIRROR_LOWER ? y0 : view == MIRROR_UPPER ? 0 : y0 / 2;
  for (int i = 0; i < wide; i++) { int at = x0 + i * step; left[i] = (u16)((at + step / 4) >> 16); right[i] = (u16)((at + step * 3 / 4) >> 16); }
  int from = (GAUGE_W - wide) / 2, top = (GAUGE_H - high) / 2;
  for (int j = 0; j < GAUGE_H; j++) {
    u32 *to = canvas + j * GAUGE_W;
    int k = j - top;
    if (k < 0 || k >= high) { for (int i = 0; i < GAUGE_W; i++) to[i] = 0xFF000000u; continue; }
    int at = y0 + k * step;
    const u8 *a = y + ((at + step / 4) >> 16) * w, *b = y + ((at + step * 3 / 4) >> 16) * w;
    int c = ((at + step / 2) >> 16) / 2;
    const u8 *colours = uv + (c < h / 2 ? c : h / 2 - 1) * w;
    for (int i = 0; i < wide; i++) line[i] = (u8)((a[left[i]] + a[right[i]] + b[left[i]] + b[right[i]] + 2) >> 2);
    for (int i = 0; i < wide; i += 2) { int s = right[i] & ~1; pairs[i] = colours[s]; pairs[i + 1] = colours[s + 1]; }
    for (int i = 0; i < from; i++) to[i] = to[GAUGE_W - 1 - i] = 0xFF000000u;
    row_colours(to + from, line, pairs, wide);
  }
  return canvas;
}
