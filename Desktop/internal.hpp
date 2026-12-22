#pragma once
#include "state.hpp"
#include "pixels.h"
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
void notice(Image &im, int xp, double percent, bool extra);
std::string compact(double value);
std::string rate(double bytes);
std::string publishedVersion(const std::string &body, const std::string &platform);
std::string checkReleases();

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
    Alignment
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
    SpeciesID = 100,
    SourceID = 110,
    FriendID = 120,
    RegionID = 130,
    ShopID = 140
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
};
struct Swim {
    std::vector<Rect> screens;
    std::vector<Crossing> links;
    int screen = 0, from = -1, next = -1;
    Point pos, goal;
    std::mt19937 random{std::random_device{}()};
    bool crossing = false;
    double age = 0, phase = 0, yaw = 1, pitch = 0, load = 0, velocity = 34, hold = 0;
    double move = -1, foodTime = -1, foodX = 0, foodY = 0, rest = 0;
    bool big = false, bonus = false, queued = false, autoQueued = false;
    int earned = 0;
    bool extra = false;
    double showXP = 0;
    Surface body, food;
    Image icon;
    void setup(std::vector<Rect> work, bool force = false);
    void target(const State &s);
    void dragTo(int x, int y);
    void animate(State &s, Stats stat, double dt);
    void notify(int xp, bool isBonus = false);
    void drop(bool automatic);
    void leap(bool high);
    void makeIcon(const State &s);
};
struct App::Impl {
    fs::path folder;
    Host &host;
    Usage usage;
    State s;
    Stats stats;
    std::array<Stats, 60> history{};

    Swim swim;
    Panel view;
    Page page = Page::Home;
    double timer = 0, lastPoll = 0, lastCheck = 0, msgTime = 0;
    bool hide = false, quit = false, close = false, readOnly = false, writeFailed = false;
    std::string message, latest;
    bool checked = false;
    std::future<std::string> request;
    int pending = -1, selected = 0, edge = 0;
    Impl(fs::path path, fs::path home, bool korean, Host &owner);
    void messageFor(std::string msg);
    void save();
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
