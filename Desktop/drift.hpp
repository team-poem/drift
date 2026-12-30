#pragma once
#include <cstdint>
#include <filesystem>
#include <string>
#include <vector>

namespace drift {
namespace fs = std::filesystem;
using Color = std::uint32_t;
struct Rect {
    int x, y, w, h;
    bool contains(int px, int py) const { return px >= x && px < x + w && py >= y && py < y + h; }
};
struct Image {
    int w = 0, h = 0;
    std::vector<Color> pixels; // premultiplied ARGB, top down
    void clear(int width, int height);
};
struct Surface {
    int x = 0, y = 0; // global screen coordinates
    bool visible = false;
    Image image;
    std::vector<std::uint8_t> hits; // one byte per pixel. Empty = click through.
    bool hit(int px, int py) const; // local coordinates
};
struct Stats {
    double cpu = 0, memory = 0; // fractions from 0 to 1
    double down = 0, up = 0;    // bytes per second
    double totalGiB = 0;
    double cacheGiB = 0, swapGiB = 0;
    bool networkReset = false;
};
struct Text {
    Rect bounds;
    std::string value; // UTF-8 single line, vertically centered
    Color rgb;
    int size; // logical pixels
    bool bold;
    int align; // 0 left, 1 center, 2 right
};
struct Button {
    Rect bounds;
    int id;
};
constexpr int panelW = 368, panelH = 476;
struct Panel {
    Image background; // opaque, render first
    std::vector<Text> texts;
    std::vector<Button> buttons;
    int hit(int x, int y) const;
};

struct Activity {
    int x = 0, y = 0;
    bool down = false, idle = true, typing = false, charging = true, reduced = false, suspended = false;
    double inputAge = 1e9;
};
struct Host {
    // startup and release-page functions are only called on explicit clicks.
    virtual bool testMode() const { return false; }
    virtual bool startsAtLogin() = 0;
    virtual bool setStartsAtLogin(bool on) = 0;
    virtual void openReleases() = 0;
    virtual std::string promptName(const std::string &, bool) { return {}; }
    virtual fs::path pickGitFolder(bool) { return {}; }
    virtual int savePNG(const Panel &, bool) { return 0; } // 1 saved, 0 cancelled, -1 failed
    // Measure the 13 px bold strip font using the same renderer as the panel.
    virtual int readingWidth(const std::string &text, bool) { return int(text.size()) * 10; }
    virtual bool license() { return false; }
    virtual bool monitor() { return false; }
    virtual void song() {}
    virtual ~Host() = default;
};
class App {
    struct Impl;
    Impl *p;

  public:
    // Pass a writable per-user Drift directory, home directory, locale and host.
    App(fs::path folder, fs::path home, bool korean, Host &host);
    ~App();
    App(const App &) = delete;
    App &operator=(const App &) = delete;
    void displays(const std::vector<Rect> &workAreas);
    void metrics(Stats current); // once a second
    void tick(double dt);        // seconds, even while hidden (1 Hz then)
    void input(Activity activity);
    void dismiss(); // End temporary previews on focus loss.
    bool hidden() const;
    bool suspended() const;
    const Panel &readings(); // Click-through status strip with native text
    int corner() const;      // 0..3 clockwise from top right, 4 hidden
    void anchor(int x, int y);
    bool refreshIcon(double time);
    void quickMenu();
    bool quitting() const;
    int fps() const;
    const Surface &whale() const;
    const Surface &food() const;
    const Image &icon() const; // 32x32
    std::string tooltip() const;
    void feed();                         // Alt-click the body
    void jump();                         // Alt-double-click
    void drag(int centerX, int centerY); // Alt-drag, global coordinates
    void overview();                     // reset when opening window
    void back();
    const Panel &panel(int hoverID = 0); // redraw on open, hover change, click and 1 Hz
    void choose(int buttonID);
    bool closeRequested(); // consume after choose
    bool korean() const;
};
// Returns -1 for normal GUI startup, otherwise process exit status for --help,
// --version, --self-test, --record-usage. Call BEFORE single-instance guard.
int commandLine(const std::vector<std::string> &args, const fs::path &folder); // args EXCLUDE argv[0]
} // namespace drift
