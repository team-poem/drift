// Installation runs in the current account. Never invoke a shell or an
// installer from the download. Keep the old executable until relaunch.
#ifdef _WIN32
#define WIN32_LEAN_AND_MEAN
#define NOMINMAX
#include <windows.h>
#include <bcrypt.h>
#else
#include <glib.h>
#include <spawn.h>
#include <sys/stat.h>
#include <sys/wait.h>
#include <unistd.h>
extern char **environ;
#endif
#include "update_internal.hpp"
#include <chrono>
#include <cstdio>
#include <fstream>
#include <memory>
#include <random>
#include <thread>

namespace drift::update {
namespace fs = std::filesystem;
using std::string;

string sha256(const string &data) {
#ifdef _WIN32
    BCRYPT_ALG_HANDLE algorithm{};
    if (BCryptOpenAlgorithmProvider(&algorithm, BCRYPT_SHA256_ALGORITHM, nullptr, 0) != 0) return {};
    BCRYPT_HASH_HANDLE hash{};
    UCHAR bytes[32];
    auto input = reinterpret_cast<PUCHAR>(const_cast<char *>(data.data()));
    bool ok = BCryptCreateHash(algorithm, &hash, nullptr, 0, nullptr, 0, 0) == 0 &&
              BCryptHashData(hash, input, ULONG(data.size()), 0) == 0 &&
              BCryptFinishHash(hash, bytes, sizeof(bytes), 0) == 0;
    if (hash) BCryptDestroyHash(hash);
    BCryptCloseAlgorithmProvider(algorithm, 0);
    if (!ok) return {};
    string result;
    constexpr char hex[] = "0123456789abcdef";
    for (auto byte : bytes) {
        result += hex[byte >> 4];
        result += hex[byte & 15];
    }
    return result;
#else
    auto input = reinterpret_cast<const guchar *>(data.data());
    std::unique_ptr<char, decltype(&g_free)> result(
        g_compute_checksum_for_data(G_CHECKSUM_SHA256, input, data.size()), g_free);
    return result ? result.get() : string{};
#endif
}

fs::path executable() {
#ifdef _WIN32
    wchar_t path[32768];
    auto length = GetModuleFileNameW(nullptr, path, std::size(path));
    return length && length < std::size(path) ? fs::path(path) : fs::path{};
#else
    auto path = fs::read_symlink("/proc/self/exe");
    return fs::equivalent(path, "/proc/self/exe") ? path : fs::path{};
#endif
}

namespace {
string read(const fs::path &path, std::size_t limit);

bool run(const fs::path &path, bool test, const string &digest) {
#ifdef _WIN32
    // Deny writes, deletion and replacement between verification and launch.
    auto close = [](HANDLE file) { CloseHandle(file); };
    HANDLE file = CreateFileW(path.c_str(), GENERIC_READ, FILE_SHARE_READ, nullptr, OPEN_EXISTING,
                              FILE_FLAG_OPEN_REPARSE_POINT, nullptr);
    if (file == INVALID_HANDLE_VALUE) return false;
    std::unique_ptr<void, decltype(close)> lock(file, close);
    BY_HANDLE_FILE_INFORMATION attributes{};
    if (!GetFileInformationByHandle(file, &attributes) ||
        attributes.dwFileAttributes & FILE_ATTRIBUTE_REPARSE_POINT)
        return false;
#endif
    if (sha256(read(path, payloadLimit)) != digest) return false;
#ifdef _WIN32
    auto command = L"\"" + path.wstring() + (test ? L"\" --self-test" : L"\" --show");
    STARTUPINFOW info{};
    info.cb = sizeof(info);
    PROCESS_INFORMATION child{};
    if (!CreateProcessW(path.c_str(), command.data(), nullptr, nullptr, FALSE, 0, nullptr, nullptr,
                        &info, &child))
        return false;
    CloseHandle(child.hThread);
    DWORD code = 1;
    auto result = test ? WaitForSingleObject(child.hProcess, 15000) : WAIT_OBJECT_0;
    if (result == WAIT_TIMEOUT) {
        TerminateProcess(child.hProcess, 1);
        WaitForSingleObject(child.hProcess, 1000);
    }
    bool ok = !test || (result == WAIT_OBJECT_0 && GetExitCodeProcess(child.hProcess, &code) && !code);
    CloseHandle(child.hProcess);
    return ok;
#else
    auto binary = path.string();
    string option = test ? "--self-test" : "--show";
    char *args[] = {binary.data(), option.data(), nullptr};
    pid_t child;
    if (posix_spawn(&child, args[0], nullptr, nullptr, args, environ) != 0) return false;
    if (!test) return true;
    for (int i = 0; i < 300; ++i) {
        int status;
        auto done = waitpid(child, &status, WNOHANG);
        if (done == child) return WIFEXITED(status) && WEXITSTATUS(status) == 0;
        if (done < 0 && errno != EINTR) return false;
        std::this_thread::sleep_for(std::chrono::milliseconds(50));
    }
    kill(child, SIGKILL);
    while (waitpid(child, nullptr, 0) < 0 && errno == EINTR) {
    }
    return false;
#endif
}

string read(const fs::path &path, std::size_t limit) {
    if (!fs::is_regular_file(fs::symlink_status(path))) return {};
    auto size = fs::file_size(path);
    if (!size || size > limit) return {};
    std::ifstream stream(path, std::ios::binary);
    string result(size, '\0');
    if (!stream.read(result.data(), result.size()) || stream.peek() != EOF) return {};
    return result;
}

bool write(const fs::path &path, const string &data) {
#ifdef _WIN32
    HANDLE file = CreateFileW(path.c_str(), GENERIC_WRITE, 0, nullptr, CREATE_NEW,
                              FILE_ATTRIBUTE_NORMAL, nullptr);
    if (file == INVALID_HANDLE_VALUE) return false;
    DWORD count;
    bool ok = WriteFile(file, data.data(), DWORD(data.size()), &count, nullptr) &&
              count == data.size() && FlushFileBuffers(file);
    return CloseHandle(file) && ok;
#else
    auto file = std::fopen(path.c_str(), "wbx");
    if (!file) return false;
    bool ok = std::fwrite(data.data(), 1, data.size(), file) == data.size() && std::fflush(file) == 0 &&
              fsync(fileno(file)) == 0;
    return std::fclose(file) == 0 && ok;
#endif
}

struct Replacement {
    fs::path target, dir, next, previous;
    string digest, originalDigest;
#ifndef _WIN32
    fs::path record, saved, amended;
    string originalRecord;
#endif
    // Never remove a backup when a rollback itself failed.
    ~Replacement() {
        if (dir.empty()) return;
        std::error_code error;
        fs::remove(next, error);
#ifndef _WIN32
        fs::remove(amended, error);
#endif
        fs::remove(dir, error);
    }

    bool prepare(const fs::path &path, const string &data, const string &expected) {
        if (!path.is_absolute() || data.empty() || data.size() > payloadLimit ||
            expected.size() != 64 || sha256(data) != expected ||
            !fs::is_regular_file(fs::symlink_status(path)))
            return false;
        auto original = read(path, payloadLimit);
        if (original.empty()) return false;
        originalDigest = sha256(original);
        if (originalDigest.empty()) return false;
        target = path;
        digest = expected;
        auto parent = target.parent_path();
        std::random_device random;
        auto folder = parent / (".drift-" + std::to_string(random()) + "-" + std::to_string(random()));
#ifdef _WIN32
        if (!CreateDirectoryW(folder.c_str(), nullptr)) return false;
#else
        struct stat app{}, base{};
        if (lstat(target.c_str(), &app) || lstat(parent.c_str(), &base) || app.st_uid != geteuid() ||
            base.st_uid != geteuid() || ((app.st_mode | base.st_mode) & 0022) ||
            (app.st_mode & (S_ISUID | S_ISGID)) || mkdir(folder.c_str(), 0700))
            return false;
#endif
        dir = std::move(folder);
        previous = dir / "previous.exe";
        next = dir / "next.exe";
        if (!write(next, data)) return false;
#ifndef _WIN32
        if (chmod(next.c_str(), app.st_mode & 0777)) return false;
        // install.sh checks all installed files on upgrade and uninstall.
        // Update just its first checksum, leaving other entries untouched.
        record = parent / ".installed";
        if (fs::exists(fs::symlink_status(record))) {
            if (parent.filename() != "team-poem-drift" || target.filename() != "drift") return false;
            originalRecord = read(record, 16384);
            auto line = originalDigest + "  team-poem-drift/drift\n";
            if (originalRecord.compare(0, line.size(), line) != 0) return false;
            saved = dir / "previous.installed";
            amended = dir / "next.installed";
            if (!write(amended, digest + originalRecord.substr(originalDigest.size()))) return false;
        }
#endif
        return run(next, true, digest);
    }

    bool replace() {
        if (sha256(read(next, payloadLimit)) != digest ||
            sha256(read(target, payloadLimit)) != originalDigest)
            return false;
#ifdef _WIN32
        // Windows can rename a running image but normally cannot delete it.
        if (!MoveFileW(target.c_str(), previous.c_str())) return false;
        if (MoveFileW(next.c_str(), target.c_str())) return true;
        MoveFileW(previous.c_str(), target.c_str());
        return false;
#else
        // Keep both original inodes until the new process has started.
        if (saved.empty()) {
            if (fs::exists(fs::symlink_status(record))) return false;
        } else if (read(record, 16384) != originalRecord)
            return false;
        if (link(target.c_str(), previous.c_str())) return false;
        if (!saved.empty() &&
            (link(record.c_str(), saved.c_str()) || rename(amended.c_str(), record.c_str()))) {
            unlink(previous.c_str());
            unlink(saved.c_str());
            return false;
        }
        if (!rename(next.c_str(), target.c_str())) return true;
        if (!saved.empty()) rename(saved.c_str(), record.c_str());
        unlink(previous.c_str());
        return false;
#endif
    }

    void rollback() {
#ifdef _WIN32
        MoveFileExW(previous.c_str(), target.c_str(), MOVEFILE_REPLACE_EXISTING);
#else
        if (!rename(previous.c_str(), target.c_str()) && !saved.empty())
            rename(saved.c_str(), record.c_str());
#endif
    }

    void commit() {
        std::error_code error;
        fs::remove(previous, error);
#ifndef _WIN32
        if (!saved.empty()) fs::remove(saved, error);
#endif
    }
};
std::unique_ptr<Replacement> pending;
} // namespace

bool install(const fs::path &target, const string &data, const string &digest) {
    if (pending) return false;
    auto replacement = std::make_unique<Replacement>();
    if (!replacement->prepare(target, data, digest) || !replacement->replace()) return false;
    pending = std::move(replacement);
    return true;
}
} // namespace drift::update

namespace drift {
int finishUpdate(int status) {
    auto pending = std::move(update::pending);
    if (!pending) return status;
    try {
        if (status == 0 && update::run(pending->target, false, pending->digest)) {
            pending->commit();
            return 0;
        }
    } catch (const std::exception &) {
        // Filesystem errors after the event loop exits also require rollback.
    }
    pending->rollback();
    return 1;
}
} // namespace drift
