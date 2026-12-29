#include <algorithm>
#include <charconv>
#include <cctype>
#include <thread>
#include "sync.hpp"
#include "drift_version.h"
#include <nlohmann/json.hpp>
#include <cmath>
#include <cstdio>
#ifdef _WIN32
#include <windows.h>
#else
#include <spawn.h>
#include <sys/socket.h>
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
// Only fixed error markers cross the helper pipe, never a provider's response text.
QuotaIssue webIssue(const string &raw) {
    if (raw == "[-401]") return QuotaIssue::SignIn;
    if (raw == "[-403]") return QuotaIssue::Denied;
    if (raw == "[-409]") return QuotaIssue::Workspace;
    if (raw == "[-429]") return QuotaIssue::Throttled;
    if (raw == "[-502]") return QuotaIssue::Network;
    if (raw == "[-204]") return QuotaIssue::Unreported;
    return QuotaIssue::None;
}
Reading parseQuota(int i, const string &raw) try {
    auto j = Json::parse(raw);
    Reading r;
    if (webSource(i) && (r.issue = webIssue(raw)) != QuotaIssue::None) return r;
    auto now = std::time(nullptr);
    int count = 0;
    auto add = [&](int period, double left, int64_t reset) {
        if (period && count < 3 && left >= 0 && left <= 100 && reset > now &&
            reset < now + 367 * 86400) {
            r.report.windows[count++] = {period, int(left), reset};
            r.report.recorded = now;
        }
    };
    if (i == CodexCLI) {
        if (j["id"] == 2 && j["error"].is_object()) {
            auto message = j["error"].value("message", "");
            std::transform(message.begin(), message.end(), message.begin(),
                           [](unsigned char c) { return std::tolower(c); });
            for (auto pattern : {"not signed in", "not logged in", "authentication required", "requires login"})
                if (message.find(pattern) != string::npos) r.issue = QuotaIssue::SignIn;
            if (r.issue == QuotaIssue::None) {
                r.issue = QuotaIssue::Unreported;
                for (auto pattern : {"timeout", "timed out"})
                    if (message.find(pattern) != string::npos) r.issue = QuotaIssue::Timeout;
                for (auto pattern : {"connection failed", "connection refused", "network is unreachable", "error sending request"})
                    if (message.find(pattern) != string::npos) r.issue = QuotaIssue::Network;
            }
            return r;
        }
        if (j["id"] != 2 || !j["result"].is_object()) return {};
        auto &result = j["result"];
        auto &byId = result["rateLimitsByLimitId"];
        // An empty named bucket must not hide a usable account-wide reading.
        // Never mix windows from different snapshots or other model IDs.
        for (auto *candidate : {byId.is_object() && byId.contains("codex") ? &byId["codex"] : nullptr,
                                &result["rateLimits"]}) {
            if (!candidate || !candidate->is_object()) continue;
            auto &pool = *candidate;
            if (!pool["limitId"].is_null() && pool["limitId"] != "codex") continue;
            for (auto period : {"primary", "secondary"}) {
                auto &w = pool[period];
                if (!w.is_object() || !w["usedPercent"].is_number() || !w["resetsAt"].is_number_integer())
                    continue;
                const auto &duration = w["windowDurationMins"];
                int minutes = -1; // Plan, duration not reported.
                if (!duration.is_null()) {
                    if (!duration.is_number_integer()) continue;
                    auto n = duration.get<std::int64_t>();
                    if (n < 1 || n > 525600) continue;
                    minutes = int(n);
                }
                add(minutes, 100 - w["usedPercent"].get<double>(), w["resetsAt"].get<std::int64_t>());
            }
            if (!count) continue;
            auto &plan = pool["planType"];
            r.report.shared = plan == "plus" || plan == "business" || plan == "pro";
            auto &windows = r.report.windows;
            if (count == 2 && windows[1].minutes > 0 &&
                (windows[0].minutes < 0 || windows[0].minutes > windows[1].minutes))
                std::swap(windows[0], windows[1]);
            break;
        }
    } else if (i == 0) {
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
    if (!r.report.recorded) r.issue = QuotaIssue::Unreported;
    return r;
} catch (...) {
    return {};
}

// A tray app started outside a shell may not inherit nvm/fnm's bin directory.
// Only consider versioned installations below the user's known package roots.
std::vector<fs::path> nodeVersions(const fs::path &base) {
    using Version = std::array<int, 3>;
    std::vector<std::pair<Version, fs::path>> choices;
    std::error_code ec;
    for (fs::directory_iterator it(base, ec), end; !ec && it != end; it.increment(ec)) {
        auto name = it->path().filename().u8string();
        if (name.empty() || name.front() != 'v') continue;
        const char *p = name.data() + 1, *limit = name.data() + name.size();
        Version version{};
        bool valid = true;
        for (int n = 0; n < 3; ++n) {
            auto result = std::from_chars(p, limit, version[n]);
            p = result.ptr;
            if (result.ec != std::errc() || version[n] < 0 ||
                (n < 2 ? (p == limit || *p != '.') : p != limit)) {
                valid = false;
                break;
            }
            if (n < 2) ++p;
        }
        if (valid) choices.emplace_back(version, it->path());
    }
    std::sort(choices.rbegin(), choices.rend());
    std::vector<fs::path> paths;
    for (auto &item : choices) {
        paths.push_back(item.second);
        if (paths.size() == 24) break;
    }
    return paths;
}

namespace {
using Stop = std::shared_ptr<std::atomic_bool>;
// One short-lived Codex app-server connection. Never open a thread, read auth files or send a prompt.
static const string initialize =
    R"({"method":"initialize","id":1,"params":{"clientInfo":{"name":"drift","title":"Drift","version":")" DRIFT_VERSION
    R"("}}})"
    "\n";
static const string query = R"({"method":"initialized"})"
                            "\n"
                            R"({"method":"account/rateLimits/read","id":2})"
                            "\n";
struct Protocol {
    size_t position = 0;
    bool requested = false;
    string response;
    template <class Send> bool read(const string &bytes, Send send) {
        for (;;) {
            auto end = bytes.find('\n', position);
            if (end == string::npos) return true;
            auto row = Json::parse(bytes.begin() + position, bytes.begin() + end, nullptr, false);
            auto start = position;
            position = end + 1;
            if (!row.is_object() || row.contains("method") || !row.contains("id")) continue;
            if (row["id"] == 1 && !requested) {
                if (!row["result"].is_object() || !send(query)) return false;
                requested = true;
            } else if (row["id"] == 2 && requested) {
                response = bytes.substr(start, end - start);
                return false;
            }
        }
    }
};
string run(int i, bool login, const Stop &cancel, QuotaIssue &issue) {
    bool codex = i == CodexCLI;
    Protocol rpc;
    string args = codex    ? "app-server"
                  : i == 0 ? "api --hostname github.com copilot_internal/user"
                  : i == 1 ? "usage --json"
                           : "--quota-view " + std::to_string(i) + (login ? " login" : " refresh");
    auto deadline = steady_clock::now() + seconds(!webSource(i) ? 12 : login ? 300 : 30);
    string result;
    char buf[4096];
    auto active = [&] { return !*cancel && steady_clock::now() < deadline && result.size() <= 524288; };
    bool failed = false;
#ifdef _WIN32
    wchar_t path[32768];
    if (!GetModuleFileNameW(nullptr, path, 32768)) return {};
    fs::path exe = path;
    std::wstring cliEnv;
    auto home = _wgetenv(L"USERPROFILE");
    if (codex) {
        if (!home || !fs::path(home).is_absolute()) return {};
        // Supply the CLI's own profile, without forwarding unrelated API keys or runtime flags.
        for (auto key : {L"APPDATA", L"CODEX_HOME", L"LOCALAPPDATA", L"SystemRoot", L"TEMP", L"TMP",
                         L"USERPROFILE"}) {
            auto value = _wgetenv(key);
            if (value && fs::path(value).is_absolute()) {
                cliEnv += std::wstring(key) + L"=" + value;
                cliEnv.push_back(0);
            }
        }
        cliEnv.push_back(0);
        std::vector<fs::path> choices{fs::path(home) / L".local/bin/codex.exe",
                                      fs::path(home) / L".cargo/bin/codex.exe",
                                      fs::path(home) / L"scoop/shims/codex.exe"};
        if (auto local = _wgetenv(L"LOCALAPPDATA"); local && fs::path(local).is_absolute())
            choices.emplace_back(fs::path(local) / L"Microsoft/WinGet/Links/codex.exe");
        auto packages = [&](const fs::path &folder) {
            auto scope = folder / L"node_modules/@openai";
            for (auto root : {scope, scope / L"codex/node_modules/@openai"})
                for (auto name : {L"codex-win32-x64", L"codex"})
                    choices.push_back(root / name / L"vendor/x86_64-pc-windows-msvc/codex/codex.exe");
        };
        if (auto npm = _wgetenv(L"APPDATA"); npm && fs::path(npm).is_absolute()) {
            packages(fs::path(npm) / L"npm");
            for (auto &path : nodeVersions(fs::path(npm) / L"nvm")) packages(path);
            for (auto &path : nodeVersions(fs::path(npm) / L"fnm/node-versions"))
                packages(path / L"installation");
        }
        if (auto local = _wgetenv(L"LOCALAPPDATA"); local && fs::path(local).is_absolute())
            for (auto &path : nodeVersions(fs::path(local) / L"nvm")) packages(path);
        auto found = std::find_if(choices.begin(), choices.end(),
                                  [](auto &p) { return p.is_absolute() && fs::is_regular_file(p); });
        if (found == choices.end()) {
            issue = QuotaIssue::MissingCLI;
            return {};
        }
        exe = *found;
    } else if (i < 2) {
        auto base = _wgetenv(i ? L"USERPROFILE" : L"ProgramFiles");
        if (!base) return {};
        exe = fs::path(base) / (i ? L".local/bin/grok.exe" : L"GitHub CLI/gh.exe");
        if (!fs::exists(exe)) {
            auto local = _wgetenv(L"LOCALAPPDATA");
            if (!local) return {};
            exe = fs::path(local) / (i ? L"Programs/Grok/grok.exe" : L"Programs/GitHub CLI/gh.exe");
        }
        if (!fs::is_regular_file(exe)) {
            issue = QuotaIssue::MissingCLI;
            return {};
        }
    }
    std::wstring cmd = L"\"" + exe.wstring() + L"\" " + std::wstring(args.begin(), args.end());
    SECURITY_ATTRIBUTES sa{sizeof(sa), nullptr, TRUE};
    HANDLE input, output;
    if (!CreatePipe(&input, &output, &sa, 0)) return {};
    SetHandleInformation(input, HANDLE_FLAG_INHERIT, 0);
    HANDLE requests = nullptr, writer = nullptr;
    if (codex && !CreatePipe(&requests, &writer, &sa, 0)) {
        CloseHandle(input);
        CloseHandle(output);
        return {};
    }
    if (writer) SetHandleInformation(writer, HANDLE_FLAG_INHERIT, 0);
    STARTUPINFOW start{};
    start.cb = sizeof(start);
    start.dwFlags = STARTF_USESTDHANDLES;
    start.hStdOutput = output;
    start.hStdInput = requests;
    PROCESS_INFORMATION child{};
    bool launched = CreateProcessW(
        exe.c_str(), cmd.data(), nullptr, nullptr, TRUE, CREATE_NO_WINDOW | CREATE_UNICODE_ENVIRONMENT,
        codex ? cliEnv.data() : nullptr, codex ? home : nullptr, &start, &child);
    CloseHandle(output);
    if (requests) CloseHandle(requests);
    if (!launched) {
        if (writer) CloseHandle(writer);
        CloseHandle(input);
        return {};
    }
    CloseHandle(child.hThread);
    auto sendRequest = [&](const string &bytes) {
        DWORD n = 0;
        return WriteFile(writer, bytes.data(), DWORD(bytes.size()), &n, nullptr) && n == bytes.size();
    };
    bool done = false;
    bool ready = !codex || sendRequest(initialize);
    while (ready && active()) {
        DWORD size = 0, n = 0;
        if (PeekNamedPipe(input, nullptr, 0, nullptr, &size, nullptr) && size) {
            if (!ReadFile(input, buf, std::min<DWORD>(size, sizeof buf), &n, nullptr)) break;
            result.append(buf, n);
            if (codex && !rpc.read(result, sendRequest)) break;
        } else if (done)
            break;
        else
            done = WaitForSingleObject(child.hProcess, 60) == WAIT_OBJECT_0;
    }
    if (writer) CloseHandle(writer);
    if (!done && WaitForSingleObject(child.hProcess, 350) != WAIT_OBJECT_0)
        TerminateProcess(child.hProcess, 1);
    DWORD code = 1;
    GetExitCodeProcess(child.hProcess, &code);
    CloseHandle(input);
    CloseHandle(child.hProcess);
    failed = !codex && code != 0;
#else
    fs::path exe = "/proc/self/exe";
    if (codex || i < 2) {
        string name = codex ? "codex" : i ? "grok" : "gh";
        auto home = std::getenv("HOME");
        exe = "/usr/bin/" + name;
        for (auto base : {"/usr/local/bin/", "/snap/bin/", "/home/linuxbrew/.linuxbrew/bin/"})
            if (!fs::exists(exe)) exe = base + name;
        if (!fs::exists(exe) && home) exe = fs::path(home) / ".local/bin" / name;
        if (!codex && access(exe.c_str(), X_OK) != 0) {
            issue = QuotaIssue::MissingCLI;
            return {};
        }
    }
    auto home = std::getenv("HOME");
    std::vector<string> cliEnv;
    std::vector<char *> vars;
    if (codex) {
        if (!home || !fs::path(home).is_absolute()) return {};
        string paths = "/usr/local/bin:/usr/bin:/bin:/snap/bin:/home/linuxbrew/.linuxbrew/bin";
        auto available = [](const fs::path &p) {
            std::error_code ec;
            return fs::is_regular_file(p, ec) && access(p.c_str(), X_OK) == 0;
        };
        for (auto base : {".local/bin", ".npm-global/bin", ".volta/bin", ".cargo/bin", ".bun/bin",
                          ".local/share/pnpm"}) {
            auto dir = fs::path(home) / base;
            if (!available(exe)) exe = dir / "codex";
            if (dir.string().find(':') == string::npos) paths += ":" + dir.string();
        }
        for (string base : {".nvm/versions/node", ".local/share/fnm/node-versions"}) {
            if (available(exe)) break;
            for (auto &path : nodeVersions(fs::path(home) / base)) {
                auto bin = path / (base == ".nvm/versions/node" ? "bin" : "installation/bin");
                if (!available(bin / "codex") || bin.string().find(':') != string::npos) continue;
                exe = bin / "codex";
                paths = bin.string() + ":" + paths;
                break;
            }
        }
        if (!available(exe)) {
            issue = QuotaIssue::MissingCLI;
            return {};
        }
        cliEnv = {string("HOME=") + home, "NO_COLOR=1", "PATH=" + paths};
        auto config = std::getenv("CODEX_HOME");
        if (config && fs::path(config).is_absolute())
            cliEnv.emplace_back(string("CODEX_HOME=") + config);
        for (auto &entry : cliEnv)
            vars.push_back(entry.data());
        vars.push_back(nullptr);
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
    int requests[2] = {-1, -1};
    if (codex && socketpair(AF_UNIX, SOCK_STREAM | SOCK_CLOEXEC, 0, requests)) {
        close(fd[0]);
        close(fd[1]);
        return {};
    }
    posix_spawn_file_actions_t actions;
    posix_spawn_file_actions_init(&actions);
    posix_spawn_file_actions_adddup2(&actions, fd[1], 1);
    if (codex) {
        posix_spawn_file_actions_addchdir_np(&actions, home);
        posix_spawn_file_actions_adddup2(&actions, requests[0], 0);
    } else
        posix_spawn_file_actions_addopen(&actions, 0, "/dev/null", O_RDONLY, 0);
    posix_spawn_file_actions_addopen(&actions, 2, "/dev/null", O_WRONLY, 0);
    pid_t pid;
    int rc = posix_spawn(&pid, command.c_str(), &actions, nullptr, argv.data(),
                         codex ? vars.data() : environ);
    posix_spawn_file_actions_destroy(&actions);
    close(fd[1]);
    if (codex) close(requests[0]);
    if (rc) {
        if (codex) close(requests[1]);
        close(fd[0]);
        return {};
    }
    fcntl(fd[0], F_SETFL, O_NONBLOCK);
    int status = 0;
    bool done = false;
    auto sendRequest = [&](const string &bytes) {
        return send(requests[1], bytes.data(), bytes.size(), MSG_NOSIGNAL) == ssize_t(bytes.size());
    };
    bool ready = !codex || sendRequest(initialize);
    while (ready && active()) {
        auto n = read(fd[0], buf, sizeof buf);
        if (n > 0) {
            result.append(buf, n);
            if (codex && !rpc.read(result, sendRequest)) break;
        } else if (done)
            break;
        else if (waitpid(pid, &status, WNOHANG) == pid)
            done = true;
        else
            std::this_thread::sleep_for(milliseconds(60));
    }
    close(fd[0]);
    if (codex) {
        close(requests[1]);
        for (int j = 0; !done && j < 10; j++) {
            done = waitpid(pid, &status, WNOHANG) == pid;
            if (!done) std::this_thread::sleep_for(milliseconds(35));
        }
    }
    if (!done) {
        kill(pid, SIGKILL);
        waitpid(pid, &status, 0);
    }
    failed = !codex && (!WIFEXITED(status) || WEXITSTATUS(status));
#endif
    if (steady_clock::now() >= deadline) issue = QuotaIssue::Timeout;
    return !failed && active() ? (codex ? rpc.response : result) : string{};
}
} // namespace
Sync::~Sync() {
    for (auto &j : jobs)
        if (j.stop) *j.stop = true;
}
bool Sync::ok(int i) const {
    auto &r = jobs[i].history.data;
    auto now = std::time(nullptr);
    if (now - r.report.recorded >= 3600 || r.report.recorded > now + 60) return false;
    if (!r.balance.empty()) return true;
    for (auto w : r.report.windows)
        if (w.reset > now) return true;
    return false;
}
void Sync::merge(Limits &data) const {
    for (int i = 0; i < SyncCount; i++) {
        auto &dest = data[syncBrand[i]];
        if (i == 2 || !ok(i)) continue;
        if (dest.windows[0].minutes && dest.recorded >= recorded(i)) continue;
        dest = {};
        dest.shared = jobs[i].history.data.report.shared;
        dest.synced = recorded(i);
        // A scheduled refresh is not user activity. ok() checks the actual timestamp.
        dest.recorded = 0;
        int n = 0;
        for (auto w : jobs[i].history.data.report.windows)
            if (w.reset > std::time(nullptr)) dest.windows[n++] = w;
    }
}
void Sync::poll(const fs::path &folder, int mask, bool force, int toggle) {
    for (int i = 0; i < SyncCount; i++) {
        auto &j = jobs[i];
        bool enabled = mask & (1 << i);
        if (toggle == (1 << i)) failed &= ~toggle;
        if (!enabled) {
            if (j.stop) *j.stop = true;
            j.history = {};
            j.next = {};
            j.login = false;
            j.resumed = false;
            if (webSource(i) && toggle == (1 << i)) j.forget = true;
        } else if (toggle == (1 << i) && webSource(i))
            j.login = true;
        if (busy(i)) {
            if (j.task.wait_for(seconds(0)) != std::future_status::ready) continue;
            try {
                auto result = j.task.get();
                if (!*j.stop) {
                    j.history.receive(std::move(result));
                    if (j.history.retrying) j.next = steady_clock::now() + seconds(20);
                }
            } catch (...) {
                j.history.receive({});
            }
        }
        if (j.resumed) {
            // An ordinary check can finish while the network comes back.
            if (!ok(i) || std::time(nullptr) - recorded(i) >= 30) {
                j.history.retrying = false;
                j.next = {};
            }
            j.resumed = false;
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
        if (webSource(i) && !j.login) {
            if (force) j.next = {};
            if (busy(3) || busy(4) || busy(5) || busy(ClaudeWeb)) continue;
        }
        if (force || j.login) j.history.retrying = false;
        j.next = steady_clock::now() + minutes(5);
        j.stop = std::make_shared<std::atomic_bool>(false);
        try {
            j.task = std::async(std::launch::async, [i, login = j.login, stop = j.stop] {
                QuotaIssue issue = QuotaIssue::None;
                auto result = parseQuota(i, i == 2 ? deepBalance() : run(i, login, stop, issue));
                if (i == 2 && !std::getenv("DEEPSEEK_API_KEY")) issue = QuotaIssue::MissingKey;
                if (issue != QuotaIssue::None) result.issue = issue;
                return result;
            });
        } catch (...) {
        }
        j.login = false;
    }
}
} // namespace drift
