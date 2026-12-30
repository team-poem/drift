// Win32 host. The model, pixel art, controls and preferences live in drift::App.
#ifndef UNICODE
#define UNICODE
#endif
#ifndef _WIN32_WINNT
#define _WIN32_WINNT 0x0a00
#endif
#define WIN32_LEAN_AND_MEAN
#define NOMINMAX
#include <winsock2.h>
#include <ws2tcpip.h>
#include <windows.h>
#include <windowsx.h>
#include <iphlpapi.h>
#include <shellapi.h>
#include <shlobj.h>
#include <shellscalingapi.h>

#include "native.hpp"
#include "sync.hpp"
#include "updates.hpp"
#include <commdlg.h>
#include <wincodec.h>
#include <mmsystem.h>
#include <psapi.h>
#include <wtsapi32.h>
#include <algorithm>
#include <chrono>
#include <cstdio>
#include <cstdlib>
#include <iterator>
#include <map>
#include <stdexcept>

namespace {
using namespace drift;
using Clock = std::chrono::steady_clock;
using Seconds = std::chrono::duration<double>;

constexpr wchar_t dashboardClass[] = L"TeamPoem.Drift.Dashboard";
constexpr wchar_t overlayClass[] = L"TeamPoem.Drift.Overlay";
constexpr UINT trayMessage = WM_APP + 1, showMessage = WM_APP + 2;
constexpr wchar_t runKey[] = L"Software\\Microsoft\\Windows\\CurrentVersion\\Run";
constexpr wchar_t runName[] = L"TeamPoem.Drift";
constexpr UINT trayID = 1;

std::wstring wide(const std::string &s) {
    int count = MultiByteToWideChar(CP_UTF8, 0, s.data(), int(s.size()), nullptr, 0);
    std::wstring result(count, 0);
    if (count) MultiByteToWideChar(CP_UTF8, 0, s.data(), int(s.size()), result.data(), count);
    return result;
}

struct NamePrompt {
    std::wstring initial;
    bool ko;
    std::string value{};
    static INT_PTR CALLBACK dispatch(HWND w, UINT msg, WPARAM wp, LPARAM lp) {
        if (msg == WM_INITDIALOG) {
            auto &prompt = *reinterpret_cast<NamePrompt *>(lp);
            SetWindowLongPtrW(w, DWLP_USER, lp);
            if (prompt.ko) {
                SetWindowTextW(w, L"이름 짓기");
                SetDlgItemTextW(w, IDCANCEL, L"취소");
                SetDlgItemTextW(w, IDOK, L"저장");
            }
            SendDlgItemMessageW(w, 21, EM_SETLIMITTEXT, 24, 0);
            SetDlgItemTextW(w, 21, prompt.initial.c_str());
            SendDlgItemMessageW(w, 21, EM_SETSEL, 0, -1);
            return TRUE;
        }
        if (msg != WM_COMMAND) return FALSE;
        if (LOWORD(wp) == IDOK) {
            auto *self = reinterpret_cast<NamePrompt *>(GetWindowLongPtrW(w, DWLP_USER));
            wchar_t name[25]{};
            char encoded[100]{};
            int n = GetDlgItemTextW(w, 21, name, 25);
            if (self && n &&
                WideCharToMultiByte(CP_UTF8, WC_ERR_INVALID_CHARS, name, n, encoded, 99, nullptr,
                                    nullptr))
                self->value = encoded;
        } else if (LOWORD(wp) != IDCANCEL)
            return FALSE;
        EndDialog(w, LOWORD(wp));
        return TRUE;
    }
};
HFONT textFont(int height, bool bold, bool ko) {
    return CreateFontW(-height, 0, 0, 0, bold ? FW_SEMIBOLD : FW_NORMAL, FALSE, FALSE, FALSE,
                       DEFAULT_CHARSET, OUT_DEFAULT_PRECIS, CLIP_DEFAULT_PRECIS, CLEARTYPE_QUALITY,
                       DEFAULT_PITCH, ko ? L"Malgun Gothic" : L"Segoe UI");
}

struct WindowsHost final : Host {
    bool smoke;
    std::wstring startup;
    explicit WindowsHost(bool testing) : smoke(testing) {
        wchar_t file[MAX_PATH];
        DWORD n = GetModuleFileNameW(nullptr, file, MAX_PATH);
        // The Run key accepts at most 260 characters, including both quotes.
        if (n > 0 && n <= MAX_PATH - 2) startup = std::wstring(L"\"") + file + L"\"";
    }
    HWND parent = nullptr;
    bool modal = false;
    fs::path pickGitFolder(bool ko) override {
        if (smoke) return {};
        HRESULT init = CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED);
        IFileOpenDialog *dialog = nullptr;
        fs::path folder;
        if (SUCCEEDED(init) && SUCCEEDED(CoCreateInstance(CLSID_FileOpenDialog, nullptr,
                CLSCTX_INPROC_SERVER, IID_PPV_ARGS(&dialog)))) {
            dialog->SetTitle(ko ? L"Git 저장소 폴더 선택" : L"Choose a Git repository");
            modal = true;
            IShellItem *item = nullptr;
            if (SUCCEEDED(dialog->SetOptions(FOS_PICKFOLDERS | FOS_FORCEFILESYSTEM |
                                            FOS_DONTADDTORECENT | FOS_NOCHANGEDIR |
                                            FOS_PATHMUSTEXIST)) &&
                SUCCEEDED(dialog->Show(parent)) && SUCCEEDED(dialog->GetResult(&item))) {
                PWSTR value = nullptr;
                if (SUCCEEDED(item->GetDisplayName(SIGDN_FILESYSPATH, &value))) {
                    folder = value;
                    CoTaskMemFree(value);
                }
                item->Release();
            }
            modal = false;
            dialog->Release();
        }
        if (SUCCEEDED(init)) CoUninitialize();
        return folder;
    }
    std::string promptName(const std::string &current, bool ko) override {
        if (smoke) return {};
        NamePrompt dialog{wide(current), ko};
        modal = true;
        DialogBoxParamW(GetModuleHandleW(nullptr), MAKEINTRESOURCEW(20), parent, NamePrompt::dispatch,
                        reinterpret_cast<LPARAM>(&dialog));
        modal = false;
        return dialog.value;
    }
    int savePNG(const Panel &card, bool ko) override;
    void song() override {
        if (!smoke)
            PlaySoundW(reinterpret_cast<LPCWSTR>(whaleSong().data()), nullptr,
                       SND_MEMORY | SND_ASYNC | SND_NODEFAULT);
    }
    int readingWidth(const std::string &text, bool ko) override {
        auto value = wide(text);
        auto primary = MonitorFromPoint({0, 0}, MONITOR_DEFAULTTOPRIMARY);
        UINT dx = 96, dy = 96;
        GetDpiForMonitor(primary, MDT_EFFECTIVE_DPI, &dx, &dy);
        HDC dc = GetDC(nullptr);
        if (!dc) return Host::readingWidth(text, ko);
        auto font = textFont(MulDiv(13, dy, 96), true, ko);
        auto previous = SelectObject(dc, font);
        RECT r{};
        DrawTextW(dc, value.c_str(), int(value.size()), &r, DT_SINGLELINE | DT_NOPREFIX | DT_CALCRECT);
        SelectObject(dc, previous);
        DeleteObject(font);
        ReleaseDC(nullptr, dc);
        return r.right > 0 ? MulDiv(r.right, 96, dx) : Host::readingWidth(text, ko);
    }
    bool license() override {
        wchar_t path[32768];
        DWORD n = GetModuleFileNameW(nullptr, path, DWORD(std::size(path)));
        if (smoke || !n || n >= std::size(path)) return false;
        auto file = fs::path(path).parent_path() / L"LICENSE";
        std::error_code ec;
        if (!fs::is_regular_file(file, ec)) return false;
        wchar_t folder[MAX_PATH];
        UINT length = GetSystemDirectoryW(folder, MAX_PATH);
        if (!length || length >= MAX_PATH) return false;
        auto editor = fs::path(folder) / L"notepad.exe";
        auto argument = L"\"" + file.wstring() + L"\"";
        return reinterpret_cast<INT_PTR>(ShellExecuteW(parent, L"open", editor.c_str(),
                                                       argument.c_str(), nullptr, SW_SHOW)) > 32;
    }
    bool monitor() override {
        wchar_t system[MAX_PATH];
        UINT n = GetSystemDirectoryW(system, MAX_PATH);
        if (smoke || !n || n >= MAX_PATH) return false;
        auto file = fs::path(system) / L"Taskmgr.exe";
        return reinterpret_cast<INT_PTR>(
                   ShellExecuteW(parent, L"open", file.c_str(), nullptr, nullptr, SW_SHOW)) > 32;
    }
    bool testMode() const override { return smoke; }
    bool startsAtLogin() override {
        if (smoke || startup.empty()) return false;
        wchar_t value[MAX_PATH + 1];
        DWORD size = sizeof(value);
        return RegGetValueW(HKEY_CURRENT_USER, runKey, runName, RRF_RT_REG_SZ, nullptr, value, &size) ==
                   ERROR_SUCCESS &&
               CompareStringOrdinal(value, -1, startup.c_str(), -1, TRUE) == CSTR_EQUAL;
    }
    bool setStartsAtLogin(bool on) override {
        if (smoke || startup.empty()) return false;
        if (on)
            return RegSetKeyValueW(HKEY_CURRENT_USER, runKey, runName, REG_SZ, startup.c_str(),
                                   DWORD((startup.size() + 1) * sizeof(wchar_t))) == ERROR_SUCCESS;
        LSTATUS status = RegDeleteKeyValueW(HKEY_CURRENT_USER, runKey, runName);
        return status == ERROR_SUCCESS || status == ERROR_FILE_NOT_FOUND;
    }
    void openReleases() override {
        if (!smoke)
            ShellExecuteW(nullptr, L"open", L"https://github.com/team-poem/drift/releases/latest",
                          nullptr, nullptr, SW_SHOWNORMAL);
    }
};

struct Counters {
    static std::uint64_t time(FILETIME f) {
        return (std::uint64_t(f.dwHighDateTime) << 32) | f.dwLowDateTime;
    }
    std::uint64_t idle = 0, total = 0;
    struct Bytes {
        std::uint64_t received, sent;
    };
    std::map<ULONG64, Bytes> previous;

    Stats sample(double elapsed) {
        Stats stats;
        FILETIME i, k, u;
        if (GetSystemTimes(&i, &k, &u)) {
            // The kernel time returned by Windows already includes idle time.
            auto all = time(k) + time(u);
            if (total && all > total && time(i) >= idle)
                stats.cpu = std::max(0., 1. - double(time(i) - idle) / double(all - total));
            idle = time(i);
            total = all;
        }
        MEMORYSTATUSEX mem{};
        mem.dwLength = sizeof(mem);
        if (GlobalMemoryStatusEx(&mem) && mem.ullTotalPhys) {
            stats.memory = 1. - double(mem.ullAvailPhys) / mem.ullTotalPhys;
            stats.totalGiB = double(mem.ullTotalPhys) / (1024 * 1024 * 1024);
        }

        PERFORMANCE_INFORMATION info{};
        if (GetPerformanceInfo(&info, sizeof(info)))
            stats.cacheGiB = double(info.SystemCache) * info.PageSize / 1073741824.;
        // Match counters by interface, since adapters can disappear or reset.
        // Skip VPNs when their underlying hardware is already represented.
        std::map<ULONG64, Bytes> current;
        MIB_IF_TABLE2 *table = nullptr;
        if (GetIfTable2(&table) == NO_ERROR) {
            for (ULONG n = 0; n < table->NumEntries; ++n) {
                auto &row = table->Table[n];
                if (row.OperStatus != IfOperStatusUp ||
                    !row.InterfaceAndOperStatusFlags.HardwareInterface ||
                    row.Type == IF_TYPE_SOFTWARE_LOOPBACK || row.Type == IF_TYPE_TUNNEL)
                    continue;
                auto id = row.InterfaceLuid.Value;
                current[id] = {row.InOctets, row.OutOctets};
                auto prior = previous.find(id);
                if (prior == previous.end() || elapsed <= 0 || elapsed >= 4) {
                    stats.networkReset = true;
                    continue;
                }
                auto old = prior->second;
                if (row.InOctets < old.received || row.OutOctets < old.sent) {
                    stats.networkReset = true;
                    continue;
                }
                stats.down += (row.InOctets - old.received) / elapsed;
                stats.up += (row.OutOctets - old.sent) / elapsed;
            }
            FreeMibTable(table);
        }
        stats.networkReset |= current.size() != previous.size();
        if (stats.networkReset) stats.down = stats.up = 0;
        previous.swap(current);
        return stats;
    }
};

BITMAPINFO description(int w, int h) {
    BITMAPINFO info{};
    info.bmiHeader.biSize = sizeof(BITMAPINFOHEADER);
    info.bmiHeader.biWidth = w;
    info.bmiHeader.biHeight = -h;
    info.bmiHeader.biPlanes = 1;
    info.bmiHeader.biBitCount = 32;
    info.bmiHeader.biCompression = BI_RGB;
    return info;
}

// DIB sections use the same top-down premultiplied BGRA layout as Image.
struct Bitmap {
    HDC dc = CreateCompatibleDC(nullptr);
    HBITMAP bitmap = nullptr;
    HGDIOBJ original = nullptr;
    int w = 0, h = 0;
    Color *pixels = nullptr;
    Bitmap() = default;
    Bitmap(const Bitmap &) = delete;
    Bitmap &operator=(const Bitmap &) = delete;
    ~Bitmap() {
        if (original) SelectObject(dc, original);
        if (bitmap) DeleteObject(bitmap);
        if (dc) DeleteDC(dc);
    }
    void size(int width, int height) {
        if (width == w && height == h && bitmap) return;
        auto info = description(width, height);
        void *data = nullptr;
        auto next = CreateDIBSection(dc, &info, DIB_RGB_COLORS, &data, nullptr, 0);
        if (!dc || !next) throw std::runtime_error("Could not allocate a drawing surface.");
        auto old = SelectObject(dc, next);
        if (bitmap)
            DeleteObject(bitmap);
        else
            original = old;
        bitmap = next;
        w = width;
        h = height;
        pixels = static_cast<Color *>(data);
    }
};

unsigned render(Bitmap &canvas, const Panel &panel, bool ko) {
    unsigned textDraws = 0;
    auto &bg = panel.background;
    auto info = description(bg.w, bg.h);
    HDC dc = canvas.dc;
    SetStretchBltMode(dc, COLORONCOLOR);
    if (StretchDIBits(dc, 0, 0, canvas.w, canvas.h, 0, 0, bg.w, bg.h, bg.pixels.data(), &info,
                      DIB_RGB_COLORS, SRCCOPY) <= 0)
        throw std::runtime_error("Could not draw the dashboard.");
    // Draw the text at native device resolution after scaling the pixel art.
    SetBkMode(dc, TRANSPARENT);
    auto x = [&](int v) { return MulDiv(v, canvas.w, bg.w); };
    auto y = [&](int v) { return MulDiv(v, canvas.h, bg.h); };
    std::map<int, HFONT> fonts;
    for (auto &t : panel.texts) {
        if (t.value.empty()) continue;
        auto &font = fonts[t.size * 2 + int(t.bold)];
        if (!font) font = textFont(y(t.size), t.bold, ko);
        auto previous = SelectObject(dc, font);
        auto c = t.rgb;
        SetTextColor(dc, RGB(c >> 16, c >> 8, c));
        auto b = t.bounds;
        RECT rect{x(b.x), y(b.y), x(b.x + b.w), y(b.y + b.h)};
        UINT align = t.align == 2 ? DT_RIGHT : t.align == 1 ? DT_CENTER : DT_LEFT;
        auto value = wide(t.value);
        if (DrawTextW(dc, value.c_str(), int(value.size()), &rect,
                      DT_SINGLELINE | DT_NOPREFIX | DT_VCENTER | DT_END_ELLIPSIS | align))
            ++textDraws;
        SelectObject(dc, previous);
    }
    for (auto &entry : fonts)
        DeleteObject(entry.second);
    GdiFlush();
    return textDraws;
}

// The card is composed locally, with all text drawn using the same font as the dashboard.
int WindowsHost::savePNG(const Panel &card, bool ko) {
    if (smoke) return 0;
    wchar_t path[32768] = L"Drift.png";
    OPENFILENAMEW dialog{};
    dialog.lStructSize = sizeof(dialog);
    dialog.hwndOwner = parent;
    dialog.lpstrFile = path;
    dialog.nMaxFile = DWORD(std::size(path));
    dialog.lpstrDefExt = L"png";
    dialog.lpstrFilter = L"PNG (*.png)\0*.png\0";
    dialog.lpstrTitle = ko ? L"프로필 카드 저장" : L"Save profile card";
    dialog.Flags = OFN_PATHMUSTEXIST | OFN_OVERWRITEPROMPT | OFN_NOCHANGEDIR;
    modal = true;
    BOOL chosen = GetSaveFileNameW(&dialog);
    modal = false;
    if (!chosen) return CommDlgExtendedError() ? -1 : 0;
    Bitmap canvas;
    canvas.size(card.background.w, card.background.h);
    render(canvas, card, ko);
    HRESULT init = CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED);
    IWICImagingFactory *factory = nullptr;
    IWICStream *stream = nullptr;
    IWICBitmapEncoder *encoder = nullptr;
    IWICBitmapFrameEncode *frame = nullptr;
    WICPixelFormatGUID format = GUID_WICPixelFormat32bppBGRA;
    for (int i = 0; i < canvas.w * canvas.h; ++i)
        canvas.pixels[i] |= 0xff000000;
    bool ok = SUCCEEDED(CoCreateInstance(CLSID_WICImagingFactory, nullptr, CLSCTX_INPROC_SERVER,
                                         IID_PPV_ARGS(&factory))) &&
              SUCCEEDED(factory->CreateStream(&stream)) &&
              SUCCEEDED(stream->InitializeFromFilename(path, GENERIC_WRITE)) &&
              SUCCEEDED(factory->CreateEncoder(GUID_ContainerFormatPng, nullptr, &encoder)) &&
              SUCCEEDED(encoder->Initialize(stream, WICBitmapEncoderNoCache)) &&
              SUCCEEDED(encoder->CreateNewFrame(&frame, nullptr)) &&
              SUCCEEDED(frame->Initialize(nullptr)) && SUCCEEDED(frame->SetSize(canvas.w, canvas.h)) &&
              SUCCEEDED(frame->SetPixelFormat(&format)) && format == GUID_WICPixelFormat32bppBGRA &&
              SUCCEEDED(frame->WritePixels(canvas.h, canvas.w * 4, canvas.w * canvas.h * 4,
                                           reinterpret_cast<BYTE *>(canvas.pixels))) &&
              SUCCEEDED(frame->Commit()) && SUCCEEDED(encoder->Commit());
    if (frame) frame->Release();
    if (encoder) encoder->Release();
    if (stream) stream->Release();
    if (factory) factory->Release();
    if (SUCCEEDED(init)) CoUninitialize();
    return ok ? 1 : -1;
}

struct Layer : Bitmap {
    HWND window = nullptr;
    void hide() {
        if (IsWindowVisible(window)) ShowWindow(window, SW_HIDE);
    }
    void present(const Surface &surface, HWND dashboard) {
        POINT dst{surface.x, surface.y}, src{};
        SIZE dimensions{w, h};
        BLENDFUNCTION blend{AC_SRC_OVER, 0, 255, AC_SRC_ALPHA};
        if (!UpdateLayeredWindow(window, nullptr, &dst, &dimensions, dc, &src, 0, &blend, ULW_ALPHA))
            throw std::runtime_error("Could not draw a transparent window.");
        if (!IsWindowVisible(window))
            SetWindowPos(window,
                         IsWindowVisible(dashboard) && !IsIconic(dashboard) ? dashboard : HWND_TOPMOST,
                         0, 0, 0, 0, SWP_NOACTIVATE | SWP_NOMOVE | SWP_NOSIZE | SWP_SHOWWINDOW);
    }
    void display(const Surface &surface, HWND dashboard) {
        if (!surface.visible) return hide();
        size(surface.image.w, surface.image.h);
        std::copy(surface.image.pixels.begin(), surface.image.pixels.end(), pixels);
        present(surface, dashboard);
    }
};

HICON trayImage(const Image &icon) {
    if (icon.w <= 0 || icon.h <= 0) return nullptr;
    Bitmap b;
    b.size(icon.w, icon.h);
    std::copy(icon.pixels.begin(), icon.pixels.end(), b.pixels);
    std::vector<WORD> mask(((icon.w + 15) / 16) * icon.h, 0);
    ICONINFO spec{};
    spec.fIcon = TRUE;
    spec.hbmMask = CreateBitmap(icon.w, icon.h, 1, 1, mask.data());
    spec.hbmColor = b.bitmap;
    SelectObject(b.dc, b.original); // CreateIconIndirect requires unselected bitmaps.
    HICON result = CreateIconIndirect(&spec);
    DeleteObject(spec.hbmMask);
    return result;
}

BOOL CALLBACK collectMonitor(HMONITOR monitor, HDC, LPRECT, LPARAM data) {
    auto &areas = *reinterpret_cast<std::vector<Rect> *>(data);
    MONITORINFO info{};
    info.cbSize = sizeof(info);
    if (GetMonitorInfoW(monitor, &info)) {
        RECT work = info.rcWork;
        Rect area{int(work.left), int(work.top), int(work.right - work.left),
                  int(work.bottom - work.top)};
        if (area.w > 0 && area.h > 0)
            areas.insert((info.dwFlags & MONITORINFOF_PRIMARY) ? areas.begin() : areas.end(), area);
    }
    return TRUE;
}

bool held(int key) {
    return (GetKeyState(key) & 0x8000) != 0;
}

struct Desktop {
    HINSTANCE instance;
    WindowsHost host;
    App app;
    Counters counters;
    Layer whale, decorations, food, strip;
    ActivityClock activity;
    Rect barBounds{};
    Surface bar;
    bool redrawBar = true, locked = false, mirrored = false;
    bool clonedOutputs() const {
        UINT32 paths = 0, modes = 0;
        if (GetDisplayConfigBufferSizes(QDC_ONLY_ACTIVE_PATHS, &paths, &modes) != ERROR_SUCCESS ||
            paths < 2)
            return false;
        std::vector<DISPLAYCONFIG_PATH_INFO> links(paths);
        std::vector<DISPLAYCONFIG_MODE_INFO> details(modes);
        if (QueryDisplayConfig(QDC_ONLY_ACTIVE_PATHS, &paths, links.data(), &modes, details.data(),
                               nullptr) != ERROR_SUCCESS)
            return false;
        for (UINT32 i = 0; i < paths; ++i) {
            auto &a = links[i].sourceInfo;
            for (UINT32 j = 0; j < i; ++j) {
                auto &b = links[j].sourceInfo;
                if (a.id == b.id && a.adapterId.HighPart == b.adapterId.HighPart &&
                    a.adapterId.LowPart == b.adapterId.LowPart)
                    return true;
            }
        }
        return false;
    }
    void updateBar() {
        bool redraw = redrawBar;
        if (redraw) {
            redrawBar = false;
            auto &reading = app.readings();
            barBounds = {};
            if (reading.background.w) {
                MONITORINFO monitor{};
                monitor.cbSize = sizeof(monitor);
                auto primary = MonitorFromPoint({0, 0}, MONITOR_DEFAULTTOPRIMARY);
                if (GetMonitorInfoW(primary, &monitor)) {
                    auto r = monitor.rcWork;
                    UINT dx = 96, dy = 96;
                    GetDpiForMonitor(primary, MDT_EFFECTIVE_DPI, &dx, &dy);
                    int w = MulDiv(reading.background.w, dx, 96),
                        h = MulDiv(reading.background.h, dy, 96);
                    barBounds = statusRect(
                        app.corner(),
                        {int(r.left), int(r.top), int(r.right - r.left), int(r.bottom - r.top)}, w, h);
                    bar.x = barBounds.x;
                    bar.y = barBounds.y;
                    app.anchor(bar.x + MulDiv(16, dx, 96), bar.y + h / 2);
                    strip.size(w, h);
                    render(strip, reading, app.korean());
                    // GDI clears the alpha byte when painting text.
                    for (int i = 0; i < w * h; ++i)
                        if (strip.pixels[i]) strip.pixels[i] |= 0xff000000;
                }
            }
        }
        RECT panel{};
        if (IsWindowVisible(dashboard)) GetWindowRect(dashboard, &panel);
        bool show = barBounds.w && app.corner() != 4 &&
                    !obscures(barBounds, activity.sample,
                              {int(panel.left), int(panel.top), int(panel.right - panel.left),
                               int(panel.bottom - panel.top)});
        if (!show)
            strip.hide();
        else if (redraw || !IsWindowVisible(strip.window))
            strip.present(bar, dashboard);
    }
    HWND dashboard = nullptr;
    Bitmap canvas;
    const Panel *page = nullptr;
    std::vector<Rect> workAreas;
    int hover = 0, pressed = 0;
    UINT taskbarCreated = RegisterWindowMessageW(L"TaskbarCreated");
    NOTIFYICONDATAW tray{};
    bool installed = false, version4 = false;
    bool fastFrame = false;
    unsigned bodyFrames = 0, panelPaints = 0, textDraws = 0, samples = 0;

    bool holding = false, alt = false, moved = false, doubleClick = false;
    POINT down{}, grabbed{};
    ULONGLONG feedAt = 0;

    Desktop(HINSTANCE module, bool smoke, const fs::path &folder, const fs::path &home)
        : instance(module), host(smoke),
          app(folder, home, PRIMARYLANGID(GetUserDefaultUILanguage()) == LANG_KOREAN, host) {}
    ~Desktop() {
        if (dashboard) WTSUnRegisterSessionNotification(dashboard);
        if (installed) Shell_NotifyIconW(NIM_DELETE, &tray);
        for (HWND w : {whale.window, decorations.window, food.window, strip.window, dashboard})
            if (w) DestroyWindow(w);
    }

    static LRESULT CALLBACK dispatch(HWND w, UINT msg, WPARAM wp, LPARAM lp) {
        auto *self = reinterpret_cast<Desktop *>(GetWindowLongPtrW(w, GWLP_USERDATA));
        if (!self) return DefWindowProcW(w, msg, wp, lp);
        try {
            if (w == self->dashboard) return self->panelMessage(msg, wp, lp);
            return self->overlayMessage(w, msg, wp, lp);
        } catch (...) {
            // Never propagate C++ exceptions through the system callback.
            PostQuitMessage(1);
            return 0;
        }
    }
    HWND window(DWORD extra, LPCWSTR type) {
        HWND w = CreateWindowExW(WS_EX_TOPMOST | WS_EX_TOOLWINDOW | extra, type, L"Drift", WS_POPUP, 0,
                                 0, 1, 1, nullptr, nullptr, instance, nullptr);
        if (!w) throw std::runtime_error("Could not create Drift window.");
        SetWindowLongPtrW(w, GWLP_USERDATA, reinterpret_cast<LONG_PTR>(this));
        return w;
    }
    void create() {
        WNDCLASSW wc{};
        wc.hInstance = instance;
        wc.lpfnWndProc = dispatch;
        wc.hCursor = LoadCursorW(nullptr, IDC_ARROW);
        wc.hIcon = LoadIconW(instance, MAKEINTRESOURCEW(1));
        wc.lpszClassName = host.smoke ? L"TeamPoem.Drift.Test" : dashboardClass;
        if (!RegisterClassW(&wc)) throw std::runtime_error("Could not register dashboard.");
        dashboard = window(0, wc.lpszClassName);
        wc.lpszClassName = overlayClass;
        wc.hCursor = LoadCursorW(nullptr, IDC_HAND);
        if (!RegisterClassW(&wc)) throw std::runtime_error("Could not register whale.");
        constexpr DWORD overlay = WS_EX_LAYERED | WS_EX_NOACTIVATE;
        decorations.window = window(overlay | WS_EX_TRANSPARENT, overlayClass);
        whale.window = window(overlay, overlayClass);
        food.window = window(overlay | WS_EX_TRANSPARENT, overlayClass);
        strip.window = window(overlay | WS_EX_TRANSPARENT, overlayClass);
        host.parent = dashboard;
        WTSRegisterSessionNotification(dashboard, NOTIFY_FOR_THIS_SESSION);
        tray.cbSize = sizeof(tray);
        tray.hWnd = dashboard;
        tray.uID = trayID;
        tray.uCallbackMessage = trayMessage;
        monitors();
    }

    void monitors() {
        mirrored = clonedOutputs();
        std::vector<Rect> areas;
        EnumDisplayMonitors(nullptr, nullptr, collectMonitor, reinterpret_cast<LPARAM>(&areas));
        auto same = [](Rect a, Rect b) { return a.x == b.x && a.y == b.y && a.w == b.w && a.h == b.h; };
        // WM_SETTINGCHANGE also arrives for unrelated preference changes.
        // Don't reset a meal or jump unless the work areas actually changed.
        if (areas.empty() ||
            std::equal(areas.begin(), areas.end(), workAreas.begin(), workAreas.end(), same))
            return;
        workAreas.swap(areas);
        app.displays(workAreas);
        fastFrame = true;
    }

    void overlays() {
        const Surface &s = app.whale();
        // Windows passes clicks through a layered window at zero alpha. Keep
        // companions and effects on a separate mouse-transparent layer: using
        // HTTRANSPARENT alone would only forward clicks within our own thread.
        if (!s.visible || s.hits.empty()) {
            whale.hide();
            decorations.display(s, dashboard);
        } else {
            whale.size(s.image.w, s.image.h);
            decorations.size(s.image.w, s.image.h);
            bool body = false, other = false;
            for (size_t i = 0; i < s.image.pixels.size(); ++i) {
                Color c = s.image.pixels[i];
                whale.pixels[i] = s.hits[i] ? c : 0;
                decorations.pixels[i] = s.hits[i] ? 0 : c;
                body |= (whale.pixels[i] >> 24) != 0;
                other |= (decorations.pixels[i] >> 24) != 0;
            }
            if (other)
                decorations.present(s, dashboard);
            else
                decorations.hide();
            if (body) {
                whale.present(s, dashboard);
                if (host.smoke && IsWindowVisible(whale.window)) ++bodyFrames;
            } else
                whale.hide();
        }
        food.display(app.food(), dashboard);
    }

    void updateTray() {
        if (host.smoke) return;
        auto tip = wide(app.tooltip());
        lstrcpynW(tray.szTip, tip.c_str(), int(std::size(tray.szTip)));
        HICON icon = trayImage(app.icon());
        tray.hIcon = icon ? icon : LoadIconW(instance, MAKEINTRESOURCEW(1));
        tray.uFlags = NIF_MESSAGE | NIF_ICON | NIF_TIP | NIF_SHOWTIP;
        if (installed) installed = Shell_NotifyIconW(NIM_MODIFY, &tray) != FALSE;
        if (!installed && Shell_NotifyIconW(NIM_ADD, &tray)) {
            installed = true;
            tray.uVersion = NOTIFYICON_VERSION_4;
            version4 = Shell_NotifyIconW(NIM_SETVERSION, &tray) != FALSE;
        }
        if (icon) DestroyIcon(icon);
        tray.hIcon = nullptr;
    }

    // Anchor both entry points at the tray. With no tray, use the lower right
    // corner of the pointer's display. Keep the full panel in the work area.
    void placePanel() {
        NOTIFYICONIDENTIFIER id{};
        id.cbSize = sizeof(id);
        id.hWnd = dashboard;
        id.uID = trayID;
        RECT icon{};
        POINT anchor{};
        bool found = installed && SUCCEEDED(Shell_NotifyIconGetRect(&id, &icon));
        if (found)
            anchor = {(icon.left + icon.right) / 2, (icon.top + icon.bottom) / 2};
        else if (!host.smoke)
            GetCursorPos(&anchor);
        auto monitor = MonitorFromPoint(anchor, MONITOR_DEFAULTTONEAREST);
        MONITORINFO info{};
        info.cbSize = sizeof(info);
        if (!GetMonitorInfoW(monitor, &info)) throw std::runtime_error("Could not locate the display.");
        auto r = info.rcWork;
        if (!found) anchor = {r.right, r.bottom};
        UINT dpi = 96, vertical = 96;
        GetDpiForMonitor(monitor, MDT_EFFECTIVE_DPI, &dpi, &vertical);
        int gap = MulDiv(8, int(dpi), 96);
        int w = r.right - r.left - gap * 2, h = r.bottom - r.top - gap * 2;
        double scale = std::min({dpi / 96., double(w) / panelW, double(h) / panelH});
        int width = int(panelW * scale), height = int(panelH * scale);
        canvas.size(width, height);
        int x = std::clamp(int(anchor.x) - width / 2, int(r.left) + gap, int(r.right) - width - gap);
        int y = std::clamp(int(anchor.y) - height, int(r.top) + gap, int(r.bottom) - height - gap);
        SetWindowPos(dashboard, HWND_TOPMOST, x, y, width, height, SWP_NOACTIVATE);
    }

    void renderPanel() {
        page = &app.panel(hover);
        textDraws += render(canvas, *page, app.korean());
        InvalidateRect(dashboard, nullptr, FALSE);
    }

    void showPanel(bool quick = false) {
        app.overview();
        if (quick) app.quickMenu();
        hover = pressed = 0;
        placePanel();
        renderPanel();
        ShowWindow(dashboard, SW_SHOW);
        SetForegroundWindow(dashboard);
        SetFocus(dashboard);
        UpdateWindow(dashboard);
    }

    void dismiss() {
        app.dismiss();
        if (GetCapture() == dashboard) ReleaseCapture();
        ShowWindow(dashboard, SW_HIDE);
    }

    void choose(int button) {
        if (!button) return;
        app.choose(button);
        redrawBar = true;
        if (app.hidden()) feedAt = 0;
        fastFrame = true;
        hover = 0;
        if (app.closeRequested())
            dismiss();
        else if (!app.quitting())
            renderPanel();
    }

    int hit(LPARAM lp) const {
        int x = GET_X_LPARAM(lp), y = GET_Y_LPARAM(lp);
        if (!page || x < 0 || y < 0 || x >= canvas.w || y >= canvas.h) return 0;
        return page->hit(x * panelW / canvas.w, y * panelH / canvas.h);
    }

    void navigate(WPARAM key) {
        if (key == VK_ESCAPE) return dismiss();
        if (key == VK_BACK) {
            app.back();
            hover = 0;
            return renderPanel();
        }
        if (key == VK_RETURN || key == VK_SPACE) return choose(hover);
        if (!page || page->buttons.empty()) return;
        auto &buttons = page->buttons;
        bool prev = key == VK_UP || key == VK_LEFT || (key == VK_TAB && held(VK_SHIFT));
        if (!prev && key != VK_TAB && key != VK_DOWN && key != VK_RIGHT) return;
        auto index = std::find_if(buttons.begin(), buttons.end(),
                                  [&](const Button &b) { return b.id == hover; });
        if (prev) {
            if (index == buttons.begin()) index = buttons.end();
            --index;
        } else if (index == buttons.end() || ++index == buttons.end())
            index = buttons.begin();
        hover = index->id;
        renderPanel();
    }

    LRESULT panelMessage(UINT msg, WPARAM wp, LPARAM lp) {
        if (taskbarCreated && msg == taskbarCreated) {
            // A periodic refresh may already have added the icon to the new shell.
            updateTray();
            return 0;
        }
        switch (msg) {
        case trayMessage: {
            UINT event = LOWORD(lp);
            if (event == NIN_SELECT || event == NIN_KEYSELECT || event == WM_CONTEXTMENU ||
                (!version4 && (event == WM_LBUTTONUP || event == WM_RBUTTONUP)))
                showPanel(event == WM_CONTEXTMENU || event == WM_RBUTTONUP);
            return 0;
        }
        case WM_WTSSESSION_CHANGE:
            if (wp == WTS_SESSION_LOCK || wp == WTS_SESSION_UNLOCK) locked = wp == WTS_SESSION_LOCK;
            fastFrame = true;
            return 0;
        case showMessage:
            showPanel();
            return 0;
        case WM_CLOSE:
            dismiss();
            return 0;
        case WM_ENDSESSION:
            if (wp) PostQuitMessage(0);
            return 0;
        case WM_ACTIVATE:
            if (LOWORD(wp) == WA_INACTIVE && IsWindowVisible(dashboard) && !host.smoke && !host.modal)
                dismiss();
            return 0;
        case WM_KEYDOWN:
            navigate(wp);
            return 0;
        case WM_MOUSEMOVE: {
            TRACKMOUSEEVENT track{sizeof(track), TME_LEAVE, dashboard, 0};
            TrackMouseEvent(&track);
            int id = hit(lp);
            SetCursor(LoadCursorW(nullptr, id ? IDC_HAND : IDC_ARROW));
            if (hover != id) {
                hover = id;
                renderPanel();
            }
            return 0;
        }
        case WM_MOUSELEAVE:
            if (hover) {
                hover = 0;
                renderPanel();
            }
            return 0;
        case WM_LBUTTONDOWN:
            pressed = hit(lp);
            if (pressed) SetCapture(dashboard);
            return 0;
        case WM_LBUTTONUP: {
            int id = pressed;
            if (GetCapture() == dashboard) ReleaseCapture();
            if (id == hit(lp)) choose(id);
            return 0;
        }
        case WM_CAPTURECHANGED:
            pressed = 0;
            return 0;
        case WM_ERASEBKGND:
            return 1;
        case WM_PAINT: {
            PAINTSTRUCT ps{};
            HDC dc = BeginPaint(dashboard, &ps);
            if (canvas.bitmap && BitBlt(dc, 0, 0, canvas.w, canvas.h, canvas.dc, 0, 0, SRCCOPY))
                ++panelPaints;
            EndPaint(dashboard, &ps);
            return 0;
        }
        case WM_DISPLAYCHANGE:
        case WM_SETTINGCHANGE:
            monitors();
            [[fallthrough]];
        case WM_DPICHANGED:
            if (IsWindowVisible(dashboard)) {
                placePanel();
                renderPanel();
            }
            return 0;
        }
        return DefWindowProcW(dashboard, msg, wp, lp);
    }

    void gesture(POINT p, bool release) {
        LONG dx = p.x - down.x, dy = p.y - down.y;
        if (std::abs(dx) > 4 || std::abs(dy) > 4) moved = true;
        if (moved && alt) app.drag(grabbed.x + dx, grabbed.y + dy);
        if (!release) return;
        holding = false;
        if (GetCapture() == whale.window) ReleaseCapture();
        if (moved) return;
        if (!alt)
            showPanel();
        else if (doubleClick)
            app.jump();
        else
            feedAt = GetTickCount64() + GetDoubleClickTime();
    }

    LRESULT overlayMessage(HWND w, UINT msg, WPARAM wp, LPARAM lp) {
        switch (msg) {
        case WM_MOUSEACTIVATE:
            return MA_NOACTIVATE;
        case WM_RBUTTONUP:
            if (w == whale.window && app.whale().hit(GET_X_LPARAM(lp), GET_Y_LPARAM(lp))) showPanel();
            return 0;
        case WM_LBUTTONDOWN: {
            if (w != whale.window) return 0;
            const auto &s = app.whale();
            if (!s.hit(GET_X_LPARAM(lp), GET_Y_LPARAM(lp))) return 0;
            down = {GET_X_LPARAM(lp), GET_Y_LPARAM(lp)};
            ClientToScreen(w, &down);
            grabbed = {s.x + s.image.w / 2, s.y + s.image.h / 2};
            holding = true;
            moved = false;
            alt = held(VK_MENU);
            doubleClick = alt && feedAt && GetTickCount64() <= feedAt;
            if (doubleClick) feedAt = 0;
            SetCapture(w);
            return 0;
        }
        case WM_MOUSEMOVE:
        case WM_LBUTTONUP:
            if (holding && w == whale.window) {
                POINT p{GET_X_LPARAM(lp), GET_Y_LPARAM(lp)};
                ClientToScreen(w, &p);
                gesture(p, msg == WM_LBUTTONUP);
            }
            return 0;
        case WM_CANCELMODE:
        case WM_CAPTURECHANGED:
            if (w == whale.window) holding = false;
            break;
        case WM_CLOSE:
            return 0;
        }
        return DefWindowProcW(w, msg, wp, lp);
    }

    void frame(double dt) {
        // A non-activating window may lose mouse-up outside its bounds. Only
        // poll while processing a gesture that started on the whale's body.
        POINT p{};
        if (holding && GetCursorPos(&p))
            gesture(p, !(GetAsyncKeyState(GetSystemMetrics(SM_SWAPBUTTON) ? VK_RBUTTON : VK_LBUTTON) &
                         0x8000));
        if (feedAt && GetTickCount64() >= feedAt) {
            feedAt = 0;
            app.feed();
        }
        if (GetCursorPos(&p)) {
            LASTINPUTINFO last{sizeof(last), 0};
            double idle = GetLastInputInfo(&last) ? (GetTickCount() - last.dwTime) / 1000. : -1;
            activity.update(GetTickCount64() / 1000., p.x, p.y,
                            holding || ((GetAsyncKeyState(VK_LBUTTON) | GetAsyncKeyState(VK_RBUTTON) |
                                         GetAsyncKeyState(VK_MBUTTON)) & 0x8000),
                            IsWindowVisible(dashboard), idle);
        }
        if (redrawBar) {
            SYSTEM_POWER_STATUS power{};
            activity.sample.charging = !GetSystemPowerStatus(&power) || power.ACLineStatus != 0;
            BOOL animations = TRUE;
            SystemParametersInfoW(SPI_GETCLIENTAREAANIMATION, 0, &animations, 0);
            activity.sample.reduced = !animations;
        }
        activity.sample.suspended = locked || mirrored;
        app.input(activity.sample);
        app.tick(dt);
        updateBar();
        overlays();
    }

    int smokeResult() {
        bool ok = panelPaints && textDraws && bodyFrames > 1 && samples >= 2 &&
                  IsWindowVisible(dashboard) && page && !page->buttons.empty();
        SendMessageW(dashboard, WM_KEYDOWN, VK_TAB, 0);
        ok = ok && hover != 0;
        SendMessageW(dashboard, WM_KEYDOWN, VK_ESCAPE, 0);
        ok = ok && !IsWindowVisible(dashboard);
        std::printf("Win32 smoke test %s, body frames=%u, panel paints=%u, text draws=%u, samples=%u\n",
                    ok ? "passed" : "FAILED", bodyFrames, panelPaints, textDraws, samples);
        return ok ? 0 : 2;
    }

    int run(bool show = false) {
        create();
        app.metrics(counters.sample(0));
        ++samples;
        frame(1. / 60);
        updateTray();
        if (show || host.smoke || !installed) showPanel();
        auto begin = Clock::now(), lastFrame = begin, lastSample = begin;
        while (!app.quitting()) {
            MSG msg;
            while (PeekMessageW(&msg, nullptr, 0, 0, PM_REMOVE)) {
                if (msg.message == WM_QUIT) return host.smoke ? 1 : int(msg.wParam);
                TranslateMessage(&msg);
                DispatchMessageW(&msg);
            }
            if (app.quitting()) break;
            auto now = Clock::now();
            double elapsed = Seconds(now - lastSample).count();
            if (elapsed >= 1) {
                lastSample = now;
                app.metrics(counters.sample(elapsed));
                redrawBar = true;
                ++samples;
                if (IsWindowVisible(dashboard)) renderPanel();
            }
            if (app.refreshIcon(Seconds(now - begin).count()) || elapsed >= 1) updateTray();
            double dt = Seconds(now - lastFrame).count();
            double interval = 1. / std::max(1, app.fps());
            if (dt >= interval || fastFrame) {
                fastFrame = false;
                lastFrame = now;
                frame(dt);
            }
            if (host.smoke && Seconds(now - begin).count() >= 4.5) return smokeResult();
            now = Clock::now();
            double delay = std::min(interval - Seconds(now - lastFrame).count(),
                                    1. - Seconds(now - lastSample).count());
            if (delay > 0 && !fastFrame)
                MsgWaitForMultipleObjectsEx(0, nullptr, DWORD(delay * 1000) + 1, QS_ALLINPUT,
                                            MWMO_INPUTAVAILABLE);
        }
        return host.smoke ? 5 : 0;
    }
};

fs::path specialFolder(int id) {
    wchar_t path[MAX_PATH];
    if (FAILED(SHGetFolderPathW(nullptr, id, nullptr, SHGFP_TYPE_CURRENT, path)))
        throw std::runtime_error("Could not find the current user's profile.");
    return path;
}

struct TemporaryHome {
    fs::path path =
        fs::temp_directory_path() / (L"drift-smoke-" + std::to_wstring(GetCurrentProcessId()) + L"-" +
                                     std::to_wstring(GetTickCount64()));
    TemporaryHome() {
        if (!fs::create_directory(path)) throw std::runtime_error("Could not create test directory.");
    }
    ~TemporaryHome() {
        std::error_code ignored;
        fs::remove_all(path, ignored);
    }
};

int start(HINSTANCE module, const std::vector<std::string> &args, bool smoke) {
    if (smoke) {
        TemporaryHome temp;
        fs::create_directory(temp.path / L"Drift");
        return Desktop(module, true, temp.path / L"Drift", temp.path).run();
    }
    fs::path folder = specialFolder(CSIDL_LOCAL_APPDATA | CSIDL_FLAG_CREATE) / L"Drift";
    if(args.size()==3 && args[0]=="--quota-view")return drift::quotaView(args,folder);
    bool show = args.size() == 1 && args[0] == "--show";
    if (!show) {
        int result = commandLine(args, folder);
        if (result >= 0) return result;
    }

    // Keep the guard for the process lifetime. Launching again is a second
    // route to the controls when the shell has no notification area.
    HANDLE guard = CreateMutexW(nullptr, FALSE, L"Local\\TeamPoem.Drift");
    if (!guard) throw std::runtime_error("Could not obtain a single-instance lock.");
    if (GetLastError() == ERROR_ALREADY_EXISTS) {
        CloseHandle(guard);
        for (int attempt = 0; attempt < 40; ++attempt) {
            if (HWND w = FindWindowW(dashboardClass, nullptr)) {
                DWORD pid = 0;
                GetWindowThreadProcessId(w, &pid);
                AllowSetForegroundWindow(pid);
                return PostMessageW(w, showMessage, 0, 0) ? 0 : 1;
            }
            Sleep(50);
        }
        return 1;
    }
    int status = Desktop(module, false, folder, specialFolder(CSIDL_PROFILE)).run(show);
    CloseHandle(guard);
    return status;
}
} // namespace

int WINAPI wWinMain(HINSTANCE module, HINSTANCE, PWSTR, int) {
    int count = 0;
    LPWSTR *argv = CommandLineToArgvW(GetCommandLineW(), &count);
    if (!argv) return 1;
    std::vector<std::string> args;
    for (int i = 1; i < count; ++i)
        args.push_back(std::filesystem::path(argv[i]).u8string());
    LocalFree(argv);
    if (!args.empty() && AttachConsole(ATTACH_PARENT_PROCESS)) {
        if (GetFileType(GetStdHandle(STD_OUTPUT_HANDLE)) == FILE_TYPE_CHAR)
            freopen("CONOUT$", "w", stdout);
        if (GetFileType(GetStdHandle(STD_ERROR_HANDLE)) == FILE_TYPE_CHAR)
            freopen("CONOUT$", "w", stderr);
    }
    const bool smoke = args.size() == 1 && args[0] == "--smoke-test";
    try {
        return drift::finishUpdate(start(module, args, smoke));
    } catch (const std::exception &e) {
        if (args.empty())
            MessageBoxW(nullptr, wide(e.what()).c_str(), L"Drift", MB_ICONERROR);
        else
            std::fprintf(stderr, "Drift: %s\n", e.what());
        return 1;
    }
}
