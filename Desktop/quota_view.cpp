// Each helper owns one provider profile. Only a validated numeric snapshot crosses the pipe.
#include "sync.hpp"
#ifdef _WIN32
#include <windows.h>
#include <WebView2.h>
#include <nlohmann/json.hpp>
#else
#include <gtk/gtk.h>
#include <dlfcn.h>
#endif

namespace drift {
namespace {
using std::string;
using std::filesystem::path;
const char *sites[] = {"https://cursor.com/dashboard?tab=usage", "https://gemini.google.com/usage",
                       "https://home.qwencloud.com/billing/subscription/token-plan-individual",
                       "https://claude.ai/settings/usage"};
string script, result;
int source;
bool accept(const string &raw) {
    if (raw.size() > 512 || raw.find_first_not_of("0123456789[], -") != string::npos ||
        (webIssue(raw) == QuotaIssue::None && !parseQuota(source, raw).report.recorded))
        return false;
    result = raw;
    return true;
}
#ifdef _WIN32
template <class T, class Arg, const IID &id> struct Callback final : T {
    using Fn = void (*)(Arg);
    Fn callback;
    LONG refs = 1;
    explicit Callback(Fn fn) : callback(fn) {}
    HRESULT STDMETHODCALLTYPE QueryInterface(REFIID riid, void **out) override {
        if (riid != IID_IUnknown && riid != id) {
            *out = nullptr;
            return E_NOINTERFACE;
        }
        *out = static_cast<T *>(this);
        AddRef();
        return S_OK;
    }
    ULONG STDMETHODCALLTYPE AddRef() override { return InterlockedIncrement(&refs); }
    ULONG STDMETHODCALLTYPE Release() override {
        auto r = InterlockedDecrement(&refs);
        if (!r) delete this;
        return r;
    }
    HRESULT STDMETHODCALLTYPE Invoke(HRESULT hr, Arg value) override {
        if (SUCCEEDED(hr) && value)
            callback(value);
        else
            PostQuitMessage(1);
        return S_OK;
    }
};
using Env =
    Callback<ICoreWebView2CreateCoreWebView2EnvironmentCompletedHandler, ICoreWebView2Environment *,
             IID_ICoreWebView2CreateCoreWebView2EnvironmentCompletedHandler>;
using Controller =
    Callback<ICoreWebView2CreateCoreWebView2ControllerCompletedHandler, ICoreWebView2Controller *,
             IID_ICoreWebView2CreateCoreWebView2ControllerCompletedHandler>;
using Eval = Callback<ICoreWebView2ExecuteScriptCompletedHandler, LPCWSTR,
                      IID_ICoreWebView2ExecuteScriptCompletedHandler>;
HWND window;
ICoreWebView2Controller *controller = nullptr;
ICoreWebView2 *view = nullptr;
std::wstring wide(const string &s) {
    return {s.begin(), s.end()};
}
void resized() {
    RECT bounds;
    GetClientRect(window, &bounds);
    if (controller) controller->put_Bounds(bounds);
}
void ready(ICoreWebView2Controller *c) {
    controller = c;
    c->AddRef();
    resized();
    if (FAILED(c->get_CoreWebView2(&view)) || !view) {
        PostQuitMessage(1);
        return;
    }
    ICoreWebView2Settings *settings = nullptr;
    if (SUCCEEDED(view->get_Settings(&settings))) {
        settings->put_IsWebMessageEnabled(FALSE);
        settings->put_AreHostObjectsAllowed(FALSE);
        settings->put_AreDevToolsEnabled(FALSE);
        settings->Release();
    }
    view->Navigate(wide(sites[source - 3]).c_str());
    SetTimer(window, 1, 1500, nullptr);
}
void created(ICoreWebView2Environment *e) {
    auto cb = new Controller(ready);
    if (FAILED(e->CreateCoreWebView2Controller(window, cb))) PostQuitMessage(1);
    cb->Release();
}
void evaluated(LPCWSTR output) {
    std::wstring value = output;
    if (value.size() > 1024) return;
    auto json = nlohmann::json::parse(string(value.begin(), value.end()), nullptr, false);
    if (json.is_string() && accept(json.get<string>())) PostQuitMessage(0);
}
LRESULT CALLBACK events(HWND h, UINT msg, WPARAM w, LPARAM l) {
    if (msg == WM_SIZE) resized();
    if (msg == WM_DESTROY) PostQuitMessage(0);
    if (msg == WM_TIMER && view) {
        auto cb = new Eval(evaluated);
        view->ExecuteScript(wide(script).c_str(), cb);
        cb->Release();
    }
    return DefWindowProcW(h, msg, w, l);
}
void launch(const path &profile, bool login) {
    auto module = GetModuleHandleW(nullptr);
    auto resource = FindResourceW(module, MAKEINTRESOURCEW(90), MAKEINTRESOURCEW(10));
    auto data = LockResource(LoadResource(module, resource));
    DWORD bytes = SizeofResource(module, resource), written = 0;
    if (!data || !bytes) return;
    auto file = profile / (std::to_wstring(GetCurrentProcessId()) + L"-WebView2Loader.dll");
    auto handle = CreateFileW(file.c_str(), GENERIC_WRITE, 0, nullptr, CREATE_NEW,
                              FILE_ATTRIBUTE_NORMAL, nullptr);
    if (handle == INVALID_HANDLE_VALUE) return;
    bool ok = WriteFile(handle, data, bytes, &written, nullptr) && written == bytes;
    CloseHandle(handle);
    if (!ok) return;
    auto dll = LoadLibraryExW(file.c_str(), nullptr, LOAD_LIBRARY_SEARCH_SYSTEM32);
    if (!dll) {
        DeleteFileW(file.c_str());
        return;
    }
    auto start = reinterpret_cast<decltype(&CreateCoreWebView2EnvironmentWithOptions)>(
        GetProcAddress(dll, "CreateCoreWebView2EnvironmentWithOptions"));
    if (!start || FAILED(CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED))) return;
    WNDCLASSW wc{};
    wc.hInstance = module;
    wc.lpszClassName = L"DriftQuota";
    wc.lpfnWndProc = events;
    RegisterClassW(&wc);
    window = CreateWindowW(wc.lpszClassName, L"Drift", WS_OVERLAPPEDWINDOW, CW_USEDEFAULT,
                           CW_USEDEFAULT, 900, 720, nullptr, nullptr, module, nullptr);
    if (!window) return;
    SetWindowTextW(window, wide("Drift - Sign in").c_str());
    if (login) ShowWindow(window, SW_SHOW);
    auto cb = new Env(created);
    auto hr = start(nullptr, (profile / L"session").c_str(), nullptr, cb);
    cb->Release();
    if (SUCCEEDED(hr)) {
        MSG msg;
        while (GetMessageW(&msg, nullptr, 0, 0) > 0) {
            TranslateMessage(&msg);
            DispatchMessageW(&msg);
        }
    }
    if (controller) {
        controller->Close();
        controller->Release();
    }
    if (view) view->Release();
    CoUninitialize();
    FreeLibrary(dll);
    DeleteFileW(file.c_str());
}
#else
void *lib;
template <typename F> F symbol(const char *name) {
    auto ptr = dlsym(lib, name);
    if (!ptr) throw std::runtime_error(name);
    return reinterpret_cast<F>(ptr);
}
void launch(const path &profile, bool login) {
    lib = dlopen("libwebkit2gtk-4.1.so.0", RTLD_NOW | RTLD_LOCAL);
    if (!lib) lib = dlopen("libwebkit2gtk-4.0.so.37", RTLD_NOW | RTLD_LOCAL);
    if (!lib || !gtk_init_check(nullptr, nullptr)) return;
    auto manager = symbol<void *(*)(const char *, ...)>("webkit_website_data_manager_new")(
        "base-data-directory", (profile / "data").c_str(), "base-cache-directory",
        (profile / "cache").c_str(), nullptr);
    auto context =
        symbol<void *(*)(void *)>("webkit_web_context_new_with_website_data_manager")(manager);
    auto cookies = symbol<void *(*)(void *)>("webkit_web_context_get_cookie_manager")(context);
    symbol<void (*)(void *, const char *, int)>("webkit_cookie_manager_set_persistent_storage")(
        cookies, (profile / "cookies.sqlite").c_str(), 1);
    auto view = symbol<GtkWidget *(*)(void *)>("webkit_web_view_new_with_context")(context);
    static auto eval =
        symbol<void (*)(gpointer, const char *, gssize, const char *, const char *, GCancellable *,
                        GAsyncReadyCallback, gpointer)>("webkit_web_view_evaluate_javascript");
    static auto finish = symbol<void *(*)(void *, GAsyncResult *, GError **)>(
        "webkit_web_view_evaluate_javascript_finish");
    static auto toString = symbol<char *(*)(void *)>("jsc_value_to_string");
    auto win = gtk_window_new(GTK_WINDOW_TOPLEVEL);
    gtk_window_set_title(GTK_WINDOW(win), "Drift - Sign in");
    gtk_window_set_default_size(GTK_WINDOW(win), 900, 720);
    gtk_container_add(GTK_CONTAINER(win), view);
    g_signal_connect(win, "destroy", G_CALLBACK(gtk_main_quit), nullptr);
    if (login) gtk_widget_show_all(win);
    symbol<void (*)(void *, const char *)>("webkit_web_view_load_uri")(view, sites[source - 3]);
    g_timeout_add(
        1500,
        [](gpointer widget) -> gboolean {
            eval(
                widget, script.c_str(), -1, nullptr, nullptr, nullptr,
                [](GObject *obj, GAsyncResult *r, gpointer) {
                    auto value = finish(obj, r, nullptr);
                    if (!value) return;
                    auto raw = toString(value);
                    if (raw && accept(raw)) gtk_main_quit();
                    g_free(raw);
                    g_object_unref(value);
                },
                nullptr);
            return G_SOURCE_CONTINUE;
        },
        view);
    gtk_main();
}
#endif
} // namespace
int quotaView(const std::vector<string> &args, const path &folder) try {
    if (args[1] != "3" && args[1] != "4" && args[1] != "5" && args[1] != "6") return 1;
    source = args[1][0] - '0';
    auto profile = folder / "quota-profiles" / args[1];
    std::filesystem::create_directories(profile);
#ifndef _WIN32
    std::filesystem::permissions(profile, std::filesystem::perms::owner_all);
#endif
    const bool login = args[2] == "login";
    script = "(()=>{const source=" + args[1] + ", interactive=" + (login ? "true" : "false") +
             ";return "
#include "quota_script.inc"
             ";})()";
    launch(profile, login);
    if (result.empty()) return 1;
#ifdef _WIN32
    DWORD n;
    WriteFile(GetStdHandle(STD_OUTPUT_HANDLE), result.data(), DWORD(result.size()), &n, nullptr);
#else
    std::fputs(result.c_str(), stdout);
#endif
    return 0;
} catch (...) {
    return 1;
}
} // namespace drift
