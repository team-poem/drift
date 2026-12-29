#include "usage.hpp"
#include <sqlite3.h>
#include <chrono>
#include <ctime>
#include <cstdlib>
#include <fstream>
#include <iostream>
#include <random>
#include <stdexcept>
#include <thread>

namespace fs = std::filesystem;
using namespace std::chrono_literals;
using drift::recordUsage;
using drift::Tokens;
using drift::Usage;

namespace {
void require(bool ok, const std::string &what) {
    if (!ok) throw std::runtime_error(what);
}

struct Fixture {
    fs::path dir =
        fs::temp_directory_path() / ("drift-usage-" + std::to_string(std::random_device{}()));
    Fixture() { require(fs::create_directory(dir), "could not make an isolated test directory"); }
    ~Fixture() {
        std::error_code ignored;
        fs::remove_all(dir, ignored);
    }
};

// Never inherit the developer's session directories, even when a test fails.
void isolate(const fs::path &custom) {
#ifdef _WIN32
    for (auto key : {L"APPDATA", L"COPILOT_HOME"})
        require(!_wputenv_s(key, custom.c_str()), "test environment");
    require(!_wputenv_s(L"OPENCODE_DATA_DIR", (custom / "opencode").c_str()), "test data home");
    require(!_wputenv_s(L"CLAUDE_CONFIG_DIR", L"relative") &&
                !_wputenv_s(L"CODEX_HOME", custom.c_str()) &&
                !_wputenv_s(L"GEMINI_CLI_HOME", custom.c_str()),
            "could not set test environment");
#else
    for (auto key : {"XDG_DATA_HOME", "XDG_CONFIG_HOME", "COPILOT_HOME"})
        require(!setenv(key, custom.c_str(), 1), "test environment");
    require(!setenv("OPENCODE_DATA_DIR", (custom / "opencode").c_str(), 1), "test data home");
    require(!setenv("CLAUDE_CONFIG_DIR", "relative", 1) && !setenv("CODEX_HOME", custom.c_str(), 1) &&
                !setenv("GEMINI_CLI_HOME", custom.c_str(), 1),
            "could not set test environment");
#endif
}

void write(const fs::path &path, const std::string &data, bool append = false) {
    fs::create_directories(path.parent_path());
    std::ofstream file(path, std::ios::binary | (append ? std::ios::app : std::ios::trunc));
    file << data;
    file.close();
    require(file.good(), "could not write test fixture");
}

void expect(Usage &watcher, const Tokens &expected, const std::string &phase) {
    Tokens actual;
    auto until = std::chrono::steady_clock::now() + 6s;
    do {
        const auto pending = watcher.poll();
        for (unsigned i = 0; i < actual.fresh.size(); ++i) {
            actual.fresh[i] += pending.fresh[i];
            actual.cached[i] += pending.cached[i];
            if (actual.fresh[i] > expected.fresh[i] || actual.cached[i] > expected.cached[i])
                until = std::chrono::steady_clock::now();
        }
        if (actual.fresh == expected.fresh && actual.cached == expected.cached) return;
        std::this_thread::sleep_for(25ms);
    } while (std::chrono::steady_clock::now() < until);
    for (unsigned i = 0; i < actual.fresh.size(); ++i) {
        std::cerr << phase << ", source " << i << ", expected fresh/cached " << expected.fresh[i] << '/'
                  << expected.cached[i] << ", saw " << actual.fresh[i] << '/' << actual.cached[i]
                  << '\n';
    }
    throw std::runtime_error(phase);
}

std::string claude(int output) {
    return R"({"type":"assistant","timestamp":"2099-01-01T00:00:00.123Z","message":{"id":"cl","usage":{"input_tokens":100,"cache_creation_input_tokens":20,"cache_read_input_tokens":300,"output_tokens":)" +
           std::to_string(output) + "}}}\n";
}

std::string codex(int input, int cached, int output, bool old = false) {
    return std::string(R"({"timestamp":")") + (old ? "2020" : "2099") +
           R"(-01-01T00:00:00-02:00","payload":{"type":"token_count","info":{"total_token_usage":{"input_tokens":)" +
           std::to_string(input) + R"(,"cached_input_tokens":)" + std::to_string(cached) +
           R"(,"output_tokens":)" + std::to_string(output) + ",\"reasoning_output_tokens\":50}}}}\n";
}

std::string gemini(const char *id, int output) {
    return std::string(R"({"type":"gemini","id":")") + id +
           R"(","timestamp":"2099-01-01T00:00:00+09:00","tokens":{"input":60,"cached":50,"thoughts":15,"output":)" +
           std::to_string(output) + "}}";
}

void run() {
    Fixture home;
    const auto custom = home.dir / "custom settings";
    const auto folder = home.dir / "Drift";
    const auto bridge = folder / "usage.jsonl";
    const auto cursor = folder / "cursor.jsonl";
    const auto anthropic = home.dir / ".claude/projects/demo/demo.jsonl";
    const auto openai = custom / "sessions/2099/01/01/demo.jsonl";
    const auto chats = custom / ".gemini/tmp/demo/chats";
    const auto snapshot = chats / "session-1.json";
    isolate(custom);
    require(recordUsage({"other", "old", "500", "100"}, folder) == 0, "bridge creation");
    require(recordUsage({"cursor", "old", "500", "100"}, folder) == 0, "Cursor creation");
    for (const auto &bad : std::vector<std::vector<std::string>>{{},
                                                                 {"other", "id", "1"},
                                                                 {"codex", "id", "1", "1"},
                                                                 {"cursor", "", "1", "1"},
                                                                 {"other", "id", "1", "2", "4"},
                                                                 {"opencode", "id", "-1", "1"},
                                                                 {"copilot", "id", "2", "1000000001"},
                                                                 {"cursor", "id", "15.0", "0"}})
        require(recordUsage(bad, folder) == 64, "invalid command line accepted");

    Usage watcher(folder, home.dir);
    expect(watcher, {}, "initial state");
    write(openai, codex(100, 30, 40, true));
    write(
        anthropic,
        R"({"type":"assistant","timestamp":"2020-01-01T00:00:00Z","message":{"id":"before","usage":{"input_tokens":9999}}})"
        "\n");
    auto now = std::time(nullptr);
    auto reset = std::to_string(now + 3600);
    char date[32];
    auto recorded = now - 10;
    std::strftime(date, sizeof date, "%Y-%m-%dT%H:%M:%SZ", std::gmtime(&recorded));
    write(
        openai,
        std::string(R"({"timestamp":")") + date +
            R"(","payload":{"type":"token_count","rate_limits":{"primary":{"used_percent":22.1,"window_minutes":300,"resets_at":)" +
            reset + "}}}}\n",
        true);
    require(!drift::recordLimit({"--record-limit", "cursor", "300", "14", reset}, folder),
            "cursor limit");
    require(drift::recordLimit({"--record-limit", "cursor", "300", "101", reset}, folder) == 64,
            "invalid percent");
    require(drift::recordLimit({"--record-limit", "other", "300", "42", "1"}, folder) == 64,
            "stale reset");
    // The newest valid reading wins even when several reports share one timestamp.
    const auto prefix = std::string(R"({"timestamp":")") + date +
        R"(","payload":{"type":"token_count","rate_limits":{"primary":{"used_percent":)";
    write(openai, prefix + R"(35,"resets_at":)" + reset + "}}}}\n", true);
    write(openai, prefix + R"(89,"resets_at":)" + std::to_string(now - 1) + "}}}}\n", true);
    // Restore the seventh-most-recent report even if a large tool event follows it.
    write(openai, std::string(340000, 'x') + "\n", true);
    fs::last_write_time(openai, fs::file_time_type::clock::now() - 30s);
    for (int i = 0; i < 6; ++i)
        write(openai.parent_path() / ("empty" + std::to_string(i) + ".jsonl"), "{}\n");
    watcher.enable(31);
    for (int attempt = 0; attempt < 250 && !watcher.limits()[1].windows[0].minutes; attempt++)
        std::this_thread::sleep_for(20ms);
    auto recovered = watcher.limits()[1].windows[0];
    require(recovered.left == 65 && recovered.minutes == -1, "startup recovery behind a large tool event");
    write(anthropic, claude(5) + claude(7) + claude(7), true);
    write(openai, codex(210, 90, 60) + codex(210, 90, 60), true);
    write(snapshot, "{\"messages\":[" + gemini("a", 10) + "]}");
    write(chats / "session-2.jsonl", gemini("b", 8) + "\n");
    write(chats / "unrelated.json", gemini("ignored", 100));
    write(chats.parent_path() / "session-outside.json", gemini("outside", 100));
    write(home.dir / ".codex/sessions/ignored.jsonl", codex(3, 1, 1) + codex(900, 1, 1));
    write(bridge, "bad\n{\"id\":\"part\",\"input\":", true);
    require(!recordUsage({"Cursor", "r1", "100", "20", "10"}, folder), "valid CLI counts");
    expect(watcher, {{127, 70, 68, 110, 0}, {300, 60, 100, 10, 0}}, "initial increments");

    auto limits = watcher.limits();
    require(watcher.lastLimit(1) > 0, "Codex timestamp");
    watcher.refreshLimits();
    require(limits[1].windows[0].left == 65 && limits[3].windows[0].left == 14, "limit reports");
    write(bridge, "200,\"output\":20,\"cached\":30}\n", true);
    write(bridge, "{\"timestamp\":\"invalid\",\"id\":\"bad-date\",\"input\":70}\n", true);
    write(bridge, "{\"timestamp\":\"2001-01-01T00:00:00Z\",\"id\":\"old-date\",\"input\":70}\n", true);
    for (const char *provider : {"opencode", "Open-Code", "copilot", "GitHub Copilot"})
        require(!recordUsage({provider, "shared", "1200", "200", "300"}, folder), "shared bridge CLI");
    write(snapshot,
          "{\"messages\":[" + gemini("a", 12) + "," + gemini("b", 8) + "," + gemini("c", 5) + "]}");
    write(openai, codex(240, 90, 60), true);
    write(anthropic, claude(9), true);
    expect(watcher, {{2, 30, 32, 0, 190, 1100, 1100}, {0, 0, 50, 0, 30, 300, 300}},
           "partial line and cached increments");

    // Replacing and then moving the same logical session must not replay its history.
    const auto saved = openai.parent_path() / "saved.tmp";
    const auto retired = openai.parent_path() / "retired.tmp";
    // Retain the first file ID so its reuse by an unrelated session is deterministic.
    std::error_code linkError;
    fs::create_hard_link(openai, retired, linkError);
    if (linkError) fs::rename(openai, retired);
    write(saved, codex(100, 30, 40, true) + codex(210, 90, 60) + codex(250, 90, 60));
    fs::rename(saved, openai);
    write(cursor, "{\"id\":\"r2\",\"input\":7}\n");
    // An older conversation can be prepended by the CLI. It must not evict "a".
    std::string history = "{\"messages\":[";
    for (int i = 0; i < 4097; ++i) {
        history += "{\"id\":\"old-" + std::to_string(i) +
                   "\",\"type\":\"gemini\",\"tokens\":{\"input\":100},\"timestamp\":\"2001-01-01T00:00:"
                   "00Z\"},";
    }
    write(snapshot, history + gemini("a", 12) + "," + gemini("d", 27) + "]}");
    expect(watcher, {{0, 10, 52, 7, 0}, {0, 0, 50, 0, 0}},
           "replacement, snapshot history and truncation");
    const auto moved = openai.parent_path() / "moved.jsonl";
    fs::rename(openai, moved);
    write(moved, codex(280, 100, 61), true);
    write(retired, codex(7000, 100, 23));
    fs::rename(retired, openai.parent_path() / "no-last.jsonl");
    write(
        openai.parent_path() / "new.jsonl",
        R"({"type":"session_meta","payload":{"id":"new-session"}})"
        "\n"
        R"({"timestamp":"2099-02-12T00:00:00Z","payload":{"type":"token_count","info":{"total_token_usage":{"input_tokens":3000},"last_token_usage":{"input_tokens":60,"cached_input_tokens":10,"output_tokens":2}}}})"
        "\n");
    write(chats / "session-large.json", std::string(4 * 1024 * 1024, ' ') + gemini("too-big", 91));
    write(chats / "session-large.jsonl",
          std::string(4 * 1024 * 1024, 'x') + "\n" + gemini("tail", 6) + "\n");
    expect(watcher, {{0, 73, 31, 0, 0}, {0, 20, 50, 0, 0}},
           "renamed session, first requests and 4 MiB limit");

    watcher.enable(16);
    require(!recordUsage({"cursor", "while-off", "500", "0"}, folder), "disabled bridge write");
    require(!recordUsage({"other", "pending", "31", "2"}, folder), "continuing source");
    watcher.enable(24);
    require(!recordUsage({"cursor", "after", "40", "5"}, folder), "resumed bridge write");
    require(!recordUsage({"opencode", "shared", "1200", "200", "300"}, folder), "retry after toggle");
    expect(watcher, {{0, 0, 0, 45, 33}, {}}, "resume at EOF and preserve other source");
    watcher.enable(0);
    expect(watcher, {}, "no pending tokens after disable");

    auto sql = [](const fs::path &path, const char *statement) {
        fs::create_directories(path.parent_path());
        sqlite3 *db = nullptr;
        require(sqlite3_open(path.u8string().c_str(), &db) == SQLITE_OK, "SQLite fixture open");
        // The background reader can briefly hold a shared lock during a test write.
        sqlite3_busy_timeout(db, 2000);
        if (sqlite3_exec(db, statement, nullptr, nullptr, nullptr) != SQLITE_OK) {
            std::string message = sqlite3_errmsg(db);
            sqlite3_close(db);
            throw std::runtime_error("SQLite fixture write: " + message);
        }
        sqlite3_close(db);
    };
    const auto editor = custom / "Cursor/User/globalStorage/state.vscdb";
    const auto open = custom / "opencode/opencode.db";
    const auto pilot = custom / "session-store.db";
    sql(editor, R"(CREATE TABLE cursorDiskKV(key TEXT PRIMARY KEY,value BLOB);
      INSERT INTO cursorDiskKV VALUES('bubbleId:old','{"createdAt":"2020-01-01T00:00:00Z","tokenCount":{"inputTokens":999}}');)");
    sql(open, "CREATE TABLE message(id TEXT PRIMARY KEY,time_created INTEGER,data TEXT);");
    sql(pilot, "CREATE TABLE assistant_usage_events(id INTEGER PRIMARY KEY,created_at "
               "TEXT,input_tokens INTEGER,output_tokens INTEGER,cache_read_tokens INTEGER);");
    watcher.enable(120);
    sql(editor,
        R"(INSERT INTO cursorDiskKV VALUES('bubbleId:new','{"createdAt":"2099-01-01T00:00:00Z","tokenCount":{"inputTokens":30,"outputTokens":4}}');)");
    sql(open,
        R"(INSERT INTO message VALUES('a',4070908800000,'{"role":"assistant","tokens":{"input":60,"output":10,"reasoning":7,"cache":{"read":90,"write":3}}}');)");
    sql(pilot, "INSERT INTO assistant_usage_events VALUES(1,'2099-01-01 10:00:00',120,25,100);");
    require(!recordUsage({"opencode", "overlap", "80", "0"}, folder), "bridge with native");
    expect(watcher, {{0, 0, 0, 34, 0, 80, 45}, {0, 0, 0, 0, 0, 90, 100}}, "native database usage");
    for (auto index : {3, 5, 6})
        require(watcher.status(index) == drift::LinkState::Connected, "connection status");
    sql(open, R"(UPDATE message SET data=json_set(data,'$.tokens.output',22);)");
    sql(editor,
        R"(INSERT INTO cursorDiskKV VALUES('bubbleId:empty','{"createdAt":"2099-01-01T00:00:00Z","tokenCount":{"inputTokens":0,"outputTokens":0}}');)");
    expect(watcher, {{0, 0, 0, 0, 0, 12, 0}, {}}, "in-place update without duplicate");
    sql(open,
        R"(CREATE TABLE session_message(id TEXT PRIMARY KEY,time_created INTEGER,type TEXT,data TEXT);
      INSERT INTO session_message SELECT id,time_created,'assistant',data FROM message;
      INSERT INTO session_message VALUES('b',4070908800000,'assistant','{"tokens":{"input":9,"output":3}}');)");
    expect(watcher, {{0, 0, 0, 0, 0, 12, 0}, {}}, "OpenCode v2 projection with overlapping messages");
    sql(custom / "Code/User/globalStorage/github.copilot-chat/agent-traces.db", R"(
      CREATE TABLE spans(span_id TEXT PRIMARY KEY,operation_name TEXT,start_time_ms INTEGER);
      CREATE TABLE span_attributes(span_id TEXT,key TEXT,value TEXT);
      INSERT INTO spans VALUES('turn','chat',4070908800000);
      INSERT INTO span_attributes VALUES('turn','gen_ai.usage.input_tokens','121'),
      ('turn','gen_ai.usage.output_tokens','10'),('turn','gen_ai.usage.cache_read.input_tokens','91');)");
    expect(watcher, {{0, 0, 0, 0, 0, 0, 40}, {0, 0, 0, 0, 0, 0, 91}}, "Copilot VS Code");
    require(watcher.status(3) == drift::LinkState::NoCounts, "zero counters");
    watcher.enable(0);
    require(watcher.status(6) == drift::LinkState::Off, "disabled source");

#ifndef _WIN32
    const auto linked = home.dir / "linked";
    fs::create_directory(linked);
    const auto size = fs::file_size(bridge);
    fs::create_symlink(bridge, linked / "usage.jsonl");
    require(recordUsage({"other", "linked", "99", "0"}, linked) == 1 && fs::file_size(bridge) == size,
            "followed bridge symlink");
#endif
}
} // namespace

int main() {
    try {
        run();
        std::cout
            << "Usage tests passed for seven sources, cache reads, retries, rotation and toggles.\n";
        return 0;
    } catch (const std::exception &error) {
        std::cerr << "Usage test failed: " << error.what() << '\n';
        return 1;
    }
}
