#include "internal.hpp"
#include <cstdio>
#include <string_view>
namespace drift {
#include "logos.inc"
void drawLogo(Image &im, int i, int x, int y, Color tint) {
    static_assert(std::size(marks) == brandCount);
    if (i < 0 || i >= brandCount || x < 0 || y < 0 || x + 14 > im.w || y + 14 > im.h) return;
    for (int j = 0; j < 196; ++j) {
        auto &pixel = im.pixels[(y + j / 14) * im.w + x + j % 14];
        pixel = 0xff000000 | blend(pixel, tint, marks[i][j] / 255.);
    }
}
void Image::clear(int width, int height) {
    w = width;
    h = height;
    pixels.assign(std::size_t(w) * h, 0);
}
bool Surface::hit(int px, int py) const {
    return visible && !hits.empty() && px >= 0 && py >= 0 && px < image.w && py < image.h &&
           hits[py * image.w + px];
}
int Panel::hit(int x, int y) const {
    for (auto &b : buttons)
        if (b.bounds.contains(x, y)) return b.id;
    return 0;
}
Color blend(Color a, Color b, double t) {
    Color c = 0;
    for (int i = 0; i < 24; i += 8)
        c |= Color(mix((a >> i) & 255, (b >> i) & 255, unit(t))) << i;
    return c;
}
void block(Image &im, int x, int y, int w, int h, Color c, int r) {
    r = std::max(0, std::min({w / 2, h / 2, r}));
    for (int j = std::max(0, y); j < std::min(y + h, im.h); j++) {
        int d = std::max({0, r - 1 - (j - y), r - (y + h - j)});
        int inset = d ? r - int(std::sqrt(r * r - d * d)) : 0;
        int a = std::max(0, x + inset), b = std::min(im.w, x + w - inset);
        if (a < b)
            std::fill(im.pixels.begin() + j * im.w + a, im.pixels.begin() + j * im.w + b,
                      0xff000000 | c);
    }
}
static Color over(Color a, Color b) {
    unsigned k = 255 - (a >> 24);
    if (!k || !b) return a;
    Color out = 0;
    for (int s = 0; s <= 24; s += 8)
        out |= std::min(255u, ((a >> s) & 255) + ((b >> s) & 255) * k / 255) << s;
    return out;
}
void blit(Image &dst, const Color *src, int w, int h, int x, int y, double scale, double angle,
          bool flip, Surface *target, const uint8_t *mask) {
    double ca = std::cos(angle), sa = std::sin(angle);
    int rx = int(std::ceil((std::abs(ca) * w + std::abs(sa) * h) * scale / 2));
    int ry = int(std::ceil((std::abs(sa) * w + std::abs(ca) * h) * scale / 2));
    ca /= scale;
    sa /= scale;
    for (int j = std::max(0, y - ry); j < std::min(y + ry, dst.h); j++) {
        for (int i = std::max(0, x - rx); i < std::min(x + rx, dst.w); i++) {
            double dx = i - x + .5, dy = j - y + .5;
            double u = w * .5 + ca * dx + sa * dy, v = h * .5 - sa * dx + ca * dy;
            if (u < 0 || u >= w || v < 0 || v >= h) continue;
            int k = int(v) * w + (flip ? w - 1 - int(u) : int(u)), to = j * dst.w + i;
            if (!src[k]) continue;
            dst.pixels[to] = over(src[k], dst.pixels[to]);
            if (target && mask && mask[k] >= 128) target->hits[to] = 1;
        }
    }
}
void ocean(Image &im, int h, int region) {
    auto end = seaStop(region).water;
    for (int y = 0; y < h; y++) {
        for (int x = 0; x < im.w; x++) {
            double t = x / double(im.w);
            Color c = blend(0x0b2946, end, .12 + t * .72 + y * .14 / h);
            int q = x + y / 2;
            if ((q > 248 && q < 273) || (q > 279 && q < 284) || (q > 340 && q < 387))
                c = blend(c, 0x96fdf9, .075 * t);
            double bed = std::sin(x * .032) + .4 * std::cos(x * .095) + .13 * std::sin(x * .43);
            if (y >= h - 12 + int(3 * bed) * 2) c = blend(c, 0x091d37, .46);
            if (y >= h - 5 + int(2 * bed) * 2) c = 0x0c263e;
            im.pixels[y * im.w + x] = 0xff000000 | c;
        }
    }
    for (int k = 0; k < 28; k++) {
        int x = 183 + k * 103 % 177, y = 9 + k * 67 % (h - 20);
        block(im, x, y, 2 + (k % 3) * 2, 2, blend(end, 0x9df5ff, .2 + (k % 4) * .11));
        if (k % 8 == 0) block(im, x + 2, y - 2, 2, 6, 0x8dd8e1);
    }
}
void meal(Image &im, int region) {
    im.clear(36, 36);
    if (region >= SeaCoast) {
        for (int pass = 0; pass < 2; ++pass) {
            for (int y = 0; y < 13; ++y) {
                for (int x = 0; x < 13; ++x) {
                    auto ink = seaMorsel(region, x, y);
                    if (!ink) continue;
                    int border = 1 - pass;
                    block(im, 5 + 2 * x - border, 5 + 2 * y - border, 2 + 2 * border,
                          2 + 2 * border, pass ? ink : 0x123454);
                }
            }
        }
        return;
    }
    static const char *glyphs[] = {"  oo o   "
                                   " oxxxoo  "
                                   "oxxxxwo o"
                                   "oxxxoooo "
                                   " oxoo    "
                                   "  oxxoo  "
                                   "    oxxo "
                                   "    oo o "
                                   "   oo  oo",
                                   "    oo   "
                                   " oo oxo  "
                                   " oxooxo o"
                                   "  oxoxoxo"
                                   "o  oxoxo "
                                   "oxo oxo  "
                                   " oxoxo   "
                                   "  oxo    "
                                   "   ooo   ",
                                   "         "
                                   "    oo  o"
                                   "  ooxxooo"
                                   " oxxwxxoo"
                                   "owxxxxxoo"
                                   " oowwwooo"
                                   "   ooo  o"
                                   "         "
                                   "         ",
                                   " o   o  o"
                                   "  o o oo "
                                   " oxxoooo "
                                   "oxwxxo   "
                                   " oxxoo   "
                                   "  oxoo   "
                                   " oxoo    "
                                   "oo oxo   "
                                   "     o   ",
                                   "    o    "
                                   "   oxo   "
                                   "  oxxxo  "
                                   " oxxxxxo "
                                   "  owxwo  "
                                   "   oxo   "
                                   "  oxoxo  "
                                   " ox o xo "
                                   " o  o  o ",
                                   "         "
                                   "oo     oo"
                                   "oxo o oxo"
                                   " oowxwoo "
                                   " oxxxxxo "
                                   "o oxxxo o"
                                   " o ooo o "
                                   "o o   o o"
                                   "         ",
                                   "    o    "
                                   "   oxo   "
                                   "   oxo   "
                                   "oooxwxooo"
                                   " oxxxxx o"
                                   "  oxxxo  "
                                   " oxo oxo "
                                   " oo   oo "
                                   "         "};
    Color color[] = {0xff8268, 0x4bd594, 0x88ccfa, 0xf79988, 0xc58bf5, 0xfc5a42, 0xffca54};
    for (int i = 0; i < 81; i++) {
        char c = glyphs[region][i];
        if (c == ' ') continue;
        int x = 4 + i % 9 * 3, y = 4 + i / 9 * 3;
        block(im, x - 1, y - 1, 5, 5, 0x123454);
    }
    for (int i = 0; i < 81; i++) {
        char c = glyphs[region][i];
        if (c != ' ')
            block(im, 4 + i % 9 * 3, 4 + i / 9 * 3, 3, 3,
                  c == 'w'   ? 0xffffff
                  : c == 'o' ? blend(color[region], 0xffffff, .55)
                             : color[region]);
    }
}
void notice(Image &im, int levelUp, double percent, bool extra) {
    // Only a level change needs type. Ordinary XP is a short, thin meter.
    int w = levelUp ? 82 : 58, h = levelUp ? 28 : 9;
    int x = (im.w - w) / 2, y = 6;
    Color col = extra || levelUp ? 0xffce69 : 0x76f2db;
    block(im, x, y, w, h, 0x0b223a, levelUp ? 9 : 4);
    if (levelUp) {
        static const int glyph[][5] = {
            {7, 5, 5, 5, 7}, {2, 6, 2, 2, 7}, {7, 1, 7, 4, 7}, {7, 1, 7, 1, 7},
            {5, 5, 7, 1, 1}, {7, 4, 7, 1, 7}, {7, 4, 7, 5, 7}, {7, 1, 2, 2, 2},
            {7, 5, 7, 5, 7}, {7, 5, 7, 1, 7}, {2, 7, 2, 2, 2}, {4, 4, 4, 4, 7},
            {0, 0, 5, 5, 2}, {0, 0, 0, 0, 2}};
        const auto label = "^ Lv." + std::to_string(levelUp);
        int left = im.w / 2 - int(label.size()) * 4;
        for (auto ch : label) {
            if (ch != ' ') {
                int n = ch == '^' ? 10 : ch == 'L' ? 11 : ch == 'v' ? 12 : ch == '.' ? 13 : ch - '0';
                for (int j = 0; j < 5; j++)
                    for (int i = 0; i < 3; i++)
                        if (glyph[n][j] & (4 >> i)) block(im, left + i * 2, y + j * 2 + 5, 2, 2, col);
            }
            left += 8;
        }
    }
    int inset = levelUp ? 9 : 3;
    int bar = w - 2 * inset, top = y + h - (levelUp ? 8 : 6);
    block(im, x + inset, top, bar, 3, 0x28496a);
    if (percent > 0) block(im, x + inset, top, std::max(2, int(bar * unit(percent))), 3, col);
}
// Match UsagePulse.compact on macOS, including promotion at 999.5K.
std::string compactTokens(std::uint64_t count) {
    if (count < 1000) return std::to_string(count);
    double n = double(count);
    for (char unit : std::string_view("KMBTPE")) {
        n /= 1000;
        if (n >= 999.5) continue;
        int tenths = int(std::round(n * 10));
        if (n >= 100 || tenths % 10 == 0) return std::to_string(int(std::round(n))) + unit;
        return std::to_string(tenths / 10) + "." + std::to_string(tenths % 10) + unit;
    }
    return std::to_string(count);
}
std::string compact(double value) {
    const char *names[] = {"", "K", "M", "B", "T", "Q"};
    int i = 0;
    while (value >= 1000 && i < 5) {
        value /= 1000;
        ++i;
    }
    char buf[40];
    std::snprintf(buf, sizeof(buf), i && value < 100 ? "%.1f%s" : "%.0f%s", value, names[i]);
    return buf;
}
std::string rate(double bytes) {
    return compact(bytes) + "B/s";
}
} // namespace drift
