// All downloads here are synthetic. Only copies of this test run as a candidate.
#include "update_internal.hpp"
#include <cassert>
#include <chrono>
#include <fstream>
#include <iostream>
#include <random>
#include <thread>

namespace fs = std::filesystem;
using namespace drift::update;
using std::string;

namespace {
void metadata() {
    string archive = R"({"state":"uploaded","name":"Drift-99.1.2-linux-x64.tar.gz"})";
    string binary = R"({"state":"uploaded","name":"Drift-99.1.2-linux-x64.bin"})";
    string manifest = R"({"state":"uploaded","name":"Drift-99.1.2-linux-x64.update"})";
    auto parse = [](const string &assets, string fields = "") {
        return parseRelease("{\"tag_name\":\"v99.1.2\"," + fields + "\"assets\":[" + assets + "]}",
                            "linux-x64");
    };
    assert(parse(archive).version == "99.1.2" && !parse(archive).sidecars);
    assert(!parse(archive + "," + binary).sidecars);
    assert(parse(binary + "," + manifest).version.empty());
    auto all = archive + "," + binary + "," + manifest;
    assert(parse(all).sidecars);
    assert(parse(all, "\"prerelease\":true,").version.empty());
    assert(parse(all, "\"draft\":true,").version.empty());
    all.replace(all.rfind("uploaded"), 8, "starter");
    assert(!parse(all).sidecars);
    assert(parseRelease("{}", "linux-arm64").version == "error");
    assert(parseRelease(string(524289, ' '), "linux-x64").version == "error");
}

void signatures() {
    // RFC 8032 test key 1, with a detached signature from libsodium over
    // the exact three lines below. Drift does not trust this key.
    constexpr PublicKey fixture{0xd7, 0x5a, 0x98, 0x01, 0x82, 0xb1, 0x0a, 0xb7, 0xd5, 0x4b, 0xfe,
                                0xd3, 0xc9, 0x64, 0x07, 0x3a, 0x0e, 0xe1, 0x72, 0xf3, 0xda, 0xa6,
                                0x23, 0x25, 0xaf, 0x02, 0x1a, 0x68, 0xf7, 0x07, 0x51, 0x1a};
    string hash = "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad";
    assert(sha256("abc") == hash);
    string proof = "com.team-poem.drift\nDrift-99.1.2-linux-x64.bin\n" + hash + "\n" +
                   "\x6e\x33\x69\x19\x07\x12\x20\xef\x35\xe4\xa5\x62\x35\xf0\x29\x29"
                   "\xbf\xcd\x9b\xa5\x18\xdb\x5d\xbd\x8b\xef\x99\xd6\x8f\xde\x93\x24"
                   "\x9a\x79\x7c\xb2\x2f\x83\x81\x94\xa5\x76\x4d\x76\x21\x2b\x3a\x65"
                   "\x83\xac\xc5\xaf\x91\xd9\x37\xfe\xa3\x90\x38\x2b\x9f\xd5\x37\x0a";
    auto check = [&](const string &bytes) {
        return verifiedDigest(bytes, "99.1.2", "linux-x64", fixture);
    };
    assert(check(proof) == hash);
    assert(verifiedDigest(proof, "99.1.2", "linux-x64", releaseKey).empty());
    assert(verifiedDigest(proof, "99.1.2", "linux-arm64", fixture).empty());
    assert(verifiedDigest(proof, "99.1.3", "linux-x64", fixture).empty());
    assert(verifiedDigest(proof, "0.3.2", "linux-x64", fixture).empty());
    assert(check(proof + "!").empty());
    assert(check(proof.substr(0, proof.size() - 1)).empty());
    auto forged = proof;
    forged[forged.find(hash)] = 'a';
    assert(check(forged).empty());
    proof.back() ^= 1;
    assert(check(proof).empty());
}

void formats() {
    string image(128, '\0');
    image.replace(0, 6,
                  "\x7f"
                  "ELF\x02\x01");
    image[18] = 62;
    assert(matchesPlatform(image, "linux-x64"));
    assert(!matchesPlatform(image, "linux-arm64"));
    image[18] = char(183);
    assert(matchesPlatform(image, "linux-arm64"));
    assert(!matchesPlatform(image, "windows-x64"));
    image.replace(0, 2, "MZ");
    image[60] = 64;
    image.replace(64, 6, "PE\0\0d\x86", 6);
    assert(matchesPlatform(image, "windows-x64"));
    image[63] = char(255);
    assert(!matchesPlatform(image, "windows-x64"));
}

string readFile(const fs::path &path) {
    std::ifstream stream(path, std::ios::binary);
    return {std::istreambuf_iterator<char>(stream), {}};
}

void replacements(const fs::path &self) {
    auto folder =
        fs::temp_directory_path() / ("drift-update-test-" + std::to_string(std::random_device{}()));
    if (!fs::create_directory(folder)) throw std::runtime_error("Cannot create fixture folder");
    auto app = folder / "team-poem-drift";
    if (!fs::create_directory(app)) throw std::runtime_error("Cannot create fixture app folder");
#ifdef _WIN32
    auto target = app / "Drift.exe";
#else
    auto target = app / "drift";
    fs::permissions(app, fs::perms::owner_all);
#endif
    std::ofstream(target) << "previous";
#ifndef _WIN32
    fs::permissions(target, fs::perms::owner_all);
#endif
    auto data = readFile(self);
    auto digest = sha256(data);
    assert(!install(target, data, sha256("some other file")));
    assert(!install(target, "invalid", sha256("invalid")));
    assert(readFile(target) == "previous");
#ifndef _WIN32
    auto link = app / "symlink";
    fs::create_symlink(target, link);
    assert(!install(link, data, digest));
    auto record = app / ".installed";
    auto tail = "  team-poem-drift/drift\nanother entry\n";
    std::ofstream(record) << sha256("stale") << tail;
    assert(!install(target, data, digest));
    std::ofstream(record) << sha256("previous") << tail;
#endif
    assert(install(target, data, digest));
    assert(!install(target, data, digest));
    assert(readFile(target) == data);
#ifndef _WIN32
    assert(readFile(record) == digest + tail);
#endif
    assert(drift::finishUpdate(1) == 1);
    assert(readFile(target) == "previous");
#ifndef _WIN32
    assert(readFile(record) == sha256("previous") + tail);
    fs::remove(record); // Also exercise a portable installation.
#endif
    assert(install(target, data, digest));
    std::ofstream(target) << "changed after staging";
    assert(drift::finishUpdate(0) == 1);
    assert(readFile(target) == "previous");
    assert(install(target, data, digest));
    assert(drift::finishUpdate(0) == 0);
    for (int i = 0; i < 300 && readFile(app / "relaunched") != "yes"; i++)
        std::this_thread::sleep_for(std::chrono::milliseconds(50));
    assert(readFile(app / "relaunched") == "yes");
    for (int i = 0; i < 100; i++) {
        std::error_code error;
        fs::remove_all(folder, error);
        if (!error) return;
        std::this_thread::sleep_for(std::chrono::milliseconds(50));
    }
    assert(false && "could not clean up temporary test");
}
} // namespace

int main(int argc, char **argv) {
    if (argc == 2 && string(argv[1]) == "--self-test") return 0;
#if defined(_WIN32) || defined(__linux__)
    auto self = executable();
#else
    auto self = fs::canonical(argv[0]);
#endif
    if (argc == 2 && string(argv[1]) == "--show") {
        auto app = self.parent_path();
        if (app.parent_path().filename().string().find("drift-update-test-") != 0) return 1;
        // Exercise rollback while the original process is still running.
        auto bytes = readFile(self);
        if (!install(self, bytes, sha256(bytes)) || drift::finishUpdate(1) != 1 ||
            readFile(self) != bytes)
            return 1;
        std::ofstream(app / "relaunched") << "yes";
        return 0;
    }
    metadata();
    signatures();
    formats();
    replacements(self);
    std::cout << "Signed offers, rejected downloads, rollback and relaunch passed.\n";
}
