#include <thread>
#include "sync.hpp"
#include <nlohmann/json.hpp>
#include <cmath>
#include <cstdio>
#ifdef _WIN32
#include <windows.h>
#else
#include <spawn.h>
#include <fcntl.h>
#include <unistd.h>
#include <sys/wait.h>
#endif
namespace drift {
using namespace std::chrono;
namespace fs = std::filesystem;
using std::string;
using Json = nlohmann::json;
std::int64_t quotaTime(const string &);
string deepBalance();
Reading parseQuota(int i, const string &raw) try {
    auto j = Json::parse(raw);
    Reading r;
    auto now = std::time(nullptr);
    int count = 0;
    auto add = [&](int period, double left, int64_t reset) {
        if (period && count < 3 && left >= 0 && left <= 100 && reset > now &&
            reset < now + 367 * 86400) {
            r.report.windows[count++] = {period, int(left), reset};
            r.report.recorded = now;
        }
    };
    if (i == 0) {
        auto common = j["quota_reset_date_utc"].is_string() ? quotaTime(j["quota_reset_date_utc"]) : 0;
        if (!common) common = quotaTime(j.value("quota_reset_date", "") + "T00:00:00Z");
        int m = -4;
        for (auto name : {"premium_interactions", "chat", "completions"}) {
            auto &q = j["quota_snapshots"][name];
            if (q.is_object() && q["unlimited"] == false && q["entitlement"].is_number() &&
                q["entitlement"].get<double>() > 0 && q["percent_remaining"].is_number()) {
                auto reset = q["quota_reset_at"].is_number() ? q["quota_reset_at"].get<int64_t>() : 0;
                add(m, q["percent_remaining"].get<double>(), reset > 0 ? reset : common);
                if (count) break;
            }
            m = m == -4 ? -2 : -3;
        }
    } else if (i == 1) {
        if (j["status"] == "ok" && j.contains("partialFailure") && j["partialFailure"].is_null())
            add(j["period"] == "weekly" ? 10080 : -1, 100 - j.at("usedPercent").get<double>(),
                quotaTime(j.at("resetsAt")));
    } else if (i == 2) {
        for (auto name : {"USD", "CNY"})
            for (auto &entry : j.at("balance_infos")) {
                if (entry["currency"] != name) continue;
                auto rawValue = entry.at("total_balance").get<string>();
                size_t end = 0;
                double n = std::stod(rawValue, &end);
                if (end == rawValue.size() && std::abs(n) < 1e10) {
                    char buf[40];
                    std::snprintf(buf, sizeof buf, "%s %.2f", name, n);
                    r.balance = buf;
                    r.report.recorded = now;
                    return r;
                }
            }
    } else if (j.is_array()) {
        for (auto &w : j) {
            int m = w.at(0).get<int>();
            if (m == 300 || m == 10080 || m == -1 || m == -5)
                add(m, w.at(1).get<double>(), w.at(2).get<int64_t>());
        }
    }
    return r;
} catch (...) {
    return {};
}

namespace {
using Stop = std::shared_ptr<std::atomic_bool>;
string run(int i, bool login, const Stop &cancel) {
    string args = i == 0   ? "api --hostname github.com copilot_internal/user"
                  : i == 1 ? "usage --json"
                           : "--quota-view " + std::to_string(i) + (login ? " login" : " refresh");
    auto deadline = steady_clock::now() + seconds(i < 3 ? 12 : login ? 300 : 30);
    string result;
    char buf[4096];
    auto active = [&] { return !*cancel && steady_clock::now() < deadline && result.size() <= 524288; };
#ifdef _WIN32
    wchar_t path[32768];
    if (!GetModuleFileNameW(nullptr, path, 32768)) return {};
    fs::path exe = path;
    if (i < 2) {
        auto base = _wgetenv(i ? L"USERPROFILE" : L"ProgramFiles");
        if (!base) return {};
        exe = fs::path(base) / (i ? L".local/bin/grok.exe" : L"GitHub CLI/gh.exe");
        if (!fs::exists(exe)) {
            auto local = _wgetenv(L"LOCALAPPDATA");
            if (!local) return {};
            exe = fs::path(local) / (i ? L"Programs/Grok/grok.exe" : L"Programs/GitHub CLI/gh.exe");
        }
    }
    std::wstring cmd = L"\"" + exe.wstring() + L"\" " + std::wstring(args.begin(), args.end());
    SECURITY_ATTRIBUTES sa{sizeof(sa), nullptr, TRUE};
    HANDLE input, output;
    if (!CreatePipe(&input, &output, &sa, 0)) return {};
    SetHandleInformation(input, HANDLE_FLAG_INHERIT, 0);
    STARTUPINFOW start{};
    start.cb = sizeof(start);
    start.dwFlags = STARTF_USESTDHANDLES;
    start.hStdOutput = output;
    PROCESS_INFORMATION child{};
    bool launched = CreateProcessW(exe.c_str(), cmd.data(), nullptr, nullptr, TRUE, CREATE_NO_WINDOW,
                                   nullptr, nullptr, &start, &child);
    CloseHandle(output);
    if (!launched) {
        CloseHandle(input);
        return {};
    }
    CloseHandle(child.hThread);
    bool done = false;
    while (active()) {
        DWORD size = 0, n = 0;
        if (PeekNamedPipe(input, nullptr, 0, nullptr, &size, nullptr) && size) {
            if (!ReadFile(input, buf, std::min<DWORD>(size, sizeof buf), &n, nullptr)) break;
            result.append(buf, n);
        } else if (done)
            break;
        else
            done = WaitForSingleObject(child.hProcess, 60) == WAIT_OBJECT_0;
    }
    if (!done) TerminateProcess(child.hProcess, 1);
    DWORD code = 1;
    GetExitCodeProcess(child.hProcess, &code);
    CloseHandle(input);
    CloseHandle(child.hProcess);
    if (code != 0) return {};
#else
    fs::path exe = "/proc/self/exe";
    if (i < 2) {
        string name = i ? "grok" : "gh";
        auto home = std::getenv("HOME");
        exe = "/usr/bin/" + name;
        for (auto base : {"/usr/local/bin/", "/snap/bin/", "/home/linuxbrew/.linuxbrew/bin/"})
            if (!fs::exists(exe)) exe = base + name;
        if (!fs::exists(exe) && home) exe = fs::path(home) / ".local/bin" / name;
    }
    string command = exe.string();
    std::vector<char *> argv{command.data(), args.data()};
    for (char &c : args)
        if (c == ' ') {
            c = 0;
            argv.push_back(&c + 1);
        }
    argv.push_back(nullptr);
    int fd[2];
    if (pipe2(fd, O_CLOEXEC)) return {};
    posix_spawn_file_actions_t actions;
    posix_spawn_file_actions_init(&actions);
    posix_spawn_file_actions_adddup2(&actions, fd[1], 1);
    posix_spawn_file_actions_addopen(&actions, 0, "/dev/null", O_RDONLY, 0);
    posix_spawn_file_actions_addopen(&actions, 2, "/dev/null", O_WRONLY, 0);
    pid_t pid;
    int rc = posix_spawn(&pid, command.c_str(), &actions, nullptr, argv.data(), environ);
    posix_spawn_file_actions_destroy(&actions);
    close(fd[1]);
    if (rc) {
        close(fd[0]);
        return {};
    }
    fcntl(fd[0], F_SETFL, O_NONBLOCK);
    int status = 0;
    bool done = false;
    while (active()) {
        auto n = read(fd[0], buf, sizeof buf);
        if (n > 0)
            result.append(buf, n);
        else if (done)
            break;
        else if (waitpid(pid, &status, WNOHANG) == pid)
            done = true;
        else
            std::this_thread::sleep_for(milliseconds(60));
    }
    close(fd[0]);
    if (!done) {
        kill(pid, SIGKILL);
        waitpid(pid, &status, 0);
        return {};
    }
    if (!WIFEXITED(status) || WEXITSTATUS(status)) return {};
#endif
    return active() ? result : string{};
}
} // namespace
Sync::~Sync() {
    for (auto &j : jobs)
        if (j.stop) *j.stop = true;
}
bool Sync::ok(int i) const {
    auto &r = jobs[i].data;
    auto now = std::time(nullptr);
    if (now - r.report.recorded >= 3600) return false;
    if (!r.balance.empty()) return true;
    for (auto w : r.report.windows)
        if (w.reset > now) return true;
    return false;
}
void Sync::merge(Limits &data) const {
    constexpr int ids[] = {6, 9, 8, 3, 2, 10};
    for (int i = 0; i < 6; i++) {
        auto &dest = data[ids[i]];
        if (dest.windows[0].minutes || i == 2 || !ok(i)) continue;
        // A scheduled refresh is not user activity. ok() checks the actual timestamp.
        dest.recorded = 0;
        int n = 0;
        for (auto w : jobs[i].data.report.windows)
            if (w.reset > std::time(nullptr)) dest.windows[n++] = w;
    }
}
void Sync::poll(const fs::path &folder, int mask, bool force, int toggle) {
    for (int i = 0; i < 6; i++) {
        auto &j = jobs[i];
        bool enabled = mask & (1 << i);
        if (toggle == (1 << i)) failed &= ~toggle;
        if (!enabled) {
            if (j.stop) *j.stop = true;
            j.data = {};
            j.next = {};
            j.login = false;
            if (i >= 3 && toggle == (1 << i)) j.forget = true;
        } else if (toggle == (1 << i) && i >= 3)
            j.login = true;
        if (busy(i)) {
            if (j.task.wait_for(seconds(0)) != std::future_status::ready) continue;
            try {
                auto result = j.task.get();
                if (!*j.stop) j.data = result;
            } catch (...) {
                j.data = {};
            }
        }
        if ((pending & (1 << i)) && !j.login) {
            pending &= ~(1 << i);
            if (!ok(i)) {
                failed |= 1 << i;
                j.forget = true;
                enabled = false;
            }
        }
        if (j.forget) {
            std::error_code ec;
            fs::remove_all(folder / "quota-profiles" / std::to_string(i), ec);
            j.forget = false;
        }
        if (!enabled || (!j.login && !force && steady_clock::now() < j.next)) continue;
        // Load at most one background web engine at a time.
        if (i >= 3 && !j.login) {
            if (force) j.next = {};
            if (busy(3) || busy(4) || busy(5)) continue;
        }
        j.next = steady_clock::now() + minutes(5);
        j.stop = std::make_shared<std::atomic_bool>(false);
        try {
            j.task = std::async(std::launch::async, [i, login = j.login, stop = j.stop] {
                return parseQuota(i, i == 2 ? deepBalance() : run(i, login, stop));
            });
        } catch (...) {
        }
        j.login = false;
    }
}
} // namespace drift
