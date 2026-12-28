#include "drift_version.h"
// Checks only download metadata. The user must choose Update & Relaunch
// before Drift fetches an executable.
#ifdef _WIN32
#define WIN32_LEAN_AND_MEAN
#define NOMINMAX
#include <windows.h>
#include <winhttp.h>
#elif defined(__linux__)
#include <curl/curl.h>
#endif
#include "update_internal.hpp"
#include <monocypher-ed25519.h>
#include <nlohmann/json.hpp>
#include <charconv>
#include <chrono>
#include <memory>

namespace drift {
namespace {
constexpr std::size_t metadataLimit = 512 * 1024;
constexpr char api[] = "api.github.com";
constexpr char downloads[] = "github.com";
constexpr char cdn[] = "release-assets.githubusercontent.com";
#if defined(_WIN64) && (defined(__x86_64__) || defined(_M_X64))
constexpr char target[] = "windows-x64";
#elif defined(__linux__) && defined(__aarch64__)
constexpr char target[] = "linux-arm64";
#elif defined(__linux__) && defined(__x86_64__)
constexpr char target[] = "linux-x64";
#else
constexpr char target[] = "";
#endif

using Version = std::array<unsigned, 3>;
constexpr Version current{DRIFT_COMPONENTS};

bool newer(const std::string &tag) {
    if (tag.empty() || tag[0] != 'v') return false;
    Version version{};
    auto p = tag.data() + 1, end = tag.data() + tag.size();
    for (std::size_t i = 0; i < version.size(); ++i) {
        if (i && (p == end || *p++ != '.')) return false;
        auto result = std::from_chars(p, end, version[i]);
        if (result.ec != std::errc{} || (*p == '0' && result.ptr - p > 1)) return false;
        p = result.ptr;
    }
    return p == end && version > current;
}

bool supported(const std::string &platform) {
    return platform == "windows-x64" || platform == "linux-x64" || platform == "linux-arm64";
}

std::string name(const std::string &version, const std::string &platform) {
    return "Drift-" + version + "-" + platform;
}

struct Response {
    std::size_t limit;
    std::string body, location;
};

#ifdef _WIN32
struct HttpHandle {
    HINTERNET value;
    ~HttpHandle() {
        if (value) WinHttpCloseHandle(value);
    }
};

bool fetch(const std::string &host, const std::string &path, Response &out,
           const std::string &key = {}) {
    using namespace std::chrono;
    auto deadline = steady_clock::now() + seconds(out.limit == update::payloadLimit ? 60 : 8);
    HttpHandle session{WinHttpOpen(DRIFT_AGENT_W, WINHTTP_ACCESS_TYPE_NO_PROXY, WINHTTP_NO_PROXY_NAME,
                                   WINHTTP_NO_PROXY_BYPASS, 0)};
    if (!session.value || !WinHttpSetTimeouts(session.value, 2000, 3000, 2000, 3000)) return false;
    std::wstring domain(host.begin(), host.end()), uri(path.begin(), path.end());
    HttpHandle server{WinHttpConnect(session.value, domain.c_str(), INTERNET_DEFAULT_HTTPS_PORT, 0)};
    if (!server.value) return false;
    HttpHandle request{WinHttpOpenRequest(server.value, L"GET", uri.c_str(), nullptr,
                                          WINHTTP_NO_REFERER, WINHTTP_DEFAULT_ACCEPT_TYPES,
                                          WINHTTP_FLAG_SECURE)};
    auto h = request.value;
    std::wstring auth = L"Authorization: Bearer " + std::wstring(key.begin(), key.end());
    DWORD disable =
        WINHTTP_DISABLE_REDIRECTS | WINHTTP_DISABLE_AUTHENTICATION | WINHTTP_DISABLE_COOKIES;
    if (!h || !WinHttpSetOption(h, WINHTTP_OPTION_DISABLE_FEATURE, &disable, sizeof(disable)) ||
        !WinHttpSendRequest(h, key.empty() ? nullptr : auth.c_str(),
                            DWORD(key.empty() ? 0 : auth.size()), WINHTTP_NO_REQUEST_DATA, 0, 0, 0) ||
        !WinHttpReceiveResponse(h, nullptr))
        return false;
    DWORD status = 0, bytes = sizeof(status);
    if (!WinHttpQueryHeaders(h, WINHTTP_QUERY_STATUS_CODE | WINHTTP_QUERY_FLAG_NUMBER,
                             WINHTTP_HEADER_NAME_BY_INDEX, &status, &bytes, WINHTTP_NO_HEADER_INDEX))
        return false;
    if (status == 302 && host == downloads) {
        wchar_t buffer[8192];
        bytes = sizeof(buffer);
        if (!WinHttpQueryHeaders(h, WINHTTP_QUERY_LOCATION, WINHTTP_HEADER_NAME_BY_INDEX, buffer,
                                 &bytes, WINHTTP_NO_HEADER_INDEX))
            return false;
        for (std::size_t i = 0; i < bytes / sizeof(wchar_t); ++i) {
            if (buffer[i] < 33 || buffer[i] > 126) return false;
            out.location.push_back(char(buffer[i]));
        }
        return true;
    }
    if (status != 200) return false;
    char data[16384];
    while (steady_clock::now() < deadline) {
        DWORD read = 0;
        if (!WinHttpReadData(h, data, sizeof(data), &read) || read > out.limit - out.body.size())
            return false;
        if (!read) return true;
        out.body.append(data, read);
    }
    return false;
}
#elif defined(__linux__)
std::size_t receive(char *data, std::size_t size, std::size_t count, void *context) {
    auto &out = *static_cast<Response *>(context);
    if (!size || count > (out.limit - out.body.size()) / size) return 0;
    try {
        out.body.append(data, count * size);
        return count * size;
    } catch (...) {
        return 0;
    }
}

bool fetch(const std::string &host, const std::string &path, Response &out,
           const std::string &key = {}) {
    struct Library {
        CURLcode status = curl_global_init(CURL_GLOBAL_DEFAULT);
        ~Library() {
            if (status == CURLE_OK) curl_global_cleanup();
        }
    };
    static Library library;
    if (library.status != CURLE_OK) return false;
    std::unique_ptr<CURL, decltype(&curl_easy_cleanup)> request(curl_easy_init(), curl_easy_cleanup);
    auto h = request.get();
    auto url = "https://" + host + path;
    long status = 0;
    long timeout = out.limit == update::payloadLimit ? 60000 : 8000;
    if (!h || curl_easy_setopt(h, CURLOPT_URL, url.c_str()) != CURLE_OK ||
        curl_easy_setopt(h, CURLOPT_USERAGENT, "Drift/" DRIFT_VERSION) != CURLE_OK ||
        curl_easy_setopt(h, CURLOPT_NOSIGNAL, 1L) != CURLE_OK ||
        curl_easy_setopt(h, CURLOPT_PROXY, "") != CURLE_OK ||
        curl_easy_setopt(h, CURLOPT_HTTPAUTH, long(key.empty() ? CURLAUTH_NONE : CURLAUTH_BEARER)) !=
            CURLE_OK ||
        (!key.empty() && curl_easy_setopt(h, CURLOPT_XOAUTH2_BEARER, key.c_str()) != CURLE_OK) ||
        curl_easy_setopt(h, CURLOPT_FOLLOWLOCATION, 0L) != CURLE_OK ||
        curl_easy_setopt(h, CURLOPT_CONNECTTIMEOUT_MS, 3000L) != CURLE_OK ||
        curl_easy_setopt(h, CURLOPT_TIMEOUT_MS, timeout) != CURLE_OK ||
        curl_easy_setopt(h, CURLOPT_MAXFILESIZE_LARGE, curl_off_t(out.limit)) != CURLE_OK ||
        curl_easy_setopt(h, CURLOPT_WRITEFUNCTION, receive) != CURLE_OK ||
        curl_easy_setopt(h, CURLOPT_WRITEDATA, &out) != CURLE_OK || curl_easy_perform(h) != CURLE_OK ||
        curl_easy_getinfo(h, CURLINFO_RESPONSE_CODE, &status) != CURLE_OK)
        return false;
    if (status == 200) return true;
    char *location = nullptr;
    if (status != 302 || host != downloads ||
        curl_easy_getinfo(h, CURLINFO_REDIRECT_URL, &location) != CURLE_OK || !location)
        return false;
    out.location = location;
    return true;
}
#else
bool fetch(const std::string &, const std::string &, Response &, const std::string & = {}) {
    return false;
}
#endif

// Construct the URL from validated components, ignoring every URL in the
// release JSON. Allow just GitHub's HTTPS redirect to its asset host.
std::string asset(const std::string &version, const char *suffix, std::size_t limit) {
    auto path = "/team-poem/drift/releases/download/v" + version + "/" + name(version, target) + suffix;
    Response out{limit, {}, {}};
    if (!fetch(downloads, path, out)) return {};
    if (!out.location.empty()) {
        std::string prefix = std::string("https://") + cdn + "/";
        if (out.location.compare(0, prefix.size(), prefix) != 0) return {};
        out.body.clear();
        if (!fetch(cdn, out.location.substr(prefix.size() - 1), out)) return {};
    }
    return std::move(out.body);
}

std::string checkManifest(const std::string &version) {
    return update::verifiedDigest(asset(version, ".update", 4096), version, target, update::releaseKey);
}
} // namespace

std::string deepBalance() {
    auto raw = std::getenv("DEEPSEEK_API_KEY");
    if (!raw) return {};
    std::string key(raw);
    if (key.empty() || key.size() > 1024 ||
        key.find_first_not_of("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-_.") !=
            std::string::npos)
        return {};
    Response out{65536, {}, {}};
    return fetch("api.deepseek.com", "/user/balance", out, key) && out.location.empty() ? out.body
                                                                                        : std::string{};
}
namespace update {
Release parseRelease(const std::string &body, const std::string &platform) {
    if (body.size() > metadataLimit) return {"error"};
    try {
        auto release = nlohmann::json::parse(body);
        auto tag = release.at("tag_name").get<std::string>();
        const auto &assets = release.at("assets");
        if (!assets.is_array()) return {"error"};
        if (release.value("draft", false) || release.value("prerelease", false) || !newer(tag) ||
            !supported(platform))
            return {};
        auto version = tag.substr(1);
        auto base = name(version, platform);
        auto archive = base + (platform == "windows-x64" ? ".zip" : ".tar.gz");
        bool manual = false, binary = false, manifest = false;
        for (const auto &asset : assets) {
            if (!asset.is_object() || asset.value("state", "") != "uploaded") continue;
            auto file = asset.value("name", "");
            if (file == archive) manual = true;
            if (file == base + ".bin") binary = true;
            if (file == base + ".update") manifest = true;
        }
        return manual ? Release{version, binary && manifest} : Release{};
    } catch (const nlohmann::json::exception &) {
        return {"error"};
    }
}

std::string verifiedDigest(const std::string &manifest, const std::string &version,
                           const std::string &platform, const PublicKey &key) {
    if (!newer("v" + version) || !supported(platform)) return {};
    auto header = "com.team-poem.drift\n" + name(version, platform) + ".bin\n";
    // 64 hex digest characters, a newline, then the 64-byte detached signature.
    auto size = header.size() + 65;
    if (manifest.size() != size + 64 || manifest.compare(0, header.size(), header) != 0 ||
        manifest[size - 1] != '\n')
        return {};
    auto hash = manifest.substr(header.size(), 64);
    if (hash.find_first_not_of("0123456789abcdef") != std::string::npos) return {};
    auto bytes = reinterpret_cast<const std::uint8_t *>(manifest.data());
    return crypto_ed25519_check(bytes + size, key.data(), bytes, size) == 0 ? hash : std::string{};
}

bool matchesPlatform(const std::string &data, const std::string &platform) {
    if (data.size() < 64 || data.size() > payloadLimit || !supported(platform)) return false;
    auto bytes = reinterpret_cast<const std::uint8_t *>(data.data());
    if (platform == "windows-x64") {
        std::uint32_t offset = 0;
        for (int i = 0; i < 4; i++)
            offset |= std::uint32_t(bytes[60 + i]) << (8 * i);
        return data.compare(0, 2, "MZ") == 0 && offset <= data.size() - 6 &&
               data.compare(offset, 6, "PE\0\0d\x86", 6) == 0;
    }
    return data.compare(0, 6,
                        "\x7f"
                        "ELF\x02\x01") == 0 &&
           bytes[19] == 0 && bytes[18] == (platform == "linux-arm64" ? 183 : 62);
}
} // namespace update

std::string publishedVersion(const std::string &body, const std::string &platform) {
    return update::parseRelease(body, platform).version;
}

UpdateOffer checkReleases() {
    if (!*target) return {};
    try {
        Response out{metadataLimit, {}, {}};
        if (!fetch(api, "/repos/team-poem/drift/releases/latest", out)) return {"error", {}};
        auto release = update::parseRelease(out.body, target);
        return {release.version, release.sidecars ? checkManifest(release.version) : std::string{}};
    } catch (const std::exception &) {
        return {"error", {}};
    }
}

bool stageUpdate(UpdateOffer offer) {
    try {
        if (!*target || !newer("v" + offer.version) || offer.digest.empty() ||
            checkManifest(offer.version) != offer.digest)
            return false;
        auto data = asset(offer.version, ".bin", update::payloadLimit);
        return update::matchesPlatform(data, target) &&
               update::install(update::executable(), data, offer.digest);
    } catch (const std::exception &) {
        return false;
    }
}
} // namespace drift
