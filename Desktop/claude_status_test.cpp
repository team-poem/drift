#include "claude_status.hpp"
#include <nlohmann/json.hpp>
#include <fstream>
#include <iostream>
#include <random>
#include <stdexcept>
#ifndef _WIN32
#include <sys/stat.h>
#include <sys/wait.h>
#include <unistd.h>
#endif

namespace fs = std::filesystem;
using Json = nlohmann::json;
using State = drift::ClaudeAttachment;
using std::string;

namespace {
void check(bool ok, const char *name) {
    if (!ok) throw std::runtime_error(name);
}
struct Fixture {
    fs::path dir = fs::temp_directory_path() /
                   ("drift-claude-" + std::to_string(std::random_device{}()));
    Fixture() { check(fs::create_directory(dir), "isolated fixture"); }
    ~Fixture() {
        std::error_code ignored;
        fs::remove_all(dir, ignored);
    }
};
void writeFile(const fs::path &file, const string &bytes) {
    std::ofstream f(file, std::ios::binary);
    f << bytes;
    f.close();
    check(f.good(), "write fixture");
}
string readFile(const fs::path &file) {
    std::ifstream f(file, std::ios::binary);
    check(f.good(), "read fixture");
    return {std::istreambuf_iterator<char>(f), {}};
}
#ifndef _WIN32
void run(const fs::path &dir, const string &command, const string &input, const string &expected) {
    writeFile(dir / "input", input);
    auto pid = fork();
    check(pid >= 0, "test shell");
    if (!pid) {
        if (chdir(dir.c_str()) || !freopen("input", "rb", stdin) ||
            !freopen("output", "wb", stdout)) _exit(127);
        execl("/bin/sh", "sh", "-c", command.c_str(), nullptr);
        _exit(127);
    }
    int status = 0;
    check(waitpid(pid, &status, 0) == pid && WIFEXITED(status) && WEXITSTATUS(status) == 0,
          "run test command");
    check(readFile(dir / "output") == expected, "existing command receives unchanged input");
}
#endif
} // namespace

int main() try {
    Fixture test;
    const auto config = test.dir / "config";
    const auto settings = config / "settings.json";
    const auto app = test.dir / fs::u8path("Drift '고래' (preview).exe");
    auto connect = [&](bool enable) { return drift::configureClaudeStatus(config, app, enable); };
    check(connect(true) == State::Waiting && !fs::exists(config), "no config created before Claude");
    fs::create_directory(config);
    check(connect(false) == State::Waiting && !fs::exists(settings), "disabled before first run");
#ifndef _WIN32
    writeFile(app, "#!/bin/sh\ncase \"$1\" in\n--claude-statusline) cat;;\n"
                   "--claude-limits) cat >/dev/null;;\n*) exit 42;;\nesac\n");
    check(!chmod(app.c_str(), 0700), "mock permissions");
#endif
    check(connect(true) == State::Active, "create settings");
    const auto first = readFile(settings);
    const auto quiet = Json::parse(first)["statusLine"]["command"].get<string>();
    check(quiet.find("--claude-limits") != string::npos, "no new visible status line");
    check(connect(true) == State::Active && readFile(settings) == first, "idempotent install");
#ifndef _WIN32
    run(test.dir, quiet, "{\"status\":true}\n", "");
#endif
    check(connect(false) == State::Waiting && !fs::exists(settings), "undo file creation");

    auto withPadding = Json::parse(first);
    withPadding["statusLine"]["padding"] = 4;
    withPadding["statusLine"]["refreshInterval"] = 3;
    withPadding["theme"] = "dark";
    writeFile(settings, withPadding.dump());
    check(connect(false) == State::Waiting, "detach after adding status line options");
    auto parked = Json::parse(readFile(settings));
    auto inactive = parked["statusLine"]["command"].get<string>();
    check(!inactive.empty() && inactive.front() == '#' && inactive.find("--claude-") == string::npos,
          "no Drift process after detach");
    parked["statusLine"]["command"] = quiet;
    check(parked == withPadding, "preserve status line options and other settings");
    auto disconnected = readFile(settings);
    check(connect(true) == State::Active && connect(false) == State::Waiting &&
          readFile(settings) == disconnected, "resume and detach while preserving new options");

    const auto former = test.dir / fs::u8path("Former '고래' app.exe");
    auto oldCopy = [&](bool enable) { return drift::configureClaudeStatus(config, former, enable); };
    fs::remove(settings);
    writeFile(former, "prior executable");
    check(oldCopy(true) == State::Active, "simulate previous copy");
    const auto leftover = readFile(settings);
    check(connect(true) == State::External && readFile(settings) == leftover,
          "do not take over an installed copy");
    fs::remove(former);
    auto modified = leftover;
    modified.insert(modified.find("--claude-limits"), "edited ");
    writeFile(settings, modified);
    check(connect(true) == State::External && readFile(settings) == modified,
          "do not infer ownership of a modified command");
    writeFile(settings, leftover);
    check(connect(true) == State::Active && readFile(settings) == first,
          "recover exact stale command after moving app");
    check(connect(false) == State::Waiting && !fs::exists(settings), "detach relocated app");

    const string untouched = "{\r\n  \"theme\": \"light\", \"nested\": [{\"statusLine\": {\"command\":\"x\"}}]\r\n}";
    writeFile(settings, untouched);
    check(connect(true) == State::Active, "add without replacing other fields");
    check(connect(false) == State::Waiting && readFile(settings) == untouched, "undo field addition");
    writeFile(settings, "{}\n");
    check(connect(true) == State::Active && connect(false) == State::Waiting &&
          readFile(settings) == "{}\n", "keep pre-existing empty file");

    string original = R"({"nested":["command",{"statusLine":"ok"}], "statusLine" : { "type":"command", "padding":2, "command" : "\u0063at" }, "theme":"light"})";
    writeFile(settings, original);
#ifndef _WIN32
    check(!chmod(settings.c_str(), 0640), "settings mode");
#endif
    check(oldCopy(true) == State::Active && connect(true) == State::Active &&
          readFile(settings).find("Former") == string::npos, "relocate previous wrapped command");
    check(connect(false) == State::Waiting && readFile(settings) == original,
          "preserve original shell command after relocation");
    check(connect(true) == State::Active, "chain existing command");
    auto installed = readFile(settings);
    auto line = Json::parse(installed)["statusLine"];
    auto command = line["command"].get<string>();
    check(line["padding"] == 2 && command.find("--claude-statusline") != string::npos,
          "preserve existing attributes");
    check(connect(true) == State::Active && installed == readFile(settings), "no nested relays");
#ifndef _WIN32
    struct stat info{};
    check(!stat(settings.c_str(), &info) && (info.st_mode & 0777) == 0640, "preserved settings mode");
    const string input = "{\"session_id\":\"private\",\"name\":\"🐳\"}\r\n";
    run(test.dir, command, input, input);
    fs::remove(app);
    run(test.dir, command, input, input);
#endif
    installed.replace(installed.find("light"), 5, "dark");
    original.replace(original.find("light"), 5, "dark");
    writeFile(settings, installed);
    check(connect(false) == State::Waiting && readFile(settings) == original,
          "preserve user edits on restore");

    check(connect(true) == State::Active, "attach again");
    auto edited = Json::parse(readFile(settings));
    edited["statusLine"]["padding"] = 3;
    writeFile(settings, edited.dump(2, ' ', true));
    check(connect(false) == State::Waiting, "detach after non-ASCII path re-encoding");
    const auto restored = Json::parse(readFile(settings))["statusLine"];
    check(restored["command"] == "cat" && restored["padding"] == 3, "keep other status line edits");
    check(connect(true) == State::Active, "reattach to edited status line");
    edited["statusLine"]["command"] = "custom";
    writeFile(settings, edited.dump());
    check(connect(false) == State::External && readFile(settings) == edited.dump(),
          "do not replace new user command on detach");
    edited["statusLine"]["command"] = "local-drift --claude-limits";
    writeFile(settings, edited.dump());
    check(connect(true) == State::External && readFile(settings) == edited.dump(), "manual bridge");

    for (string invalid : {"", "{", "[]", "{\"x\":1,\"x\":2}", "{\"statusLine\":true}"}) {
        writeFile(settings, invalid);
        check(connect(true) != State::Active && readFile(settings) == invalid, "unsupported settings");
    }
#ifndef _WIN32
    writeFile(settings, original);
    chmod(settings.c_str(), 0400);
    check(connect(true) == State::Unavailable && readFile(settings) == original, "read-only settings");
    fs::remove(settings);
    writeFile(test.dir / "target", "{}");
    fs::create_symlink(test.dir / "target", settings);
    check(connect(true) == State::Unavailable && readFile(settings) == "{}", "settings symlink");
    fs::create_directory_symlink(config, test.dir / "linked");
    check(drift::configureClaudeStatus(test.dir / "linked", app, true) == State::Unavailable,
          "linked directory");
    check(drift::configureClaudeStatus(test.dir / "linked" / "", app, true) == State::Unavailable,
          "linked directory with trailing slash");
#endif
    std::cout << "Claude status line setup, original output, restoration and file safety passed.\n";
    return 0;
} catch (const std::exception &error) {
    std::cerr << error.what() << '\n';
    return 1;
}
