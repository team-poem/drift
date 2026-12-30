#include "git_activity.hpp"
#include <algorithm>
#include <chrono>
#include <condition_variable>
#include <ctime>
#include <filesystem>
#include <map>
#include <mutex>
#include <string_view>
#include <thread>
#ifdef _WIN32
#define WIN32_LEAN_AND_MEAN
#ifndef NOMINMAX
#define NOMINMAX
#endif
#include <windows.h>
#else
#include <fcntl.h>
#include <sys/stat.h>
#include <unistd.h>
#endif

namespace drift {
namespace {
namespace fs = std::filesystem;
using namespace std::chrono;
using std::string;
using std::string_view;
using Clock = steady_clock;

bool local(const fs::path &p) {
    if (!p.is_absolute() || p.generic_u8string().find('\0') != string::npos) return false;
#ifdef _WIN32
    if (p.root_name().native().size() != 2 || GetDriveTypeW(p.root_path().c_str()) != DRIVE_FIXED)
        return false;
#endif
    return true;
}

bool directory(const fs::path &p) {
#ifdef _WIN32
    auto a = GetFileAttributesW(p.c_str());
    return a != INVALID_FILE_ATTRIBUTES && (a & FILE_ATTRIBUTE_DIRECTORY) &&
           !(a & FILE_ATTRIBUTE_REPARSE_POINT);
#else
    std::error_code ec;
    return fs::is_directory(fs::symlink_status(p, ec));
#endif
}

// Limit reads to metadata files. Never open symlinks, devices, FIFOs or working files.
string readBytes(const fs::path &p, uintmax_t offset, size_t n) {
    string s(n, '\0');
#ifdef _WIN32
    auto h = CreateFileW(p.c_str(), GENERIC_READ, FILE_SHARE_READ | FILE_SHARE_WRITE | FILE_SHARE_DELETE,
                         nullptr, OPEN_EXISTING, FILE_FLAG_OPEN_REPARSE_POINT, nullptr);
    if (h == INVALID_HANDLE_VALUE) return {};
    BY_HANDLE_FILE_INFORMATION info{};
    DWORD got = 0;
    LARGE_INTEGER pos{};
    pos.QuadPart = LONGLONG(offset);
    bool ok = GetFileType(h) == FILE_TYPE_DISK && GetFileInformationByHandle(h, &info) &&
              !(info.dwFileAttributes & (FILE_ATTRIBUTE_DIRECTORY | FILE_ATTRIBUTE_REPARSE_POINT)) &&
              SetFilePointerEx(h, pos, nullptr, FILE_BEGIN) && ReadFile(h, s.data(), DWORD(n), &got, nullptr);
    CloseHandle(h);
    if (!ok) return {};
#else
    int fd = open(p.c_str(), O_RDONLY | O_NONBLOCK | O_NOFOLLOW | O_CLOEXEC);
    if (fd < 0) return {};
    struct stat info{};
    auto got = !fstat(fd, &info) && S_ISREG(info.st_mode) ? pread(fd, s.data(), n, off_t(offset)) : -1;
    close(fd);
    if (got < 0) return {};
#endif
    s.resize(size_t(got));
    return s;
}

string line(const fs::path &p, size_t max = 4096) {
    auto v = readBytes(p, 0, max + 1);
    if (v.size() > max) return {};
    while (!v.empty() && (v.back() == '\n' || v.back() == '\r')) v.pop_back();
    return v;
}

// Some Windows standard libraries round timestamps to the nearest second.
// Read the timestamp and size in one call, including subsecond changes.
struct Stamp {
    std::time_t seconds{};
    unsigned fraction{};
    uintmax_t size{};
    bool file(const fs::path &p) {
#ifdef _WIN32
        WIN32_FILE_ATTRIBUTE_DATA info;
        if (!GetFileAttributesExW(p.c_str(), GetFileExInfoStandard, &info) ||
            info.dwFileAttributes & (FILE_ATTRIBUTE_DIRECTORY | FILE_ATTRIBUTE_REPARSE_POINT))
            return false;
        auto ticks = (uint64_t(info.ftLastWriteTime.dwHighDateTime) << 32) |
                     info.ftLastWriteTime.dwLowDateTime;
        seconds = std::time_t(ticks / 10000000) - 11644473600LL;
        fraction = unsigned(ticks % 10000000);
        size = (uintmax_t(info.nFileSizeHigh) << 32) | info.nFileSizeLow;
#else
        struct stat info{};
        if (lstat(p.c_str(), &info) || !S_ISREG(info.st_mode)) return false;
        seconds = info.st_mtime;
#ifdef __APPLE__
        fraction = unsigned(info.st_mtimespec.tv_nsec);
#else
        fraction = unsigned(info.st_mtim.tv_nsec);
#endif
        size = uintmax_t(info.st_size);
#endif
        return true;
    }
    bool operator==(const Stamp &s) const {
        return seconds == s.seconds && fraction == s.fraction && size == s.size;
    }
};

// A linked worktree stores its HEAD reflog separately from remote-tracking refs.
// Accept only a reciprocal link under a local .git/worktrees directory.
struct Repository {
    fs::path git, common;
    bool open(const fs::path &root) {
        if (!local(root) || !directory(root)) return false;
        git = common = root / ".git";
        if (!directory(git)) {
            auto ref = line(git);
            if (ref.compare(0, 8, "gitdir: ")) return false;
            auto linked = (root / fs::u8path(ref.substr(8))).lexically_normal();
            common = linked.parent_path().parent_path();
            if (!local(linked) || common.filename() != ".git" ||
                linked.parent_path().filename() != "worktrees" || !directory(common) ||
                !directory(linked.parent_path()) || !directory(linked)) return false;
            auto back = fs::u8path(line(linked / "gitdir"));
            if ((linked / back).lexically_normal() != git) return false;
            git = linked;
        }
        Stamp head;
        return head.file(git / "HEAD") && head.size;
    }
};

int reflogEvent(string_view row, bool remote, std::time_t since) {
    auto tab = row.find('\t');
    if (tab == string_view::npos || tab < 8) return 0;
    auto msg = row.substr(tab + 1);
    if (remote ? msg != "update by push" :
        (msg.substr(0, 8) != "commit: " && msg.substr(0, 18) != "commit (initial): " &&
         msg.substr(0, 16) != "commit (amend): ")) return 0;
    auto prefix = row.substr(0, tab);
    auto n = prefix.find(' ');
    if ((n != 40 && n != 64) || prefix.size() <= n * 2 + 8 || prefix[2 * n + 1] != ' ' ||
        prefix.substr(0, n) == prefix.substr(n + 1, n)) return 0;
    auto offset = prefix.rfind(' ');
    if (offset + 6 != prefix.size()) return 0;
    auto start = prefix.rfind(' ', offset - 1) + 1;
    if (offset <= start || offset - start > 11) return 0;
    long long seconds = 0;
    for (auto c : prefix.substr(start, offset - start)) {
        if (c < '0' || c > '9') return 0;
        seconds = seconds * 10 + c - '0';
    }
    if (seconds < since || seconds > std::time(nullptr) + 2) return 0;
    return remote ? DriftGitPush : DriftGitCommit;
}

struct Watch {
    std::map<fs::path, Stamp> known;
    Clock::time_point last{};
    std::time_t since = 0;

    // Discover reflogs in small repositories without walking a large checkout.
    // Limit both metadata probes and a changed log's tail, regardless of history size.
    int scan(const fs::path &root) {
        Repository repo;
        if (!repo.open(root)) {
            *this = {};
            return -1;
        }
        const auto now = Clock::now();
        bool fresh = since && now - last < seconds(10);
        std::map<fs::path, Stamp> next;
        int result = 0;
        auto check = [&](const fs::path &p, bool remote, bool signal) {
            Stamp stamp;
            if (!stamp.file(p)) return;
            auto size = stamp.size;
            next[p] = stamp;
            auto old = known.find(p);
            if (!fresh || !size || (old != known.end() && old->second == stamp)) return;
            auto age = std::time(nullptr) - stamp.seconds;
            if (age > 10 || age < -2) return;
            if (signal) {
                auto event = line(p, 32);
                if (event == "pr-merged") result = DriftPRMerged;
                if (event == "build-ok") result = DriftBuildOK;
                if (event == "build-failed") result = DriftBuildFailed;
                return;
            }
            uintmax_t from = old == known.end() ? 0 : old->second.size;
            if (from >= size) return;
            const auto count = std::min<uintmax_t>(8192, size - from);
            auto text = readBytes(p, size - count, size_t(count));
            string_view remaining(text);
            for (;;) {
                auto end = remaining.find('\n');
                if (end == string_view::npos) break;
                result = std::max(result, reflogEvent(remaining.substr(0, end), remote, since));
                remaining.remove_prefix(end + 1);
            }
        };
        if (directory(repo.git / "logs")) check(repo.git / "logs" / "HEAD", false, false);
        auto logs = repo.common / "logs";
        auto remotes = logs / "refs" / "remotes";
        if (directory(logs) && directory(logs / "refs") && directory(remotes)) {
            std::error_code ec;
            fs::recursive_directory_iterator it(remotes, fs::directory_options::skip_permission_denied, ec);
            for (int budget = 128; !ec && it != fs::recursive_directory_iterator() && budget-- > 0;
                 it.increment(ec)) {
                if (it.depth() >= 8 || !directory(it->path())) {
                    it.disable_recursion_pending();
                    check(it->path(), true, false);
                }
            }
        }
        check(repo.git / "drift-event", false, true);
        known = std::move(next);
        last = now;
        since = std::time(nullptr) - 1;
        return result;
    }
};
}

struct GitActivity::Impl {
    std::mutex mutex;
    std::condition_variable wake;
    std::thread worker;
    bool exit = false, requested = false;
    int status = 0, event = 0;
    unsigned generation = 0;
    string folder;
    Clock::time_point stamp{};
    ~Impl() {
        {
            std::lock_guard<std::mutex> lock(mutex);
            exit = true;
        }
        wake.notify_one();
        if (worker.joinable()) worker.join();
    }
    void run() {
        Watch reader;
        unsigned observed = 0;
        std::unique_lock<std::mutex> lock(mutex);
        while (true) {
            wake.wait(lock, [&] { return requested || exit; });
            if (exit) break;
            if (generation != observed) {
                reader = {};
                observed = generation;
            }
            auto path = folder;
            requested = false;
            lock.unlock();
            int result = -1;
            try {
                if (!path.empty()) result = reader.scan(fs::u8path(path));
            } catch (...) { reader = {}; }
            lock.lock();
            if (observed == generation) {
                status = path.empty() ? 0 : result < 0 ? -1 : 1;
                if (result > 0) {
                    stamp = Clock::now();
                    event = result;
                }
            }
        }
    }
};

GitActivity::GitActivity() = default;
GitActivity::~GitActivity() = default;
void GitActivity::reset() { poll({}); }
int GitActivity::state() const {
    if (!impl) return 0;
    std::lock_guard<std::mutex> lock(impl->mutex);
    return impl->status;
}
int GitActivity::poll(const string &folder) {
    if (!impl) {
        if (folder.empty()) return 0;
        try {
            impl = std::make_unique<Impl>();
            impl->worker = std::thread(&Impl::run, impl.get());
        } catch (...) { impl.reset(); return 0; }
    }
    std::lock_guard<std::mutex> lock(impl->mutex);
    if (impl->folder != folder) {
        impl->folder = folder;
        ++impl->generation;
        impl->status = impl->event = 0;
    } else if (folder.empty()) return 0;
    impl->requested = true;
    impl->wake.notify_one();
    int event = impl->event;
    impl->event = 0;
    return Clock::now() - impl->stamp < seconds(6) ? event : 0;
}
} // namespace drift

extern "C" void *driftGitCreate(void) { return new drift::GitActivity; }
extern "C" void driftGitDestroy(void *handle) { delete static_cast<drift::GitActivity *>(handle); }
extern "C" int driftGitPoll(void *handle, const char *folder) {
    return static_cast<drift::GitActivity *>(handle)->poll(folder);
}
extern "C" int driftGitState(void *handle) { return static_cast<drift::GitActivity *>(handle)->state(); }
