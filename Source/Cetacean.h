#pragma once

// Natural coloration comes from the species. A chosen sea still colors the
// highlights, markings and fluke tips without obscuring the field marks.
static LifeArt whalePalette(int kind, int skin, LifeArt art) {
    static const Pixel natural[4][6] = {
        {0x0d1724, 0x1a2c40, 0x2b445d, 0x466582, 0x81a1b4, 0xd9e4e8},
        {0x05080f, 0x0b1019, 0x121c28, 0x2e3848, 0x697988, 0xf8faf7},
        {0x251f25, 0x463e40, 0x625553, 0x897871, 0xb9a79a, 0xe8d9c4},
        {0x526878, 0x8ba4b8, 0xb7cad7, 0xd4e2e7, 0xf1f4f1, 0xfffdf4}};
    const Pixel *p = natural[kind];
    if (skin == 0 || kind == 1 || kind == 3) {
        int k = skin ? 44 : art.route ? 28 : 0;
        art.ink = whaleMix(p[0], art.ink, k / 2);
        art.deep = whaleMix(p[1], art.deep, k);
        art.blue = whaleMix(p[2], art.blue, k);
        art.mid = whaleMix(p[3], art.mid, k);
        art.light = whaleMix(p[4], art.light, k);
        art.ice = whaleMix(p[5], art.ice, k / 2);
        if (kind == 3 && art.youth > 0) {
            int gray = round(art.youth * 64);
            art.mid = whaleMix(art.mid, art.deep, gray);
            art.light = whaleMix(art.light, art.blue, gray);
            art.ice = whaleMix(art.ice, art.mid, gray);
        }
    }
    return lifeHighlights(art);
}

// Two points on the spine and a separate fluke angle. The back starts a beat
// before the tail stock, then the tips flex behind it. Sample the oscillators
// once per swimmer rather than evaluating a sine for every body section.
typedef struct {
    double stock, middle, fluke, paddle, shorten;
} WhaleStroke;

static WhaleStroke whaleStroke(int kind, double t, double side, Breach pose, SwimStyle swim) {
    // Reduce the contribution from cruising as a breach or turn takes over.
    double visible = side * cos(pose.roll);
    double cruise = visible * visible * (1 - pose.weight);
    double power = swim.power * (1 - .74 * pose.weight);
    double beat = sin(t);
    double stock = 9 * beat, middle = 2.25 * sin(t + .625);
    double fluke = sin(t - .85), paddle = cos(t);
    double reach, back, tip, arm;
    if (kind == 1) {
        // A braced back and a strong downstroke near the peduncle.
        reach = 9.8 * (beat + .105 * sin(2 * t - .3));
        back = 1.31 * sin(t + .47);
        tip = 1.16 * sin(t - .58);
        arm = .34 * sin(t - 1.18);
    } else if (kind == 2) {
        // Broad flukes continue to flex after the heavy trunk has settled.
        reach = 10.35 * beat;
        back = 1.95 * sin(t + .93);
        tip = .91 * sin(t - 1.21);
        arm = .21 * sin(t - .92);
    } else if (kind == 3) {
        reach = 8.8 * beat;
        back = 3.59 * sin(t + .96);
        tip = .93 * sin(t - .79);
        arm = .68 * sin(t - .13);
    } else {
        // The long white flippers sweep back with the shoulder and fold
        // down as the wave passes along the spine.
        reach = 10.25 * beat;
        back = 3.08 * sin(t + .71);
        tip = 1.07 * sin(t - 1.04);
        arm = -.72 * cos(t - .43);
    }
    stock = power * (stock + cruise * (reach - stock));
    middle = power * (middle + cruise * (back - middle));
    fluke += cruise * (tip - fluke);
    paddle += cruise * (arm * swim.power - paddle);
    // As the stock passes through neutral, the back is already bending
    // for the next half-stroke. Keep a short, stiff saddle on the orca.
    static const double bow[] = {1.21, .56, .86, 1.48};
    double pressure = swim.pressure * cruise;
    middle += bow[kind] * pressure;
    double shorten = cruise * fmin(4.6, .018 * stock * stock + .063 * middle * middle);
    if (kind == 1) {
        // Keep the tail attached through the bend and let the blade lag the stock.
        stock *= 1 - .9 * pose.weight;
        middle *= 1 - .8 * pose.weight;
        shorten += (2.8 * pose.flex * pose.flex + 1.4 * pose.kick * pose.kick) * pose.weight;
    }
    double blade = kind == 1 ? .36 * pose.flex + .73 * pose.kick : pose.flex;
    return (WhaleStroke){stock, middle, fluke * swim.power * (1 - .7 * pose.weight) + blade,
                         paddle * (1 - .82 * pose.weight) + pose.sweep * .83, shorten};
}

// Cubic through the shoulder, back and tail, tangent to the chest at u = 0.
static double whaleArc(WhaleStroke stroke, double u) {
    return u * u * (stroke.stock + (1 - u) * (8 * stroke.middle - 2 * stroke.stock));
}

static double belugaNeck(double x, double side, double nod) {
    return -3.2 * nod * side * side * (1 - easeB((x - 4) / 30));
}

// The two lobes trail the last stroke. A bank exposes the pale underside
// of one lobe while the other tip passes behind the tail stock.
static void whaleFlukes(Pixel *a, LifeArt art, int kind, double tail, double y, double flex,
                        double side, double front, double bank, double tilt, double slip,
                        double cruise, double pressure) {
    double scale = (1 - .25 * art.youth + .06 * art.age) * (kind == 2   ? 1.12
                                                            : kind == 3 ? .80
                                                                        : 1.);
    double hinge = tail - 3 * side;
    // Feather the blade through horizontal as the stock reverses.
    double range = kind == 1 ? 4.5 : kind == 2 ? 3.1 : 3.9;
    double angle = -8.5 + 4 * flex + cruise * (2.5 + range * flex);
    double s = tilt * angle * side;
    // A trailing edge bends behind the stiffer root. Hold the span
    // nearly constant through the arc, even on a forceful downstroke.
    double camber = pressure * (kind == 2 ? 3.3 : kind == 1 ? 2.1 : 2.7) * scale;
    double span = (15 + 2 * side) * scale * (1 - .055 * pressure * pressure);
    double spread = (.90 * side + .65 * front) * (1 - .47 * bank * bank);
    double pivot = hinge + 3 * side + 2 * slip;
    for (int sign = -1; sign <= 1; sign += 2) {
        double reach = sign * span * spread + (3 + bank * bank) * side;
        double lift = s * (1 - sign * .15) - sign * bank * span;
        double top = fmin(56, fmax(2, y + lift - 2 * side));
        double tip = fmin(109, pivot + reach);
        double dx = tip - hinge, dy = top - y;
        double norm = fmax(1, hypot(dx, dy));
        double nx = -sign * dy / norm, ny = sign * dx / norm;
        double width = (kind == 3 ? 3.6 : 4.6) * (1 - .32 * art.youth);
        Pixel shade = whaleMix(art.deep, art.light, round(57 * fmax(0, sign * bank)));
#define lobe(c, ...)                                                                               \
    do {                                                                                           \
        Pt pts[] = {__VA_ARGS__};                                                                  \
        int count = sizeof(pts) / sizeof(Pt);                                                      \
        for (int i = 0; i < count; i++) {                                                          \
            double u = pts[i].x, d = width * pts[i].y;                                             \
            pts[i].x = hinge + dx * u + nx * d;                                                    \
            pts[i].y = y + dy * u + ny * d + camber * 4 * u * (1 - u);                             \
        }                                                                                          \
        polygon(a, c, pts, count);                                                                 \
    } while (0)
        lobe(art.ink, {-.12, .1}, {.05, -.72}, {.44, -1.04}, {.8, -.58}, {1.02, -.13}, {.87, .24},
             {.57, .37}, {.23, .81}, {-.04, .61});
        lobe(shade, {0, 0}, {.09, -.64}, {.48, -.79}, {.77, -.43}, {.94, -.1}, {.39, .23},
             {.09, .54});
        lobe(art.stage >= 3 ? art.mark : art.mid, {.12, -.52}, {.41, -.85}, {.7, -.5}, {.48, -.48});
        if (kind == 0 || art.stage >= 3)
            lobe(art.light, {.19, .41}, {.64, .04}, {.8, .05}, {.34, .44});
#undef lobe
    }
}

// Project both flippers from the same set of joints. The trailing edge bends
// behind the leading edge, with the two wrists banking in opposite directions.
static void whaleFlipper(Pixel *a, LifeArt art, int kind, int sign, double side, double front,
                         double head, double radius, double beat, Breach pose, SwimStyle swim) {
    const double reach[] = {36, 16, 13, 14};
    const double span[] = {43, 32, 29, 29};
    const double growth[] = {.26, .08, .12, .04};
    double scale = 1 - .31 * art.youth + (.09 + (growth[kind] - .09) * side) * art.age;
    double sweep = pose.sweep * 4 + swim.fin * (kind == 0 ? -4 : 4);
    double bank = sign * (sin(pose.roll) * side + .38 * swim.slip);
    double tilt = cos(pose.roll);
    double wrap = betweenB(front, .67, 1);
    double x = head + (kind == 2 ? 7 : 2) * side + sign * front * (radius - 2 - 1.4 * wrap);
    double y = 30 + 6 * tilt - 9 * bank;
    double dx = (reach[kind] + sweep - (4.5 * (1 - sign * tilt) * side)) * side +
                sign * front * (span[kind] - radius + 2 + 1.4 * wrap);
    double dy = (kind == 0   ? 14
                 : kind == 1 ? 15
                             : 11) -
                front * 7 + (kind == 0 ? 4 : 2) * beat + 6 * swim.fin + 9 * bank;
    dx *= scale;
    dy = dy * tilt - (kind == 0 ? 24 : 15) * bank * side;
    dy = fmax(4 - y, fmin(55 - y, dy * scale));
    double norm = fmax(1, hypot(dx, dy));
    double nx = -dy / norm, ny = dx / norm;
    // Use the same outward normal on both sides when looking down the spine.
    if (sign < 0) {
        nx = -nx;
        ny = -ny;
    }
    double width = (kind == 1 ? 5.9 : kind == 0 ? 4.7 : 4.0) * scale * (1 - .29 * front);
    // The wrist sweeps back after the root. Both sides keep the same bend
    // across the instant the near and far flippers exchange places.
    double bend = (1.7 * beat + 1.5 * pose.sweep + 2.2 * sign * swim.slip) * tilt;
    double drag = swim.slip * (kind == 0 ? 4.5 : 2.5);
    double wrist = swim.pressure * (kind == 0 ? 4.8 : kind == 3 ? 2.3 : 1.5) * scale;
    // Keep the roots fixed while the outer half trails the moving shoulder.
    bend -= .56 * wrist;
    dy = fmax(4 - y, fmin(55 - y, dy + wrist));
#define fin(c, ...)                                                                                \
    do {                                                                                           \
        Pt points[] = {__VA_ARGS__};                                                               \
        int n = sizeof(points) / sizeof(Pt);                                                       \
        for (int i = 0; i < n; i++) {                                                              \
            double u = points[i].x, d = width * points[i].y;                                       \
            points[i].x = x + u * dx + nx * d + drag * u * u;                                      \
            points[i].y = y + u * dy + ny * d - bend * 4 * u * (1 - u);                            \
        }                                                                                          \
        polygon(a, c, points, n);                                                                  \
    } while (0)
    Pixel shade = kind == 3 ? art.blue : art.deep;
    Pixel light = kind == 3 ? art.ice : art.mid;
    if (sign * tilt < 0)
        light = whaleMix(light, shade, round(58 * side * fabs(tilt)));
    if (kind == 0) {
        fin(art.ink, {-.05, -.3}, {.14, -1}, {.24, -.83}, {.29, -1.04}, {.44, -.82}, {.5, -.94},
            {.65, -.68}, {.72, -.76}, {.84, -.43}, {.9, -.46}, {1.04, -.13}, {1, .31}, {.8, .74},
            {.52, .89}, {.26, .79}, {.04, .44});
        fin(light, {0, -.24}, {.17, -.77}, {.45, -.63}, {.73, -.51}, {1, 0}, {.8, .55}, {.48, .7},
            {.19, .48});
        fin(0xe7edeb, {.15, .27}, {.37, -.15}, {.52, -.05}, {.59, -.28}, {.79, -.18}, {1, 0},
            {.8, .53}, {.5, .69}, {.28, .53});
        fin(0xa7b8bc, {.25, .43}, {.63, .39}, {.97, .1}, {.8, .55}, {.48, .71});
        fin(art.ice, {.17, -.75}, {.48, -.62}, {.31, -.41});
        if (art.seed) {
            double u = .36 + .043 * ((art.seed >> 18) & 7);
            fin(art.blue, {u-.06, .46}, {u, .02}, {u+.08, .18}, {u+.04, .51});
            if (art.stage >= 2) fin(art.light, {.7, .23}, {.82, .01}, {.84, .18}, {.74, .35});
        }
    } else {
        fin(art.ink, {-.09, -.3}, {.22, -.89}, {.49, -1.05}, {.82, -.86}, {1.05, -.35}, {1.04, .32},
            {.85, .82}, {.6, .89}, {.24, .6}, {.04, .38});
        fin(shade, {0, -.3}, {.29, -.77}, {.54, -.86}, {.82, -.61}, {.98, -.29}, {.95, .29},
            {.78, .65}, {.55, .61}, {.24, .38});
        fin(light, {0, -.3}, {.31, -.79}, {.56, -.86}, {.83, -.61}, {.97, -.27},
            {.56, kind == 3 ? .24 : -.52}, {.25, -.34});
    }
#undef fin
}

typedef struct {
    double half, cy, rib, flex, upright;
} WhaleColumn;

// Rotate elliptical cross sections around the vertical axis. The outermost
// surface wins per column, so the back passes behind the head in a turn.
// No mesh, per-frame allocation or full-screen texture is needed.
// Keep the roll axis between pixel rows. Adjacent ribs should not all
// round to a different row at the instant the belly faces the viewer.
static const double whaleAxis = 30.25;

static void whaleSections(WhaleColumn *cols, LifeArt art, int kind, double radius,
                          WhaleStroke stroke, double side, double front, Breach pose,
                          SwimStyle swim) {
    double tilt = cos(pose.roll);
    for (int j = 8; j <= 180; j += front > 0 ? 1 : 2) {
        double x = j * .5, u = fmax(0, (x - 41) / 49.), q = (x - 33) / 29.5;
        double r = x < 33 ? sqrt(1 - q * q) : .15 + .425 * (1 + cos(M_PI * (x - 33) / 57.));
        double bend =
            whaleArc(stroke, u) + 9 * u * u *
                                      (swim.curl * (1 + 1.6 * (1 - u)) +
                                       pose.flex * (1.05 + 1.6 * (1 - u)) + pose.kick * .36);
        if (kind == 3 && x < 34)
            bend += belugaNeck(x, side, swim.nod);
        double cy = 30.5 - 2.5 * u + bend;
        if (kind == 0) {
            if (x < 25) {
                r *= .89 + .11 * easeB((x - 10) / 15.);
                cy -= 1.5 * (1 - easeB((x - 4) / 16.));
            }
        } else if (kind == 1) {
            if (x < 31)
                r = .21 + .79 * sqrt(fmax(0, 1 - q * q));
            if (x < 12)
                cy += (12 - x) * .32;
        } else if (kind == 2) {
            if (x < 37) {
                r = .6 + .52 * sqrt(1 - pow(fmax(0, (10 - x) / 6.), 2));
                cy -= x < 14 ? 2.4 : 1.8;
                if (x < 14)
                    r -= .1;
            }
            if (x >= 37 && x < 46) {
                cy -= 1.8 * (46 - x) / 9.;
                r += .12 * (46 - x) / 9.;
            }
        } else {
            if (x < 10) {
                r = .18 + .038 * (x - 4);
                cy += 2;
            } else if (x < 35) {
                double melon = sqrt(fmax(0, 1 - pow((x - 22) / 12.3, 2)));
                r = .57 + .59 * melon + .46 * easeB((x - 22) / 14.);
                cy -= 1.4 * melon;
            }
        }
        double upright = cy;
        cy = whaleAxis + (cy - whaleAxis - bend) * tilt + bend;
        r *= 1 + (.19 * art.youth + .09 * art.age) * (1 - u);
        double yRadius = (kind == 0 ? 12 : kind == 3 ? 12.4 : 13) * r;
        double breadth = radius * r * front;
        // The shoulders turn first. Taper the delay toward the rib cage
        // so the stock bends into the stroke rather than pivoting as a rod.
        double lag = swim.slip * (13 * u * u - 10 * u * (1 - u));
        double cx = 55.5 + (x - 55.5) * side + lag - stroke.shorten * u * u * u;
        int from = fmax(0, ceil(cx - breadth - .5)), to = fmin(W - 1, floor(cx + breadth + .5));
        for (int col = from; col <= to; col++) {
            double d = fmax(0, fabs(col - cx) - .5) / fmax(.01, breadth);
            double h = yRadius * sqrt(fmax(0, 1 - d * d));
            if (h > cols[col].half)
                cols[col] = (WhaleColumn){h, cy, x, bend, upright};
        }
    }
}

static void whaleBody(Pixel *a, LifeArt art, int kind, WhaleStroke stroke, double head, double tail,
                      double side, double front, double radius, Breach pose, SwimStyle swim) {
    WhaleColumn cols[W] = {0};
    whaleSections(cols, art, kind, radius, stroke, side, front, pose, swim);
    int tops[W] = {0}, bottoms[W] = {0};
    double face = betweenB(front, .44, 1);
    double bank = sin(pose.roll) * side, tilt = cos(pose.roll);
    // Project the eye patch from the temple and clip it to the actual cheek.
    double patchX = head - 2 * side;
    // The orca eye patch grows with the calf. Its proportions and the
    // notch of the saddle persist across themes and changes of direction.
    double patchWidth = 4 + 4 * side;
    if (art.seed) patchWidth += side * (.5 * ((art.seed >> 19) & 7) - 1.75 - art.youth);
    int saddle = art.seed ? 51 + ((art.seed >> 16) & 7) : 52;
    double farWidth = patchWidth * betweenB(front, .82, 1);
    static const double hinge[] = {28, 21, 30, 16};
    static const double jawHeight[] = {8.5, 6.5, 6.0, 4.0};
    for (int col = 1; col < W - 1; col++) {
        WhaleColumn p = cols[col];
        if (p.half <= 0)
            continue;
        int top = round(p.cy - p.half), bottom = round(p.cy + p.half);
        if (top >= bottom)
            continue;
        double across = fmin(1, fabs(col - head) / radius);
        int x = round(p.rib * (1 - face) + (5 + across * 17) * face);
        int jaw = round((33 + .082 * (p.rib - 4) + p.flex) * (1 - face) +
                        (35 - 2 * across * across) * face);
        // Use the section's original rib, not the screen column. The
        // lower jaw follows the head through a bank and the beluga's nod.
        int opening = 0, lip = 0;
        if (swim.gape > 0 && p.rib < hinge[kind]) {
            double u = (p.rib - 4) / (hinge[kind] - 4);
            double lift = swim.gape * jawHeight[kind] * (1 - u * u);
            if (kind == 2) lift *= easeB((p.rib - 6) / 5.);
            opening = round(lift);
            int upper = (opening + 2) / 4;
            int edge = jaw - round(bank * p.half) - (kind == 3 ? 2 : 0);
            lip = fmax(top + 1, fmin(bottom - 2, edge) - upper);
            bottom += opening - upper;
        }
        tops[col] = top;
        bottoms[col] = bottom;
        int sideShadow = round(3 * across * across * face);
        for (int y = top; y <= bottom; y++) {
            int d = y - top, h = bottom - y;
            double f = d / (double)(bottom - top);
            // Undo the roll around this rib before placing the pigment.
            // Only the lighting uses the screen-relative row.
            double height = y - p.cy;
            double depth = bank ? sqrt(fmax(0, p.half * p.half - height * height)) : 0;
            double skin = height * tilt + depth * bank;
            int skinY = round(p.upright + skin);
            int skinRow = round(24 * (p.cy + skin - top) / (bottom - top));
            int z = (x * 97 + skinY * 41 + x * skinY * 13) % 71;
            int row = round(24 * f + sideShadow + 2 * bank);
            Pixel c = row < 4 ? art.mid : row < 9 ? art.blue : art.deep;
            if (kind == 0) {
                if (skinRow < 10 && z < 4)
                    c = art.mid;
                if (x < 22 && (x + 1) % 4 < 2 && skinY == round(26 - (x - 5) * .22))
                    c = art.light;
                if (skinY >= jaw && x < 69) {
                    c = skinY == jaw ? art.ink : h < 3 ? 0x889ca7 : 0xe1e6df;
                    if (x < 40 && skinY > jaw + 1 && (x - (skinY - jaw) / 2) % 4 == 0)
                        c = 0x70899a;
                    if (x >= 40)
                        c = h < 3 ? art.blue : art.light;
                }
            } else if (kind == 1) {
                c = row < 3 ? art.blue : art.deep;
                for (int sign = -1; sign <= 1; sign += 2) {
                    double w = sign > 0 ? patchWidth : farWidth;
                    if (w < .5)
                        continue;
                    double delta = col - patchX - sign * front * (radius - 5);
                    double patch = delta / w;
                    double eye = (skinY - 25 + .32 * delta * side) / 3.35;
                    if (patch * patch + eye * eye < 1)
                        c = 0xfffef5;
                }
                if (x > saddle && x < 70 + 3 * art.age && skinRow < 9 && skinRow > 1 + .3 * (x - saddle))
                    c = skinRow < 5 ? art.opal ? art.ice : 0x9fa7ac : art.opal ? art.light : 0x647382;
                int bib = jaw + round((1 + 2 * sin(.15 * x) - 5 * pulseB(x, 44, 54, 62)) * side);
                if (skinY > bib && x < 62)
                    c = h < 2 ? 0xbfcad0 : 0xfffef6;
                if (skinY == jaw && x < 20)
                    c = art.ink;
            } else if (kind == 2) {
                if (x < 38 && row > 4)
                    c = row < 13 ? art.blue : art.deep;
                if (skinRow < 15 && z < 5)
                    c = art.mid;
                if (x >= 39 && x <= 73 && skinRow > 4 && skinRow < 19) {
                    int fold = (x + abs(skinRow - 10) / 3) % 5;
                    c = fold == 0 ? art.deep : fold == 1 ? art.mid : art.blue;
                }
                if (x < 39 && skinY >= jaw) {
                    c = skinY == jaw       ? art.ink
                        : skinY == jaw + 1 ? art.ice
                        : h < 2            ? art.deep
                                           : art.mid;
                    if (x < 13 && h < 3)
                        c = art.deep;
                }
            } else {
                c = row < 8 ? art.ice : row < 14 ? art.light : row < 19 ? art.mid : art.blue;
                if (row < 13 && x < 25)
                    c = art.ice;
                if (x < 21 && skinY == jaw - round(1.8 * side))
                    c = art.ink;
                else if (skinY > jaw && h > 2)
                    c = whaleMix(c, art.ice, 31);
            }
            if (d == 1)
                c = x < 55 ? art.light : art.mid;
            if (d == 2 && x > 16 && x < 35)
                c = kind == 1 ? art.mid : art.light;
            if (d == 1 && x > 18 && x < 32 && kind != 1)
                c = art.ice;
            if (art.stage >= 3 && d == 1 && x < 52)
                c = art.ice;
            if (art.stage >= 4 && d == 2 && x < 38)
                c = art.mark;
            if (opening && y >= lip && y <= lip + opening) {
                int rowInMouth = y - lip;
                c = rowInMouth == 0 || rowInMouth == opening ? art.ink : 0x321f35;
                if (opening >= 4 && rowInMouth == opening - 1) c = 0x9d5262;
                if (!kind && rowInMouth > 0 && rowInMouth < opening / 2)
                    c = x % 3 ? 0x907473 : 0xd9b99a;
                if (kind == 1 && opening >= 4 && rowInMouth == 1 && x % 3 == 1)
                    c = 0xf0eee0;
            }
            if (!h || !d || !cols[col - 1].half || !cols[col + 1].half)
                c = art.ink;
            if (art.route == 5 && d > 1 && h > 1 && y >= 0 && y < H)
                a[y * W + col] = 0xca000000 | whaleMix(0, c, 79);
            else
                dot(a, col, y, c);
        }
    }
    lifeSpots(a, art, kind, side, bank, tilt, head, tail, tops, bottoms);
    if (kind == 0 && tilt > .6) {
        for (int i = 0; i < 4; i++) {
            int x = round(head - (25 - 4 * i) * side);
            if (tops[x] && side > .25) {
                dot(a, x, tops[x] - 1, art.mid);
                dot(a, x, tops[x], art.light);
                dot(a, x + 1, tops[x], art.mid);
            }
        }
    }
}

static void whaleEyes(Pixel *a, LifeArt art, int kind, double side, double front, double head,
                      double radius, double roll, double tilt, double nod) {
    double center = head - (kind == 2 ? 1 : 11) * side;
    for (int sign = -1; sign <= 1; sign += 2) {
        // The far eye peeks around the cheek before the body faces us.
        double visible =
            (sign > 0 ? 1 : betweenB(front, .88, .996)) * betweenB(fabs(tilt), .06, .5);
        if (visible < .1)
            continue;
        double eye = center + sign * (radius - 4 + art.youth) * front;
        int ex = sign < 0 ? W - 1 - (int)round(W - 1 - eye) : (int)round(eye);
        double neck = kind == 3 ? belugaNeck(22, side, nod) : 0;
        int ey = round(30 + neck - 9 * roll * side * (tilt < 0 ? -1 : 1));
        if (visible < .93) {
            int span = round(visible * (art.stage == 0 ? 3 : 2));
            for (int j = -span; j <= span; ++j)
                for (int i = -span; i <= span; ++i)
                    if (i * i + j * j <= span * span)
                        dot(a, ex + i, ey + j, 0x050c15);
            if (span > 0)
                dot(a, ex - sign, ey - 1, art.ice);
            continue;
        }
        if (art.stage < 2) {
            lifeEye(a, ex, ey, art);
            continue;
        }
        for (int j = -1; j <= 1; j++)
            for (int i = -2; i <= 2; i++)
                if (i * i + j * j <= 4)
                    dot(a, ex + i, ey + j, 0x050c15);
        dot(a, ex - sign, ey - 1, 0xecece3);
        dot(a, ex, ey + 1, kind == 1 ? 0x63727a : 0x283748);
    }
}
