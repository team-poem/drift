#pragma once
#include "updates.hpp"
#include <array>
#include <cstdint>
#include <filesystem>

namespace drift::update {
constexpr std::size_t payloadLimit = 32 * 1024 * 1024;
using PublicKey = std::array<std::uint8_t, 32>;
// SUPublicEDKey from Source/Info.plist.
constexpr PublicKey releaseKey{0x7b, 0x45, 0xe5, 0xf1, 0xda, 0x0d, 0x2e, 0x0b, 0xe2, 0x65, 0x6b,
                               0x30, 0xc4, 0x2c, 0x36, 0x25, 0xc7, 0x61, 0x04, 0x77, 0xd0, 0x5b,
                               0x3b, 0x72, 0xca, 0x48, 0x7d, 0x68, 0x7c, 0x5f, 0x42, 0x4c};

struct Release {
    std::string version;
    bool sidecars = false;
};
Release parseRelease(const std::string &body, const std::string &platform);
std::string verifiedDigest(const std::string &manifest, const std::string &version,
                           const std::string &platform, const PublicKey &key);
bool matchesPlatform(const std::string &data, const std::string &platform);
std::string sha256(const std::string &data);
std::filesystem::path executable();

// The process owns at most one pending replacement, from stageUpdate until
// the event loop stops and releases its single-instance lock.
bool install(const std::filesystem::path &target, const std::string &data, const std::string &digest);
} // namespace drift::update
