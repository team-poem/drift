#include "internal.hpp"
#include <cstdio>
#include <chrono>
namespace drift {
App::Impl::Impl(fs::path path, fs::path home, bool korean, Host &owner)
    : folder(std::move(path)), host(owner), usage(folder, std::move(home)) {
    s.ko = korean;
    readOnly = !s.load(folder);
    s.midnight();
    usage.enable(s.grow ? s.sources : 0);
    swim.makeIcon(s);
    lastCheck = 21600;
}
void App::Impl::save() {
    if (!readOnly) writeFailed = !s.save(folder);
}
void App::Impl::messageFor(std::string msg) {
    message = std::move(msg);
    msgTime = 3;
}
void App::Impl::check() {
    if (host.testMode() || request.valid()) return;
    lastCheck = 0;
    try {
        request = std::async(std::launch::async, checkReleases);
    } catch (...) {
        checked = true;
        latest = "error";
    }
}
void App::Impl::step(double dt) {
    if (!std::isfinite(dt) || dt < 0) return;
    lastPoll += dt;
    lastCheck += dt;
    msgTime -= dt;
    if (lastPoll >= 1) {
        lastPoll = std::fmod(lastPoll, 1.);
        s.midnight();
        if (s.grow && s.sources) {
            Tokens batch = usage.poll();
            if (batch.fresh != Counts{} || batch.cached != Counts{}) {
                auto start = s.distance;
                swim.notify(s.consume(batch));
                int every = dropInterval[s.drop];
                if (!hide && every && start / every != s.distance / every) swim.drop(true);
                save();
            }
        }
        if (request.valid() && request.wait_for(std::chrono::seconds(0)) == std::future_status::ready) {
            latest = request.get();
            checked = true;
        }
        if (s.automatic && lastCheck >= 21600) check();
    }
    if (timer > 0) {
        timer -= dt;
        if (timer <= 0 && s.grow && s.today.sessions < 3) {
            ++s.today.sessions;
            swim.notify(s.earn(20));
            save();
        }
    }
    if (!hide) {
        auto before = s.today.catches + s.today.plays;
        int xp = s.active().xp;
        swim.animate(s, stats, dt);
        if (xp != s.active().xp || before != s.today.catches + s.today.plays) save();
    }
}
void App::Impl::show(Page dest) {
    pending = -1;
    msgTime = 0;
    if (dest == Page::Map) selected = s.region;
    if (dest == Page::Alignment) edge = 0;
    page = dest;
}
void App::Impl::act(int id) {
    s.midnight();
    msgTime = 0;
    if (id >= Home && id <= Alignment) {
        show(Page(id - Home));
        return;
    }
    if (id >= SpeciesID && id < SpeciesID + 6) {
        s.kind = id - SpeciesID;
        swim.move = -1;
        swim.makeIcon(s);
    } else if (id >= SourceID && id < SourceID + 5 && s.grow) {
        s.sources ^= 1u << (id - SourceID);
        usage.enable(s.sources);
        if (!s.sources) swim.autoQueued = false;
    } else if (id >= FriendID && id < FriendID + 7 && s.grow) {
        s.dismissed ^= s.friends() & (1 << (id - FriendID));
    } else if (id >= RegionID && id < RegionID + 7 && s.grow) {
        selected = id - RegionID;
        return;
    } else if (id >= ShopID && id < ShopID + 10 && s.grow) {
        int item = id - ShopID;
        if (!(s.owned & (1 << item))) {
            pending = item;
            return;
        }
        s.equip(item);
        swim.makeIcon(s);
    } else
        switch (id) {
        case MemoryPage:
        case NetworkPage:
            show(Page::System);
            return;
        case Toggle:
            hide = !hide;
            close = true;
            swim.body.visible = !hide;
            swim.food.visible = false;
            swim.autoQueued = swim.queued = false;
            swim.foodTime = -1;
            return;
        case Quit:
            quit = true;
            return;
        case Feed:
        case Leap:
        case Signature:
            hide = false;
            close = true;
            if (id == Feed)
                swim.drop(false);
            else {
                swim.leap(id == Signature);
                if (swim.move == 0) {
                    swim.notify(s.play());
                    save();
                }
            }
            return;
        case Recall:
            hide = false;
            swim.setup(swim.screens, true);
            close = true;
            return;
        case Focus5:
        case Focus15:
        case Focus25:
            timer = id == Focus5 ? 300 : id == Focus15 ? 900 : 1500;
            show(Page::Home);
            return;
        case Stop:
            timer = 0;
            return;
        case Growth:
            s.grow = !s.grow;
            usage.enable(s.grow ? s.sources : 0);
            if (!s.grow) {
                swim.autoQueued = false;
                swim.showXP = 0;
            }
            swim.makeIcon(s);
            break;
        case Language:
            s.ko = !s.ko;
            break;
        case Click:
            s.click = !s.click;
            break;
        case Automatic:
            s.automatic = !s.automatic;
            if (s.automatic) check();
            break;
        case Speed:
            s.pace = (s.pace + 1) % 3;
            break;
        case Size:
            s.size = (s.size + 1) % 3;
            break;
        case React:
            s.react = !s.react;
            break;
        case Free:
            s.freeSwim = !s.freeSwim;
            break;
        case Drop:
            s.drop = (s.drop + 1) % 4;
            if (!s.drop) swim.autoQueued = false;
            break;
        case Login:
            if (!host.setStartsAtLogin(!host.startsAtLogin()))
                messageFor(t("Could not change startup settings.", "시작 설정을 변경하지 못했습니다."));
            return;
        case Light:
            s.light = !s.light;
            break;
        case Power:
            s.eco = !s.eco;
            break;
        case Check:
            check();
            return;
        case Release:
            host.openReleases();
            return;
        case AllFriends:
            if (s.friends() & ~s.dismissed)
                s.dismissed = s.friends();
            else
                s.dismissed = 0;
            break;
        case Snack:
            pending = 10;
            return;
        case Cancel:
            pending = -1;
            return;
        case Confirm:
            if (page == Page::Map && selected >= 0 && selected <= s.unlocked()) {
                s.region = selected;
                messageFor(t("You’ve arrived.", "이 지역으로 이동했어요."));
            } else if (page == Page::Shop && s.grow && pending >= 0) {
                if (pending == 10 && s.pearls() >= 4 && s.today.snacks < 3 &&
                    s.active().level() < 100) {
                    ++s.today.snacks;
                    s.spent += 4;
                    swim.notify(s.earn(15), true);
                } else if (pending < 10)
                    s.equip(pending);
                pending = -1;
            }
            break;
        case NextEdge:
        case PreviousEdge:
        case AlignMore:
        case AlignLess:
        case AlignReset: {
            int n = int(swim.links.size());
            if (n == 0 || edge >= n) return;
            if (id == PreviousEdge || id == NextEdge) {
                edge = (edge + (id == NextEdge ? 1 : n - 1)) % n;
                return;
            }
            const auto &link = swim.links[edge];
            auto &shift = s.shifts[link.key];
            int extent = std::min(10000, int((link.high - link.low) / 2));
            shift = id == AlignReset
                        ? 0
                        : std::clamp(shift + (id == AlignMore ? 10 : -10), -extent, extent);
            if (!shift) s.shifts.erase(link.key);
            break;
        }
        case Back:
            if (pending != -1) {
                pending = -1;
                return;
            }
            if (page == Page::Friends)
                show(Page::Map);
            else if (page == Page::Shop)
                show(Page::Profile);
            else if (page == Page::Alignment || page == Page::Update)
                show(Page::Settings);
            else
                show(Page::Home);
            return;
        default:
            return;
        }
    save();
}
App::App(fs::path path, fs::path home, bool ko, Host &owner) : p(new Impl(path, home, ko, owner)) {}
App::~App() {
    delete p;
}
void App::displays(const std::vector<Rect> &areas) {
    p->swim.setup(areas);
    p->edge = 0;
}
void App::metrics(Stats samples) {
    p->stats = samples;
    std::rotate(p->history.begin(), p->history.begin() + 1, p->history.end());
    p->history.back() = samples;

    p->swim.makeIcon(p->s);
}
void App::tick(double dt) {
    p->step(dt);
}
bool App::hidden() const {
    return p->hide;
}
bool App::quitting() const {
    return p->quit;
}
int App::fps() const {
    return p->hide ? 1 : p->s.eco ? 24 : 48;
}
const Surface &App::whale() const {
    return p->swim.body;
}
const Surface &App::food() const {
    return p->swim.food;
}
const Image &App::icon() const {
    return p->swim.icon;
}
std::string App::tooltip() const {
    auto &s = p->s;
    auto line = "Drift   CPU " + std::to_string(int(p->stats.cpu * 100)) + "%   " +
                p->t("Memory ", "메모리 ") + std::to_string(int(p->stats.memory * 100)) + "%";
    if (s.grow)
        line += "\nLv. " + std::to_string(s.active().level()) + "   " + compact(s.today.fresh()) +
                p->t(" tokens", " 토큰");
    if (p->timer > 0)
        line += "   " + std::to_string(int(std::ceil(p->timer / 60))) + p->t(" min", "분");
    if (!p->latest.empty() && p->latest != "error") line += "   ↑ " + p->latest;
    return line;
}
void App::feed() {
    if (p->hide) return;
    p->act(Feed);
    p->close = false;
}
void App::jump() {
    if (p->hide) return;
    p->act(Leap);
    p->close = false;
}
void App::drag(int x, int y) {
    p->swim.dragTo(x, y);
}
void App::overview() {
    p->close = false;
    p->show(Page::Home);
}
void App::back() {
    p->act(Back);
}
const Panel &App::panel(int hoverID) {
    p->paint(hoverID);
    return p->view;
}
void App::choose(int id) {
    p->act(id);
}
bool App::closeRequested() {
    bool close = p->close;
    p->close = false;
    return close;
}
bool App::korean() const {
    return p->s.ko;
}
int commandLine(const std::vector<std::string> &args, const fs::path &folder) {
    if (args.empty()) return -1;
    if (args[0] == "--show" || args[0] == "--smoke-test") return args.size() == 1 ? -1 : 64;
    if (args[0] == "--record-usage") return recordUsage({args.begin() + 1, args.end()}, folder);
    if (args[0] == "--help") {
        std::puts("Drift [--show | --self-test | --version | --record-usage provider id input output "
                  "[cached]]");
        return 0;
    }
    if (args[0] == "--version") {
        std::puts("Drift 0.3.3");
        return 0;
    }
    if (args[0] != "--self-test") return 64;
    State s;
    s.grow = true;
    s.sources = 1;
    Tokens sample;
    sample.fresh[0] = 30000;
    if (s.consume(sample) != 105 || s.region != 1 || s.friends() != 3 || !s.equip(0) ||
        s.pearls() != 27)
        return 1;
    Swim swim;
    swim.setup({{-1024, 200, 1024, 768}, {0, 0, 1280, 900}});
    if (swim.links.size() != 1) return 1;
    for (int kind = 0; kind < 6; kind++) {
        s.kind = kind;
        swim.animate(s, {}, 1. / 48);
        if (std::count(swim.body.hits.begin(), swim.body.hits.end(), 1) < 75) return 1;
    }
    std::puts("Drift 0.3.3: six swimmers, click masks, growth, shop and two displays passed.");
    return 0;
}
} // namespace drift
