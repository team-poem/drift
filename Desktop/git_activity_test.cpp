#include "git_activity.hpp"
#include <chrono>
#include <ctime>
#include <filesystem>
#include <fstream>
#include <iostream>
#include <random>
#include <stdexcept>
#include <thread>

namespace fs = std::filesystem;
using namespace std::chrono_literals;
using std::string;

namespace {
void check(bool ok, const char *name) {
    if (!ok) throw std::runtime_error(name);
}
struct Fixture {
    fs::path dir = fs::temp_directory_path() / ("drift-git-" + std::to_string(std::random_device{}()));
    Fixture() { check(fs::create_directory(dir), "temporary folder"); }
    ~Fixture() {
        std::error_code ec;
        fs::remove_all(dir, ec);
    }
};
void write(const fs::path &path, const string &text, bool append = false) {
    fs::create_directories(path.parent_path());
    std::ofstream out(path, std::ios::binary | (append ? std::ios::app : std::ios::trunc));
    out << text;
    out.close();
    check(out.good(), "fixture write");
}
string event(const string &action, int age = 0) {
    return string(40, '0') + " " + string(40, '1') + " A <example@example.invalid> " +
           std::to_string(std::time(nullptr) - age) + " +0000\t" + action + "\n";
}
} // namespace

int main() try {
    Fixture fixture;
    auto root = fixture.dir / "test repo";
    auto git = root / ".git";
    auto head = git / "logs/HEAD";
    auto remote = git / "logs/refs/remotes/origin/topic/main";
    auto signal = git / "drift-event";
    write(git / "HEAD", "ref: refs/heads/topic/main\n");
    write(head, event("commit: old"));
    write(signal, "build-ok\n");
    drift::GitActivity gitActivity;
    auto poll = [&] { return gitActivity.poll(root.u8string()); };
    auto quiet = [&] {
        for (int i = 0; i < 12; ++i) {
            check(poll() == 0, "unexpected or repeated event");
            std::this_thread::sleep_for(10ms);
        }
    };
    auto expect = [&](int what) {
        for (int i = 0; i < 250; ++i) {
            auto value = poll();
            if (value) {
                check(value == what, "wrong event");
                return;
            }
            std::this_thread::sleep_for(10ms);
        }
        throw std::runtime_error("missing event " + std::to_string(what));
    };
    check(gitActivity.poll("") == 0 && gitActivity.state() == 0, "default off");
    quiet();
    check(gitActivity.state() == 1, "started");
    write(head, event("checkout: moving from main to feature") + event("commit: old", 600), true);
    write(remote, event("fetch origin: fast-forward"));
    quiet();
    write(head, event("commit: new"), true);
    expect(DriftGitCommit);
    quiet();
    write(head, event("commit (amend): updated"), true);
    expect(DriftGitCommit);
    write(remote, event("update by push"), true);
    expect(DriftGitPush);
    write(signal, "arbitrary\n");
    quiet();
    write(signal, "pr-merged\n");
    expect(DriftPRMerged);
    write(signal, "build-failed\n");
    expect(DriftBuildFailed);
    write(signal, "build-ok\n");
    expect(DriftBuildOK);
    gitActivity.reset();
    write(head, event("commit: disabled"), true);
    quiet();
#ifndef _WIN32
    fs::remove(signal);
    fs::create_symlink(fixture.dir / "outside", signal);
    write(fixture.dir / "outside", "build-failed\n");
    quiet();
#endif
    auto worktree = fixture.dir / "branch";
    auto linked = git / "worktrees/branch";
    write(worktree / ".git", "gitdir: " + linked.generic_u8string() + "\n");
    write(linked / "gitdir", (worktree / ".git").generic_u8string() + "\n");
    write(linked / "HEAD", "ref: refs/heads/branch\n");
    root = worktree;
    quiet();
    check(gitActivity.state() == 1, "worktree");
    write(head, event("commit: unrelated worktree"), true);
    quiet();
    write(linked / "logs/HEAD", event("commit (initial): worktree"));
    expect(DriftGitCommit);
    root = fixture.dir;
    quiet();
    check(gitActivity.state() < 0, "non-repository");
    std::cout << "Git commits, explicit pushes, optional events, opt-out and worktrees passed.\n";
    return 0;
} catch (const std::exception &e) {
    std::cerr << e.what() << '\n';
    return 1;
}
