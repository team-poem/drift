#pragma once

static LifeArt sharkPalette(LifeArt art, int spotted, int skin) {
    if (skin == 0) {
        // Tint both species without losing the silver flank or warm spots.
        int mix = art.route ? 32 : 0;
        if (art.mark == art.ice && !art.route)
            art.mark = spotted ? 0xf9e6a3 : 0xfbf7e8;
        art.ink = whaleMix(spotted ? 0x0d262b : 0x17232e, art.ink, mix / 2);
        art.deep = whaleMix(spotted ? 0x163b40 : 0x35434e, art.deep, mix);
        art.blue = whaleMix(spotted ? 0x265252 : 0x586975, art.blue, mix);
        art.mid = whaleMix(spotted ? 0x476d64 : 0x87969f, art.mid, mix);
        art.light = whaleMix(spotted ? 0x9bab88 : 0xb8c8cd, art.light, mix);
        art.ice = whaleMix(spotted ? 0xffedbc : 0xe8f2f2, art.ice, mix / 2);
    }
    return lifeHighlights(art);
}

// Project the same fin on both sides of the rib cage. Its leading edge
// catches more light as it sweeps from a silhouette into the foreground.
static void sharkPectoral(Pixel *a, LifeArt art, int spotted, double head, double side,
                          double front, double beat, double bank, int sign, double radius) {
    // Let the fin roots slip around the chest as the shoulders turn.
    double wrap = easeB(1 - side / .55);
    double x = head + 5 * side + sign * front * (radius - 1 - 2.3 * wrap);
    double y = 35 - sign * bank * 6 - 2.5 * wrap;
    double reach = (spotted ? 25 : 21) * side + sign * front * ((spotted ? 23 : 25) + 2.3 * wrap);
    reach *= 1 - .3 * art.youth + .11 * art.age;
    double tx = x + reach - (sign < 0 ? 7 * side : 0);
    double ty =
        fmin(58, 42 + side * side * (sign < 0 ? 5 : 10) + 3 * beat * (front + sign * side * .65) +
                     sign * 9 * bank - 4 * art.youth);
    double dx = side + sign * front, w = 10 * side + sign * front * 3;
    double ex = x + .55 * reach, ey = (y + ty) * .5;
    double bend = spotted ? 2.5 : 0;
    Pixel c = whaleMix(art.deep, art.blue, round(50 + 50 * side * sign));
    Pixel lit = whaleMix(art.blue, art.mid, round(54 + 46 * side * sign));
    poly(art.ink, {x - 2 * side, y}, {x + w, y - 2}, {ex + 3 * dx, ey - 3}, {tx + dx, ty - 3},
         {tx, ty}, {tx - 4 * dx, ty - 1}, {ex - 3 * dx, ey + 2 + bend}, {x + dx, y + 5});
    poly(c, {x - side, y}, {x + w - side, y - 2}, {ex + 2 * dx, ey - 3}, {tx - dx, ty - 3},
         {tx - dx, ty - 1}, {ex - 3 * dx, ey + 1 + bend}, {x + 2 * dx, y + 4});
    poly(lit, {x, y}, {x + w, y - 2}, {ex + 2 * dx, ey - 3}, {tx - dx, ty - 3}, {ex - dx, ey});
    poly(art.light, {x + 3 * dx, y + 2}, {ex, ey + 1 + bend}, {tx - 3 * dx, ty - 2},
         {ex - 3 * dx, ey + 1 + bend});
    if (spotted || art.stage >= 3) {
        dot(a, round(x + 6 * dx), round(y + 1), art.ice);
        dot(a, round(ex), round(ey), art.mark);
        dot(a, round(ex + 5 * dx), round(ey + 2), art.ice);
    } else {
        poly(art.ink, {ex + 2 * dx, ey - 3}, {tx + dx, ty - 3}, {tx, ty}, {tx - 4 * dx, ty - 1},
             {tx - 3 * dx, ty - 3});
    }
}

// Four 14-pixel sections run from the shoulders to the tail joint. Store
// their offsets in screen space so the fins follow the same spine as the skin.
typedef struct {
    Pt joint[5];
    double sweep, reach, lift, fin;
} SharkStroke;

static SharkStroke sharkStroke(double t, int spotted, double power, double cruise) {
    // A great white holds its shoulders steady and drives the narrow tail
    // joint. A whale shark starts the wave farther forward, over a wider arc.
    static const double amplitude[2][4] = {{0, .05, .22, .64}, {.17, .42, .62, .69}};
    static const double lead[2][4] = {{0, 1.1, .62, 0}, {2.95, 2.1, 1.08, 0}};
    SharkStroke stroke = {0};
    double scale = sqrt(fmin(1.30, fmax(0, power)));
    for (int j = spotted ? 0 : 1; j < 4; j++) {
        double yaw = sin(t + lead[spotted][j]);
        if (!spotted)
            yaw += .22 * yaw * (1 - yaw * yaw);
        double z = amplitude[spotted][j] * scale * yaw;
        // A lateral stroke foreshortens the side view on both half-beats.
        // The slight downward viewing angle reveals which way the tail went.
        stroke.joint[j + 1].x = stroke.joint[j].x + 14 * cruise * (sqrt(1 - z * z) - 1);
        stroke.joint[j + 1].y = stroke.joint[j].y + (spotted ? 2.9 : 2.05) * cruise * z;
    }
    // One tail rotation drives both lobes. A short delay in the fin
    // keeps it moving past the moment when the tail joint reverses.
    double sweep = sin(t - (spotted ? .69 : .52));
    if (!spotted)
        sweep += .22 * sweep * (1 - sweep * sweep);
    stroke.sweep = sweep * scale;
    double z = (spotted ? .81 : .70) * stroke.sweep;
    stroke.reach = 20 * sqrt(1 - z * z);
    stroke.lift = (spotted ? 4.1 : 1.7) * z * cruise;
    stroke.fin = scale * (spotted ? .74 * cos(t + 1.28) : .14 * cos(t - .3));
    return stroke;
}

static Pt sharkOffset(const SharkStroke *stroke, double u) {
    if (u <= 0)
        return stroke->joint[0];
    int j = u < 1 ? (int)(4 * u) : 3;
    double f = 4 * u - j;
    Pt a = stroke->joint[j], b = stroke->joint[j + 1];
    return (Pt){a.x + (b.x - a.x) * f, a.y + (b.y - a.y) * f};
}

// The tail bends away from the torso. Its vertical lobes shorten in depth,
// following the last stroke after the nose has already changed direction.
static void sharkTail(Pixel *a, LifeArt art, int spotted, double x, double y, double span,
                      double beat, double bank, double front, double lift, double cruise, double pressure) {
    double height = (1 - .26 * art.youth + .1 * art.age) * (1 - .32 * bank * bank) *
                    (1 + (.13 - .072 * cruise) * beat) * (1 - .26 * front * front);
    double top = fmax(1.5, y + lift - (spotted ? 21.5 : 19) * height);
    double bottom = fmin(58, y + lift * .77 + (spotted ? 13 : 16) * height);
    span *= 1 - .20 * art.youth;
    double dx = span / hypot(span, 3);
    double upper = x + span, lower = x + span * (spotted ? .69 : .84);
    // The longer upper lobe trails the lower one through a sculling
    // stroke. Project that twist along the tail, keeping the root fixed.
    double twist = (spotted ? 4.1 : 2.8) * pressure * beat * dx;
    upper = fmin(109, upper + twist);
    lower -= .65 * twist;
    double heel = x + span * .5;
    double recede = front * front;
    Pixel face =
        whaleMix(art.blue, art.mid,
                 round((1 - recede) * (50 + (68 * cruise - 30) * fmin(1, fmax(-1, beat)))));
    Pixel edge = whaleMix(art.light, art.mid, round(recede * 80));
    poly(art.ink, {x - 5 * dx, y - 1}, {x + span * .22, y - 4}, {x + span * .43, top + 6},
         {upper - 3 * dx, top}, {upper + dx, top}, {upper - 2 * dx, top + 7}, {upper, top + 6},
         {heel + 2 * dx, y - 3}, {heel, y + 2}, {lower, bottom - 1}, {lower, bottom + 1},
         {lower - 5 * dx, bottom - 1}, {x + span * .05, y + 4}, {x - 5 * dx, y + 2});
    poly(face, {x - 2 * dx, y - 2}, {x + span * .24, y - 3}, {x + span * .43 + dx, top + 6},
         {upper - dx, top + 1}, {heel + dx, y - 4}, {heel - dx, y + 2}, {lower - dx, bottom - 1},
         {lower - 5 * dx, bottom - 2}, {x + span * .07, y + 3}, {x - 2 * dx, y + 1});
    poly(edge, {x + span * .24, y - 3}, {x + span * .43 + dx, top + 6}, {upper - dx, top + 1},
         {x + span * .68, top + 5});
    poly(art.stage >= 3 ? art.mark : edge, {x + span * .18, y + 3}, {lower - 2 * dx, bottom - 1},
         {x + span * .45, y + 6});
    // A vertical tail keeps a narrow edge as it turns through the line of sight.
    if (fabs(span) < 5) {
        for (int j = ceil(top); j <= floor(bottom); j++) {
            double u = j < y ? (y - j) / (y - top) : (j - y) / (bottom - y);
            int col = round(x + span * (.17 + .73 * u));
            if (col >= 0 && col < W && !a[j * W + col])
                dot(a, col, j, art.ink);
        }
    }
    if (spotted || art.stage >= 3) {
        for (int i = 1; i <= 3; i++)
            dot(a, round(x + span * (.21 + .16 * i)), round(y - (i * 4 - .5) * height), art.mark);
    }
}

static void sharkBite(Pixel *a, int kind, double amount) {
    if (amount <= .05 || (kind != 4 && kind != 5))
        return;
    double drop = 32 + fmin(1, amount) * (kind == 4 ? 5 : 7);
    int x = kind == 4 ? 7 : 4;
    poly(0x0a172d, {x, 31}, {12, 32}, {20, 31}, {17, drop - 1}, {10, drop + 1}, {x, drop});
    poly(0xb94d67, {x + 1, drop - 1}, {13, drop - 2}, {16, drop - 1}, {11, drop}, {x + 1, drop});
    if (kind == 4 && amount > .45) {
        for (int i = 8; i <= 15; i += 3)
            poly(0xf9f7de, {i, 32}, {i + 2, 32}, {i + 1, 34});
    }
}

// Build the visible envelope of a tapered, bending spine. At each station
// the breadth of the body projects onto x, keeping the snout and shoulders
// round when the tail passes behind them.
static void sharkSections(int spotted, double head, double radius, double height, double side,
                          double front, double lag, double bend, double youth,
                          const SharkStroke *stroke, double *extent, double *center,
                          double *source) {
    for (int i = 6; i <= 176; i++) {
        double x = i * .5;
        double u = (x - 32) / 56, q = (x - 32) / 29;
        double r;
        if (x < 32) {
            double wide = sqrt(fmax(0, 1 - q * q));
            double sharp = .09 + .91 * sin((1 + q) * M_PI_2);
            r = spotted ? .41 + .59 * wide : sharp + .2 * youth * (wide - sharp);
            u = 0;
        } else {
            r = .17 + .83 * (1 + cos(M_PI * u)) * .5;
        }
        double span = .48 + front * radius * r;
        Pt offset = sharkOffset(stroke, u);
        double cx = head + (x - 32) * side + u * u * lag + offset.x;
        double cy = 30 + u * (u * bend - 1) + offset.y;
        double halfH = height * r * (1 - .16 * u * front) + .3;
        int first = (int)fmax(0, ceil(cx - span));
        int last = (int)fmin(W - 1, floor(cx + span));
        double inv = 1 / fmax(.08, span - .3);
        for (int col = first; col <= last; col++) {
            double d = fmax(0, fabs(col - cx) - .30) * inv;
            double size = halfH * halfH * fmax(0, 1 - d * d);
            if (size <= extent[col])
                continue;
            extent[col] = size;
            center[col] = cy;
            source[col] = x;
        }
    }
}

static void drawShark(Pixel *a, int kind, double t, LifeArt art, Breach pose, SwimStyle swim,
                      int skin) {
    const int spotted = kind == 5;
    art = sharkPalette(art, spotted, skin);
    const Pixel ink = art.ink, deep = art.deep, blue = art.blue, mid = art.mid, light = art.light,
                ice = art.ice;
    double front = swim.front, side = sqrt(fmax(0, 1 - front * front));
    double face = easeB((front - .38) / .62);
    double bank = pose.roll * side + .32 * swim.slip;
    double power = swim.power * (1 - .75 * pose.weight);
    double tailBeat = sin(t) * power + pose.kick * .48;
    double lobeBeat = sin(t - .87) * power + pose.kick * .48;
    double head = 55.5 - 23.5 * side;
    double radius = (spotted ? 20 : 14) + 2 * art.youth + art.age;
    // Carry the last tail stroke through the turn. A longer delay in the
    // lobes lets the peduncle clear the snout before the tip catches up.
    double trail = swim.slip * (.62 + .38 * front);
    double cruise = side * side * (1 - pose.weight);
    SharkStroke stroke = sharkStroke(t, spotted, swim.power, cruise);
    double lag = (15 + 5 * tailBeat) * trail - 4 * tailBeat * tailBeat * side * (1 - cruise);
    double tail = head + 56 * side + lag + stroke.joint[4].x;
    double bend = 1.65 * tailBeat * (1 - cruise) + 8 * swim.curl + 7 * pose.flex;
    double reach = 20 - 8 * lobeBeat * lobeBeat;
    double span = (reach + (stroke.reach - reach) * cruise) * side + (9 + 6 * lobeBeat) * trail;
    bend += (spotted ? 1.8 : 2.6) * front * front * sin(t - .55);
    double ty = 29 + bend + stroke.joint[4].y;
    double tip = fmin(109, fmax(2, tail + span));
    double beat = lobeBeat + (stroke.sweep - lobeBeat) * cruise;
    sharkTail(a, art, spotted, tail, ty, tip - tail, beat, bank, front, stroke.lift, cruise, swim.pressure);
    Pt rearOffset = sharkOffset(&stroke, 43. / 56);
    double rear = head + 43 * side + .59 * lag + rearOffset.x;
    double rearY = 29 + .59 * bend + rearOffset.y;
    double axial = side + .40 * swim.slip;
    poly(ink, {rear - 6 * axial, rearY - 2}, {rear + 2 * axial, rearY - 9},
         {rear + 3 * axial, rearY - 5}, {rear + 7 * axial, rearY - 2});
    poly(mid, {rear - 3 * axial, rearY - 2}, {rear + axial, rearY - 7},
         {rear + 3 * axial, rearY - 2});
    poly(ink, {rear - 2 * axial, rearY + 2}, {rear + 7 * axial, rearY + 9},
         {rear + 6 * axial, rearY + 3});
    poly(light, {rear, rearY + 2}, {rear + 5 * axial, rearY + 7}, {rear + 4 * axial, rearY + 3});
    Pt pelvicOffset = sharkOffset(&stroke, 29.5 / 56);
    double pelvic = head + 29.5 * side + lag * .28 + pelvicOffset.x;
    double pelvicY = bend * .3 + pelvicOffset.y;
    poly(ink, {pelvic - 4 * axial, 33 + pelvicY}, {pelvic + 9 * axial, 43 + pelvicY},
         {pelvic + 7 * axial, 31 + pelvicY});
    poly(mid, {pelvic - 2 * axial, 33 + pelvicY}, {pelvic + 7 * axial, 41 + pelvicY},
         {pelvic + 5 * axial, 33 + pelvicY});
    double dorsal = spotted ? 23 : 14;
    Pt dorsalOffset = sharkOffset(&stroke, dorsal / 56);
    double dx = head + dorsal * side + 2 * swim.slip + dorsalOffset.x;
    double peak = dx + (spotted ? 7 : 4) * side + bank * 5;
    double dy = (spotted ? 8 : 3) + 5 * art.youth + 6 * bank * bank + dorsalOffset.y;
    double half = 1.4 + 10 * side;
    double ridge = dx + bank * 2.5;
    double leading = ridge - 1 - (spotted ? 4 : 3) * side;
    double trailing = ridge + 1 + (spotted ? 8.5 : 3.4) * side;
    double back = dy + 7 + 2 * side;
    poly(ink, {dx - half, 22}, {leading, dy + 7}, {peak - 1, dy}, {peak + 1, dy}, {trailing, back},
         {dx + half - 4 * side, 22 - 3 * side}, {dx + half, 22}, {dx, 26});
    poly(blue, {dx - half + 1 + side, 22}, {leading + 1, dy + 7}, {peak, dy + 2},
         {trailing - 1, back}, {dx + half - 1 - 4 * side, 22 - 3 * side},
         {dx + half - 1 - side, 22});
    poly(mid, {dx - half + 1 + side, 22}, {leading + 1, dy + 7}, {peak, dy + 2},
         {peak - 2 * side, dy + 7});
    if (!spotted) {
        poly(deep, {peak, dy + 4}, {trailing - 1 + side, dy + 11}, {peak - 4 * side, dy + 13});
    }
    if (art.stage >= 3) {
        poly(art.mark, {ridge - 4 * side, dy + 7}, {peak, dy + 1}, {peak, dy + 3}, {ridge, dy + 7});
    }
    poly(light, {dx - 9.4 * side, 21}, {leading + 1, dy + 7}, {peak, dy + 2},
         {ridge - 3.4 * side, dy + 8});
    if (spotted && side > .2) {
        dot(a, round(dx + 2 * side), round(dy + 8), ice);
        dot(a, round(dx - side), round(dy + 11), ice);
        dot(a, round(dx + 4 * side), round(dy + 5), ice);
    }
    mantle(a, art, kind, head, side, cos(bank), dorsalOffset.y, t);
    double fin =
        swim.fin + pose.sweep * .42 + .36 * cos(t - .3) * (1 - cruise) + stroke.fin * cruise;
    sharkPectoral(a, art, spotted, head, side, front, fin, bank, -1, radius);
    // At a frontal angle the snout covers both fin roots, so exchanging the
    // visible side doesn't suddenly bring the far fin across the chest.
    if (side < .23)
        sharkPectoral(a, art, spotted, head, side, front, fin, bank, 1, radius);

    int tops[W] = {0}, bottoms[W] = {0};
    double size[W] = {0}, center[W], source[W];
    double height = (spotted ? 13. : 12.) * (1 + .19 * art.youth + .10 * art.age);
    sharkSections(spotted, head, radius, height, side, front, lag, bend, art.youth, &stroke, size,
                  center, source);
    Pixel belly = spotted ? 0xe3e2c6 : 0xf9fcfb;
    Pixel shadow = spotted ? 0xa6baae : 0xb4c8d4;
    // The spots wrap around the head. Scale their spacing with age while
    // retaining each shark's characteristic stagger from the first day.
    int repeat = art.seed ? 5 + ((art.seed >> 16) & 1) + (art.stage >= 3) : 6;
    int stagger = art.seed ? 1 + ((art.seed >> 18) & 3) : 3;
    int phase = art.seed ? (art.seed >> 22) & 3 : 0;
    for (int col = 0; col < W; col++) {
        if (size[col] <= 0)
            continue;
        double cy = center[col], r = sqrt(size[col]);
        int top = round(cy - r), bottom = round(cy + r);
        if (bottom <= top)
            continue;
        tops[col] = top;
        bottoms[col] = bottom;
        double x = source[col];
        double relative = fabs(col - head) / radius;
        double across = fmin(1, relative) * face;
        // Spread the markings around the curve of the snout.
        double flank = x + (.72 * front + .28 * face) * (32 + col - head - x);
        int rib = round(11 * face + fabs(flank - 32 * face));
        double zigzag = 1.25 * sin(x * .55 + phase) + .75 * sin(x * 1.3);
        double lip = (spotted ? .54 : .29) - .47 * bank * side;
        int jaw = round(cy + lip * r + (spotted ? .35 : 1) * zigzag * side - 1.2 * across);
        int bevel = round(8 * across * across);
        for (int y = top; y <= bottom; y++) {
            int d = y - top, h = bottom - y;
            double f = d / (double)(bottom - top);
            int row = round((f + .11 * bank * side) * 26) + bevel;
            Pixel c = row < 4 ? mid : row < 9 ? blue : row < 14 ? deep : blue;
            if (!spotted) {
                c = row < 4 ? mid : row < 8 ? blue : row < 12 ? deep : row < 14 ? blue : mid;
                if ((rib * 13 + y * 41 + rib * y * 3) % 53 < 2 && f < .35)
                    c = light;
                if (row > 15 && rib < 65 && d > 2)
                    c = light;
                if (row == 3 && rib > 27 && rib < 46)
                    c = light;
            } else if (d > 1 && y < jaw) {
                int band = rib + (row > 8 ? 1 : 0);
                if (rib > 35) {
                    if (row == 6 || row == 10 || row == 15)
                        c = mid;
                    if (row == 7 || row == 11 || row == 16)
                        c = deep;
                    if (band % 16 == 0 && row < 18)
                        c = light;
                }
                int offset = (row / 4) % 2 ? stagger : 0;
                int spot = (rib + phase + offset) % repeat;
                if (row % 4 == 0 && spot < 2)
                    c = ice;
                if (row % 4 == 1 && spot == 0)
                    c = ice;
            }
            if (d == 1)
                c = light;
            if (d == 1 && rib > 18 && rib < 38)
                c = ice;
            if (y >= jaw)
                c = h == 1 ? mid : h < 3 + bevel / 3 ? shadow : y == jaw ? ice : belly;
            if (d == 2 && art.stage >= 4 && x < 58)
                c = art.mark;
            if (d == 0 || h == 0)
                c = ink;
            if (art.route == 5 && d > 1 && h > 1 && y >= 0 && y < H)
                a[y * W + col] = 0xca000000 | whaleMix(0, c, 79);
            else
                dot(a, col, y, c);
        }
    }
    lifeSpots(a, art, kind, side, bank * side, 1, head, tail, tops, bottoms);
    // Each slit opens slightly later than the one in front of it.
    if (side > .08)
        for (int i = 0; i < 5; i++) {
            double gx = head + (-7 + i * 2.7) * side + front * (radius - 1);
            double visible = easeB((side - .08 - i * .04) / .32);
            int slit = round(((spotted ? 4.8 : 4.2) * side + sin(t - i * .31) * .64) * visible);
            if (slit < 1)
                continue;
            int gy = round(29 - bank * 4 * side);
            for (int j = -slit; j <= slit; j++) {
                int xx = round(gx + (slit * slit - j * j) * .042 + .10 * j);
                if (xx < 1 || xx >= W || gy + j <= tops[xx] || gy + j >= bottoms[xx])
                    continue;
                dot(a, xx, gy + j, ink);
                if (side > .55 && abs(j) <= round(slit * easeB((side - .55) / .35)))
                    dot(a, xx - 1, gy + j, j < 0 ? blue : light);
            }
        }
    if (side >= .23)
        sharkPectoral(a, art, spotted, head, side, front, fin, bank, 1, radius);
    // The whale shark feeds through a broad, nearly horizontal terminal mouth.
    double width = radius * (spotted ? .81 : .66);
    int mx = round(head - hypot((spotted ? 28 : 25) * side, width * front) - .025 * front);
    int endX = round(head - (spotted ? 11 : 10) * side + width * front + .025 * front);
    int rise = round(bank * 6 * side);
    for (int x = mx; x <= endX; x++) {
        double u = (x - mx) / (double)(endX - mx);
        int y = round(32 - rise + (spotted ? .65 : 1.10) * sin(u * M_PI) - .5 * u * side);
        // The white shark hinges its jaw below the snout. A whale
        // shark keeps a broad opening almost to the corner of its mouth.
        int gap = round(swim.gape * (spotted ? 8 * (1 - u * u * u) : 7 * (1 - u * u)));
        if (gap > 0 && bottoms[x] > tops[x]) {
            int lip = y - (gap + 2) / 4;
            int chin = fmax(lip + gap + 2, bottoms[x] + (gap + 1) / 3);
            for (int j = lip; j <= chin; ++j) {
                Pixel c = j == chin ? ink : j >= chin - 2 ? shadow : belly;
                if (j <= lip + gap) {
                    c = j == lip || j == lip + gap ? ink : 0x251f32;
                    if (gap > 3 && j == lip + gap - 1) c = spotted ? 0x895463 : 0xb94d67;
                    if (!spotted && gap >= 4 && ((x - mx) % 3 == 1 || j == lip + 1)
                        && j > lip && j <= lip + 2) c = 0xfcf9e7;
                }
                dot(a, x, j, c);
            }
            continue;
        }
        dot(a, x, y, ink);
        dot(a, x, y + 1, spotted ? 0xbec7ad : 0xffffff);
        if (spotted) {
            dot(a, x, y - 1, ink);
            dot(a, x, y - 2, ice);
        }
    }
    if (!spotted && front < .90)
        dot(a, mx + 2, 29 - rise, ink);
    for (int sign = -1; sign <= 1; sign += 2) {
        // The far eye first appears at the edge of the snout.
        double reveal = sign < 0 ? easeB((front - .76) / .22) : 1;
        if (reveal < .08)
            continue;
        int ex = round(head +
                       (sign < 0 ? -radius + 3 - (1 - reveal) * 4
                                 : -(spotted ? 18 : 14) * side + (radius - 3) * front) +
                       .25 * front * sign);
        int ey = 28 - rise;
        if (art.stage < 2 && reveal > .76)
            lifeEye(a, ex, ey - 1, art);
        else {
            int width = reveal < .50 ? 0 : 1;
            int height = reveal < .26 ? 0 : 1;
            for (int j = -height; j <= height; j++)
                for (int i = -width; i <= width; i++)
                    dot(a, ex + i, ey + j, 0x09151e);
            if (sign > 0 && front < .83 && !spotted) {
                dot(a, ex + 2, ey, 0x09151e);
                dot(a, ex + 2, ey - 1, ink);
            }
            if (reveal > .36)
                dot(a, ex, ey - 1, ice);
            if (sign > 0 && !spotted && art.stage >= 3 && side > .3) {
                for (int i = 0; i < 3; i++)
                    dot(a, ex + 2 + i, ey - 3 - i, ice);
            }
        }
    }
}
