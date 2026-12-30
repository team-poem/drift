// Linux desktop integration. Use GTK's X11 backend for global positioning
// and per-pixel input regions, including under XWayland.
#include "native.hpp"
#include "sync.hpp"
#include "updates.hpp"

#include <gtk/gtk.h>
#include <gdk/gdkx.h>
#include <X11/extensions/scrnsaver.h>
#include <X11/extensions/Xrandr.h>
#include <glib-unix.h>
#include <fcntl.h>
#include <sys/file.h>
#include <sys/inotify.h>
#include <unistd.h>

#include <algorithm>
#include <cerrno>
#include <csignal>
#include <cmath>
#include <fstream>
#include <iostream>
#include <map>
#include <sstream>
#include <stdexcept>

namespace {
using namespace drift;

double seconds() {
    return g_get_monotonic_time() / 1000000.0;
}

void paintText(GtkWidget *widget, cairo_t *cr, const std::vector<Text> &texts);
cairo_surface_t *bitmap(const Image &image);

class LinuxHost final : public Host {
    fs::path entry;
    bool testing;
    static constexpr auto ownerKey = "X-Team-Poem-Drift";

    enum class Entry { Missing, Enabled, Disabled, Other };
    Entry loginEntry() const {
        if (g_file_test(entry.c_str(), G_FILE_TEST_IS_SYMLINK)) return Entry::Other;
        if (!g_file_test(entry.c_str(), G_FILE_TEST_EXISTS)) return Entry::Missing;
        if (!g_file_test(entry.c_str(), G_FILE_TEST_IS_REGULAR)) return Entry::Other;
        auto *file = g_key_file_new();
        const char *group = G_KEY_FILE_DESKTOP_GROUP;
        const char *enabled = "X-GNOME-Autostart-enabled";
        bool ours = g_key_file_load_from_file(file, entry.c_str(), G_KEY_FILE_NONE, nullptr) &&
                    g_key_file_get_boolean(file, group, ownerKey, nullptr);
        bool on = ours && g_key_file_has_key(file, group, "Exec", nullptr) &&
                  !g_key_file_get_boolean(file, group, "Hidden", nullptr) &&
                  (!g_key_file_has_key(file, group, enabled, nullptr) ||
                   g_key_file_get_boolean(file, group, enabled, nullptr));
        g_key_file_unref(file);
        if (!ours) return Entry::Other;
        return on ? Entry::Enabled : Entry::Disabled;
    }

  public:
    explicit LinuxHost(bool smoke)
        : entry(fs::path(g_get_user_config_dir()) / "autostart/team-poem-drift.desktop"),
          testing(smoke) {}

    GtkWidget *parent = nullptr;
    bool modal = false;
    fs::path pickGitFolder(bool ko) override {
        if (testing) return {};
        modal = true;
        auto *dialog = gtk_file_chooser_dialog_new(
            ko ? "Git 저장소 폴더 선택" : "Choose a Git repository", GTK_WINDOW(parent),
            GTK_FILE_CHOOSER_ACTION_SELECT_FOLDER, ko ? "취소" : "Cancel", GTK_RESPONSE_CANCEL,
            ko ? "선택" : "Choose", GTK_RESPONSE_ACCEPT, nullptr);
        auto *chooser = GTK_FILE_CHOOSER(dialog);
        gtk_file_chooser_set_local_only(chooser, TRUE);
        gtk_file_chooser_set_create_folders(chooser, FALSE);
        fs::path folder;
        if (gtk_dialog_run(GTK_DIALOG(dialog)) == GTK_RESPONSE_ACCEPT) {
            gchar *path = gtk_file_chooser_get_filename(chooser);
            if (path && g_utf8_validate(path, -1, nullptr)) folder = path;
            g_free(path);
        }
        gtk_widget_destroy(dialog);
        modal = false;
        return folder;
    }
    std::string promptName(const std::string &current, bool ko) override {
        if (testing) return {};
        modal = true;
        auto *dialog =
            gtk_dialog_new_with_buttons(ko ? "이름 짓기" : "Name your swimmer", GTK_WINDOW(parent),
                                        GTK_DIALOG_MODAL, ko ? "취소" : "Cancel", GTK_RESPONSE_CANCEL,
                                        ko ? "저장" : "Save", GTK_RESPONSE_OK, nullptr);
        auto *entry = gtk_entry_new();
        gtk_entry_set_max_length(GTK_ENTRY(entry), 24);
        gtk_entry_set_text(GTK_ENTRY(entry), current.c_str());
        gtk_entry_set_activates_default(GTK_ENTRY(entry), TRUE);
        gtk_widget_set_size_request(entry, 264, 36);
        auto *content = gtk_dialog_get_content_area(GTK_DIALOG(dialog));
        gtk_container_set_border_width(GTK_CONTAINER(content), 18);
        gtk_container_add(GTK_CONTAINER(content), entry);
        gtk_dialog_set_default_response(GTK_DIALOG(dialog), GTK_RESPONSE_OK);
        gtk_widget_show_all(dialog);
        std::string value;
        if (gtk_dialog_run(GTK_DIALOG(dialog)) == GTK_RESPONSE_OK)
            value = gtk_entry_get_text(GTK_ENTRY(entry));
        gtk_widget_destroy(dialog);
        modal = false;
        return value;
    }
    int savePNG(const Panel &card, bool ko) override {
        if (testing) return 0;
        modal = true;
        auto *dialog = gtk_file_chooser_dialog_new(ko ? "프로필 카드 저장" : "Save profile card",
                                                   GTK_WINDOW(parent), GTK_FILE_CHOOSER_ACTION_SAVE,
                                                   ko ? "취소" : "Cancel", GTK_RESPONSE_CANCEL,
                                                   ko ? "저장" : "Save", GTK_RESPONSE_ACCEPT, nullptr);
        auto *chooser = GTK_FILE_CHOOSER(dialog);
        gtk_file_chooser_set_current_name(chooser, "Drift.png");
        gtk_file_chooser_set_do_overwrite_confirmation(chooser, TRUE);
        gtk_file_chooser_set_local_only(chooser, TRUE);
        int result = 0;
        if (gtk_dialog_run(GTK_DIALOG(dialog)) == GTK_RESPONSE_ACCEPT) {
            gchar *path = gtk_file_chooser_get_filename(chooser);
            Image copy = card.background;
            auto *surface = bitmap(copy);
            auto *cr = cairo_create(surface);
            paintText(parent, cr, card.texts);
            cairo_destroy(cr);
            result = path && cairo_surface_write_to_png(surface, path) == CAIRO_STATUS_SUCCESS ? 1 : -1;
            cairo_surface_destroy(surface);
            g_free(path);
        }
        gtk_widget_destroy(dialog);
        modal = false;
        return result;
    }
    int readingWidth(const std::string &text, bool) override {
        auto *layout = gtk_widget_create_pango_layout(parent, text.c_str());
        auto *font = pango_font_description_from_string("Sans");
        pango_font_description_set_absolute_size(font, 13 * PANGO_SCALE);
        pango_font_description_set_weight(font, PANGO_WEIGHT_BOLD);
        pango_layout_set_font_description(layout, font);
        int width = 0;
        pango_layout_get_pixel_size(layout, &width, nullptr);
        pango_font_description_free(font);
        g_object_unref(layout);
        return width;
    }
    bool license() override {
        if (testing) return false;
        std::error_code ec;
        auto exe = fs::read_symlink("/proc/self/exe", ec);
        if (ec) return false;
        auto file = exe.parent_path() / "LICENSE";
        if (!fs::is_regular_file(file, ec)) return false;
        auto *uri = g_filename_to_uri(file.c_str(), nullptr, nullptr);
        bool ok = uri && gtk_show_uri_on_window(GTK_WINDOW(parent), uri, GDK_CURRENT_TIME, nullptr);
        g_free(uri);
        return ok;
    }
    bool monitor() override {
        if (testing) return false;
        for (const char *name : {"gnome-system-monitor", "plasma-systemmonitor", "xfce4-taskmanager",
                                 "mate-system-monitor", "lxtask"}) {
            gchar *path = g_find_program_in_path(name);
            if (!path) continue;
            gchar *args[] = {path, nullptr};
            auto ok = g_spawn_async(nullptr, args, nullptr, G_SPAWN_DEFAULT, nullptr, nullptr, nullptr,
                                    nullptr);
            g_free(path);
            if (ok) return true;
        }
        return false;
    }
    void song() override {
        if (testing) return;
        for (const char *program : {"paplay", "aplay"}) {
            auto *proc = g_subprocess_new(G_SUBPROCESS_FLAGS_STDIN_PIPE, nullptr, program, nullptr);
            if (!proc) continue;
            auto &wave = whaleSong();
            auto *bytes = g_bytes_new_static(wave.data(), wave.size());
            g_subprocess_communicate_async(proc, bytes, nullptr, nullptr, nullptr);
            g_bytes_unref(bytes);
            g_object_unref(proc);
            break;
        }
    }
    bool testMode() const override { return testing; }

    bool startsAtLogin() override { return !testing && loginEntry() == Entry::Enabled; }

    bool setStartsAtLogin(bool on) override {
        if (testing || loginEntry() == Entry::Other) return false;
        std::error_code ec;
        if (!on) {
            fs::remove(entry, ec);
            return !ec;
        }
        auto path = fs::read_symlink("/proc/self/exe", ec).string();
        if (ec || path.empty() || path.find_first_of("\r\n") != std::string::npos ||
            !g_utf8_validate(path.c_str(), -1, nullptr))
            return false;
        fs::create_directories(entry.parent_path(), ec);
        if (ec) return false;

        // Escape the Exec argument first. GKeyFile handles the separate
        // desktop-entry escaping step, including its extra backslashes.
        std::string exec = "\"";
        for (char c : path) {
            if (c == '\\' || c == '"' || c == '$' || c == '`') exec += '\\';
            if (c == '%') exec += '%';
            exec += c;
        }
        exec += '"';
        auto *file = g_key_file_new();
        const char *group = G_KEY_FILE_DESKTOP_GROUP;
        g_key_file_set_string(file, group, "Type", "Application");
        g_key_file_set_string(file, group, "Name", "Drift");
        g_key_file_set_string(file, group, "Exec", exec.c_str());
        g_key_file_set_boolean(file, group, "Terminal", false);
        g_key_file_set_boolean(file, group, ownerKey, true);
        bool ok = g_key_file_save_to_file(file, entry.c_str(), nullptr);
        g_key_file_unref(file);
        return ok;
    }

    void openReleases() override {
        if (testing) return;
        GError *error = nullptr;
        if (!gtk_show_uri_on_window(nullptr, "https://github.com/team-poem/drift/releases/latest",
                                    gtk_get_current_event_time(), &error)) {
            std::cerr << "Drift: " << error->message << '\n';
            g_error_free(error);
        }
    }
};

// A second process only has to close the file it opened for writing. The
// exclusive lock goes away even on a crash. This also works without D-Bus.
struct Instance {
    int lock = -1;
    int events = -1;
    bool acquire(const fs::path &folder) {
        fs::create_directories(folder);
        fs::path file = folder / "desktop.lock";
        lock = open(file.c_str(), O_CREAT | O_RDWR | O_NOFOLLOW | O_CLOEXEC, 0600);
        events = inotify_init1(IN_NONBLOCK | IN_CLOEXEC);
        if (lock < 0 || events < 0 || inotify_add_watch(events, file.c_str(), IN_CLOSE_WRITE) < 0)
            throw std::runtime_error("Cannot watch " + file.string());
        if (flock(lock, LOCK_EX | LOCK_NB) == 0) return true;
        if (errno == EWOULDBLOCK) return false;
        throw std::runtime_error("Cannot lock " + file.string());
    }
    ~Instance() {
        if (events >= 0) close(events);
        if (lock >= 0) close(lock);
    }
};

class Metrics {
    using Counter = std::uint64_t;
    struct Traffic {
        Counter received, sent;
    };
    std::map<std::string, Traffic> previous;
    Counter total = 0, idle = 0;
    double last = 0;

  public:
    Stats sample(double now) {
        Stats stats;
        std::ifstream cpu("/proc/stat");
        std::string label;
        Counter user, nice, system, rest, wait, irq, soft, steal;
        if (cpu >> label >> user >> nice >> system >> rest >> wait >> irq >> soft >> steal) {
            Counter unused = rest + wait;
            Counter sum = user + nice + system + unused + irq + soft + steal;
            if (total && sum > total && unused >= idle)
                stats.cpu = std::clamp(1.0 - double(unused - idle) / (sum - total), 0.0, 1.0);
            total = sum;
            idle = unused;
        }

        std::ifstream mem("/proc/meminfo");
        Counter kib = 0, available = 0, cache = 0, swap = 0, freeSwap = 0;
        std::string line;
        while (std::getline(mem, line)) {
            std::istringstream fields(line);
            fields >> label;
            if (label == "MemTotal:") fields >> kib;
            if (label == "MemAvailable:") fields >> available;
            if (label == "Cached:") fields >> cache;
            if (label == "SwapTotal:") fields >> swap;
            if (label == "SwapFree:") {
                fields >> freeSwap;
                break;
            }
        }
        if (kib) {
            stats.cacheGiB = cache / 1048576.;
            stats.swapGiB = (swap - std::min(swap, freeSwap)) / 1048576.;
            stats.totalGiB = kib / 1048576.0;
            stats.memory = std::clamp(1.0 - double(available) / kib, 0.0, 1.0);
        }

        // Match counters by interface so reconnects and newly created
        // interfaces cannot produce a large artificial spike.
        std::ifstream net("/proc/net/dev");
        std::map<std::string, Traffic> current, fallback;
        while (std::getline(net, line)) {
            auto colon = line.rfind(':');
            if (colon == std::string::npos) continue;
            std::string name = line.substr(0, colon);
            name.erase(0, name.find_first_not_of(" \t"));
            if (name.empty() || name == "lo") continue;
            std::string state;
            std::ifstream("/sys/class/net/" + name + "/operstate") >> state;
            if (state == "down" || state == "lowerlayerdown" || state == "dormant") continue;
            std::istringstream fields(line.substr(colon + 1));
            Traffic traffic{};
            Counter skipped;
            fields >> traffic.received;
            for (int i = 0; i < 7; ++i)
                fields >> skipped;
            if (!(fields >> traffic.sent)) continue;
            // Count the adapter once even when a bridge, VPN or container
            // reports the same packet. Guests may expose only a virtual NIC.
            std::error_code ec;
            auto device = fs::path("/sys/class/net") / name;
            if (fs::exists(device / "device", ec))
                current[name] = traffic;
            else if (name.rfind("eth", 0) == 0 || name.rfind("en", 0) == 0 || name.rfind("wl", 0) == 0)
                fallback[name] = traffic;
        }
        if (current.empty()) current.swap(fallback);
        for (auto &[name, traffic] : current) {
            auto it = previous.find(name);
            if (it == previous.end() || now <= last || now - last >= 4 ||
                traffic.received < it->second.received || traffic.sent < it->second.sent) {
                stats.networkReset = true;
                break;
            }
            stats.down += (traffic.received - it->second.received) / (now - last);
            stats.up += (traffic.sent - it->second.sent) / (now - last);
        }
        last = now;
        stats.networkReset |= current.size() != previous.size();
        if (stats.networkReset) stats.down = stats.up = 0;
        previous.swap(current);
        return stats;
    }
};

cairo_surface_t *bitmap(const Image &image) {
    auto *bytes = reinterpret_cast<unsigned char *>(const_cast<Color *>(image.pixels.data()));
    return cairo_image_surface_create_for_data(bytes, CAIRO_FORMAT_ARGB32, image.w, image.h,
                                               image.w * 4);
}

void paint(cairo_t *cr, const Image &image) {
    auto *surface = bitmap(image);
    cairo_save(cr);
    cairo_set_operator(cr, CAIRO_OPERATOR_SOURCE);
    cairo_set_source_surface(cr, surface, 0, 0);
    cairo_pattern_set_filter(cairo_get_source(cr), CAIRO_FILTER_NEAREST);
    cairo_paint(cr);
    cairo_restore(cr);
    cairo_surface_destroy(surface);
}

void paintText(GtkWidget *widget, cairo_t *cr, const std::vector<Text> &texts) {
    auto *layout = gtk_widget_create_pango_layout(widget, nullptr);
    auto *font = pango_font_description_from_string("Sans");
    pango_layout_set_single_paragraph_mode(layout, true);
    pango_layout_set_ellipsize(layout, PANGO_ELLIPSIZE_END);
    for (auto &text : texts) {
        auto b = text.bounds;
        pango_font_description_set_absolute_size(font, text.size * PANGO_SCALE);
        pango_font_description_set_weight(font, text.bold ? PANGO_WEIGHT_BOLD : PANGO_WEIGHT_NORMAL);
        pango_layout_set_font_description(layout, font);
        pango_layout_set_width(layout, b.w * PANGO_SCALE);
        pango_layout_set_alignment(layout, text.align == 2   ? PANGO_ALIGN_RIGHT
                                           : text.align == 1 ? PANGO_ALIGN_CENTER
                                                             : PANGO_ALIGN_LEFT);
        pango_layout_set_text(layout, text.value.c_str(), -1);
        int height = 0;
        pango_layout_get_pixel_size(layout, nullptr, &height);
        auto c = text.rgb;
        cairo_set_source_rgb(cr, ((c >> 16) & 255) / 255., ((c >> 8) & 255) / 255., (c & 255) / 255.);
        cairo_move_to(cr, b.x, b.y + (b.h - height) / 2);
        pango_cairo_show_layout(cr, layout);
    }
    pango_font_description_free(font);
    g_object_unref(layout);
}

class Overlay {
    const Surface *surface = nullptr;
    cairo_region_t *input = nullptr;
    cairo_region_t *outline = nullptr;
    int width = 0, height = 0;
    bool rgba = false;
    std::vector<cairo_rectangle_int_t> runs;

    // Each horizontal run forms one rectangle. Cairo merges equal runs on
    // neighboring rows before they are sent to the X server.
    cairo_region_t *region(bool forInput) {
        runs.clear();
        auto &image = surface->image;
        if (forInput && surface->hits.empty()) return cairo_region_create();
        for (int y = 0; y < image.h; ++y) {
            int start = -1;
            for (int x = 0; x <= image.w; ++x) {
                int offset = y * image.w + x;
                bool inside = x < image.w && (forInput ? surface->hits[offset] != 0
                                                       : (image.pixels[offset] >> 24) >= 96);
                if (inside && start < 0) start = x;
                if (!inside && start >= 0) {
                    runs.push_back({start, y, x - start, 1});
                    start = -1;
                }
            }
        }
        return cairo_region_create_rectangles(runs.data(), static_cast<int>(runs.size()));
    }

    void applyShape(bool forInput, cairo_region_t *shape) {
        auto *&old = forInput ? input : outline;
        if (shape && old && cairo_region_equal(shape, old)) {
            cairo_region_destroy(shape);
            return;
        }
        if (forInput)
            gtk_widget_input_shape_combine_region(window, shape);
        else
            gtk_widget_shape_combine_region(window, shape);
        if (old) cairo_region_destroy(old);
        old = shape;
    }

    static gboolean draw(GtkWidget *, cairo_t *cr, Overlay *self) {
        if (self->surface && self->surface->visible) {
            paint(cr, self->surface->image);
            ++self->draws;
        }
        return TRUE;
    }

  public:
    GtkWidget *window = gtk_window_new(GTK_WINDOW_POPUP);
    unsigned draws = 0;

    explicit Overlay(const char *title) {
        auto *w = GTK_WINDOW(window);
        gtk_window_set_title(w, title);
        gtk_window_set_accept_focus(w, false);
        gtk_window_set_focus_on_map(w, false);
        gtk_window_set_decorated(w, false);
        gtk_window_set_skip_taskbar_hint(w, true);
        gtk_window_set_skip_pager_hint(w, true);
        gtk_window_set_keep_above(w, true);
        gtk_window_stick(w);
        gtk_widget_set_app_paintable(window, true);
        if (auto *visual = gdk_screen_get_rgba_visual(gtk_widget_get_screen(window))) {
            gtk_widget_set_visual(window, visual);
            rgba = true;
        }
        gtk_widget_add_events(window, GDK_BUTTON_PRESS_MASK | GDK_BUTTON_RELEASE_MASK |
                                          GDK_BUTTON1_MOTION_MASK);
        g_signal_connect(window, "draw", G_CALLBACK(draw), this);
        gtk_widget_realize(window);
    }

    ~Overlay() {
        gtk_widget_destroy(window);
        if (input) cairo_region_destroy(input);
        if (outline) cairo_region_destroy(outline);
    }

    bool hasBody() const {
        return input && !cairo_region_is_empty(input) && cairo_region_num_rectangles(input) > 1;
    }

    bool excludes(Rect panel) const {
        if (!surface || !input || !panel.w || !panel.h) return false;
        cairo_rectangle_int_t blocked{panel.x - surface->x, panel.y - surface->y, panel.w, panel.h};
        return cairo_region_contains_rectangle(input, &blocked) == CAIRO_REGION_OVERLAP_OUT;
    }

    void update(const Surface &next, Rect panel) {
        surface = &next;
        if (!next.visible || next.image.pixels.empty()) {
            if (gtk_widget_get_visible(window)) gtk_widget_hide(window);
            return;
        }
        if (width != next.image.w || height != next.image.h) {
            width = next.image.w;
            height = next.image.h;
            gtk_window_resize(GTK_WINDOW(window), width, height);
        }
        // X11 popup windows can cover a managed window, even when the
        // dashboard has focus. Cut out its rectangle from both shapes.
        cairo_rectangle_int_t covered{panel.x - next.x, panel.y - next.y, panel.w, panel.h};
        bool overlap = panel.w > 0 && covered.x < width && covered.y < height &&
                       covered.x + covered.width > 0 && covered.y + covered.height > 0;
        auto *clickable = region(true);
        if (overlap) cairo_region_subtract_rectangle(clickable, &covered);
        applyShape(true, clickable);
        if (!rgba || !gtk_widget_is_composited(window) || overlap) {
            auto *bounds = region(false);
            if (overlap) cairo_region_subtract_rectangle(bounds, &covered);
            applyShape(false, bounds);
        } else if (outline)
            applyShape(false, nullptr);

        gtk_window_move(GTK_WINDOW(window), next.x, next.y);
        if (!gtk_widget_get_visible(window)) gtk_widget_show(window);
        gtk_widget_queue_draw(window);
    }
};

// The XEmbed status icon is optional. Shells without a tray can open the
// dashboard by launching Drift again even with all pointer gestures off.
G_GNUC_BEGIN_IGNORE_DEPRECATIONS
class Tray {
    GtkStatusIcon *icon = gtk_status_icon_new();
    Image previous;

  public:
    Tray(GCallback activate, GCallback menu, gpointer owner) {
        gtk_status_icon_set_title(icon, "Drift");
        g_signal_connect(icon, "activate", activate, owner);
        g_signal_connect(icon, "popup-menu", menu, owner);
    }
    ~Tray() {
        gtk_status_icon_set_visible(icon, false);
        g_object_unref(icon);
    }
    void refresh(const App &app) {
        auto &image = app.icon();
        if (!image.pixels.empty() && image.pixels != previous.pixels) {
            auto *source = bitmap(image);
            auto *pixels = gdk_pixbuf_get_from_surface(source, 0, 0, image.w, image.h);
            gtk_status_icon_set_from_pixbuf(icon, pixels);
            gtk_status_icon_set_visible(icon, true);
            g_object_unref(pixels);
            cairo_surface_destroy(source);
            previous = image;
        }
        gtk_status_icon_set_tooltip_text(icon, app.tooltip().c_str());
    }
    bool anchor(int &x, int &y) {
        GdkRectangle r;
        if (!gtk_status_icon_is_embedded(icon) ||
            !gtk_status_icon_get_geometry(icon, nullptr, &r, nullptr))
            return false;
        x = r.x + r.width / 2;
        y = r.y + r.height / 2;
        return true;
    }
};
G_GNUC_END_IGNORE_DEPRECATIONS

class Desktop {
    App &app;
    LinuxHost &host;
    Metrics metrics;
    Overlay bar{"Drift Readings"};
    ActivityClock clock;
    XScreenSaverInfo *saver = nullptr;
    Rect bounds{};
    Surface strip;
    bool refreshStrip = true;
    double sampledInput = -1, idleTime = -1;
    bool mirrored = false, screenOff = false;
    bool clonedOutputs() const {
        auto *xd = gdk_x11_display_get_xdisplay(display);
        int major = 0, minor = 0;
        if (!XRRQueryVersion(xd, &major, &minor) || major < 1 || (major == 1 && minor < 3))
            return false;
        auto *resources = XRRGetScreenResourcesCurrent(xd, DefaultRootWindow(xd));
        if (!resources) return false;
        std::vector<std::pair<int, int>> positions;
        bool clone = false;
        for (int i = 0; i < resources->ncrtc && !clone; ++i) {
            auto *crtc = XRRGetCrtcInfo(xd, resources, resources->crtcs[i]);
            if (!crtc) continue;
            if (crtc->mode && crtc->noutput) {
                auto position = std::make_pair(crtc->x, crtc->y);
                clone = crtc->noutput > 1 ||
                        std::find(positions.begin(), positions.end(), position) != positions.end();
                positions.push_back(position);
            }
            XRRFreeCrtcInfo(crtc);
        }
        XRRFreeScreenResources(resources);
        return clone;
    }
    void input(double now, bool sample) {
        auto *seat = gdk_display_get_default_seat(display);
        auto *mouse = seat ? gdk_seat_get_pointer(seat) : nullptr;
        int x = 0, y = 0;
        GdkModifierType flags{};
        if (mouse) gdk_window_get_device_position(gdk_get_default_root_window(), mouse, &x, &y, &flags);
        if (saver && now - sampledInput >= .25) {
            sampledInput = now;
            auto *xd = gdk_x11_display_get_xdisplay(display);
            if (XScreenSaverQueryInfo(xd, DefaultRootWindow(xd), saver)) {
                idleTime = saver->idle / 1000.;
                screenOff = saver->state == ScreenSaverOn;
            }
        }
        if (sample) {
            gboolean animations = TRUE;
            g_object_get(gtk_settings_get_default(), "gtk-enable-animations", &animations, nullptr);
            clock.sample.reduced = !animations;
            clock.sample.charging = true;
            std::error_code ec;
            for (auto &device : fs::directory_iterator("/sys/class/power_supply", ec)) {
                std::string status;
                if (std::ifstream(device.path() / "status") >> status && status == "Discharging")
                    clock.sample.charging = false;
            }
        }
        clock.sample.suspended = screenOff || mirrored;
        clock.update(now, x, y, flags & (GDK_BUTTON1_MASK | GDK_BUTTON2_MASK | GDK_BUTTON3_MASK),
                     visible(),
                     idleTime < 0 ? -1 : idleTime + now - sampledInput);
        app.input(clock.sample);
    }
    void updateBar(bool sample, Rect covered) {
        bool redraw = sample || refreshStrip;
        if (redraw) {
            refreshStrip = false;
            auto &reading = app.readings();
            strip.image = reading.background;
            if (strip.image.w) {
                auto *surface = bitmap(strip.image);
                auto *cr = cairo_create(surface);
                paintText(panel, cr, reading.texts);
                cairo_destroy(cr);
                cairo_surface_flush(surface);
                cairo_surface_destroy(surface);
                auto *m = gdk_display_get_primary_monitor(display);
                if (!m) m = gdk_display_get_monitor(display, 0);
                if (!m) return;
                GdkRectangle r;
                gdk_monitor_get_workarea(m, &r);
                bounds = statusRect(app.corner(), {r.x, r.y, r.width, r.height}, strip.image.w,
                                    strip.image.h);
                strip.x = bounds.x;
                strip.y = bounds.y;
                app.anchor(strip.x + 16, strip.y + 13);
            }
        }
        bool show = strip.image.w && app.corner() != 4 && !obscures(bounds, clock.sample, covered);
        if (show != strip.visible || redraw) {
            strip.visible = show;
            bar.update(strip, covered);
        }
    }
    Overlay whale{"Drift Whale"}, food{"Drift Food"};
    GtkWidget *panel = gtk_window_new(GTK_WINDOW_TOPLEVEL);
    const Panel *page = nullptr;
    GdkDisplay *display = gdk_display_get_default();
    GdkCursor *pointer = gdk_cursor_new_for_display(display, GDK_HAND2);
    std::vector<Rect> displays;
    Tray tray;
    bool testing;
    bool moving = false, pressed = false;
    int startX = 0, startY = 0, offsetX = 0, offsetY = 0;
    int hover = 0, pressedButton = 0;
    int anchorX = 0, anchorY = 0;
    Rect panelBounds{};
    double scale = 1, lastFrame = 0, lastSample = 0;
    guint frameTimer = 0, feedTimer = 0, reader = 0, smokeTimer = 0;
    unsigned panelDraws = 0, samples = 0;
    int result = 0;

    bool visible() const { return gtk_widget_get_visible(panel); }
    void refresh() {
        page = &app.panel(hover);
        if (auto *window = gtk_widget_get_window(panel))
            gdk_window_set_cursor(window, hover ? pointer : nullptr);
        gtk_widget_queue_draw(panel);
    }

    void monitors() {
        mirrored = clonedOutputs();
        std::vector<Rect> areas;
        int count = gdk_display_get_n_monitors(display);
        for (int i = 0; i < count; ++i) {
            GdkRectangle r;
            gdk_monitor_get_workarea(gdk_display_get_monitor(display, i), &r);
            if (r.width > 0 && r.height > 0) areas.push_back({r.x, r.y, r.width, r.height});
        }
        auto same = [](Rect a, Rect b) { return a.x == b.x && a.y == b.y && a.w == b.w && a.h == b.h; };
        if (areas.empty() ||
            std::equal(areas.begin(), areas.end(), displays.begin(), displays.end(), same))
            return;
        displays.swap(areas);
        app.displays(displays);
        if (visible()) position();
    }

    void position() {
        auto *monitor = gdk_display_get_monitor_at_point(display, anchorX, anchorY);
        if (!monitor) return;
        GdkRectangle r;
        gdk_monitor_get_workarea(monitor, &r);
        scale = std::min({1.0, double(r.width) / panelW, double(r.height) / panelH});
        if (scale <= 0) scale = 1;
        int w = int(std::ceil(panelW * scale)), h = int(std::ceil(panelH * scale));
        int x = anchorX - w / 2;
        int y = anchorY + 16;
        if (y + h > r.y + r.height) y = anchorY - h - 16;
        gtk_widget_set_size_request(panel, w, h);
        gtk_window_move(GTK_WINDOW(panel), std::clamp(x, r.x, r.x + std::max(0, r.width - w)),
                        std::clamp(y, r.y, r.y + std::max(0, r.height - h)));
    }

    void show(int x, int y) {
        anchorX = x;
        anchorY = y;
        hover = pressedButton = 0;
        app.overview();
        position();
        refresh();
        gtk_window_present_with_time(GTK_WINDOW(panel), gtk_get_current_event_time());
    }

    void showNearPointer(bool fromTray) {
        int x = 0, y = 0;
        if (!fromTray || !tray.anchor(x, y)) {
            auto *seat = gdk_display_get_default_seat(display);
            auto *mouse = seat ? gdk_seat_get_pointer(seat) : nullptr;
            if (mouse) gdk_device_get_position(mouse, nullptr, &x, &y);
        }
        show(x, y);
    }

    void select(int id) {
        if (hover == id) return;
        hover = id;
        refresh();
    }

    void choose(int id) {
        if (!id) return;
        bool hidden = app.hidden();
        hover = pressedButton = 0;
        app.choose(id);
        refreshStrip = true;
        if (app.quitting()) {
            gtk_main_quit();
            return;
        }
        if (app.closeRequested())
            gtk_widget_hide(panel);
        else
            refresh();
        tray.refresh(app);
        if (hidden != app.hidden()) {
            if (frameTimer) g_source_remove(frameTimer);
            frameTimer = g_timeout_add(1, frame, this);
        }
    }

    static gboolean drawPanel(GtkWidget *widget, cairo_t *cr, Desktop *self) {
        if (self->page) {
            cairo_scale(cr, self->scale, self->scale);
            paint(cr, self->page->background);
            paintText(widget, cr, self->page->texts);
            ++self->panelDraws;
        }
        return TRUE;
    }

    static gboolean key(GtkWidget *, GdkEventKey *event, Desktop *self) {
        switch (event->keyval) {
        case GDK_KEY_Escape:
            gtk_widget_hide(self->panel);
            return TRUE;
        case GDK_KEY_BackSpace:
            self->hover = 0;
            self->app.back();
            self->refresh();
            return TRUE;
        case GDK_KEY_Return:
        case GDK_KEY_KP_Enter:
        case GDK_KEY_space:
            self->choose(self->hover);
            return TRUE;
        case GDK_KEY_Tab:
        case GDK_KEY_ISO_Left_Tab:
        case GDK_KEY_Up:
        case GDK_KEY_Left:
        case GDK_KEY_Down:
        case GDK_KEY_Right: {
            bool reverse = event->keyval == GDK_KEY_Up || event->keyval == GDK_KEY_Left ||
                           event->keyval == GDK_KEY_ISO_Left_Tab || (event->state & GDK_SHIFT_MASK);
            auto &buttons = self->page->buttons;
            if (buttons.empty()) return TRUE;
            auto it = std::find_if(buttons.begin(), buttons.end(),
                                   [self](const Button &b) { return b.id == self->hover; });
            if (reverse) {
                if (it == buttons.begin()) it = buttons.end();
                --it;
            } else if (it == buttons.end() || ++it == buttons.end())
                it = buttons.begin();
            self->select(it->id);
            return TRUE;
        }
        default:
            return FALSE;
        }
    }

    int button(double x, double y) const { return page->hit(int(x / scale), int(y / scale)); }

    static gboolean panelClick(GtkWidget *, GdkEventButton *event, Desktop *self) {
        if (event->button != GDK_BUTTON_PRIMARY) return FALSE;
        int id = self->button(event->x, event->y);
        if (event->type == GDK_BUTTON_PRESS) self->pressedButton = id;
        if (event->type == GDK_BUTTON_RELEASE) {
            if (id && id == self->pressedButton) self->choose(id);
            self->pressedButton = 0;
        }
        return TRUE;
    }

    static gboolean bodyClick(GtkWidget *, GdkEventButton *event, Desktop *self) {
        if (event->type == GDK_BUTTON_PRESS) {
            auto &sprite = self->app.whale();
            if (!sprite.hit(int(event->x), int(event->y))) return FALSE;
            if (event->button == GDK_BUTTON_PRIMARY && (event->state & GDK_MOD1_MASK)) {
                self->pressed = true;
                self->moving = false;
                self->startX = int(event->x_root);
                self->startY = int(event->y_root);
                self->offsetX = sprite.image.w / 2 - int(event->x);
                self->offsetY = sprite.image.h / 2 - int(event->y);
            } else if (event->button == GDK_BUTTON_PRIMARY || event->button == GDK_BUTTON_SECONDARY) {
                self->show(int(event->x_root), int(event->y_root));
            }
        } else if (event->type == GDK_2BUTTON_PRESS && self->pressed) {
            self->pressed = false;
            if (self->feedTimer) g_source_remove(self->feedTimer);
            self->feedTimer = 0;
            self->app.jump();
        } else if (event->type == GDK_BUTTON_RELEASE && self->pressed &&
                   event->button == GDK_BUTTON_PRIMARY) {
            self->pressed = false;
            if (self->moving) {
                self->app.drag(int(event->x_root) + self->offsetX, int(event->y_root) + self->offsetY);
            } else {
                gint delay = 250;
                g_object_get(gtk_settings_get_default(), "gtk-double-click-time", &delay, nullptr);
                if (self->feedTimer) g_source_remove(self->feedTimer);
                self->feedTimer = g_timeout_add(
                    delay,
                    [](gpointer data) -> gboolean {
                        auto *desktop = static_cast<Desktop *>(data);
                        desktop->feedTimer = 0;
                        desktop->app.feed();
                        return G_SOURCE_REMOVE;
                    },
                    self);
            }
        }
        return TRUE;
    }

    static gboolean bodyMotion(GtkWidget *widget, GdkEventMotion *event, Desktop *self) {
        if (!self->pressed || !(event->state & GDK_BUTTON1_MASK)) return FALSE;
        int x = int(event->x_root), y = int(event->y_root);
        if (self->moving || gtk_drag_check_threshold(widget, self->startX, self->startY, x, y)) {
            self->moving = true;
            self->app.drag(x + self->offsetX, y + self->offsetY);
        }
        return TRUE;
    }

    static void activate(GtkStatusIcon *, Desktop *self) { self->showNearPointer(true); }
    static void popup(GtkStatusIcon *, guint, guint, Desktop *self) {
        self->showNearPointer(true);
        self->app.quickMenu();
        self->refresh();
    }

    static gboolean secondLaunch(gint fd, GIOCondition condition, gpointer data) {
        char buf[4096];
        if ((condition & G_IO_IN) && read(fd, buf, sizeof buf) > 0)
            static_cast<Desktop *>(data)->showNearPointer(false);
        return G_SOURCE_CONTINUE;
    }

    static gboolean frame(gpointer data) {
        auto *self = static_cast<Desktop *>(data);
        double now = seconds();
        // GLib timers use integer milliseconds. Avoid skipping a whole
        // sampling interval on the 1 Hz hidden timer due to rounding.
        bool sample = !self->samples || now - self->lastSample >= 0.999;
        if (sample) {
            self->monitors();
            self->app.metrics(self->metrics.sample(now));
            self->lastSample = now;
            ++self->samples;
        }
        self->input(now, sample);
        self->app.tick(self->lastFrame ? now - self->lastFrame : 1.0 / 60);
        if (self->app.quitting() && !self->host.modal) {
            self->frameTimer = 0;
            gtk_main_quit();
            return G_SOURCE_REMOVE;
        }
        self->lastFrame = now;
        Rect covered = self->visible() ? self->panelBounds : Rect{};
        self->updateBar(sample, covered);
        self->whale.update(self->app.whale(), covered);
        self->food.update(self->app.food(), covered);
        if (self->app.refreshIcon(now) || sample) self->tray.refresh(self->app);
        if (sample && self->visible()) self->refresh();
        int fps = self->app.hidden() ? 1 : std::max(1, self->app.fps());
        auto delay = std::max(1L, std::lround((1.0 / fps - (seconds() - now)) * 1000));
        self->frameTimer = g_timeout_add(guint(delay), frame, self);
        return G_SOURCE_REMOVE;
    }

    static gboolean smokeCheck(gpointer data) {
        auto *self = static_cast<Desktop *>(data);
        self->smokeTimer = 0;
        bool ok = gtk_widget_get_mapped(self->whale.window) && self->whale.draws > 1 &&
                  self->whale.excludes(self->panelBounds) && gtk_widget_get_mapped(self->panel) &&
                  self->panelDraws && self->page && !self->page->buttons.empty() &&
                  !self->page->texts.empty() && self->samples >= 2;
        // At high DPI the panel can cover the entire swimmer. Check for a
        // clickable body at the same location once the panel goes away.
        gtk_widget_hide(self->panel);
        self->whale.update(self->app.whale(), {});
        ok = ok && self->whale.hasBody();
        std::cout << "GTK smoke test " << (ok ? "passed" : "FAILED")
                  << ", whale draws=" << self->whale.draws << ", body mask=" << self->whale.hasBody()
                  << ", panel draws=" << self->panelDraws << ", samples=" << self->samples << '\n';
        self->result = ok ? 0 : 1;
        gtk_main_quit();
        return G_SOURCE_REMOVE;
    }

  public:
    Desktop(App &core, LinuxHost &owner, bool smoke)
        : app(core), host(owner), tray(G_CALLBACK(activate), G_CALLBACK(popup), this), testing(smoke) {
        host.parent = panel;
        int eventBase, errorBase;
        if (XScreenSaverQueryExtension(gdk_x11_display_get_xdisplay(display), &eventBase, &errorBase))
            saver = XScreenSaverAllocInfo();
        g_signal_connect(panel, "hide",
                         G_CALLBACK(+[](GtkWidget *, Desktop *self) { self->app.dismiss(); }), this);
        gdk_window_set_cursor(gtk_widget_get_window(whale.window), pointer);
        g_signal_connect(whale.window, "button-press-event", G_CALLBACK(bodyClick), this);
        g_signal_connect(whale.window, "button-release-event", G_CALLBACK(bodyClick), this);
        g_signal_connect(whale.window, "motion-notify-event", G_CALLBACK(bodyMotion), this);
        auto *w = GTK_WINDOW(panel);
        gtk_window_set_title(w, "Drift");
        gtk_window_set_decorated(w, false);
        gtk_window_set_resizable(w, false);
        gtk_window_set_keep_above(w, true);
        gtk_window_set_skip_taskbar_hint(w, true);
        gtk_window_set_skip_pager_hint(w, true);
        gtk_window_set_type_hint(w, GDK_WINDOW_TYPE_HINT_UTILITY);
        gtk_widget_set_app_paintable(panel, true);
        gtk_widget_add_events(panel, GDK_BUTTON_PRESS_MASK | GDK_BUTTON_RELEASE_MASK |
                                         GDK_POINTER_MOTION_MASK | GDK_LEAVE_NOTIFY_MASK);
        g_signal_connect(
            panel, "configure-event",
            G_CALLBACK(+[](GtkWidget *widget, GdkEventConfigure *event, Desktop *self) -> gboolean {
                auto &bounds = self->panelBounds;
                gtk_window_get_position(GTK_WINDOW(widget), &bounds.x, &bounds.y);
                bounds.w = event->width;
                bounds.h = event->height;
                return FALSE;
            }),
            this);
        g_signal_connect(panel, "draw", G_CALLBACK(drawPanel), this);
        g_signal_connect(panel, "key-press-event", G_CALLBACK(key), this);
        g_signal_connect(panel, "button-press-event", G_CALLBACK(panelClick), this);
        g_signal_connect(panel, "button-release-event", G_CALLBACK(panelClick), this);
        g_signal_connect(panel, "delete-event", G_CALLBACK(gtk_widget_hide_on_delete), nullptr);
        g_signal_connect(panel, "focus-out-event",
                         G_CALLBACK(+[](GtkWidget *widget, GdkEventFocus *, Desktop *self) -> gboolean {
                             if (!self->testing && !self->host.modal) gtk_widget_hide(widget);
                             return FALSE;
                         }),
                         this);
        g_signal_connect(panel, "motion-notify-event",
                         G_CALLBACK(+[](GtkWidget *, GdkEventMotion *event, Desktop *self) -> gboolean {
                             self->select(self->button(event->x, event->y));
                             return TRUE;
                         }),
                         this);
        g_signal_connect(panel, "leave-notify-event",
                         G_CALLBACK(+[](GtkWidget *, GdkEventCrossing *, Desktop *self) -> gboolean {
                             self->select(0);
                             return TRUE;
                         }),
                         this);
    }

    int run(int eventFd, bool showPanel) {
        frame(this);
        if (testing) {
            result = 1;
            if (displays.empty()) return 1;
            auto r = displays.front();
            show(r.x + 3 * r.w / 4, r.y + r.h / 10);
            smokeTimer = g_timeout_add(5000, smokeCheck, this);
        } else {
            reader = g_unix_fd_add(eventFd, G_IO_IN, secondLaunch, this);
            if (showPanel) showNearPointer(false);
        }
        // Leave the event loop normally on logout and release the instance lock.
        auto quit = [](gpointer) -> gboolean {
            gtk_main_quit();
            return G_SOURCE_CONTINUE;
        };
        guint terminate = g_unix_signal_add(SIGTERM, quit, nullptr);
        guint interrupt = g_unix_signal_add(SIGINT, quit, nullptr);
        gtk_main();
        g_source_remove(terminate);
        g_source_remove(interrupt);
        return result;
    }
    ~Desktop() {
        if (saver) XFree(saver);
        if (reader) g_source_remove(reader);
        if (feedTimer) g_source_remove(feedTimer);
        if (frameTimer) g_source_remove(frameTimer);
        if (smokeTimer) g_source_remove(smokeTimer);
        gtk_widget_destroy(panel);
        if (pointer) g_object_unref(pointer);
    }
};

struct TestHome {
    fs::path path;
    ~TestHome() {
        std::error_code ec;
        if (!path.empty()) fs::remove_all(path, ec);
    }
};

int start(int argc, char **argv) {
    std::vector<std::string> args(argv + 1, argv + argc);
    bool smoke = args.size() == 1 && args.front() == "--smoke-test";
    bool show = args.size() == 1 && args.front() == "--show";
    fs::path folder = fs::path(g_get_user_config_dir()) / "drift";
    if(args.size()==3 && args[0]=="--quota-view")return drift::quotaView(args,folder);
    fs::path home = g_get_home_dir();
    if (!smoke && !show) {
        int status = commandLine(args, folder);
        if (status != -1) return status;
    }

    TestHome temporary;
    Instance instance;
    if (smoke) {
        auto *tmp = g_dir_make_tmp("drift-smoke-XXXXXX", nullptr);
        if (!tmp) throw std::runtime_error("Cannot create temporary home for smoke test");
        temporary.path = tmp;
        g_free(tmp);
        home = temporary.path;
        folder = home / ".config/drift";
        fs::create_directories(folder);
    } else if (!instance.acquire(folder))
        return 0;

    g_set_application_name("Drift");
    gdk_set_allowed_backends("x11");
    if (!gtk_init_check(nullptr, nullptr))
        throw std::runtime_error("Drift needs X11 or XWayland. Check DISPLAY and try GDK_BACKEND=x11.");
    if (!gdk_display_supports_input_shapes(gdk_display_get_default()))
        throw std::runtime_error("Drift requires the X Shape extension with input regions.");

    bool korean = g_str_has_prefix(g_get_language_names()[0], "ko");
    LinuxHost host(smoke);
    App app(folder, home, korean, host);
    Desktop desktop(app, host, smoke);
    return desktop.run(instance.events, show);
}
} // namespace

int main(int argc, char **argv) {
    try {
        return drift::finishUpdate(start(argc, argv));
    } catch (const std::exception &error) {
        std::cerr << "Drift: " << error.what() << '\n';
        return 1;
    }
}
