#include "drift_version.h"
#include "internal.hpp"
#include "update_internal.hpp"
#include <cstdio>
#include <chrono>
namespace drift {
static fs::path statusExecutable(const Host &host) {
    if (host.testMode()) return {};
    try {
        return update::executable();
    } catch (const fs::filesystem_error &) {
        return {};
    }
}
App::Impl::Impl(fs::path path, fs::path home, bool korean, Host &owner)
    : folder(std::move(path)), host(owner), usage(folder, std::move(home), statusExecutable(owner)) {
    s.ko = korean;
    readOnly = !s.load(folder);
    checkDay();
    usage.enable(s.monitoring() ? s.sources : 0);
    swim.makeIcon(s);
    lastCheck = 3600;
}
void App::Impl::pollLimits(bool force, int bit) {
    if (host.testMode()) return;
    int pending = sync.pending;
    if (!s.monitoring()) sync.pending = 0;
    sync.poll(folder, s.monitoring() ? (s.syncMask | sync.pending) : 0, force, bit);
    int connected = pending & ~sync.pending & ~sync.failed;
    if (s.monitoring() && connected) {
        s.syncMask |= connected;
        save();
    }
}
void App::Impl::checkDay() {
    int previous = s.today.date;
    s.midnight();
    if (s.today.date != previous) {
        swim.autoQueued = false;
        swim.showXP = 0;
    }
}
void App::Impl::save() {
    if (!readOnly) writeFailed = !s.save(folder);
}
void App::Impl::messageFor(std::string msg) {
    message = std::move(msg);
    msgTime = 3;
}
void App::Impl::refreshUpdateBadge() {
    bool visible = !latest.empty() && latest != "error" && !staging.valid();
    if (visible == swim.updateBadge) return;
    swim.updateBadge = visible;
    swim.makeIcon(s);
}
void App::Impl::check() {
    if (host.testMode() || request.valid() || staging.valid()) return;
    lastCheck = 0;
    try {
        request = std::async(std::launch::async, checkReleases);
    } catch (...) {
        checked = true;
        latest = "error";
        refreshUpdateBadge();
    }
}
void App::Impl::step(double dt) {
    if (!std::isfinite(dt) || dt < 0) return;
    if (staging.valid() && staging.wait_for(std::chrono::seconds(0)) == std::future_status::ready) {
        try {
            quit = staging.get();
        } catch (...) {
            quit = false;
        }
        installError = !quit;
        refreshUpdateBadge();
        if (quit) {
            save();
            return;
        }
        messageFor(
            t("Install failed. Your current copy is intact.", "설치하지 못해 기존 버전을 유지합니다."));
    }
    lastPoll += dt;
    finished = std::max(0., finished - dt);
    lastCheck += dt;
    msgTime -= dt;
    if (lastPoll >= 1) {
        if (sync.wake.ready(std::time(nullptr), suspended) && s.monitoring()) {
            usage.refreshLimits();
            sync.afterWake();
        }
        pollLimits();
        auto remainder = std::fmod(lastPoll, 1.);
        pulse.advance(lastPoll - remainder);
        lastPoll = remainder;
        checkDay();
        if (!s.grow && s.monitorPaused && s.sources) {
            auto batch = usage.poll();
            if (batch.fresh != Counts{} || batch.cached != Counts{}) {
                pulse.push(batch, 0);
            }
        }
        if (s.grow && s.sources) {
            Tokens batch = usage.poll();
            if (batch.fresh != Counts{} || batch.cached != Counts{}) {
                auto start = s.today.fresh();
                auto gained = s.consume(batch);
                pulse.push(batch, gained);
                swim.notify(gained);
                unsigned source = mealSource(start, batch.fresh, dropInterval[s.drop], s.sources);
                if (source && !hide && !suspended && !swim.reduced && swim.alignEdge < 0) {
                    if (anchor)
                        swim.dropAt(true, *anchor);
                    else
                        swim.drop(true);
                    swim.queuedSource = source;
                }
                save();
            }
        }
        if (request.valid() && request.wait_for(std::chrono::seconds(0)) == std::future_status::ready) {
            try {
                offer = request.get();
            } catch (...) {
                offer = {"error", {}};
            }
            latest = offer.version;
            refreshUpdateBadge();
            installError = false;
            checked = true;
        }
        checkIfDue(CheckReason::Hourly);
    }
    if (timer > 0) {
        timer -= dt;
        if (timer <= 0) {
            finished = 12;
            swim.notify(s.focus());
            if (!hide && !swim.reduced && s.kind < 4) swim.spout();
            save();
        }
    }
    swim.focused = timer > 0;
    if (!suspended && (!hide || swim.alignEdge >= 0)) {
        auto before = s.today.catches + s.today.plays;
        int xp = s.active().xp;
        swim.animate(s, stats, dt);
        if (swim.dirty || xp != s.active().xp || before != s.today.catches + s.today.plays) {
            swim.dirty = false;
            save();
        }
    }
}
void App::Impl::show(Page dest) {
    pending = -1;
    msgTime = 0;
    if (dest == Page::Map) selected = s.region;
    if (dest == Page::Tokens && !s.grow && !range) range = 2;
    syncMenu = false;
    limitPage = pinPage = 0;
    pinPicker = false;
    if (dest == Page::Shop && page != Page::Shop && page != Page::Tokens) fromShop = page;
    if (dest == Page::Friends && page != Page::Friends) fromFriends = page;
    if (dest == Page::Tokens && page != Page::TokenChart && page != Page::Sources)
        showLimits = s.counter == 5 && ((!ranked(limits()).empty()) ||
                                        (s.monitoring() && ((s.sources & 3) || s.syncMask)));
    if (dest == Page::Sources && page != Page::Bridge && page != Page::Sources) fromSources = page;
    if (dest == Page::HowTo && page != Page::HowTo) fromHelp = page;
    if (dest == Page::Tokens && page != Page::TokenChart && page != Page::Sources) fromTokens = page;
    if (page == Page::Alignment) swim.align();

    if (dest == Page::Alignment) {
        swim.autoQueued = false;
        edge = 0;
        swim.alignShifts = s.shifts;
        swim.alignScales = s.scales;
        if (!swim.links.empty()) swim.align(edge);
    }
    marketPage = marketID = -1;
    reefGame = {};
    page = dest;
}
void App::Impl::act(int id) {
    checkDay();
    msgTime = 0;
    if (id == SyncNow && (page == Page::Sources || page == Page::Tokens) && s.monitoring()) {
        usage.refreshLimits();
        pollLimits(true);
        messageFor(t("Checking limits…", "한도 확인 중…"));
        return;
    }
    if (page == Page::Sources) {
        if (id == MonitorPaused) {
            s.monitorPaused = !s.monitorPaused;
            usage.enable(s.monitoring() ? s.sources : 0);
            pollLimits();
            save();
            return;
        }
        if (id == SyncMenu || (syncMenu && id == Back)) {
            syncMenu = !syncMenu;
            return;
        }
        if (syncMenu) {
            if (id == SharedIcon)
                s.sharedIcon = !s.sharedIcon;
            else if (s.monitoring() && id >= SyncID && id < SyncID + SyncCount) {
                int bit = 1 << (id - SyncID);
                if (webSource(id - SyncID) && !(s.syncMask & bit))
                    sync.pending ^= bit;
                else
                    s.syncMask ^= bit;
                pollLimits(false, bit);
            }
            save();
            return;
        }
    }
    if (page == Page::Tokens && (id == LimitNext || id == LimitPrev)) {
        limitPage += id == LimitNext ? 1 : -1;
        return;
    }
    if (page == Page::Bar) {
        if (pinPicker && (id == PinNext || id == PinPrev)) {
            pinPage = (pinPage + (id == PinNext ? 1 : 4)) % 5;
            return;
        }
        if (id == PinMenu) {
            pinPicker = true;
            return;
        }
        if (pinPicker && id == Back) {
            syncMenu = false;
            limitPage = pinPage = 0;
            pinPicker = false;
            return;
        }
        if (pinPicker && (id == AutoPins || (id >= PinID && id < PinID + brandCount))) {
            int i = id - PinID;
            auto pin = std::find(s.pins.begin(), s.pins.end(), i);
            if (id == AutoPins)
                s.pins.clear();
            else if (pin != s.pins.end())
                s.pins.erase(pin);
            else if (s.pins.size() < 2)
                s.pins.push_back(i);
            s.counter = 5;
            save();
            return;
        }
    }
    if (page == Page::Tokens && id == LimitTab) {
        showLimits = true;
        return;
    }
    if (page == Page::MoreGames) {
        if (id == Back && reefGame.mode) {
            reefGame = {};
            return;
        }
        if (id == ReefDive || id == ReefPairs || (id == ReefReplay && reefGame.ended)) {
            int mode = id == ReefReplay ? reefGame.mode : id == ReefDive ? 1 : 2;
            const std::array<int64_t, SeaFields> empty{};
            reefGame = reefBegin(mode, swim.random(), s.grow ? s.harbor.data() : empty.data());
            return;
        }
        if (id == ReefGear && s.grow) {
            show(Page::Shop);
            marketPage = 8;
            return;
        }
        if (id >= ReefTile && id < ReefTile + 12) {
            if (reefTurn(&reefGame, id - ReefTile) && s.grow &&
                reefFinish(&reefGame, s.harbor.data(), s.today.date)) {
                swim.notify(s.play());
                save();
            }
            return;
        }
    }
    if (page == Page::Shop && s.grow) {
        if (id == MarketQuest) {
            if (marketPage == 0 || marketPage == 7) return;
            id = s.marketReady() ? Shelf + 7 : Shelf;
        }
        if (id == MarketStyle) id = Shelf + 1;
        if (id == MarketFood) id = Shelf + 5;
        if (id == Basics || id == ColorList || id == HatList || (id >= Shelf && id <= Shelf + 8)) {
            marketPage = id < Basics ? id - Shelf : -1;
            colors = id == ColorList;
            marketID = pending = -1;
            return;
        }
        if (marketPage >= 0) {
            if (id >= MarketRow && id < MarketRow + 4) {
                marketDay = s.today.date;
                marketID = seaItem(marketDay, marketPage, id - MarketRow);
                return;
            }
            if ((id == MarketBuy || id == MarketShine) && marketID >= 0) {
                if (marketDay != s.today.date) {
                    marketID = -1;
                    return;
                }
                int before = s.active().xp;
                if (s.order(marketID, id == MarketShine)) {
                    if (s.active().xp > before) swim.notify(s.active().xp - before, true);
                    swim.makeIcon(s);
                    if (marketID == 24 && !s.harbor[SeaReturn]) marketID = 27;
                    save();
                }
                return;
            }
        }
    }
#include "growth_actions.inc"
    if (id >= Swimming && id <= MoreGames) {
        show(Page(int(Page::Swimming) + id - Swimming));
        return;
    }
    if (id >= MoveID && id < MoveID + 8) {
        int n = id - MoveID + 1;
        if (s.grow && s.active().level() >= moveLevels[n - 1] && swim.perform(s, n)) {
            hide = false;
            close = true;
            save();
            if (n == 7 && s.kind < 4) host.song();
        }
        return;
    }
    if (id >= RangeID && id < RangeID + 3) {
        showLimits = false;
        range = id - RangeID;
        return;
    }
    if (id >= DetailID && id < DetailID + 3) {
        detail = id - DetailID;
        show(Page::Breakdown);
        return;
    }
    if (id >= Home && id <= Alignment) {
        if (id == Update && page == Page::Quick) check();
        if (id == System) detail = 0;
        show(Page(id - Home));
        return;
    }
    if (id >= SpeciesID && id < SpeciesID + 6) {
        swim.cancelPlay();
        s.setSpecies(id - SpeciesID);
        swim.move = -1;
        swim.makeIcon(s);
    } else if (id >= SourceID && id < SourceID + 7 && s.monitoring()) {
        s.sources ^= 1u << (id - SourceID);
        usage.enable(s.sources);
        if (!(s.sources & swim.queuedSource)) swim.autoQueued = false;
    } else if (id >= FriendID && id < FriendID + 7 && s.grow) {
        s.dismissed ^= s.friends() & (1 << (id - FriendID));
    } else if (id >= RegionID && id < RegionID + SeaStops && s.grow) {
        selected = id - RegionID;
        return;
    } else if (id >= ShopID && id < ShopID + 10 && s.grow) {
        pending = id - ShopID;
        return;
    } else
        switch (id) {
        case Install:
            if (offer.digest.empty() || request.valid() || staging.valid() || host.testMode()) return;
            installError = false;
            show(Page::Update);
            try {
                staging = std::async(std::launch::async, stageUpdate, offer);
                refreshUpdateBadge();
            } catch (...) {
                installError = true;
            }
            return;
        case Later:
            close = true;
            return;
        case OpenLicense:
            if (!host.license()) messageFor(t("License unavailable", "라이선스를 열 수 없습니다."));
            return;
        case MapPrevious:
        case MapNext:
            selected = id == MapNext ? SeaCoast : 0;
            if ((s.region >= SeaCoast) == (id == MapNext)) selected = s.region;
            return;
        case Monitor:
            if (host.monitor())
                close = true;
            else
                messageFor(t("No system monitor found.", "시스템 모니터를 찾지 못했습니다."));
            return;
        case BarReading:
            s.reading = s.reading == 6 ? 2 : s.reading == 5 ? 0 : s.reading == 1 ? 6 : s.reading + 1;
            break;
        case BarCounter:
            s.counter = (s.counter + 1) % 6;
            break;
        case BarLevel:
            s.barLevel = !s.barLevel;
            break;
        case BarCorner:
            s.corner = (s.corner + 1) % 5;
            break;
        case ShowXP:
            s.showXP = !s.showXP;
            break;
        case AnimateIcon:
            s.animateIcon = !s.animateIcon;
            swim.makeIcon(s);
            break;
        case IdleMove:
            s.ambientPlay = !s.ambientPlay;
            swim.nextMove = swim.age + 60;
            break;
        case Typing:
            s.typing = (s.typing + 1) % 3;
            break;
        case Interval:
            if (!s.freeSwim) s.afterCross = (s.afterCross + 1) % 5;
            break;
        case Opacity:
            s.opacity = (s.opacity + 1) % 4;
            break;
        case Nearby:
            s.nearby = (s.nearby + 1) % 3;
            break;
        case Slalom:
        case FishHunt:
        case Hearts:
            if (swim.startGame(s, id == Slalom ? 7 : id == FishHunt ? 6 : 3)) {
                hide = false;
                close = true;
            }
            return;
        case EndGame:
            swim.cancelPlay();
            return;
        case MemoryPage:
        case NetworkPage:
            detail = id == NetworkPage ? 2 : 1;
            show(Page::Breakdown);
            return;
        case Toggle:
            hide = !hide;
            if (hide) swim.cancelPlay();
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
            else if (swim.leap(id == Signature)) {
                swim.notify(s.play());
                save();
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
        case Focus50:
            timer = id == Focus5 ? 300 : id == Focus15 ? 900 : id == Focus25 ? 1500 : 3000;
            finished = 0;
            show(Page::Home);
            return;
        case Stop:
            timer = 0;
            return;
        case Growth:
            swim.cancelPlay();
            // Reset the readers at the boundary so pending pre-growth events can never award XP.
            if (!s.grow && s.monitorPaused) usage.enable(0);
            s.grow = !s.grow;
            if (s.grow) s.begin();
            if (!s.grow || page == Page::Evolution || page == Page::Home) show(Page::Profile);
            usage.enable(s.monitoring() ? s.sources : 0);
            pollLimits();
            if (!s.grow) {
                swim.autoQueued = false;
                swim.showXP = swim.spark = 0;
                s.levelUp = s.evolved = false;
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
            s.size = (s.size + 1) % 4;
            break;
        case React:
            s.react = !s.react;
            break;
        case Free:
            if (s.freeSwim) {
                s.lane = 0;
                s.freeSwim = false;
            } else if (s.lane < 2)
                ++s.lane;
            else
                s.freeSwim = true;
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
            s.dismissed = (s.friends() & s.dismissed) ? (127 & ~s.friends()) : 127;
            break;
        case Snack:
            if (page != Page::Shop || !s.grow || s.pearls() < SeaSnack || s.today.snacks >= 3 ||
                s.active().level() >= 100)
                return;
            ++s.today.snacks;
            s.spent += SeaSnack;
            swim.notify(s.earn(SeaSnackXP), true);
            swim.makeIcon(s);
            break;
        case Cancel:
            pending = -1;
            return;
        case Confirm:
            if (page == Page::Map && selected >= 0 && selected <= s.unlocked()) {
                s.region = selected;
                messageFor(t("You’ve arrived.", "이 지역으로 이동했어요."));
            } else if (page == Page::Shop && s.grow && pending >= 0) {
                if (pending < 10) s.equip(pending);
                swim.makeIcon(s);
                pending = -1;
            }
            break;
        case SaveAlign:
            if (page != Page::Alignment || swim.links.empty()) return;
            s.shifts = swim.alignShifts;
            s.scales = swim.alignScales;
            show(Page::Settings);
            break;
        case NextEdge:
        case PreviousEdge:
        case AlignTop:
        case AlignCenter:
        case AlignBottom:
        case AlignUpFine:
        case AlignDownFine:
        case AlignMore:
        case AlignLess:
        case ScaleLess:
        case ScaleMore:
        case Preview:
        case AlignReset: {
            int n = int(swim.links.size());
            if (page != Page::Alignment || n == 0 || edge >= n) return;
            if (id == PreviousEdge || id == NextEdge) {
                edge = (edge + (id == NextEdge ? 1 : n - 1)) % n;
                swim.align(edge);
                return;
            }
            if (id == Preview) {
                swim.align(edge, !swim.preview);
                return;
            }
            const auto &link = swim.links[edge];
            auto &offsets = swim.alignShifts;
            auto &scales = swim.alignScales;
            if (id == AlignReset) {
                offsets.erase(link.key);
                scales.erase(link.key);
            } else if (id == ScaleLess || id == ScaleMore) {
                int scale = scales.count(link.key) ? scales.at(link.key) : 100;
                scale = std::clamp(scale + (id == ScaleMore ? 5 : -5), 50, 170);
                if (scale == 100)
                    scales.erase(link.key);
                else
                    scales[link.key] = scale;
            } else {
                auto &shift = offsets[link.key];
                if (id >= AlignTop && id <= AlignBottom) {
                    auto a = swim.screens[link.from], b = swim.screens[link.to];
                    double t = .5 * (id - AlignTop);
                    shift = int(std::round(b.y - a.y + t * (b.h - a.h)));
                } else
                    shift += id == AlignUpFine     ? -1
                             : id == AlignDownFine ? 1
                             : id == AlignMore     ? 10
                                                   : -10;
                shift = link.clampOffset(shift);
                if (!shift) offsets.erase(link.key);
            }
            swim.align(edge);
            return;
        }
        case Back:
            if (pending != -1 && page != Page::Shop) {
                pending = -1;
                return;
            }
            if (page == Page::Swimming || page == Page::Bar || page == Page::About)
                show(Page::Settings);
            else if (page == Page::Advanced)
                show(Page::Swimming);
            else if (page == Page::Moves || page == Page::MoreGames)
                show(Page::Play);
            else if (page == Page::HowTo)
                show(fromHelp);
            else if (page == Page::Tokens)
                show(fromTokens);
            else if (page == Page::Sources)
                show(fromSources);
            else if (page == Page::TokenChart)
                show(Page::Tokens);
            else if (page == Page::Bridge)
                show(Page::Sources);
            else if (page == Page::Breakdown)
                show(Page::System);
            else if (page == Page::Friends)
                show(fromFriends);
            else if (page == Page::Shop)
                show(fromShop);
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
    if (p->page == Page::Alignment) p->show(Page::Alignment);
}
void App::metrics(Stats samples) {
    p->stats = samples;
    if (samples.networkReset) {
        p->networkSamples = 0;
        for (auto &item : p->history)
            item.up = item.down = 0;
    } else
        p->networkSamples = std::min(60, p->networkSamples + 1);
    p->samples = std::min(60, p->samples + 1);
    std::rotate(p->history.begin(), p->history.begin() + 1, p->history.end());
    p->history.back() = samples;
}
void App::tick(double dt) {
    p->step(dt);
}
void App::input(Activity activity) {
    auto &swim = p->swim;
    swim.idle = activity.idle;
    swim.inputAge = activity.inputAge;
    if ((activity.suspended || hidden()) && (swim.party.idle || swim.party.mask || swim.ambient.active)) {
        ambientStop(&swim.ambient);
        swim.socialSwim = {};
        swim.ocean = {};
        swim.party = {};
        swim.followers = {};
    }
    swim.charging = activity.charging;
    swim.reduced = activity.reduced;
    swim.typing = activity.typing;
    p->suspended = activity.suspended;
    if (activity.suspended || activity.reduced) swim.autoQueued = false;
    if (!hidden() && !suspended())
        swim.pointer({double(activity.x), double(activity.y)}, activity.down);
    if (suspended()) swim.body.visible = swim.food.visible = false;
}
bool App::suspended() const {
    return p->suspended;
}
bool App::refreshIcon(double time) {
    if (!p->s.animateIcon || p->swim.reduced || hidden() || suspended() ||
        time - p->lastIcon < (p->s.eco ? .45 : .20))
        return false;
    p->lastIcon = time;
    p->swim.makeIcon(p->s);
    return true;
}
void App::quickMenu() {
    p->show(Page::Quick);
}
void App::dismiss() {
    if (p->page == Page::Alignment) p->show(Page::Home);
}
bool App::hidden() const {
    return p->hide && p->swim.alignEdge < 0;
}
bool App::quitting() const {
    return p->quit;
}
int App::fps() const {
    if (hidden() || suspended()) return 1;
    if (p->swim.resting()) return p->s.eco ? 10 : 15;
    return p->s.eco ? 24 : 60;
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
    if (s.monitoring()) {
        auto limits = s.counter == 5 ? p->summary(p->limits()) : "";
        line +=
            (s.grow && s.barLevel ? "\nLv. " + std::to_string(s.active().level()) + "   " : "\n") +
            (limits.empty() ? compactTokens(total(p->displayCounts().fresh)) + p->t(" tokens", " 토큰")
                            : limits);
    }
    if (s.monitoring() && p->sync.ok(2)) line += "\nDeepSeek " + p->sync.balance();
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
    p->checkIfDue(CheckReason::Dashboard);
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
    if (args[0] == "--record-limit" || args[0] == "--claude-limits" || args[0] == "--claude-statusline")
        return recordLimit(args, folder);
    if (args[0] == "--record-usage") return recordUsage({args.begin() + 1, args.end()}, folder);
    if (args[0] == "--help") {
        std::puts("Drift [--show | --self-test | --version | --record-usage provider id input output "
                  "[cached] | --claude-limits | --record-limit provider minutes percent reset]");
        return 0;
    }
    if (args[0] == "--version") {
        std::puts("Drift " DRIFT_VERSION);
        return 0;
    }
    if (args[0] != "--self-test") return 64;
    State s;
    s.grow = true;
    s.sources = 1;
    Tokens sample;
    sample.fresh[0] = 30000;
    s.harbor[SeaBonus] = 56;
    s.quietEvolution = true; // Test the click mask outside the evolution animation.
    if (s.consume(sample) != 136 || s.region != 1 || s.friends() != 3 || !s.equip(0) ||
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
    std::puts("Drift " DRIFT_VERSION
              ": six swimmers, click masks, growth, shop and two displays passed.");
    return 0;
}
} // namespace drift
