#pragma once
#include "state.hpp"
#include "updates.hpp"
#include "readings.hpp"
#include "git_activity.hpp"
#include "../Source/Glance.h"
#include "../Source/AgentActivity.h"
#include "sync.hpp"
#include "pixels.h"
#include "../Source/Steering.h"
#include "../Source/Ambient.h"
#include "../Source/LivingOcean.h"
#include "../Source/Course.h"
#include "../Source/Stroke.h"
#include "../Source/WorkArea.h"
#include "../Source/School.h"
#include "../Source/Encounters.h"
#include "../Source/FeedingStroke.h"
#include "play.hpp"
#include <array>
#include <string>
#include <deque>
#include <future>
#include <random>

namespace drift {
inline constexpr double pi = 3.141592653589793;
inline double unit(double x) {
    return std::clamp(x, 0., 1.);
}
inline double ease(double v) {
    v = unit(v);
    return v * v * (3 - 2 * v);
}
inline double mix(double a, double b, double t) {
    return a + (b - a) * t;
}
Color blend(Color a, Color b, double t);
void block(Image &im, int x, int y, int w, int h, Color c, int radius = 0);
void blit(Image &dst, const Color *src, int w, int h, int x, int y, double scale = 1, double angle = 0,
          bool flip = false, Surface *target = nullptr, const uint8_t *mask = nullptr);
void meal(Image &im, int region);
void ocean(Image &im, int height, int region);
void notice(Image &im, int levelUp, double percent, bool extra);
std::string compact(double value);
std::string compactTokens(std::uint64_t count);
std::string rate(double bytes);
std::string publishedVersion(const std::string &body, const std::string &platform);

enum class Page {
    Home,
    Profile,
    Settings,
    Play,
    Map,
    Tokens,
    Shop,
    System,
    Friends,
    Update,
    Alignment,
    Swimming,
    Bar,
    Moves,
    HowTo,
    TokenChart,
    Sources,
    Breakdown,
    Bridge,
    Quick,
    About,
    Advanced,
    MoreGames,
#include "growth_pages.inc"
};
enum Action {
    Home = 1,
    ProfilePage,
    Settings,
    Play,
    Map,
    TokensPage,
    Shop,
    System,
    Friends,
    Update,
    Alignment,
    Toggle,
    Quit,
    Feed,
    Leap,
    Signature,
    Recall,
    Focus5,
    Focus15,
    Focus25,
    Stop,
    Growth,
    Language,
    Click,
    Automatic,
    Speed,
    Size,
    React,
    Free,
    Drop,
    Login,
    Light,
    Power,
    Check,
    Release,
    AllFriends,
    Snack,
    Back,
    Confirm,
    Cancel,
    NextEdge,
    PreviousEdge,
    AlignLess,
    AlignMore,
    AlignReset,
    MemoryPage,
    NetworkPage,
    Swimming,
    Bar,
    Moves,
    HowTo,
    TokenChart,
    Sources,
    Breakdown,
    Bridge,
    Quick,
    About,
    Advanced,
    MoreGames,
    Focus50,
    FishHunt,
    Hearts,
    EndGame,
    Monitor,
    BarReading,
    BarCounter,
    BarLevel,
    BarCorner,
    ShowXP,
    IdleMove,
    Typing,
    Interval,
    Opacity,
    Nearby,
    ScaleLess,
    ScaleMore,
    Preview,
    SaveAlign,
    Install,
    AnimateIcon,
    Later,
    OpenLicense,
    MapPrevious,
    MapNext,
    SpeciesID = 100,
    SourceID = 110,
    FriendID = 120,
    ShopID = 140,
    MoveID = 150,
    RangeID = 160,
    DetailID = 170,
    RegionID = 180,
    SampleID = 200,
#include "growth_ids.inc"

};
enum {
    MarketOpen = 700,
    MarketLeft,
    MarketRight,
    MarketStyle,
    MarketFood,
    MarketQuest,
    MarketBuy,
    MarketShine,
    MarketList,
    MarketGear,
    MarketRow = 710,
    ReefDive = 720,
    ReefPairs,
    ReefGear,
    ReefReplay,
    Slalom,
    ReefTile = 730,
    AlignTop = 750,
    AlignCenter,
    AlignBottom,
    AlignUpFine,
    AlignDownFine,
    LimitTab = 770,
    PinMenu,
    AutoPins,
    LimitNext,
    LimitPrev,
    SyncMenu,
    SyncNow,
    SharedIcon,
    PinPrev,
    PinNext,
    MonitorPaused,
    GitFolder,
    SyncID = 850,
    PinID = 900,
    Shelf = 800,
    Basics = 811,
    HatList,
    ColorList
};
struct Point {
    double x = 0, y = 0;
};
struct Crossing {
    int from, to;
    bool vertical;
    Point middle;
    double low, high;
    std::string key;
    bool portrait = false;
    double destLow = 0, destHigh = 0;
    int clampOffset(int value) const {
        int half = std::min(300, int((high - low) / 2));
        return portrait
                   ? std::clamp(value, int(std::ceil(destLow - high)), int(std::floor(destHigh - low)))
                   : std::clamp(value, -half, half);
    }
};
struct Swim {
    std::vector<Rect> screens;
    std::vector<Crossing> links;
    int screen = 0, from = -1, next = -1;
    Point pos, goal, pursuit{};
    double turnGoal = 1;
    std::mt19937 random{std::random_device{}()};
    bool crossing = false;
    double age = 0, phase = 0, yaw = 1, pitch = 0, load = 0, velocity = 34, hold = 0;
    OceanSwim ocean{};
    SwimCourse course{};
    WorkArea workArea{};
    bool deferredCrossing = false;
    void clearWorkArea() {
        if (workArea.started) workArea = {};
        deferredCrossing = false;
    }
    SchoolCycle socialSwim{};
    FeedingRun mealRun{};
    double chaseDrive = 0, chaseReach = 0;
    double bubbleUntil = 0;
    double move = -1, foodTime = -1, foodX = 0, foodY = 0, rest = 0;
    bool big = false, bonus = false, queued = false, autoQueued = false;
    int earned = 0;
    bool extra = false;
    double showXP = 0;
    Surface body, food;
    Image icon;
    bool updateBadge = false;
    int barSignal = 0;
    DriftReaction reaction{};
    bool focused = false, charging = true, reduced = false, idle = true, typing = false;
    BubbleGate gate{};
    bool resultRing = false;
    bool dirty = false, resultHunt = false, preview = false;
    int game = 0, score = 0, trick = 0, alignEdge = -1;
    double remaining = 0, result = 0;
    std::map<std::string, int> alignShifts, alignScales;
    void pointer(Point p, bool down = false);
    void spout();
    void cancelPlay();
    bool startGame(State &s, int id);
    bool perform(State &s, int number);
    Point guideAnchor(const State &s, const Crossing &link) const;
    void align(int edge = -1, bool preview = false);
    void setup(std::vector<Rect> work, bool force = false);
    void target(const State &s);
    void dragTo(int x, int y);
    void animate(State &s, Stats stat, double dt);
    void notify(int xp, bool isBonus = false);
    void drop(bool automatic);
    void dropAt(bool automatic, Point origin);
    bool leap(bool high);
    void makeIcon(const State &s);

    Point cursor, orbit, lastHeart, origin, landing;
    std::optional<Point> manualAt, automaticAt, activeAt;
    bool hasCursor = false, pressed = false, nearbyLife = false;
    SwimParty party{};
    double inputAge = 1e9;
    bool resting() const { return party.idle >= 300 && !game && move < 0 && foodTime < 0 && !trick; }
    DepthStroke depth{};
    StrokeCycle cycle{}, partnerCycle{};
    DepthStroke partnerDepth{};
    double partnerPhase = -1.3;
    double turnDrive = 0;
    double movedAt = -100, look = 0, hover = 0, love = 0, keyTime = 0, fade = 1;
    double trickTime = 0, spark = 0, breath = -1, nextMove = 60, spin = 1;
    AmbientCycle ambient{};
    unsigned queuedSource = 0, activeSource = 0;
    double autoExpiry = 0, activeExpiry = 0, chaseLimit = 0, preyAge = 0;
    double previewTime = 0, sleeping = 0, scale = 1;
    int preyScreen = 0, crossEdge = -1, direction = 1;
    bool straight = false, exiting = false;
    int lastLane = -1, lastStage = -1;
    double lastWidth = 112;
    touch::Gesture gesture{};
    struct Follower {
        Point offset;
        double yaw = 0, pitch = 0, glide = 0, wake = 0, rise = 0;
        bool visible = false;
    };
    std::array<Follower, 8> followers{};
    Surface mapped;
    double gestures(State &s, double dt);
    void playStep(State &s, double dt);
    void contact(State &s, Point head);
    void spawnPrey(Point p);
    Point steer(const State &s, Point target, int destination);
    int hop(int destination) const;
    void approach(int edge, const State &s);
    void advanceRoute(const State &s);
    void alignment(const State &s, double dt);
    Point local(Point p, const State &s) const;
    void project(const State &s, Point center);
    void poseMove(Pose &pose, Point &center, double &angle, double dt, int kind);
    void effects(const State &s, const Pose &pose, double angle, int sign, bool foreground);
    void drawVisitors(State &s, Color *pixels, double front);
    void shoal(State &s, double heading, double tilt, double dt, bool quiet);
};
enum class CheckReason { Hourly, Dashboard };
inline bool updateDue(CheckReason reason, double elapsed, bool automatic, bool busy, bool offered) {
    if (!automatic || busy) return false;
    if (reason == CheckReason::Dashboard) return !offered && elapsed >= 600;
    return elapsed >= 3600;
}

void drawLogo(Image &, int, int, int, Color);
struct App::Impl {
    fs::path folder;
    Host &host;
    Usage usage;
    GitActivity gitActivity;
    std::array<DriftTrends, brandCount> trends{};
    std::array<DriftActivitySummary, 7> activityDetails{};
    std::array<int, 7> signals{};
    int gitEvent = 0;
    std::time_t gitUntil = 0;
    int signalFor(int i) const {
        return s.monitoring() && s.counter && i >= 0 && i < int(signals.size()) && (s.sources & (1u << i))
                   ? signals[i] : 0;
    }
    void sampleGlance();
    std::string glanceTip(const Limits &limits) const;
    Sync sync;
    void pollLimits(bool force = false, int bit = 0);
    bool syncMenu = false;
    int limitPage = 0, pinPage = 0;
    Limits limits() const;
    std::string quotaNotice(int source) const;
    const Tokens &displayCounts() const {return s.grow ? s.today.counts : pulse.session;}
    int logo(int i, const Limits &data) const {
        return i == 1 && s.sharedIcon && data[1].shared ? 7 : i;
    }
    State s;
    Stats stats;
    std::array<Stats, 60> history{};

    Swim swim;
    Panel view, strip;
    Pulse pulse;
    int range = 0, detail = 0, samples = 0, networkSamples = 0;
    Page fromSources = Page::Settings, fromTokens = Page::Home, fromHelp = Page::Play;
    bool pinPicker = false, showLimits = false, colors = false;
    Page fromShop = Page::Profile;
    Page fromFriends = Page::Map;
    std::vector<int> ranked(const Limits &) const;
    std::string periodLabel(int minutes) const;
    std::string shortTool(int) const;
    std::string summary(const Limits &) const;
    void checkDay();
    bool suspended = false;
    double lastIcon = 0;
    double finished = 0;
    std::optional<Point> anchor;
#include "growth_fields.inc"
    void exportCard();
    std::string moveName(int number) const;
    std::string tool(int i) const;
    std::string metric() const;
    std::string live() const;
    std::string dropStatus() const;
    Page page = Page::Home;
    double timer = 0, lastPoll = 0, lastCheck = 0, msgTime = 0;
    bool hide = false, quit = false, close = false, readOnly = false, writeFailed = false;
    std::string message, latest;
    bool checked = false;
    UpdateOffer offer;
    std::future<UpdateOffer> request;
    std::future<bool> staging;
    bool installError = false;
    ReefRound reefGame{};
    int marketPage = -1, marketID = -1, marketDay = 0;
    int pending = -1, selected = 0, edge = 0;
    Impl(fs::path path, fs::path home, bool korean, Host &owner);
    void messageFor(std::string msg);
    void save();
    void checkIfDue(CheckReason reason) {
        if (updateDue(reason, lastCheck, s.automatic, request.valid() || staging.valid(),
                      swim.updateBadge))
            check();
    }
    void refreshUpdateBadge();
    void check();
    void step(double dt);
    void act(int id);
    void show(Page dest);
    void paint(int hover);
    std::string t(const char *en, const char *ko) const { return s.ko ? ko : en; }
    std::string species(int i) const;
    std::string region(int i) const;
    std::string buddy(int i) const;
};
} // namespace drift
