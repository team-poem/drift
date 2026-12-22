// Release checks read public metadata only. The user opens GitHub to download.
#ifdef _WIN32
#define WIN32_LEAN_AND_MEAN
#define NOMINMAX
#include <windows.h>
#include <winhttp.h>
#elif defined(__linux__)
#include <curl/curl.h>
#endif
#include "internal.hpp"
#include <nlohmann/json.hpp>
#include <charconv>
#include <chrono>
#include <memory>

namespace drift {
namespace {
constexpr std::size_t limit = 512 * 1024;
using Version = std::array<unsigned, 3>;
constexpr Version current{0, 3, 3};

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

#ifdef _WIN32
struct HttpHandle {
    HINTERNET value;
    ~HttpHandle() {
        if (value) WinHttpCloseHandle(value);
    }
};

bool fetch(std::string &body) {
    using namespace std::chrono;
    auto deadline = steady_clock::now() + seconds(8);
    HttpHandle session{WinHttpOpen(L"Drift/0.3.3", WINHTTP_ACCESS_TYPE_NO_PROXY, WINHTTP_NO_PROXY_NAME,
                                   WINHTTP_NO_PROXY_BYPASS, 0)};
    if (!session.value || !WinHttpSetTimeouts(session.value, 2000, 3000, 2000, 3000)) return false;
    HttpHandle server{WinHttpConnect(session.value, L"api.github.com", INTERNET_DEFAULT_HTTPS_PORT, 0)};
    if (!server.value) return false;
    HttpHandle request{
        WinHttpOpenRequest(server.value, L"GET", L"/repos/team-poem/drift/releases/latest", nullptr,
                           WINHTTP_NO_REFERER, WINHTTP_DEFAULT_ACCEPT_TYPES, WINHTTP_FLAG_SECURE)};
    auto h = request.value;
    DWORD disable =
        WINHTTP_DISABLE_REDIRECTS | WINHTTP_DISABLE_AUTHENTICATION | WINHTTP_DISABLE_COOKIES;
    if (!h || !WinHttpSetOption(h, WINHTTP_OPTION_DISABLE_FEATURE, &disable, sizeof(disable)) ||
        !WinHttpSendRequest(h, WINHTTP_NO_ADDITIONAL_HEADERS, 0, WINHTTP_NO_REQUEST_DATA, 0, 0, 0) ||
        !WinHttpReceiveResponse(h, nullptr))
        return false;
    DWORD status = 0, bytes = sizeof(status);
    if (!WinHttpQueryHeaders(h, WINHTTP_QUERY_STATUS_CODE | WINHTTP_QUERY_FLAG_NUMBER,
                             WINHTTP_HEADER_NAME_BY_INDEX, &status, &bytes, WINHTTP_NO_HEADER_INDEX) ||
        status != 200)
        return false;
    char data[16384];
    while (steady_clock::now() < deadline) {
        DWORD read = 0;
        if (!WinHttpReadData(h, data, sizeof(data), &read) || read > limit - body.size()) return false;
        if (!read) return true;
        body.append(data, read);
    }
    return false;
}
#elif defined(__linux__)
std::size_t receive(char *data, std::size_t size, std::size_t count, void *context) {
    auto &body = *static_cast<std::string *>(context);
    if (!size || count > (limit - body.size()) / size) return 0;
    try {
        body.append(data, count * size);
        return count * size;
    } catch (...) {
        return 0;
    }
}

bool fetch(std::string &body) {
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
    constexpr char url[] = "https://api.github.com/repos/team-poem/drift/releases/latest";
    long status = 0;
    return h && curl_easy_setopt(h, CURLOPT_URL, url) == CURLE_OK &&
           curl_easy_setopt(h, CURLOPT_USERAGENT, "Drift/0.3.3") == CURLE_OK &&
           curl_easy_setopt(h, CURLOPT_NOSIGNAL, 1L) == CURLE_OK &&
           curl_easy_setopt(h, CURLOPT_PROXY, "") == CURLE_OK &&
           curl_easy_setopt(h, CURLOPT_HTTPAUTH, long(CURLAUTH_NONE)) == CURLE_OK &&
           curl_easy_setopt(h, CURLOPT_FOLLOWLOCATION, 0L) == CURLE_OK &&
           curl_easy_setopt(h, CURLOPT_CONNECTTIMEOUT_MS, 3000L) == CURLE_OK &&
           curl_easy_setopt(h, CURLOPT_TIMEOUT_MS, 8000L) == CURLE_OK &&
           curl_easy_setopt(h, CURLOPT_MAXFILESIZE_LARGE, curl_off_t(limit)) == CURLE_OK &&
           curl_easy_setopt(h, CURLOPT_WRITEFUNCTION, receive) == CURLE_OK &&
           curl_easy_setopt(h, CURLOPT_WRITEDATA, &body) == CURLE_OK &&
           curl_easy_perform(h) == CURLE_OK &&
           curl_easy_getinfo(h, CURLINFO_RESPONSE_CODE, &status) == CURLE_OK && status == 200;
}
#else
bool fetch(std::string &) {
    return false;
}
#endif
} // namespace

std::string publishedVersion(const std::string &body, const std::string &platform) {
    if (body.size() > limit) return "error";
    try {
        auto release = nlohmann::json::parse(body);
        auto tag = release.at("tag_name").get<std::string>();
        const auto &assets = release.at("assets");
        if (!assets.is_array()) return "error";
        if (release.value("draft", false) || release.value("prerelease", false) || !newer(tag))
            return {};
        if (platform != "windows-x64" && platform != "linux-x64" && platform != "linux-arm64")
            return {};
        auto version = tag.substr(1);
        auto name =
            "Drift-" + version + "-" + platform + (platform == "windows-x64" ? ".zip" : ".tar.gz");
        for (const auto &asset : assets)
            if (asset.is_object() && asset.value("name", "") == name &&
                asset.value("state", "") == "uploaded")
                return version;
        return {};
    } catch (const nlohmann::json::exception &) {
        return "error";
    }
}

std::string checkReleases() {
#if defined(_WIN64) && (defined(__x86_64__) || defined(_M_X64))
    constexpr char platform[] = "windows-x64";
#elif defined(__linux__) && defined(__aarch64__)
    constexpr char platform[] = "linux-arm64";
#elif defined(__linux__) && defined(__x86_64__)
    constexpr char platform[] = "linux-x64";
#else
    constexpr char platform[] = "";
#endif
    if (platform[0] == '\0') return {};
    try {
        std::string body;
        return fetch(body) ? publishedVersion(body, platform) : "error";
    } catch (const std::exception &) {
        return "error";
    }
}
} // namespace drift
