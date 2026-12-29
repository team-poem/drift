#include "claude_status.hpp"
#include <nlohmann/json.hpp>
#include <memory>
#include <optional>
#include <random>
#include <set>
#include <vector>
#ifdef _WIN32
#ifndef NOMINMAX
#define NOMINMAX
#endif
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <aclapi.h>
#else
#include <fcntl.h>
#include <sys/stat.h>
#include <unistd.h>
#endif

namespace drift {
namespace {
namespace fs = std::filesystem;
using std::string;
using Json = nlohmann::json;
using State = ClaudeAttachment;
constexpr size_t maxSize = 2 * 1024 * 1024;

// Claude executes the existing command in its own shell. Drift never runs it, stores
// it separately, or receives its output. Keep the fallback if Drift is removed.
struct Relay {
    string prefix, suffix, added, created;
};
std::optional<Relay> relay(const fs::path &executable) {
    const string path = executable.generic_u8string();
    if (!executable.is_absolute() || path.find_first_of("\r\n\0", 0, 3) != string::npos)
        return {};
    string quoted = "'";
    for (char c : path) {
#ifdef _WIN32
        if (c == '$' || c == 96 || c == '"' || c == '!') return {};
        if (c == '\'') quoted += "''";
#else
        if (c == '\'') quoted += "'\\''";
#endif
        else quoted += c;
    }
    quoted += "'";
#ifdef _WIN32
    // The same command can be launched by Git Bash or PowerShell. Use the
    // system binary rather than looking for a script on the project's PATH.
    wchar_t systemDir[MAX_PATH];
    auto n = GetSystemDirectoryW(systemDir, MAX_PATH);
    if (!n || n >= MAX_PATH) return {};
    auto shell = fs::path(systemDir).generic_u8string();
    if (shell.find_first_not_of("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789:/._-")
        != string::npos) return {};
    auto command = shell + "/WindowsPowerShell/v1.0/powershell.exe -NoProfile -NonInteractive -Command \"";
    auto wrap = [&](const string &tag, bool pass) {
        return command + "[void]'DriftClaudeV1-" + tag + "';if([IO.File]::Exists(" + quoted +
               ")){[Diagnostics.Process]::Start([Diagnostics.ProcessStartInfo]@{FileName=" + quoted +
               ";Arguments='--claude-" + (pass ? "statusline" : "limits") +
               "';UseShellExecute=[bool]0}).WaitForExit()}" +
               (pass ? "else{[Console]::OpenStandardInput().CopyTo([Console]::OpenStandardOutput())}" : "") +
               "\"";
    };
    return Relay{wrap("pipe", true) + " | ", "", wrap("added", false), wrap("created", false)};
#else
    const auto guard = "if [ -x " + quoted + " ]; then " + quoted;
    const auto quiet = "; " + guard + " --claude-limits; fi";
    return Relay{": DriftClaudeV1-pipe; " + guard +
                     " --claude-statusline; else /bin/cat; fi | (\n",
                 "\n)", ": DriftClaudeV1-added" + quiet, ": DriftClaudeV1-created" + quiet};
#endif
}

// Locate a member of an already validated object. Only splice the value being
// changed, preserving escaped characters, whitespace and unrelated settings.
struct Span {
    size_t key, value, end;
};
size_t endString(const string &s, size_t i) {
    while (s.at(++i) != '"')
        if (s[i] == '\\') ++i;
    return i + 1;
}
Span member(const string &s, size_t object, const string &key) {
    size_t keyStart = 0, value = 0;
    int depth = 1;
    for (size_t i = object + 1; ; ++i) {
        const char c = s.at(i);
        if (c == '"') {
            auto end = endString(s, i);
            if (value == i) return {keyStart, value, end};
            if (depth == 1 && !value) {
                auto colon = s.find_first_not_of(" \n\r\t", end);
                if (s.at(colon) == ':' && Json::parse(s.substr(i, end - i)) == key) {
                    keyStart = i;
                    value = s.find_first_not_of(" \r\n\t", colon + 1);
                }
            }
            i = end - 1;
        } else if (c == '[' || c == '{') ++depth;
        else if (c == ']' || c == '}') {
            --depth;
            if (value && depth == 1) return {keyStart, value, i + 1};
            if (!depth) throw std::invalid_argument("missing member");
        }
    }
}
string escaped(const string &value) {
    auto json = Json(value).dump();
    return json.substr(1, json.size() - 2);
}

bool wrapped(const string &s, const string &prefix, const string &suffix) {
    return s.size() >= prefix.size() + suffix.size() && s.compare(0, prefix.size(), prefix) == 0 &&
           s.compare(s.size() - suffix.size(), suffix.size(), suffix) == 0;
}
bool matches(const Relay &r, const string &command) {
    return command == r.added || command == r.created || wrapped(command, r.prefix, r.suffix);
}

// A crash can leave a relay pointing to an app that was subsequently moved.
// Decode only our literal quoting, then regenerate and compare the full wrapper
// before even checking the old path. Never guess at another program's command.
std::optional<Relay> missingRelay(const string &command) {
    if (command.find("DriftClaudeV1-") == string::npos) return {};
#ifdef _WIN32
    const string begin = ";if([IO.File]::Exists('", apostrophe = "''";
#else
    const string begin = "; if [ -x '", apostrophe = "'\\''";
#endif
    size_t i = command.find(begin);
    if (i == string::npos) return {};
    i += begin.size();
    string path;
    for (;;) {
        auto end = command.find('\'', i);
        if (end == string::npos || end - i + path.size() > 32768) return {};
        path.append(command, i, end - i);
        if (command.compare(end, apostrophe.size(), apostrophe)) break;
        path += '\'';
        i = end + apostrophe.size();
    }
    if (path.compare(0, 2, "//") == 0) return {};
    auto file = fs::u8path(path);
    auto old = relay(file);
    if (!old || !matches(*old, command)) return {};
    std::error_code ec;
    if (fs::symlink_status(file, ec).type() != fs::file_type::not_found) return {};
    return old;
}

State edit(string &bytes, const Relay &relay, bool enable) {
    // Reject duplicate keys rather than risk editing a different occurrence.
    std::vector<std::set<string>> keys;
    auto inspect = [&](int depth, Json::parse_event_t event, Json &item) {
        if (depth > 80) throw std::invalid_argument("deep settings");
        if (event == Json::parse_event_t::object_start) keys.emplace_back();
        if (event == Json::parse_event_t::object_end) keys.pop_back();
        if (event == Json::parse_event_t::key && !keys.back().insert(item.get<string>()).second)
            throw std::invalid_argument("ambiguous settings");
        return true;
    };
    auto root = Json::parse(bytes, inspect);
    if (!root.is_object()) return State::Unavailable;
    auto start = bytes.find('{');
    auto found = root.find("statusLine");
    if (found == root.end()) {
        if (!enable) return State::Waiting;
        const string entry = R"("statusLine":{"type":"command","command":)" +
                             Json(relay.added).dump() + "}";
        bytes.insert(start + 1, entry + (root.empty() ? "" : ","));
        return State::Active;
    }
    const auto &line = *found;
    if (!line.is_object() || !line.contains("type") || line["type"] != "command" ||
        !line.contains("command") || !line["command"].is_string()) return State::External;
    auto command = line["command"].get<string>();
    auto field = member(bytes, start, "statusLine");
    auto token = member(bytes, field.value, "command");
    auto setCommand = [&](const string &replacement) {
        bytes.replace(token.value, token.end - token.value, Json(replacement).dump());
    };
    // A status line needs a command. If a user has since added their own
    // attributes, keep them and leave a comment that runs nothing in either shell.
    constexpr auto inactive = "# DriftClaudeV1-inactive";
    if (command == inactive) {
        if (enable) setCommand(relay.added);
        return enable ? State::Active : State::Waiting;
    }
    auto previous = matches(relay, command) ? std::nullopt : missingRelay(command);
    const auto &owner = previous ? *previous : relay;
    if (command == owner.added || command == owner.created) {
        if (enable) {
            if (previous) setCommand(command == owner.created ? relay.created : relay.added);
            return State::Active;
        }
        if (line.size() != 2) {
            setCommand(inactive);
            return State::Waiting;
        }
        auto after = bytes.find_first_not_of(" \r\n\t", field.end);
        auto before = bytes.find_last_not_of(" \r\n\t", field.key - 1);
        if (bytes.at(after) == ',') field.end = after + 1;
        else if (bytes.at(before) == ',') field.key = before;
        bytes.erase(field.key, field.end - field.key);
        if (command == owner.created && bytes == "{}\n") bytes.clear();
        return State::Waiting;
    }
    auto old = bytes.substr(token.value + 1, token.end - token.value - 2);
    const auto prefix = escaped(owner.prefix), suffix = escaped(owner.suffix);
    if (wrapped(command, owner.prefix, owner.suffix)) {
        if (enable && !previous) return State::Active;
        if (wrapped(old, prefix, suffix)) {
            bytes.replace(token.end - 1 - suffix.size(), suffix.size(), enable ? escaped(relay.suffix) : "");
            bytes.replace(token.value + 1, prefix.size(), enable ? escaped(relay.prefix) : "");
        } else {
            // The user's editor may have changed the encoding of the same path.
            auto original = command.substr(owner.prefix.size(),
                command.size() - owner.prefix.size() - owner.suffix.size());
            setCommand(enable ? relay.prefix + original + relay.suffix : original);
        }
        return enable ? State::Active : State::Waiting;
    }
    if (!enable || command.empty() || command.find("--claude-limits") != string::npos ||
        command.find("--claude-statusline") != string::npos ||
        command.find("DriftClaudeV1-") != string::npos || command.find('\0') != string::npos)
        return State::External;
#ifdef _WIN32
    // A command group has different syntax in PowerShell and Bash. Don't
    // redirect the input of just the first statement of a compound command.
    if (command.find_first_of(";&\r\n{}()<>") != string::npos) return State::External;
#endif
    bytes.insert(token.end - 1, suffix);
    bytes.insert(token.value + 1, prefix);
    return State::Active;
}

// Reopen and compare just before replacement. Do not follow a link, overwrite
// someone else's settings, or replace a file Claude edited while we parsed it.
#ifdef _WIN32
struct Handle {
    HANDLE value;
    ~Handle() { if (value != INVALID_HANDLE_VALUE && value) CloseHandle(value); }
};
bool owned(HANDLE file) {
    PSID owner = nullptr;
    PSECURITY_DESCRIPTOR descriptor = nullptr;
    if (GetSecurityInfo(file, SE_FILE_OBJECT, OWNER_SECURITY_INFORMATION, &owner,
                        nullptr, nullptr, nullptr, &descriptor) != ERROR_SUCCESS) return false;
    std::unique_ptr<void, decltype(&LocalFree)> cleanup(descriptor, LocalFree);
    Handle token{nullptr};
    if (!OpenProcessToken(GetCurrentProcess(), TOKEN_QUERY, &token.value)) return false;
    alignas(TOKEN_USER) unsigned char buffer[sizeof(TOKEN_USER) + SECURITY_MAX_SID_SIZE];
    DWORD size = 0;
    if (GetTokenInformation(token.value, TokenUser, buffer, sizeof buffer, &size) &&
        EqualSid(owner, reinterpret_cast<TOKEN_USER *>(buffer)->User.Sid)) return true;
    return GetTokenInformation(token.value, TokenOwner, buffer, sizeof buffer, &size) &&
           EqualSid(owner, reinterpret_cast<TOKEN_OWNER *>(buffer)->Owner);
}

struct Settings {
    fs::path path;
    BY_HANDLE_FILE_INFORMATION first{};
    bool present = false;
    std::vector<unsigned char> security;

    bool read(string &bytes, bool compare = false) {
        Handle file{CreateFileW(path.c_str(), GENERIC_READ, FILE_SHARE_READ | FILE_SHARE_DELETE,
                               nullptr, OPEN_EXISTING, FILE_FLAG_OPEN_REPARSE_POINT, nullptr)};
        if (file.value == INVALID_HANDLE_VALUE)
            return GetLastError() == ERROR_FILE_NOT_FOUND && !compare;
        BY_HANDLE_FILE_INFORMATION info{};
        if (GetFileType(file.value) != FILE_TYPE_DISK ||
            !GetFileInformationByHandle(file.value, &info) ||
            info.dwFileAttributes & (FILE_ATTRIBUTE_DIRECTORY | FILE_ATTRIBUTE_READONLY |
                                     FILE_ATTRIBUTE_REPARSE_POINT) ||
            info.nNumberOfLinks != 1 || info.nFileSizeHigh || info.nFileSizeLow > maxSize ||
            !owned(file.value)) return false;
        if (compare) {
            if (first.dwVolumeSerialNumber != info.dwVolumeSerialNumber ||
                first.nFileIndexHigh != info.nFileIndexHigh || first.nFileIndexLow != info.nFileIndexLow ||
                CompareFileTime(&first.ftLastWriteTime, &info.ftLastWriteTime)) return false;
        } else {
            first = info;
            present = true;
            DWORD size = 0;
            GetKernelObjectSecurity(file.value, DACL_SECURITY_INFORMATION, nullptr, 0, &size);
            if (!size) return false;
            security.resize(size);
            if (!GetKernelObjectSecurity(file.value, DACL_SECURITY_INFORMATION,
                                         security.data(), size, &size)) return false;
        }
        DWORD count = 0;
        bytes.resize(info.nFileSizeLow);
        return ReadFile(file.value, bytes.data(), info.nFileSizeLow, &count, nullptr) &&
               count == info.nFileSizeLow;
    }
    bool replace(const string &before, const string &after) {
        string current;
        if (after.empty())
            return read(current, true) && current == before && DeleteFileW(path.c_str());
        auto tmp = path;
        tmp += ".drift-" + std::to_string(std::random_device{}());
        SECURITY_ATTRIBUTES attr{sizeof(SECURITY_ATTRIBUTES), security.data(), FALSE};
        HANDLE f = CreateFileW(tmp.c_str(), GENERIC_WRITE, 0, present ? &attr : nullptr,
                               CREATE_NEW, FILE_ATTRIBUTE_NORMAL, nullptr);
        if (f == INVALID_HANDLE_VALUE) return false;
        DWORD count = 0;
        bool ok = WriteFile(f, after.data(), DWORD(after.size()), &count, nullptr) &&
                  count == after.size() && FlushFileBuffers(f);
        ok = CloseHandle(f) && ok;
        if (ok && present)
            ok = read(current, true) && current == before &&
                 ReplaceFileW(path.c_str(), tmp.c_str(), nullptr, 0, nullptr, nullptr);
        else if (ok) ok = MoveFileExW(tmp.c_str(), path.c_str(), MOVEFILE_WRITE_THROUGH);
        if (!ok) DeleteFileW(tmp.c_str());
        return ok;
    }
};
#else
struct Descriptor {
    int value;
    ~Descriptor() { if (value >= 0) close(value); }
};
struct Settings {
    int dir;
    struct stat first{};
    bool present = false;
    static constexpr auto name = "settings.json";

    bool read(string &bytes, bool compare = false) {
        Descriptor file{openat(dir, name, O_RDONLY | O_CLOEXEC | O_NONBLOCK | O_NOFOLLOW)};
        if (file.value < 0) return errno == ENOENT && !compare;
        struct stat info{};
        if (fstat(file.value, &info) || !S_ISREG(info.st_mode) || info.st_uid != geteuid() ||
            info.st_nlink != 1 || !(info.st_mode & S_IWUSR) || (info.st_mode & 0022) ||
            info.st_size < 0 || size_t(info.st_size) > maxSize) return false;
        if (compare && (first.st_dev != info.st_dev || first.st_ino != info.st_ino ||
                       first.st_mode != info.st_mode || first.st_gid != info.st_gid)) return false;
        first = info;
        present = true;
        bytes.resize(size_t(info.st_size));
        return ::read(file.value, bytes.data(), bytes.size()) == info.st_size;
    }
    bool replace(const string &before, const string &after) {
        string current;
        if (after.empty())
            return read(current, true) && current == before && unlinkat(dir, name, 0) == 0;
        auto tmp = ".settings.json.drift-" + std::to_string(std::random_device{}());
        Descriptor out{openat(dir, tmp.c_str(), O_WRONLY | O_CREAT | O_CLOEXEC | O_NOFOLLOW | O_EXCL,
                              0600)};
        if (out.value < 0) return false;
        bool ok = write(out.value, after.data(), after.size()) == ssize_t(after.size());
        if (ok && present) {
            struct stat info{};
            ok = !fstat(out.value, &info) &&
                 (info.st_gid == first.st_gid || !fchown(out.value, uid_t(-1), first.st_gid)) &&
                 !fchmod(out.value, first.st_mode & 0777);
        }
        if (ok && !fsync(out.value)) {
            if (present) {
                if (read(current, true) && current == before &&
                    !renameat(dir, tmp.c_str(), dir, name)) return true;
            } else if (!linkat(dir, tmp.c_str(), dir, name, 0)) {
                unlinkat(dir, tmp.c_str(), 0);
                return true;
            }
        }
        unlinkat(dir, tmp.c_str(), 0);
        return false;
    }
};
#endif
} // namespace

ClaudeAttachment configureClaudeStatus(const fs::path &configDir, const fs::path &executable,
                                       bool enable) noexcept try {
    if (!configDir.is_absolute() || configDir == configDir.root_path()) return State::Unavailable;
    // A trailing slash makes open(2) follow even the last directory symlink.
    const auto directory = configDir.has_filename() ? configDir : configDir.parent_path();
    if (directory.filename() == "." || directory.filename() == "..") return State::Unavailable;
#ifdef _WIN32
    Handle dir{CreateFileW(directory.c_str(), FILE_READ_ATTRIBUTES | READ_CONTROL,
                           FILE_SHARE_READ | FILE_SHARE_WRITE, nullptr, OPEN_EXISTING,
                           FILE_FLAG_BACKUP_SEMANTICS | FILE_FLAG_OPEN_REPARSE_POINT, nullptr)};
    if (dir.value == INVALID_HANDLE_VALUE) {
        auto err = GetLastError();
        return err == ERROR_PATH_NOT_FOUND || err == ERROR_FILE_NOT_FOUND ?
               State::Waiting : State::Unavailable;
    }
    BY_HANDLE_FILE_INFORMATION info{};
    if (!GetFileInformationByHandle(dir.value, &info) ||
        !(info.dwFileAttributes & FILE_ATTRIBUTE_DIRECTORY) ||
        (info.dwFileAttributes & FILE_ATTRIBUTE_REPARSE_POINT) || !owned(dir.value))
        return State::Unavailable;
    Settings settings{directory / "settings.json", {}, false, {}};
#else
    Descriptor dir{open(directory.c_str(), O_RDONLY | O_DIRECTORY | O_CLOEXEC | O_NOFOLLOW)};
    if (dir.value < 0) return errno == ENOENT ? State::Waiting : State::Unavailable;
    struct stat info{};
    if (fstat(dir.value, &info) || info.st_uid != geteuid() || (info.st_mode & 0022))
        return State::Unavailable;
    Settings settings{dir.value};
#endif
    string bytes;
    if (!settings.read(bytes)) return State::Unavailable;
    if (!settings.present && !enable) return State::Waiting;
    auto command = relay(executable);
    if (!command) return State::Unavailable;
    string result = bytes;
    if (!settings.present) {
        result = R"({"statusLine":{"type":"command","command":)" +
                 Json(command->created).dump() + "}}\n";
    }
    auto state = settings.present ? edit(result, *command, enable) : State::Active;
    if (result != bytes && (result.size() > maxSize ||
        (!result.empty() && !Json::accept(result)) || !settings.replace(bytes, result)))
        return State::Unavailable;
    return state;
} catch (...) {
    return State::Unavailable;
}
} // namespace drift

extern "C" int driftConfigureClaudeStatus(const char *config, const char *executable, int enabled) try {
    if (config && executable)
        return int(drift::configureClaudeStatus(std::filesystem::u8path(config),
                                                std::filesystem::u8path(executable), enabled != 0));
    return int(drift::ClaudeAttachment::Unavailable);
} catch (...) {
    return int(drift::ClaudeAttachment::Unavailable);
}
