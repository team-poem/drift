#include "internal.hpp"

namespace drift {
namespace {
double distance(Point a, Point b) {
    return std::hypot(a.x - b.x, a.y - b.y);
}
Point inset(Point p, Rect r, double mx, double my) {
    mx = std::min(mx, .42 * r.w);
    my = std::min(my, .42 * r.h);
    return {std::clamp(p.x, r.x + mx, r.x + r.w - mx), std::clamp(p.y, r.y + my, r.y + r.h - my)};
}
int nearest(const std::vector<Rect> &screens, Point p) {
    double best = 1e30;
    int found = 0;
    for (int i = 0; i < int(screens.size()); i++) {
        if (screens[i].contains(int(std::floor(p.x)), int(std::floor(p.y)))) return i;
        double d = distance(p, inset(p, screens[i], 0, 0));
        if (d < best) {
            best = d;
            found = i;
        }
    }
    return found;
}
void paintPrey(Surface &food, int region, double t, bool ring, bool automatic) {
    meal(food.image, region);
    if (!ring && !automatic) return;
    Image image;
    image.clear(52, 52);
    blit(image, food.image.pixels.data(), 36, 36, 26, 26);
    for (int i = 0; i < 72; i++) {
        double a = i * pi / 36 + t, r = 21 + 1.2 * std::sin(t * 4);
        if (!ring && i % 12) continue;
        Color tint = ring ? 0x57e5d9 : 0xffcb68;
        int x = int(25 + std::cos(a) * r), y = int(25 + std::sin(a) * r);
        block(image, x - 1, y - 1, 4, 4, ring ? 0x18526b : 0x764022);
        block(image, x, y, 2, 2, i % 12 ? tint : 0xffffff);
    }
    food.image = std::move(image);
}
} // namespace

void Swim::pointer(Point p, bool down) {
    if (down || (hasCursor && distance(cursor, p) > .1)) movedAt = age;
    hasCursor = true;
    cursor = p;
    pressed = down;
}

void Swim::spout() {
    breath = 0;
}

void Swim::cancelPlay() {
    ambient.automaticSignature = 0;
    if ((game || foodTime >= 0) && !crossing) goal = pos;
    game = trick = 0;
    remaining = result = love = hover = look = 0;
    move = foodTime = -1;
    food.visible = queued = false;
    gesture = {};
}

bool Swim::leap(bool high) {
    if (move >= 0 || trick || alignEdge >= 0) return false;
    cancelPlay();
    sleeping = keyTime = hold = move = 0;
    big = high;
    spin = 1;
    return true;
}

bool Swim::perform(State &s, int number) {
    if (!s.grow || number < 1 || number > 8 || s.active().level() < moveLevels[number - 1] ||
        move >= 0 || trick || alignEdge >= 0)
        return false;
    if (screens.empty()) setup({});
    cancelPlay();
    if (number == 5 || number == 8) {
        leap(true);
        spin = -1;
    }
    sleeping = keyTime = hold = trickTime = 0;
    trick = number;
    orbit = pos;
    notify(s.play());
    dirty = true;
    return true;
}

bool Swim::startGame(State &s, int id) {
    if ((id != 3 && id != 6 && id != 7) || alignEdge >= 0) return false;
    if (screens.empty()) setup({});
    bool stop = game == id;
    cancelPlay();
    if (stop) return false;
    sleeping = hold = keyTime = 0;
    score = 0;
    game = id;
    pursuit = {velocity * (yaw > .5 ? 1 : -1), -velocity * std::sin(pitch)};
    remaining = id == 7 ? 30 : 20;
    gate = {};
    if (id == 6 || id == 7) spawnPrey(pos);
    notify(s.play());
    dirty = true;
    return true;
}

void Swim::drop(bool automatic) {
    if (automatic) {
        autoQueued = true;
        autoExpiry = age + 150;
        queuedSource = 0;
        automaticAt.reset();
    } else {
        if (game || foodTime >= 0) cancelPlay();
        queued = true;
        manualAt.reset();
        sleeping = keyTime = 0;
    }
}
void Swim::dropAt(bool automatic, Point at) {
    drop(automatic);
    (automatic ? automaticAt : manualAt) = at;
}

double Swim::gestures(State &s, double dt) {
    Point p = local(cursor, s);
    bool ready = hasCursor && s.click && !pressed && !game && !trick && move < 0 && foodTime < 0 &&
                 hold <= 0 && sleeping <= 0;
    // A detour itself sweeps an arc around a stationary pointer. Only a
    // moving pointer can start a gesture while the swimmer passes it.
    if (ready && (!ocean.detour || age - movedAt < .15 || gesture.hover > 0)) {
        // pos is the route, not the center of the painted whale. Sampling
        // the route turns a successful detour into a hover over empty water.
        Point at = pos;
        if (body.visible && !straight && body.image.w) {
            at.x = body.x + body.image.w / 2;
            at.y = body.y + body.image.h / 2;
        }
        int action = touch::sample(gesture, (p.x - at.x) / scale, (p.y - at.y) / scale, age, dt);
        if (gesture.hover >= .98) hover = .45;
        if (action == touch::Pat) {
            love = 1.35;
            hover = .7;
            notify(s.play());
            dirty = true;
        } else if (action == touch::Spin) {
            double direction = gesture.spinDirection;
            if (leap(true)) {
                spin = direction;
                notify(s.play());
                dirty = true;
            }
        }
    } else {
        gesture = {};
        hover = 0;
    }
    look += ((hover > 0 || love > 0 ? 1. : 0.) - look) * std::min(1., dt * 8);
    return hover > 0 ? 0 : gesture.hover > 0 ? .02 : std::abs(gesture.angleSum) > 1 ? .15 : 1;
}

void Swim::spawnPrey(Point p) {
    preyScreen = screen;
    if (game == 7 && gate.cleared && gate.cleared % 4 == 0) {
        int n = 0;
        for (const auto &l : links)
            if ((screen == l.from || screen == l.to) && random() % ++n == 0)
                preyScreen = screen == l.from ? l.to : l.from;
    }
    Rect r = screens[preyScreen];
    double radius = std::min(255., .31 * std::min(r.w, r.h));
    double phase = 2 * pi * std::generate_canonical<double, 24>(random);
    double best = -1;
    for (int i = 0; i < 9 && best < .83 * radius; i++) {
        double a = phase + 2 * pi * i / 9;
        Point q = inset({p.x + radius * std::cos(a), p.y + radius * std::sin(a)}, r,
                        120 * std::max(1., scale), 70 * std::max(1., scale));
        if (distance(p, q) > best) {
            best = distance(p, q);
            landing = q;
        }
    }
    foodX = landing.x;
    foodY = landing.y;
    preyAge = 0;
}

void Swim::playStep(State &s, double dt) {
    if (game && (remaining -= dt) <= 1e-8) {
        resultRing = game == 7;
        resultHunt = game == 6;
        int &last = resultRing ? s.lastSlalom : resultHunt ? s.lastHunt : s.lastHearts;
        int &best = resultRing ? s.bestSlalom : resultHunt ? s.bestHunt : s.bestHearts;
        last = score;
        best = std::max(best, score);
        dirty = true;
        cancelPlay();
        result = 5;
    }
    // Only a focus timer suspends a falling meal. Keep its original deadline
    // and prefer a newer request if tokens arrived during the chase.
    bool enabled = s.grow && s.drop && !reduced;
    if (!enabled) autoQueued = false;
    if (foodTime >= 0 && bonus && (focused || !enabled)) {
        if (enabled && !autoQueued && age < activeExpiry && (!activeSource || (s.sources & activeSource))) {
            queuedSource = activeSource;
            autoQueued = true;
            autoExpiry = activeExpiry;
            automaticAt = activeAt;
        }
        cancelPlay();
    }
    bool quiet = idle && !typing && !focused && !pressed && !reduced && age - movedAt > 1.5 &&
                 !gesture.hover && hover <= 0 && look < .05 && result <= 0 && sleeping <= 0;
    bool free = !game && move < 0 && !trick && foodTime < 0 && hold <= 0;
    if (free && (queued || (autoQueued && quiet && !ambient.active && party.idle < 300 && rest <= 0))) {
        bonus = !queued;
        queued = false;
        if (bonus) {
            autoQueued = false;
            activeExpiry = autoExpiry;
            activeSource = queuedSource;
            rest = 45;
        } else {
            notify(s.play());
            dirty = true;
        }
        activeAt = bonus ? automaticAt : manualAt;
        preyScreen = activeAt ? nearest(screens, *activeAt) : screen;
        if (preyScreen != screen && hop(preyScreen) == -1) {
            preyScreen = screen;
            activeAt.reset();
        }
        Rect r = screens[preyScreen];
        double mid = r.x + r.w * .5;
        origin = inset(activeAt.value_or(Point{mid, double(r.y)}), r, 20, 11);
        auto roll = [&]() { return std::generate_canonical<double, 24>(random); };
        double shift = (origin.x > mid ? -1 : 1) * std::min(300., .28 * r.w) * (.42 + .58 * roll());
        double size = std::max(1., scale);
        landing = inset({origin.x + shift, r.y + (.47 + .28 * roll()) * r.h}, r, 120 * size, 70 * size);
        pursuit = {velocity * (yaw > .5 ? 1 : -1), -velocity * std::sin(pitch)};
        mealRun = {};
        foodTime = 0;
        dt = std::min(dt, .1); // queued during the preceding frame, starts now
        Rect here = screens[screen];
        double travel = screen == preyScreen ? distance(pos, landing) : std::hypot(here.w, here.h);
        chaseLimit = std::max(14., travel / 260 + 6);
    } else if (free && quiet && s.ambientPlay && age >= nextMove && !s.evolved &&
               !straight && !course.mode && !reaction.depth && !ocean.breathing && fade > .95 && (yaw == 0 || yaw == 1) && ambientDue(&ambient, party.idle)) {
        auto area = screens[screen];
        double side = pos.y > area.y + area.h * .5 ? 1 : -1;
        if (s.kind == 3) {
            for (const auto &f : followers) {
                if (!f.visible) continue;
                side = f.offset.y < 0 ? 1 : -1;
                break;
            }
        }
        if (ambientBegin(&ambient, s.kind, side, party.mask)) ambient.automaticSignature = leap(true);
        nextMove = age + 78 + random() % 33;
    }
    if (foodTime >= 0) {
        if ((foodTime += dt) >= chaseLimit) {
            cancelPlay();
            return;
        }
        double u = unit(foodTime / 1.65);
        foodX = mix(origin.x, landing.x, ease(u)) + 22 * std::sin(pi * u) * std::sin(2 * pi * u);
        foodY = mix(origin.y, landing.y, ease(u));
        preyAge = std::max(0., foodTime - 1.65);
    } else if (game == 7) {
        food.image.clear(80, 80);
        bubbleArt(food.image.pixels.data(), reduced ? 0 : int(age * 10) % 8, gate.inside || gate.combo);
        food.x = int(std::round(foodX)) - 40;
        food.y = int(std::round(foodY)) - 40;
        food.visible = true;
        return;
    } else if (game == 6) {
        preyAge += dt;
        foodX = landing.x;
        foodY = landing.y;
    } else
        return;
    double bob = game == 6 ? 1 : ease(preyAge / .32);
    foodX += 14 * bob * std::sin(preyAge * 1.6);
    foodY += 6 * bob * std::sin(preyAge * 3);
    paintPrey(food, s.grow ? s.region : 0, age, game == 6, foodTime >= 0 && bonus);
    food.visible = true;
    food.x = int(std::round(foodX)) - food.image.w / 2;
    food.y = int(std::round(foodY)) - food.image.h / 2;
}

void Swim::contact(State &s, Point head) {
    if (game == 7) {
        if (crossing || screen != preyScreen) {
            gate.armed = gate.inside = 0;
            return;
        }
        int points = bubblePass(&gate, head.x - foodX, head.y - foodY);
        if (points) {
            score += points;
            spawnPrey(head);
        }
        return;
    }
    if (crossing) return;
    if (game == 3 && hasCursor && love <= 0 && distance(head, cursor) < 32 * scale &&
        (!score || distance(lastHeart, cursor) >= 80)) {
        lastHeart = cursor;
        bubbleUntil = age + .55;
        score++;
        love = .72;
    }
    if ((game != 6 && foodTime < 0) || screen != preyScreen ||
        crossing ||
        distance(head, {foodX, foodY}) >= (foodTime >= 0 ? 6 : 10))
        return;
    if (game == 6 && preyAge > .24) {
        bubbleUntil = age + .55;
        score++;
        love = .6;
        if (score == 5 && s.grow) {
            notify(s.completeHunt(score));
            dirty = true;
        }
        spawnPrey(head);
        food.x = int(std::round(foodX)) - food.image.w / 2;
        food.y = int(std::round(foodY)) - food.image.h / 2;
    } else if (foodTime > .24) {
        if (bonus) {
            notify(s.catchFood(), true);
            dirty = true;
        }
        cancelPlay();
        bubbleUntil = age + .55;
        hold = .43;
    }
}

// Return the first edge on a shortest path. A disconnected monitor must
// never make the swimmer leave the visible desktop.
int Swim::hop(int destination) const {
    if (screen == destination) return -1;
    std::vector<int> path(screens.size(), -1), queue{screen};
    for (size_t i = 0; i < queue.size(); i++) {
        int at = queue[i];
        for (int n = 0; n < int(links.size()); n++) {
            const auto &l = links[n];
            int to = l.from == at ? l.to : l.to == at ? l.from : -1;
            if (to < 0 || to == screen || path[to] >= 0) continue;
            path[to] = at == screen ? n : path[at];
            if (to == destination) return path[to];
            queue.push_back(to);
        }
    }
    return -1;
}

Point Swim::steer(const State &s, Point target, int destination) {
    if (destination < 0) destination = nearest(screens, target);
    // Don't reverse or pick a new pair until the tail has cleared the seam.
    if (crossing && !straight && next != destination && hop(destination) != crossEdge) {
        crossing = false;
        next = crossEdge = -1;
    }
    if (crossing) advanceRoute(s);
    if (!crossing && screen != destination) {
        int edge = hop(destination);
        if (edge >= 0) approach(edge, s);
    }
    if (crossing) return goal;
    return inset(target, screens[screen], 20 * scale, 30 * scale);
}
} // namespace drift
