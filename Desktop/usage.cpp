#include "usage.hpp"
#include "../Source/AgentStore.h"
#include <nlohmann/json.hpp>
#include <algorithm>
#include <atomic>
#include <cerrno>
#include <charconv>
#include <chrono>
#include <condition_variable>
#include <csignal>
#include <cstdio>
#include <cstdlib>
#include <ctime>
#include <iostream>
#include <cmath>
#include <deque>
#include <map>
#include <memory>
#include <mutex>
#include <set>
#include <string_view>
#include <thread>
#include <unordered_map>

#ifdef _WIN32
#ifndef NOMINMAX
#define NOMINMAX
#endif
#include <windows.h>
#include <fcntl.h>
#include <io.h>
#else
#include <fcntl.h>
#include <sys/stat.h>
#include <unistd.h>
#ifdef __linux__
#include <sys/inotify.h>
#endif
#endif

namespace drift {
namespace {
namespace fs = std::filesystem;
using namespace std::chrono;
using Json = nlohmann::json;
using View = std::string_view;
using Number = std::uint64_t;
enum Source { Claude, Codex, Gemini, Cursor, Other, OpenCode, Copilot, SourceCount };
constexpr Number maxBytes = 4 * 1024 * 1024;
constexpr Number maxTokens = 1000000000;
constexpr auto help = "Usage: Drift --record-usage <cursor|opencode|copilot|other> <request-id> "
                      "<input> <output> [cached]\n"
                      "Include cache hits in input. Reuse the request ID when retrying.\n";

std::string provider(View name) {
    if (name.size() > 32) return {};
    constexpr auto spaces = " \t\r\n";
    const auto first = name.find_first_not_of(spaces);
    if (first == View::npos) return {};
    std::string lowercase(name.substr(first, name.find_last_not_of(spaces) - first + 1));
    for (char &c : lowercase)
        if (c >= 'A' && c <= 'Z') c = char(c + ('a' - 'A'));
    if (lowercase == "opencode" || lowercase == "open-code") return "OpenCode";
    if (lowercase == "copilot" || lowercase == "github-copilot" || lowercase == "github copilot")
        return "Copilot";
    if (lowercase == "other") return "Other";
    if (lowercase == "cursor") return "Cursor";
    return {};
}

fs::path configDir(Source source, const fs::path &fallback) {
#ifdef _WIN32
    static constexpr const wchar_t *names[] = {L"CLAUDE_CONFIG_DIR", L"CODEX_HOME", L"GEMINI_CLI_HOME"};
    const auto *value = _wgetenv(names[source]);
#else
    static constexpr const char *names[] = {"CLAUDE_CONFIG_DIR", "CODEX_HOME", "GEMINI_CLI_HOME"};
    const auto *value = std::getenv(names[source]);
#endif
    const fs::path custom = value ? fs::path(value) : fs::path();
    return custom.is_absolute() ? custom : fallback;
}

fs::path location(Source source, const fs::path &folder, const fs::path &home) {
    if (source >= Cursor) return folder / (source == Cursor ? "cursor.jsonl" : "usage.jsonl");
    if (source == Gemini) return configDir(source, home) / ".gemini" / "tmp";
    if (source == Codex) return configDir(source, home / ".codex") / "sessions";
    return configDir(source, home / ".claude") / "projects";
}

bool directory(const fs::path &path) {
#ifdef _WIN32
    const DWORD attrs = GetFileAttributesW(path.c_str());
    return attrs != INVALID_FILE_ATTRIBUTES && (attrs & FILE_ATTRIBUTE_DIRECTORY) &&
           !(attrs & FILE_ATTRIBUTE_REPARSE_POINT);
#else
    std::error_code error;
    return fs::is_directory(fs::symlink_status(path, error));
#endif
}

// One handle for metadata and data, including when a tool atomically replaces a session.
struct File {
    enum Mode { Read, Append, Create };
    Number size = 0, id = 0;
    bool valid = false;
#ifdef _WIN32
    HANDLE handle;
    explicit File(const fs::path &path, Mode mode = Read) {
        handle =
            CreateFileW(path.c_str(), mode == Read ? GENERIC_READ : FILE_APPEND_DATA | FILE_READ_ATTRIBUTES,
                        FILE_SHARE_READ | FILE_SHARE_WRITE | FILE_SHARE_DELETE, nullptr,
                        mode == Create ? CREATE_NEW : mode == Append ? OPEN_ALWAYS : OPEN_EXISTING,
                        FILE_FLAG_OPEN_REPARSE_POINT, nullptr);
        BY_HANDLE_FILE_INFORMATION info{};
        if (handle == INVALID_HANDLE_VALUE || GetFileType(handle) != FILE_TYPE_DISK ||
            !GetFileInformationByHandle(handle, &info) ||
            (info.dwFileAttributes & (FILE_ATTRIBUTE_REPARSE_POINT | FILE_ATTRIBUTE_DIRECTORY)))
            return;
        id = (Number(info.nFileIndexHigh) << 32) | info.nFileIndexLow;
        size = (Number(info.nFileSizeHigh) << 32) | info.nFileSizeLow;
        valid = true;
    }
    ~File() {
        if (handle != INVALID_HANDLE_VALUE) CloseHandle(handle);
    }
    bool read(Number offset, char *data, std::size_t length) const {
        LARGE_INTEGER at{};
        at.QuadPart = static_cast<LONGLONG>(offset);
        DWORD n = 0;
        return SetFilePointerEx(handle, at, nullptr, FILE_BEGIN) &&
               ReadFile(handle, data, DWORD(length), &n, nullptr) && n == length;
    }
    bool appendLine(const std::string &line) const {
        DWORD n = 0;
        return valid && WriteFile(handle, line.data(), DWORD(line.size()), &n, nullptr) &&
               n == line.size();
    }
#else
    int handle;
    explicit File(const fs::path &path, Mode mode = Read) {
        int flags = mode == Read ? O_RDONLY : O_WRONLY | O_CREAT | (mode == Create ? O_EXCL : O_APPEND);
        handle = ::open(path.c_str(), flags | O_NOFOLLOW | O_CLOEXEC | O_NONBLOCK, 0600);
        struct stat info{};
        if (handle < 0 || fstat(handle, &info) || !S_ISREG(info.st_mode)) return;
        id = info.st_ino;
        size = Number(info.st_size);
        valid = true;
    }
    ~File() {
        if (handle >= 0) ::close(handle);
    }
    bool read(Number offset, char *data, std::size_t length) const {
        return pread(handle, data, length, off_t(offset)) == ssize_t(length);
    }
    bool appendLine(const std::string &line) const {
        return valid && ::write(handle, line.data(), line.size()) == ssize_t(line.size());
    }
#endif
    File(const File &) = delete;
    File &operator=(const File &) = delete;
};

// A directory notification only asks the worker to check metadata. Missing roots,
// unsupported filesystems and exhausted watch quotas still work through polling.
class Changes {
    steady_clock::time_point refresh{};
#ifdef __linux__
    int fd = -1;
    std::unordered_map<int, fs::path> directories;
    void reset() {
        if (fd >= 0) ::close(fd);
        fd = -1;
        directories.clear();
    }
    // A moved directory or a dropped event invalidates the descriptor-to-path map.
    bool collect(std::set<fs::path> &modified) {
        alignas(inotify_event) char events[16384];
        const auto bytes = ::read(fd, events, sizeof events);
        if (bytes < 0) return errno == EAGAIN;
        if (!bytes) return false;
        for (std::size_t i = 0; i < std::size_t(bytes);) {
            const auto *event = reinterpret_cast<const inotify_event *>(events + i);
            const auto dir = directories.find(event->wd);
            if (!event->len || (event->mask & IN_ISDIR) || dir == directories.end()) return false;
            modified.insert(dir->second / event->name);
            i += sizeof(inotify_event) + event->len;
        }
        return true;
    }
#elif defined(_WIN32)
    HANDLE event = INVALID_HANDLE_VALUE;
    // On some filesystems changes in nested folders do not wake the parent.
    // Recheck while a session is active and back off once it goes idle.
    steady_clock::time_point activeUntil = steady_clock::now() + seconds(30);
    void reset() {
        if (event != INVALID_HANDLE_VALUE) FindCloseChangeNotification(event);
        event = INVALID_HANDLE_VALUE;
    }
#else
    void reset() {}
#endif
  public:
    ~Changes() { reset(); }
    void sawUsage() {
#ifdef _WIN32
        const auto now = steady_clock::now();
        activeUntil = now + seconds(30);
        refresh = std::min(refresh, now + seconds(3));
#endif
    }
    void refreshNow() { refresh = {}; }
    bool rescan(const fs::path &root, std::set<fs::path> &modified) {
        const auto now = steady_clock::now();
#ifdef __linux__
        if (fd >= 0 && now < refresh && collect(modified)) return false;
        reset();
        fd = inotify_init1(IN_NONBLOCK | IN_CLOEXEC);
        if (fd < 0) return true;
        watch(root);
#elif defined(_WIN32)
        (void)modified;
        if (event != INVALID_HANDLE_VALUE && now < refresh &&
            WaitForSingleObject(event, 0) == WAIT_TIMEOUT)
            return false;
        reset();
        event =
            FindFirstChangeNotificationW(root.c_str(), TRUE,
                                         FILE_NOTIFY_CHANGE_FILE_NAME | FILE_NOTIFY_CHANGE_DIR_NAME |
                                             FILE_NOTIFY_CHANGE_SIZE | FILE_NOTIFY_CHANGE_LAST_WRITE);
#else
        (void)root;
        (void)modified;
#endif
        refresh = now + seconds(60);
#ifdef _WIN32
        if (now < activeUntil) refresh = now + seconds(3);
#endif
        return true;
    }
    void watch(const fs::path &path) {
#ifdef __linux__
        if (fd < 0) return;
        if (directories.size() >= 4096) {
            reset();
            return;
        }
        const int wd = inotify_add_watch(fd, path.c_str(),
                                         IN_DONT_FOLLOW | IN_ONLYDIR | IN_CREATE | IN_MOVED_TO |
                                             IN_MOVE_SELF | IN_MODIFY | IN_CLOSE_WRITE);
        if (wd < 0)
            reset();
        else
            directories.emplace(wd, path);
#else
        (void)path;
#endif
    }
};

const Json &field(const Json &row, const char *key) {
    static const Json none;
    const auto found = row.find(key);
    return found == row.end() ? none : *found;
}
View text(const Json &row, const char *key) {
    const auto *value = field(row, key).get_ptr<const std::string *>();
    return value ? View(*value) : View{};
}
Number count(const Json &row, const char *key) {
    const Json &value = field(row, key);
    if (!value.is_number_integer()) return 0;
    const auto n = value.get<Number>();
    return n <= maxTokens ? n : 0;
}

// Compare ISO 8601 timestamps in UTC, preserving fractional seconds and explicit offsets.
bool recent(View iso, system_clock::time_point start, std::int64_t *stamp = nullptr,
            double *precise = nullptr) {
    if (iso.size() < 20 || iso.size() > 40 || iso[4] != '-' || iso[7] != '-' || iso[10] != 'T' ||
        iso[13] != ':' || iso[16] != ':')
        return false;
    auto digits = [&](std::size_t pos, std::size_t length = 2) {
        int n = 0;
        for (char c : iso.substr(pos, length)) {
            if (c < '0' || c > '9') return -1;
            n = n * 10 + c - '0';
        }
        return n;
    };
    std::tm t{};
    t.tm_year = digits(0, 4) - 1900;
    t.tm_mon = digits(5) - 1;
    t.tm_mday = digits(8);
    t.tm_hour = digits(11);
    t.tm_min = digits(14);
    t.tm_sec = digits(17);
    if (t.tm_year < 70 || t.tm_mon < 0 || t.tm_mon > 11 || t.tm_mday < 1 || t.tm_mday > 31 ||
        t.tm_hour < 0 || t.tm_hour > 23 || t.tm_min < 0 || t.tm_min > 59 || t.tm_sec < 0 ||
        t.tm_sec > 59)
        return false;
    std::size_t pos = 19;
    int fraction = 0, offset = 0;
    if (iso[pos] == '.') {
        ++pos;
        int place = 100000000;
        while (pos < iso.size() && iso[pos] >= '0' && iso[pos] <= '9') {
            fraction += (iso[pos++] - '0') * place;
            place /= 10;
        }
        if (pos == 20) return false;
    }
    if (iso.substr(pos) != "Z") {
        if (iso.size() != pos + 6 || (iso[pos] != '+' && iso[pos] != '-') || iso[pos + 3] != ':')
            return false;
        const int h = digits(pos + 1), m = digits(pos + 4);
        if (h < 0 || h > 23 || m < 0 || m > 59) return false;
        offset = (h * 60 + m) * 60 * (iso[pos] == '+' ? 1 : -1);
    }
    const int day = t.tm_mday;
#ifdef _WIN32
    const auto epoch = _mkgmtime64(&t);
#else
    const auto epoch = timegm(&t);
#endif
    if (epoch < 0 || day != t.tm_mday) return false;
    if (stamp) *stamp = epoch - offset;
    if (precise) *precise = epoch - offset + fraction / 1e9;
    const auto at = start.time_since_epoch();
    const auto whole = duration_cast<seconds>(at);
    return epoch - offset > whole.count() ||
           (epoch - offset == whole.count() && nanoseconds(fraction) >= at - whole);
}

struct Count {
    Number fresh = 0, cached = 0;
    void add(Count delta) {
        fresh += delta.fresh;
        cached += delta.cached;
    }
};

struct Position {
    fs::file_time_type changed{};
    Number file = 0, size = 0, offset = 0;
    std::size_t session = 0, tip = 0, tipID = 0, marker = 0;
};

Count codexTokens(const Json &usage) {
    const auto input = count(usage, "input_tokens");
    const auto cached = std::min(input, count(usage, "cached_input_tokens"));
    // Reasoning tokens are already part of output_tokens.
    return {input - cached + count(usage, "output_tokens"), cached};
}

// Detect a truncate-and-refill between scans without retaining any log text.
std::size_t marker(const File &file, Number offset) {
    char tail[64];
    const auto n = std::size_t(std::min<Number>(offset, sizeof tail));
    if (!n || !file.read(offset - n, tail, n)) return 0;
    return std::hash<View>{}(View(tail, n));
}

static fs::path database(int kind, const fs::path &home) {
    auto directory = [](const char *name, fs::path fallback) {
#ifdef _WIN32
        auto value = _wgetenv(fs::path(name).c_str());
#else
        auto value = std::getenv(name);
#endif
        return value && fs::path(value).is_absolute() ? fs::path(value) : fallback;
    };
    if (kind == OpenCode)
        return directory("OPENCODE_DATA_DIR",
                         directory("XDG_DATA_HOME", home / ".local/share") / "opencode") /
               "opencode.db";
    if (kind == Copilot) return directory("COPILOT_HOME", home / ".copilot") / "session-store.db";
    if (kind != Cursor && kind != DriftCodeDB) return {};
#ifdef _WIN32
    auto base = directory("APPDATA", home / "AppData/Roaming");
#else
    auto base = directory("XDG_CONFIG_HOME", home / ".config");
#endif
    if (kind == DriftCodeDB)
        return base / "Code/User/globalStorage/github.copilot-chat/agent-traces.db";
    return base / "Cursor/User/globalStorage/state.vscdb";
}

struct DatabaseReader {
    const fs::path db;
    explicit DatabaseReader(const fs::path &path) : db(path) {}
    LinkState state = LinkState::Missing;
    std::unique_ptr<DriftStore, decltype(&driftStoreDestroy)> store{nullptr, driftStoreDestroy};
    fs::file_time_type stamp{}, walStamp{};
    steady_clock::time_point recheck{};
    bool nativeMode = false;
    Count read(int kind, system_clock::time_point start) {
        std::error_code ec;
        if (!fs::is_regular_file(fs::symlink_status(db, ec))) {
            state = ec && ec != std::errc::no_such_file_or_directory ? LinkState::Unreadable
                                                                     : LinkState::Missing;
            stamp = {};
            return {};
        }
        auto time = fs::last_write_time(db, ec);
        auto wal = db;
        wal += "-wal";
        auto log = fs::last_write_time(wal, ec);
        // A second commit can share a timestamp on Windows or network volumes.
        if (store && time == stamp && log == walStamp && steady_clock::now() < recheck) return {};
        if (!store) store.reset(driftStoreCreate());
        auto value = driftStoreRead(store.get(), kind, db.u8string().c_str(),
                                    duration<double>(start.time_since_epoch()).count());
        if (value.ok && !value.more) {
            bool recentWrite = stamp != time || walStamp != log;
            stamp = time;
            walStamp = log;
            recheck = steady_clock::now() + seconds(recentWrite ? 3 : 20);
        } else
            recheck = {};
        if (value.fresh || value.cached) nativeMode = true;
        state = !value.ok             ? LinkState::Unreadable
                : value.missingCounts ? LinkState::NoCounts
                : nativeMode          ? LinkState::Connected
                                      : LinkState::Waiting;
        return {value.fresh, value.cached};
    }
};

constexpr const char *keys[] = {"claude", "codex", "gemini", "cursor", "other", "opencode", "copilot"};
double epochSeconds(system_clock::time_point t = system_clock::now()) {
    return duration<double>(t.time_since_epoch()).count();
}
fs::path activityPath(const fs::path &folder, int i) {
    return folder / (std::string(keys[i]) + "-activity.json");
}
fs::path reportPath(const fs::path &folder, int i) {
    if (i >= SourceCount) return folder / "limits" / (std::string(brands[i]) + ".json");
    return folder / (std::string(keys[i]) + "-limits.json");
}
LimitReport parseLimits(const Json &limits, std::int64_t stamp, bool codex = false) {
    LimitReport report;
    auto now = std::time(nullptr);
    if (stamp <= now - 3600 || stamp > now + 60 || !limits.is_object()) return report;
    if (!field(limits, "limit_id").is_null() && text(limits, "limit_id") != "codex") return report;
    auto plan = text(limits, "plan_type");
    report.shared =
        text(limits, "limit_id") == "codex" && (plan == "plus" || plan == "pro" || plan == "business");
    int n = 0;
    for (int i = 0; i < 2; ++i) {
        auto &v = field(limits, i ? "secondary" : "primary");
        auto &used = field(v, "used_percent");
        auto &end = field(v, "resets_at");
        if (!used.is_number() || !end.is_number_integer()) continue;
        auto reset = end.get<std::int64_t>();
        auto pct = used.get<double>();
        int minutes = -1;
        const auto &duration = field(v, "window_minutes");
        if (!codex || !duration.is_null()) {
            if (!duration.is_number_integer()) continue;
            auto value = duration.get<std::int64_t>();
            if (value < 1 || value > 525600) continue;
            minutes = int(value);
        }
        if (pct < 0 || pct > 100 || reset <= stamp || reset <= now || reset > stamp + 366 * 86400)
            continue;
        report.recorded = stamp;
        report.windows[n++] = {minutes, int(std::floor(100 - pct)), reset};
    }
    if (n == 2 && report.windows[1].minutes > 0 &&
        (report.windows[0].minutes < 0 || report.windows[0].minutes > report.windows[1].minutes))
        std::swap(report.windows[0], report.windows[1]);
    return report;
}
std::int64_t claudeTime(const Json &value) {
    if (value.is_number()) {
        double n = value.get<double>();
        if (n > 0 && n < 1e14) return std::int64_t(n < 1e11 ? n : n / 1000);
    }
    std::int64_t stamp = 0;
    auto iso = value.get_ptr<const std::string *>();
    return iso && recent(*iso, {}, &stamp) ? stamp : 0;
}

LimitReport claudeReport(const Json &limits, std::int64_t stamp, bool cache) {
    LimitReport report;
    auto now = std::time(nullptr);
    if (stamp <= now - 3600 || stamp > now + 60 || !limits.is_object()) return report;
    const auto &entries = field(limits, "limits");
    int n = 0;
    for (int i = 0; i < 2; ++i) {
        auto add = [&](const Json &window) {
            const auto &raw = field(window, cache ? "utilization" : "used_percentage");
            const auto &used = cache && !raw.is_number() ? field(window, "percent") : raw;
            if (!used.is_number()) return false;
            auto pct = used.get<double>();
            auto reset = claudeTime(field(window, "resets_at"));
            if (pct < 0 || pct > 100 || reset <= stamp || reset <= now || reset > stamp + 366 * 86400)
                return false;
            report.recorded = stamp;
            report.windows[n++] = {i ? 10080 : 300, int(std::floor(100 - pct)), reset};
            return true;
        };
        const auto &window = field(limits, i ? "seven_day" : "five_hour");
        if (add(window)) continue;
        if (cache && entries.is_array())
            for (const auto &entry : entries)
                if (text(entry, "kind") == (i ? "weekly_all" : "session") && add(entry))
                    break;
    }
    return report;
}

// Keep only the two account IDs long enough to compare them. No settings or identifiers
// are retained in the reader, and the file's modification time never extends a quota.
LimitReport cachedClaude(const std::string &bytes) {
    auto row = Json::parse(bytes, [](int depth, Json::parse_event_t event, Json &item) {
        if (event != Json::parse_event_t::key) return true;
        const View key = item.get_ref<const std::string &>();
        if (depth == 1) return key == "oauthAccount" || key == "cachedUsageUtilization";
        return key == "accountUuid" || key == "fetchedAtMs" || key == "utilization" ||
               key == "five_hour" || key == "seven_day" || key == "limits" || key == "kind" ||
               key == "percent" || key == "resets_at";
    }, false);
    const auto &cache = field(row, "cachedUsageUtilization");
    const auto account = text(field(row, "oauthAccount"), "accountUuid");
    if (account.empty() || account != text(cache, "accountUuid")) return {};
    const auto &fetched = field(cache, "fetchedAtMs");
    if (!fetched.is_number()) return {};
    const double millis = fetched.get<double>();
    if (millis < 1e11 || millis >= 1e14) return {};
    return claudeReport(field(cache, "utilization"), std::int64_t(millis / 1000), true);
}

struct ReportFile {
    fs::file_time_type modified{};
    Number size = 0;
    LimitReport value;

    LimitReport read(const fs::path &path, bool cache = false) {
        std::error_code ec;
        if (!fs::is_regular_file(fs::symlink_status(path, ec))) {
            size = 0;
            return {};
        }
        auto stamp = fs::last_write_time(path, ec);
        if (ec) return {};
        auto length = fs::file_size(path, ec);
        if (ec || !length || length > (cache ? maxBytes : 4096)) {
            size = 0;
            return {};
        }
        if (stamp == modified && length == size) return value;
        File file(path);
        if (!file.valid || file.size != length) return {};
        std::string bytes(length, ' ');
        if (!file.read(0, bytes.data(), length)) return {};
        modified = stamp;
        size = length;
        if (cache) return value = cachedClaude(bytes);
        auto json = Json::parse(bytes, nullptr, false);
        const auto &recorded = field(json, "recorded");
        return value = recorded.is_number_integer() ? parseLimits(json, recorded.get<std::int64_t>())
                                                    : LimitReport{};
    }
};

class Reader {
    fs::file_time_type hookModified{};
    DriftActivity events{};
    void observe(const Json &row, const Position &pos, Count tokens) {
        const auto type = text(row, "type");
        int event = DriftQuiet;
        auto session = pos.session;
        if (source == Claude) {
            if (field(row, "isSidechain") == true) return;
            if (type == "assistant" && !field(row, "message").is_object()) return;
            const auto id = text(row, "sessionId");
            session = id.empty() ? pos.file : std::hash<View>{}(id);
            event = driftClaudeActivity(std::string(type).c_str(),
                std::string(text(field(row, "message"), "stop_reason")).c_str(),
                std::string(text(field(row, "data"), "type")).c_str(),
                std::string(text(row, "notification_type")).c_str(), field(row, "isApiErrorMessage") == true);
        } else if (type == "event_msg") {
            event = driftCodexActivity(std::string(text(field(row, "payload"), "type")).c_str());
        }
        if (!event && (tokens.fresh || tokens.cached)) event = DriftRecent;
        double stamp = 0;
        if (event && recent(text(row, "timestamp"), start, nullptr, &stamp))
            driftRecordActivity(&events, session, event, false, stamp, epochSeconds(start), epochSeconds());
    }
    bool initial = true;
    fs::path claudeFile;
    ReportFile local, cached;
    bool codexReport(const Json &row) {
        const auto &payload = field(row, "payload");
        if (text(payload, "type") != "token_count" || !field(payload, "rate_limits").is_object())
            return false;
        std::int64_t stamp = 0;
        if (!recent(text(row, "timestamp"), system_clock::now() - hours(1), &stamp) ||
            stamp < report.recorded)
            return false;
        auto value = parseLimits(field(payload, "rate_limits"), stamp, true);
        if (!value.recorded) return false;
        report = value;
        return true;
    }
    void tailReport(const fs::path &path) {
        File f(path);
        if (!f.valid || !f.size) return;
        std::string bytes(std::min<Number>(f.size, 1048576), ' ');
        if (!f.read(f.size - bytes.size(), bytes.data(), bytes.size())) return;
        View view(bytes);
        // Work backwards so the newest reading in this file wins if timestamps tie.
        while (!view.empty() && active) {
            auto start = view.rfind('\n');
            auto line = view.substr(start == View::npos ? 0 : start + 1);
            if (line.find("rate_limits") != View::npos && line.find("token_count") != View::npos) {
                if (codexReport(Json::parse(line.begin(), line.end(), nullptr, false))) break;
            }
            if (start == View::npos) break;
            view.remove_suffix(view.size() - start);
        }
    }

    DatabaseReader mainDB, codeDB;
    bool received = false, bridgeMode = false;
    const Source source;
    const fs::path root;
    const system_clock::time_point start = system_clock::now();
    // File modification times can have coarser resolution than the event timestamps.
    fs::file_time_type since = fs::file_time_type::clock::now() - seconds(1);
    Changes changes;
    std::map<fs::path, Position> files;
    std::unordered_map<std::size_t, Count> seen;
    std::deque<std::size_t> order;
    // File IDs can be reused immediately after an atomic save. Keep even keys for
    // anonymous Codex sessions and odd keys for IDs supplied in session_meta.
    std::size_t nextSession = 0;

    Count update(std::size_t key, Count current, bool include, Count first) {
        if (!current.fresh && !current.cached) return {};
        auto [it, inserted] = seen.try_emplace(key, current);
        if (inserted) {
            if (order.size() == 4096) {
                seen.erase(order.front());
                order.pop_front();
            }
            order.push_back(key);
            return include ? first : Count{};
        }
        auto &old = it->second;
        const Count extra{current.fresh - std::min(current.fresh, old.fresh),
                          current.cached - std::min(current.cached, old.cached)};
        old.add(extra);
        return include ? extra : Count{};
    }

    Count codex(const Json &row, Position &position) {
        const auto &payload = field(row, "payload");
        if (text(row, "type") == "session_meta") {
            const auto id = text(payload, "id");
            if (!id.empty()) position.session = std::hash<View>{}(id) | 1;
            return {};
        }
        if (text(payload, "type") != "token_count") return {};
        codexReport(row);
        const auto &info = field(payload, "info");
        const auto total = codexTokens(field(info, "total_token_usage"));
        return update(position.session, total, recent(text(row, "timestamp"), start),
                      codexTokens(field(info, "last_token_usage")));
    }

    Count message(const Json &row) {
        auto id = text(row, "id");
        Count value;
        std::size_t tag = 0;
        if (source == Claude) {
            if (text(row, "type") != "assistant") return {};
            const auto &msg = field(row, "message");
            const auto &usage = field(msg, "usage");
            id = text(msg, "id");
            if (id.empty()) id = text(row, "requestId");
            value = {count(usage, "input_tokens") + count(usage, "cache_creation_input_tokens") +
                         count(usage, "output_tokens"),
                     count(usage, "cache_read_input_tokens")};
        } else {
            if (source == Gemini && text(row, "type") != "gemini") return {};
            if (source == Other) {
                const auto name = provider(text(row, "provider"));
                tag = name == "OpenCode" ? 1 : name == "Copilot" ? 2 : 0;
            }
            const auto &usage = source == Gemini ? field(row, "tokens") : row;
            const auto input = count(usage, "input");
            const auto cached = std::min(input, count(usage, "cached"));
            value = {input - cached + count(usage, "output"), cached};
            if (source == Gemini) value.fresh += count(usage, "thoughts");
        }
        if (id.empty()) return {};
        const bool include =
            (source >= Cursor && !row.contains("timestamp")) || recent(text(row, "timestamp"), start);
        // Old messages in a rewritten snapshot must not evict recent IDs.
        if (source == Gemini && !include) return {};
        auto delta = update(std::hash<View>{}(id) ^ tag, value, include, value);
        if (tag) {
            bridges[tag - 1].add(delta);
            return {};
        }
        return delta;
    }

    Count decode(View line, Position &position) {
        if (source == Codex && line.find("\"token_count\"") == View::npos &&
            line.find("\"event_msg\"") == View::npos &&
            line.find("\"session_meta\"") == View::npos)
            return {};
        if (source == Claude && line.find("\"assistant\"") == View::npos &&
            line.find("\"progress\"") == View::npos && line.find("\"permission_request\"") == View::npos &&
            line.find("\"notification\"") == View::npos) return {};
        const auto row = Json::parse(line.begin(), line.end(), nullptr, false);
        if (!row.is_object()) return {};
        if (source == Codex || source == Claude) {
            auto delta = source == Codex ? codex(row, position) : message(row);
            observe(row, position, delta);
            return delta;
        }
        const auto &messages = field(row, "messages");
        if (source != Gemini || !messages.is_array()) return message(row);
        // A growing Gemini snapshot can include thousands of previously counted rows.
        auto hashAt = [&](std::size_t i) { return std::hash<View>{}(text(messages[i], "id")); };
        std::size_t begin = 0;
        if (position.tip > 127 && position.tip < messages.size() &&
            hashAt(position.tip) == position.tipID)
            begin = position.tip - 127;
        Count result;
        for (std::size_t i = begin; i < messages.size(); ++i) {
            if (text(messages[i], "id").empty()) continue;
            position.tip = i;
            position.tipID = hashAt(i);
            result.add(message(messages[i]));
        }
        return result;
    }

    Count consume(const fs::path &path, bool notified = false) {
        if (source == Gemini) {
            const auto parent = path.parent_path();
            static const fs::path prefix("session-");
            if (parent.filename() != "chats" || parent.parent_path().parent_path() != root ||
                (path.extension() != ".json" && path.extension() != ".jsonl") ||
                path.filename().native().find(prefix.native()) != 0)
                return {};
        } else if (path.extension() != ".jsonl")
            return {};
        std::error_code ec;
        if (!fs::is_regular_file(fs::symlink_status(path, ec))) return {};
        const auto changed = fs::last_write_time(path, ec);
        // Renaming an already written temporary file preserves its modification time.
        if (ec || (!notified && source < Cursor && changed < since)) return {};
        const auto it = files.find(path);
        if (it != files.end() && it->second.changed == changed &&
            fs::file_size(path, ec) == it->second.size)
            return {};
        File file(path);
        if (!file.valid) return {};
        Position pos;
        if (it != files.end())
            pos = it->second;
        else if (source == Codex) {
            // Carry the cursor across a rename only if the previously read tail
            // still belongs to this file. A matching inode alone is insufficient.
            for (auto prior = files.begin(); prior != files.end(); ++prior) {
                const auto &old = prior->second;
                if (old.file != file.id || !old.marker || old.offset > file.size ||
                    marker(file, old.offset) != old.marker)
                    continue;
                pos = old;
                if (!fs::exists(prior->first, ec) && !ec) files.erase(prior);
                break;
            }
            if (!pos.session) pos.session = (++nextSession) << 1;
        }
        const bool snapshot = path.extension() == ".json";
        if (snapshot && file.size > maxBytes) return {};
        if (snapshot || file.id != pos.file || pos.offset > file.size ||
            (pos.marker && marker(file, pos.offset) != pos.marker))
            pos.offset = 0;
        pos.changed = changed;
        pos.file = file.id;
        pos.size = file.size;
        const bool clipped = file.size - pos.offset > maxBytes;
        if (clipped) pos.offset = file.size - maxBytes;
        std::string bytes(std::size_t(file.size - pos.offset), '\0');
        if (!bytes.empty() && !file.read(pos.offset, bytes.data(), bytes.size())) return {};
        Count result;
        if (snapshot) {
            result = decode(bytes, pos);
        } else {
            const View data(bytes);
            std::size_t begin = 0;
            while (active) {
                const auto end = data.find('\n', begin);
                if (end == View::npos) break;
                if (begin || !clipped) result.add(decode(data.substr(begin, end - begin), pos));
                begin = end + 1;
            }
            pos.offset += begin;
            pos.marker = marker(file, pos.offset);
        }
        if (files.size() >= 256 && it == files.end()) {
            files.erase(std::min_element(files.begin(), files.end(), [](const auto &a, const auto &b) {
                return a.second.changed < b.second.changed;
            }));
        }
        files[path] = pos;
        return result;
    }

  public:
    LimitReport report;
    DriftActivity activity(const fs::path &folder, Count delta) {
        if (source != Claude && source != Codex && (delta.fresh || delta.cached))
            events.recent = epochSeconds();
        const auto path = activityPath(folder, source);
        std::error_code ec;
        auto modified = fs::last_write_time(path, ec);
        if (ec || modified == hookModified) return events;
        File file(path);
        if (!file.valid || !file.size || file.size > 256) return events;
        std::string bytes(file.size, ' ');
        if (!file.read(0, bytes.data(), file.size)) return events;
        hookModified = modified;
        auto row = Json::parse(bytes, nullptr, false);
        auto &stamp = field(row, "timestamp");
        auto state = text(row, "state");
        if (stamp.is_number() && state.find('\0') == View::npos)
            driftRecordActivity(&events, 0, driftHookActivity(std::string(state).c_str()), true,
                                stamp.get<double>(), epochSeconds(start), epochSeconds());
        return events;
    }
    void refreshLimits() {
        local = {};
        cached = {};
        if (source == Codex) initial = true;
        if (source == Codex || source == Claude) changes.refreshNow();
    }
    void loadReport(const fs::path &folder) {
        if (source == Codex) return;
        report = local.read(reportPath(folder, source));
        if (source != Claude) return;
        auto config = cached.read(claudeFile, true);
        // A newer source's last window may have reset while both files stayed unchanged.
        auto now = std::time(nullptr);
        auto live = [now](const LimitReport &r) {
            return r.recorded > now - 3600 && r.recorded <= now + 60 &&
                   (r.windows[0].reset > now || r.windows[1].reset > now);
        };
        if (!live(report)) report = {};
        if (config.recorded > report.recorded && live(config)) report = config;
    }
    Count bridges[2]{}; // OpenCode and Copilot share the usage.jsonl reader.
    std::atomic_bool active{true};
    LinkState state = LinkState::Checking;
    Reader(Source kind, fs::path path, const fs::path &home)
        : mainDB(database(kind, home)),
          codeDB(kind == Copilot ? database(DriftCodeDB, home) : fs::path{}), source(kind),
          root(std::move(path)) {
        if (source == Claude) claudeFile = configDir(Claude, home) / ".claude.json";
        // Bridges have no mandatory timestamps. Capture EOF before enable() returns.
        if (source == Cursor || source == Other) {
            File file(root);
            if (file.valid) {
                auto &pos = files[root];
                pos.file = file.id;
                pos.size = pos.offset = file.size;
                pos.marker = marker(file, pos.offset);
            }
        }
    }
    Count scan() {
        if (!mainDB.db.empty() && !bridgeMode) {
            auto delta = mainDB.read(source, start);
            state = mainDB.state;
            if (source == Copilot) {
                delta.add(codeDB.read(DriftCodeDB, start));
                if (state == LinkState::Missing || codeDB.state == LinkState::Connected ||
                    (state != LinkState::Connected && codeDB.state == LinkState::Waiting))
                    state = codeDB.state;
            }
            if (source != Cursor || mainDB.nativeMode) return delta;
        }
        if (source == Cursor || source == Other) {
            auto delta = consume(root);
            if (delta.fresh || delta.cached) bridgeMode = true;
            if (bridgeMode || (source == Other && (bridges[0].fresh || bridges[1].fresh))) {
                bridgeMode = true;
                state = LinkState::Bridge;
            } else if (source == Other)
                state = LinkState::Waiting;
            return delta;
        }
        auto delta = scanLogs();
        received |= delta.fresh || delta.cached;
        state = !directory(root) ? LinkState::Missing
                : received       ? LinkState::Connected
                                 : LinkState::Waiting;
        return delta;
    }
    Count scanLogs() {
        if (!directory(root)) return {};
        Count result;
        std::set<fs::path> modified;
        if (!changes.rescan(root, modified)) {
            for (const auto &path : modified) {
                if (!active) break;
                result.add(consume(path, true));
            }
            return result;
        }
        const auto next = fs::file_time_type::clock::now() - seconds(1);
        std::error_code ec;
        std::set<std::pair<fs::file_time_type, fs::path>> tails;
        for (fs::recursive_directory_iterator
                 it(root, fs::directory_options::skip_permission_denied, ec),
             end;
             active && !ec && it != end; it.increment(ec)) {
            const auto &path = it->path();
            const auto type = it->symlink_status(ec);
            if (fs::is_directory(type)) {
                if (it.depth() >= (source == Gemini ? 2 : 16) || !directory(path) ||
                    (source == Gemini && it.depth() == 1 && path.filename() != "chats"))
                    it.disable_recursion_pending();
                else
                    changes.watch(path);
                continue;
            }
            if (fs::is_regular_file(type)) {
                if (source == Codex && initial && path.extension() == ".jsonl") {
                    std::error_code err;
                    auto modified = fs::last_write_time(path, err);
                    if (!err && modified > next - hours(1)) {
                        tails.emplace(modified, path);
                        if (tails.size() > 12) tails.erase(tails.begin());
                    }
                }
                result.add(consume(path));
            }
        }
        for (auto &entry : tails)
            tailReport(entry.second);
        initial = false;
        if (!ec) since = next;
        if (result.fresh || result.cached) changes.sawUsage();
        return result;
    }
};
} // namespace
std::int64_t quotaTime(const std::string &iso) {
    std::int64_t stamp = 0;
    return recent(iso, {}, &stamp) ? stamp : 0;
}

struct Usage::Impl {
    fs::path folder, home;
    const fs::path executable, claudeDir;
    std::atomic<ClaudeAttachment> attachment{ClaudeAttachment::Waiting};
    std::mutex mutex;
    std::condition_variable wake;
    bool stopping = false, refreshRequested = false;
    unsigned mask = 0;
    std::array<std::shared_ptr<Reader>, SourceCount> readers;
    Tokens pending;
    Limits reports{};
    std::array<std::int64_t, brandCount> lastRead{};
    fs::file_time_type lastDirectory{};
    std::array<LinkState, SourceCount> states{};
    std::array<DriftActivity, SourceCount> activities{};
    std::thread worker;

    Impl(fs::path data, fs::path user, fs::path exe)
        : folder(std::move(data)), home(std::move(user)), executable(std::move(exe)),
          claudeDir(configDir(Claude, home / ".claude")) {}
    ~Impl() {
        {
            std::lock_guard<std::mutex> lock(mutex);
            stopping = true;
            for (auto &reader : readers)
                if (reader) reader->active = false;
        }
        wake.notify_one();
        if (worker.joinable()) worker.join();
    }
    void run() {
        std::unique_lock<std::mutex> lock(mutex);
        bool enabled = false;
        auto retry = steady_clock::time_point::min();
        while (!stopping) {
            wake.wait(lock, [&] { return stopping || mask || enabled; });
            if (stopping) break;
            const bool wanted = !executable.empty() && readers[Claude] != nullptr;
            // Only retry if Claude was not installed when Drift started. Never fight
            // a user edit or hold the UI's polling lock during a settings change.
            if (enabled != wanted || (wanted && attachment == ClaudeAttachment::Waiting &&
                                      steady_clock::now() >= retry)) {
                enabled = wanted;
                lock.unlock();
                if (enabled || attachment == ClaudeAttachment::Active)
                    attachment = configureClaudeStatus(claudeDir, executable, enabled);
                if (!enabled) attachment = ClaudeAttachment::Waiting;
                retry = steady_clock::now() + seconds(20);
                lock.lock();
                continue;
            }
            const auto current = readers;
            const bool refresh = refreshRequested;
            refreshRequested = false;
            for (unsigned i = 0; i < SourceCount; ++i) {
                if (!current[i] || !current[i]->active) continue;
                lock.unlock();
                Count delta;
                DriftActivity activity{};
                try {
                    if (refresh) current[i]->refreshLimits();
                    current[i]->loadReport(folder);
                    if (i == Other) {
                        std::error_code ec;
                        auto stamp = fs::last_write_time(folder / "limits", ec);
                        if (ec) stamp = {};
                        bool changed;
                        {
                            std::lock_guard<std::mutex> guard(mutex);
                            changed = stamp != lastDirectory;
                        }
                        if (changed) {
                            Limits extra{};
                            for (int k = SourceCount; k < brandCount; k++) {
                                File f(reportPath(folder, k));
                                if (!f.valid || !f.size || f.size > 4096) continue;
                                std::string bytes(f.size, ' ');
                                if (!f.read(0, bytes.data(), f.size)) continue;
                                auto j = Json::parse(bytes, nullptr, false);
                                if (field(j, "recorded").is_number_integer())
                                    extra[k] = parseLimits(j, field(j, "recorded").get<std::int64_t>());
                            }
                            std::lock_guard<std::mutex> guard(mutex);
                            if (current[i] == readers[i]) {
                                lastDirectory = stamp;
                                std::copy(extra.begin() + SourceCount, extra.end(),
                                          reports.begin() + SourceCount);
                                for (int k = SourceCount; k < brandCount; ++k)
                                    if (extra[k].recorded) lastRead[k] = extra[k].recorded;
                            }
                        }
                    }
                    delta = current[i]->scan();
                    activity = current[i]->activity(folder, delta);
                } catch (const fs::filesystem_error &) {
                } // A tool can rotate files during enumeration.
                lock.lock();
                if (current[i] == readers[i]) {
                    reports[i] = current[i]->report;
                    if (reports[i].recorded) lastRead[i] = reports[i].recorded;
                    states[i] = current[i]->state;
                    activities[i] = activity;
                    pending.fresh[i] += delta.fresh;
                    pending.cached[i] += delta.cached;
                    if (i == Other) {
                        for (int n = 0; n < 2; ++n) {
                            auto &bridge = current[i]->bridges[n];
                            if (!current[OpenCode + n] && !readers[OpenCode + n]) {
                                pending.fresh[OpenCode + n] += bridge.fresh;
                                pending.cached[OpenCode + n] += bridge.cached;
                                if (bridge.fresh || bridge.cached) states[Other] = LinkState::Bridge;
                            }
                            bridge = {};
                        }
                    }
                }
            }
            wake.wait_for(lock, seconds(1),
                          [&] { return stopping || refreshRequested || current != readers; });
        }
        lock.unlock();
        if (attachment == ClaudeAttachment::Active)
            configureClaudeStatus(claudeDir, executable, false);
    }
};

Usage::Usage(fs::path folder, fs::path home, fs::path exe)
    : p(new Impl(std::move(folder), std::move(home), std::move(exe))) {}
Usage::~Usage() {
    delete p;
}

void Usage::enable(unsigned mask) {
    mask &= (1u << SourceCount) - 1;
    std::lock_guard<std::mutex> lock(p->mutex);
    if (mask == p->mask) return;
    for (unsigned i = 0; i < SourceCount; ++i) {
        if (!((mask ^ p->mask) & (1u << i))) continue;
        p->reports[i] = {};
        p->lastRead[i] = 0;
        p->activities[i] = {};
        if (i == Other) {
            p->lastDirectory = {};
            std::fill(p->reports.begin() + SourceCount, p->reports.end(), LimitReport{});
            std::fill(p->lastRead.begin() + SourceCount, p->lastRead.end(), 0);
        }
        auto &reader = p->readers[i];
        p->states[i] = (mask & (1u << i)) ? LinkState::Checking : LinkState::Off;
        if (mask & (1u << i))
            reader =
                std::make_shared<Reader>(Source(i), location(Source(i), p->folder, p->home), p->home);
        else {
            reader->active = false;
            reader.reset();
            p->pending.fresh[i] = p->pending.cached[i] = 0;
            if (i == Other)
                for (auto j = unsigned(OpenCode); j < p->pending.fresh.size(); ++j)
                    if (!(mask & (1u << j))) p->pending.fresh[j] = p->pending.cached[j] = 0;
        }
    }
    p->mask = mask;
    if (!p->worker.joinable()) p->worker = std::thread(&Impl::run, p);
    p->wake.notify_one();
}

ClaudeAttachment Usage::claudeStatus() const { return p->attachment; }
int Usage::activity(unsigned index) const {
    return activitySummary(index).state;
}
DriftActivitySummary Usage::activitySummary(unsigned index) const {
    std::lock_guard<std::mutex> lock(p->mutex);
    return index < SourceCount ? driftActivitySummary(&p->activities[index], epochSeconds())
                               : DriftActivitySummary{};
}
LinkState Usage::status(unsigned index) const {
    std::lock_guard<std::mutex> lock(p->mutex);
    return p->states.at(index);
}

void Usage::refreshLimits() {
    std::lock_guard<std::mutex> lock(p->mutex);
    p->refreshRequested = true;
    p->wake.notify_one();
}
std::int64_t Usage::lastLimit(unsigned index) const {
    std::lock_guard<std::mutex> lock(p->mutex);
    return p->lastRead.at(index);
}
Limits Usage::limits() const {
    std::lock_guard<std::mutex> lock(p->mutex);
    auto reports = p->reports;
    auto now = std::time(nullptr);
    for (auto &r : reports) {
        if (r.recorded <= now - 3600 || r.recorded > now + 60) r = {};
        for (auto &w : r.windows)
            if (w.reset <= now) w = {};
        if (!r.windows[0].minutes) std::swap(r.windows[0], r.windows[1]);
    }
    return reports;
}
// Forward each chunk before parsing. The original status command must still receive
// input on the first turn, on malformed JSON, and when recording a report fails.
static int readStatus(bool forward, LimitReport &report) {
    bool writing = forward;
#ifdef _WIN32
    if (_fileno(stdin) < 0 || _setmode(_fileno(stdin), _O_BINARY) == -1) return 1;
    if (forward && (_fileno(stdout) < 0 || _setmode(_fileno(stdout), _O_BINARY) == -1)) writing = false;
#else
    if (forward) std::signal(SIGPIPE, SIG_IGN);
#endif
    std::string input;
    bool oversized = false;
    char bytes[8192];
    for (;;) {
#ifdef _WIN32
        auto n = _read(_fileno(stdin), bytes, sizeof bytes);
#else
        auto n = ::read(STDIN_FILENO, bytes, sizeof bytes);
#endif
        if (n < 0 && errno == EINTR) continue;
        if (n < 0) return 1;
        if (!n) break;
        // A command like echo may exit before reading anything.
        if (writing && !std::cout.write(bytes, n).flush()) writing = false;
        if (input.size() + n > maxBytes) oversized = true;
        if (!oversized) input.append(bytes, n);
    }
    if (oversized) return forward ? 0 : 64;
    auto row = Json::parse(input, nullptr, false);
    if (!row.is_object()) return forward ? 0 : 64;
    report = claudeReport(field(row, "rate_limits"), std::time(nullptr), false);
    return 0;
}

static int saveReport(const fs::path &dest, const Json &out) {
    std::error_code ec;
    fs::create_directories(dest.parent_path(), ec);
    if (ec) return 1;
    auto temp = dest;
    temp += "." + std::to_string(steady_clock::now().time_since_epoch().count()) + ".tmp";
    // Use the same wide Windows paths as the reader, even with a non-ASCII profile.
    bool written;
    {
        File output(temp, File::Create);
        if (!output.valid) return 1;
        written = output.appendLine(out.dump());
    }
    if (written) fs::rename(temp, dest, ec);
    if (!written || ec) {
        fs::remove(temp, ec);
        return 1;
    }
    return 0;
}

int recordLimit(const std::vector<std::string> &args, const fs::path &folder) {
    int index = Claude;
    LimitReport report;
    auto now = std::time(nullptr);
    const bool forward = args.size() == 1 && args[0] == "--claude-statusline";
    if (forward || (args.size() == 1 && args[0] == "--claude-limits")) {
        int result = readStatus(forward, report);
        if (result || !report.recorded) return result;
    } else if (args.size() == 5 && args[0] == "--record-limit") {
        auto lower = [](std::string x) {
            for (auto &c : x)
                if (c >= 'A' && c <= 'Z') c += 32;
            return x;
        };
        auto name = lower(args[1]);
        if (name == "openai" || name == "gpt") name = "chatgpt";
        if (name == "meta") name = "llama";
        if (name == "glm" || name == "zai") name = "z.ai";
        if (name == "xai") name = "grok";
        for (index = 0; index < brandCount && lower(brands[index]) != name; ++index) {
        }
        if (index == brandCount || index == Codex) return 64;
        std::int64_t values[3]{};
        for (int i = 0; i < 3; i++) {
            auto &v = args[i + 2];
            auto end = v.data() + v.size();
            auto parsed = std::from_chars(v.data(), end, values[i]);
            if (parsed.ec != std::errc{} || parsed.ptr != end || values[i] < 0) return 64;
        }
        if (values[1] > 100) return 64;
        report = parseLimits(Json{{"primary",
                                   {{"window_minutes", values[0]},
                                    {"used_percent", 100 - values[1]},
                                    {"resets_at", values[2]}}}},
                             now);
        if (!report.recorded) return 64;
    } else
        return 64;
    Json out = {{"recorded", report.recorded}};
    for (int i = 0; i < 2; i++) {
        auto w = report.windows[i];
        if (w.minutes)
            out[i ? "secondary" : "primary"] = {
                {"window_minutes", w.minutes}, {"used_percent", 100 - w.left}, {"resets_at", w.reset}};
    }
    const auto dest = reportPath(folder, index);
    auto code = saveReport(dest, out);
    return forward ? 0 : code;
}
int recordActivity(const std::vector<std::string> &args, const fs::path &folder) {
    if (args.size() != 2 || driftHookActivity(args[1].c_str()) < 0) return 64;
    for (int i = 0; i < SourceCount; ++i)
        if (args[0] == keys[i])
            return saveReport(activityPath(folder, i), Json{{"state", args[1]}, {"timestamp", epochSeconds()}});
    return 64;
}
Tokens Usage::poll() {
    std::unique_lock<std::mutex> lock(p->mutex, std::try_to_lock);
    if (!lock) return {};
    const Tokens result = p->pending;
    p->pending = {};
    return result;
}

int recordUsage(const std::vector<std::string> &fields, const fs::path &folder) {
    if (fields.size() == 1 && (fields[0] == "-h" || fields[0] == "--help")) {
        std::fputs(help, stdout);
        return 0;
    }
    auto invalid = [] {
        std::fputs(help, stderr);
        return 64;
    };
    if (fields.size() < 4 || fields.size() > 5) return invalid();
    const auto name = provider(fields[0]);
    if (name.empty() || fields[1].empty() || fields[1].size() > 256) return invalid();
    Number counts[3]{};
    for (std::size_t i = 2; i < fields.size(); ++i) {
        const auto &arg = fields[i];
        const auto end = arg.data() + arg.size();
        const auto result = std::from_chars(arg.data(), end, counts[i - 2]);
        if (result.ec != std::errc() || result.ptr != end || counts[i - 2] > maxTokens)
            return invalid();
    }
    if (counts[2] > counts[0]) return invalid();
    Json row = {{"id", fields[1]}, {"input", counts[0]}, {"output", counts[1]}, {"cached", counts[2]}};
    if (name == "Copilot" || name == "OpenCode") row["provider"] = name;
    std::string line;
    try {
        line = row.dump() + '\n';
    } catch (const Json::exception &) {
        return invalid();
    }
    std::error_code error;
    fs::create_directories(folder, error);
    if (!error &&
        File(folder / (name == "Cursor" ? "cursor.jsonl" : "usage.jsonl"), File::Append).appendLine(line))
        return 0;
    std::fputs("Could not append to the Drift usage file.\n", stderr);
    return 1;
}
} // namespace drift
