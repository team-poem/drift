#include "state.hpp"
#include <nlohmann/json.hpp>
#include <fstream>
#include <ctime>
#include <limits>
#include <random>
#ifdef _WIN32
#ifndef NOMINMAX
#define NOMINMAX
#endif
#include <windows.h>
#else
#include <cerrno>
#include <unistd.h>
#endif

namespace drift {
using json = nlohmann::json;
namespace {
// Counting local dates avoids treating a 23- or 25-hour day as two days or none.
int ordinal(int year, int dayOfYear) {
    int y = year - 1;
    return 365 * y + y / 4 - y / 100 + y / 400 + dayOfYear + 1;
}
std::uint32_t newSeed(const std::vector<Profile> &pod) {
    std::random_device random;
    std::uint32_t seed = random();
    while (!seed ||
           std::any_of(pod.begin(), pod.end(), [seed](const Profile &p) { return p.seed == seed; }))
        ++seed;
    return seed;
}

// The native inputs return UTF-8. Truncate only between characters and collapse whitespace.
std::string profileName(const std::string &str) {
    std::string result;
    int count = 0;
    bool space = false;
    for (size_t i = 0; i < str.size() && count < 24;) {
        size_t start = i;
        unsigned ch = static_cast<unsigned char>(str[i++]);
        if (ch >= 128) {
            if (ch < 194 || ch > 244) return {};
            int extra = ch < 224 ? 1 : ch < 240 ? 2 : 3;
            ch &= 0x7f >> (extra + 1);
            for (int n = 0; n < extra; ++n) {
                if (i == str.size() || (str[i] & 0xc0) != 0x80) return {};
                ch = (ch << 6) | (str[i++] & 0x3f);
            }
            if ((extra == 2 && ch < 2048) || (extra == 3 && ch < 65536) ||
                (ch >= 0xd800 && ch <= 0xdfff) || ch > 0x10ffff)
                return {};
        }
        if (ch <= ' ' || (ch >= 0x7f && ch <= 0xa0) || ch == 0x1680 || (ch >= 0x2000 && ch <= 0x200a) ||
            ch == 0x2028 || ch == 0x2029 || ch == 0x202f || ch == 0x205f || ch == 0x3000) {
            space = count > 0;
            continue;
        }
        if (space) {
            if (++count == 24) break;
            result += ' ';
            space = false;
        }
        result.append(str, start, i - start);
        ++count;
    }
    return result;
}
} // namespace

int State::bestLevel() const {
    int best = 1;
    for (const auto &p : pod)
        best = std::max(best, p.level());
    return best;
}
int State::unlocked() const {
    int best = bestLevel(), n = 0;
    while (n + 1 < SeaStops && distance / 1000 >= std::uint64_t(seaStop(n + 1).km) &&
           best >= seaStop(n + 1).level)
        ++n;
    return n;
}
int State::friends() const {
    return distance < 1000 ? 0 : (1 << std::min(unlocked() + 1, int(SeaCoast))) - 1;
}
void State::midnight() {
    auto now = std::time(nullptr);
    std::tm tm{};
#ifdef _WIN32
    if (localtime_s(&tm, &now)) return;
#else
    if (!localtime_r(&now, &tm)) return;
#endif
    rollDay(ordinal(1900 + tm.tm_year, tm.tm_yday));
}
void State::rollDay(int date) {
    if (date == today.date) return;
    if (today.date && (today.xp || today.fresh() || today.counts.cached != Counts{}))
        recent[today.date] = today;
    // Retain a previously visited date across timezone changes, but don't include future days in mix.
    auto i = recent.find(date);
    today = i == recent.end() ? Day{} : i->second;
    today.date = date;
    recent.erase(date);
    recent.erase(recent.begin(), recent.lower_bound(date - 29));
    recent.erase(recent.upper_bound(date + 29), recent.end());
}
Counts State::mix() const {
    auto totals = today.counts.fresh;
    for (const auto &[date, day] : recent) {
        if (date < today.date - 29 || date >= today.date) continue;
        for (size_t i = 0; i < totals.size(); ++i)
            totals[i] += day.counts.fresh[i];
    }
    return totals;
}
Color State::accent() const {
    if (!grow || !tint) return 0;
    auto shares = mix();
    auto total = std::accumulate(shares.begin(), shares.end(), std::uint64_t(0));
    if (!total) return 0;
    Color result = 0;
    for (int shift : {0, 8, 16}) {
        double sum = 0;
        for (size_t i = 0; i < shares.size(); ++i)
            sum += double(shares[i]) * ((mixColors[i] >> shift) & 255);
        result |= Color(std::round(sum / total)) << shift;
    }
    return result;
}
void State::begin() {
    grow = true;
    if (!active().born) {
        active().born = today.date;
        active().species = kind;
    }
    if (!active().seed) active().seed = newSeed(pod);
    kind = active().species;
}
double State::widthForMode(int mode) const {
    if (!grow || mode == 2) return 112;
    if (mode == 3) return 68;
    int from = active().stage(), to = active().nextStage();
    double amount = std::clamp(double(active().level() - milestones[from]) /
                                   std::max(1, milestones[to] - milestones[from]),
                               0., 1.);
    double natural = growthWidths[from] + .65 * (growthWidths[to] - growthWidths[from]) * amount;
    return mode == 1 ? std::min(100., natural * .82) : natural;
}
void State::setSpecies(int species) {
    if (species < 0 || species > 5) return;
    kind = species;
    if (grow || !active().born) active().species = kind;
}
bool State::select(int i) {
    if (!grow || i < 0 || i >= int(pod.size())) return false;
    index = i;
    kind = active().species;
    partner = -1;
    levelUp = evolved = false;
    advance();
    return true;
}
bool State::adopt(const std::string &name, int species) {
    if (!canAdopt() || species < 0 || species > 5) return false;
    Profile calf;
    calf.name = profileName(name);
    if (calf.name.empty()) calf.name = (ko ? "새끼 " : "Calf ") + std::to_string(pod.size());
    calf.born = today.date;
    calf.seed = newSeed(pod);
    calf.species = species;
    pod.push_back(calf);
    return select(int(pod.size() - 1));
}
bool State::rename(const std::string &name) {
    auto clean = profileName(name);
    if (!grow || clean.empty() || clean == active().name) return false;
    active().name = clean;
    return true;
}
// A pair shares one record on its earlier pod member, regardless of who leads.
// Slots 0–6 belong to the active whale's guide entries.
static std::pair<int, int> visitKey(const State &s, int slot) {
    if (slot >= 0 && slot < 7) return {s.index, slot};
    if (slot != 7 || s.partner < 0 || s.partner >= int(s.pod.size()) || s.partner == s.index)
        return {-1, -1};
    return {std::min(s.index, s.partner), 7 + std::max(s.index, s.partner)};
}
int State::visitDays(int slot) const {
    auto [owner, key] = visitKey(*this, slot);
    if (owner < 0) return 0;
    const auto &visits = pod[owner].visits;
    auto it = visits.find(key);
    return it == visits.end() ? 0 : it->second.count;
}
bool State::rememberSwim(int mask) {
    if (!grow || today.date <= 0) return false;
    bool changed = false;
    for (int slot = 0; slot < 8; ++slot) {
        if (!(mask & (1 << slot))) continue;
        auto [owner, key] = visitKey(*this, slot);
        if (owner < 0) continue;
        auto &visit = pod[owner].visits[key];
        if (visit.lastDay >= today.date) continue;
        visit.lastDay = today.date;
        ++visit.count;
        changed = true;
    }
    return changed;
}
void State::advance() {
    if (!grow || !autoEvolve) return;
    // Entering adulthood requires an explicit theme choice, even in automatic mode.
    while (active().pending() && active().nextStage() != 2) {
        if (!active().form) active().firstEvolutionDay = active().ageInDays(today.date);
        ++active().form;
        if (!quietEvolution) evolved = true;
    }
}
bool State::evolve(int stage, int route) {
    if (!grow || route < 0 || route > 5) return false;
    auto &p = active();
    if (p.pending() && stage == p.nextStage()) {
        if (!p.form) p.firstEvolutionDay = p.ageInDays(today.date);
        ++p.form;
        if (stage >= 2) p.route = route;
        if (!quietEvolution) evolved = true;
        advance();
        return true;
    }
    if (stage != p.stage() || stage < 2 || route == p.route) return false;
    p.route = route;
    return true;
}

int State::earn(int amount) {
    if (!grow || amount < 0) return 0;
    auto &p = active();
    int before = unlocked(), level = p.level();
    auto award = [&](int id, bool done) {
        if (done && !(achievements & (1 << id))) {
            achievements |= 1 << id;
            ++today.badges;
            return 30;
        }
        return 0;
    };
    auto add = [](int &value, int delta) {
        value += std::min(delta, std::numeric_limits<int>::max() - value);
    };
    add(amount, award(0, distance >= 100000));
    add(amount, award(1, workDays >= 7));
    add(amount, award(2, focusCount >= 10));
    add(amount, award(3, p.bond == 100));
    add(amount, award(4, workDays >= 100));
    add(p.xp, amount);
    // XP from this activity may itself qualify the pod for the final region.
    int frontier = unlocked();
    if (frontier > before) region = frontier;
    int bonus = award(5, frontier >= SeaCoast - 1);
    add(p.xp, bonus);
    add(amount, bonus);
    add(today.xp, amount);
    if (level < 100 && p.xp >= threshold(100)) p.maxLevelDay = p.ageInDays(today.date);
    if (p.level() > level && !quietEvolution) levelUp = true;
    advance();
    return amount;
}
int State::play() {
    if (!grow || today.plays >= 3) return 0;
    ++today.plays;
    active().bond = std::min(100, active().bond + 1);
    return earn(SeaPlayXP);
}
int State::focus() {
    if (!grow || today.sessions >= 3) return 0;
    ++today.sessions;
    if (focusCount < std::numeric_limits<int>::max()) ++focusCount;
    return earn(SeaFocusXP);
}
int State::completeHunt(int score) {
    if (!grow || today.huntWon || score < 5) return 0;
    today.huntWon = true;
    active().bond = std::min(100, active().bond + 2);
    return earn(15);
}
int State::catchFood() {
    if (!grow || !today.fresh() || today.catches >= 1000000000) return 0;
    int amount = nextCatchXP();
    if (harbor[SeaBoost]) {
        --harbor[SeaBoost];
        ++today.boosted;
    }
    ++today.catches;
    return earn(amount);
}
int State::consume(Tokens t) {
    if (!grow) return 0;
    int before = unlocked(), xp = today.tokenXP();
    auto old = distance;
    bool seen = false;
    for (size_t i = 0; i < t.fresh.size(); ++i) {
        if (!(sources & (1u << i)) && !(i >= 5 && (sources & 16))) continue;
        auto n = std::min(t.fresh[i], maxCount - distance);
        auto cached = std::min(t.cached[i], maxCount - today.counts.cached[i]);
        if (n || cached) seen = true;
        distance += n;
        today.counts.fresh[i] += n;
        today.counts.cached[i] += cached;
    }
    if (!seen) return 0;
    if (!xp && distance > old && workDays < std::numeric_limits<int>::max()) ++workDays;
    active().totalTokens += distance - old;
    int delta = earn(today.tokenXP() - xp);
    if (unlocked() > before) region = unlocked();
    return delta;
}
bool State::order(int id, bool upgrade) {
    if (!grow) return false;
    auto receipt = seaOrder(harbor.data(), context(), id, upgrade);
    if (!receipt.ok) return false;
    spent += receipt.cost;
    active().bond = std::min(100, active().bond + receipt.bond);
    today.marketXP += receipt.xp;
    if (receipt.xp || receipt.bond) earn(receipt.xp);
    return true;
}
bool State::equip(int item) {
    if (!grow || item < 0 || item >= 10) return false;
    if (!(owned & (1 << item))) {
        if (pearls() < std::uint64_t(seaClassic(item))) return false;
        spent += seaClassic(item);
        owned |= 1 << item;
    }
    auto &special = harbor[item < 5 ? SeaHat : SeaSkin];
    int &slot = item < 5 ? active().hat : active().dye;
    slot = !special && slot == item % 5 + 1 ? 0 : item % 5 + 1;
    special = 0;
    return true;
}

namespace {
std::uint64_t integer(const json &v, std::uint64_t high) {
    if (!v.is_number_unsigned() || v.get<std::uint64_t>() > high)
        throw std::runtime_error("Invalid counter");
    return v.get<std::uint64_t>();
}
constexpr int maxInt = std::numeric_limits<int>::max();
constexpr size_t stateLimit = 4 * 1024 * 1024;
std::string readState(const fs::path &path) {
    auto bytes = fs::file_size(path);
    if (bytes > stateLimit) throw std::runtime_error("State file too large");
    std::ifstream in(path, std::ios::binary);
    std::string data(bytes, '\0');
    if (!in.read(data.data(), data.size()) || in.peek() != std::char_traits<char>::eof())
        throw std::runtime_error("Cannot read state file");
    return data;
}

#ifdef _WIN32
HANDLE privateFile(const fs::path &path) {
    // Grant access to the running user explicitly. An elevated process can
    // otherwise create files owned by the local Administrators group.
    HANDLE token;
    if (!OpenProcessToken(GetCurrentProcess(), TOKEN_QUERY, &token)) return INVALID_HANDLE_VALUE;
    alignas(TOKEN_USER) BYTE identity[sizeof(TOKEN_USER) + SECURITY_MAX_SID_SIZE];
    DWORD size = 0;
    BOOL read = GetTokenInformation(token, TokenUser, identity, sizeof(identity), &size);
    CloseHandle(token);
    if (!read) return INVALID_HANDLE_VALUE;
    auto sid = reinterpret_cast<TOKEN_USER *>(identity)->User.Sid;
    alignas(ACL) BYTE entries[sizeof(ACL) + sizeof(ACCESS_ALLOWED_ACE) + SECURITY_MAX_SID_SIZE];
    auto acl = reinterpret_cast<ACL *>(entries);
    SECURITY_DESCRIPTOR descriptor;
    if (!InitializeAcl(acl, sizeof(entries), ACL_REVISION) ||
        !AddAccessAllowedAce(acl, ACL_REVISION, FILE_ALL_ACCESS, sid) ||
        !InitializeSecurityDescriptor(&descriptor, SECURITY_DESCRIPTOR_REVISION) ||
        !SetSecurityDescriptorDacl(&descriptor, TRUE, acl, FALSE) ||
        !SetSecurityDescriptorControl(&descriptor, SE_DACL_PROTECTED, SE_DACL_PROTECTED))
        return INVALID_HANDLE_VALUE;
    SECURITY_ATTRIBUTES attributes{sizeof(SECURITY_ATTRIBUTES), &descriptor, FALSE};
    return CreateFileW(path.c_str(), GENERIC_WRITE, 0, &attributes, CREATE_NEW, FILE_ATTRIBUTE_NORMAL,
                       nullptr);
}
#endif

// Write privately before publishing either file. A backup must never replace
// an existing file, even if another writer claimed the name during the copy.
bool writeState(const fs::path &dest, const std::string &data, bool replace) {
#ifdef _WIN32
    auto tmp = dest.parent_path() / ("state-" + std::to_string(std::random_device{}()) + ".tmp");
    HANDLE file = privateFile(tmp);
    if (file == INVALID_HANDLE_VALUE) return false;
    DWORD written = 0;
    bool ok = WriteFile(file, data.data(), DWORD(data.size()), &written, nullptr) &&
              written == data.size() && FlushFileBuffers(file);
    if (!CloseHandle(file)) ok = false;
    DWORD options = MOVEFILE_WRITE_THROUGH | (replace ? MOVEFILE_REPLACE_EXISTING : 0);
    if (ok && MoveFileExW(tmp.c_str(), dest.c_str(), options)) return true;
    DeleteFileW(tmp.c_str());
    return false;
#else
    auto tmp = (dest.parent_path() / "state-XXXXXX").string();
    int file = mkstemp(tmp.data()); // Exclusive creation with owner read/write permissions.
    if (file < 0) return false;
    size_t offset = 0;
    while (offset < data.size()) {
        ssize_t n = write(file, data.data() + offset, data.size() - offset);
        if (n < 0 && errno == EINTR) continue;
        if (n <= 0) break;
        offset += size_t(n);
    }
    bool ok = offset == data.size() && fsync(file) == 0;
    if (close(file)) ok = false;
    if (ok && replace && rename(tmp.c_str(), dest.c_str()) == 0) return true;
    bool backedUp = ok && !replace && link(tmp.c_str(), dest.c_str()) == 0;
    unlink(tmp.c_str());
    return backedUp;
#endif
}
bool preserveV1(const fs::path &folder, const std::string &data) {
    for (unsigned n = 1;; ++n) {
        auto name = n == 1 ? "state-v1.json" : "state-v1-" + std::to_string(n) + ".json";
        auto path = folder / name;
        auto status = fs::symlink_status(path);
        if (!fs::exists(status)) return writeState(path, data, false);
        if (fs::is_regular_file(status) && fs::file_size(path) == data.size() &&
            readState(path) == data)
            return true;
    }
}
Day readDay(const json &d, std::uint64_t distance, bool legacy) {
    Day day;
    day.date = integer(d.at("date"), 9999999);
    day.plays = integer(d.at("plays"), 3);
    day.catches = integer(d.at("catches"), legacy ? 5 : 1000000000);
    day.sessions = integer(d.at("sessions"), 3);
    day.snacks = integer(d.at("snacks"), 3);
    for (size_t i = 0; i < (legacy ? 5 : day.counts.fresh.size()); ++i) {
        day.counts.fresh[i] = integer(d.at("new").at(i), distance);
        day.counts.cached[i] = integer(d.at("cached").at(i), maxCount);
    }
    if (day.fresh() > distance) throw std::runtime_error("Invalid daily total");
    if (!d.contains("oldPlay"))
        day.migrate();
    else {
        day.legacyPlay = integer(d.at("oldPlay"), day.plays);
        day.legacyFocus = integer(d.at("oldFocus"), day.sessions);
        day.legacyCatch = integer(d.at("oldCatch"), std::min(5, day.catches));
        day.legacySnacks = integer(d.at("oldSnacks"), day.snacks);
        day.tokenOffset = int(integer(d.at("oldTokens"), 901)) - 1;
        day.boosted = integer(d.at("boosted"), day.catches);
        day.marketXP = integer(d.at("marketXP"), maxInt);
    }
    if (legacy) {
        if (day.date) day.date = ordinal(day.date / 1000, day.date % 1000);
        day.xp = day.activityXP();
    } else {
        day.xp = integer(d.at("xp"), maxInt);
        day.huntWon = d.at("hunt").get<bool>();
        if (d.contains("badges")) day.badges = integer(d.at("badges"), 6);
    }
    return day;
}
json writeDay(const Day &day) {
    return {{"date", day.date},
            {"oldPlay", day.legacyPlay},
            {"oldFocus", day.legacyFocus},
            {"oldCatch", day.legacyCatch},
            {"oldSnacks", day.legacySnacks},
            {"oldTokens", day.tokenOffset + 1},
            {"boosted", day.boosted},
            {"marketXP", day.marketXP},
            {"plays", day.plays},
            {"catches", day.catches},
            {"sessions", day.sessions},
            {"snacks", day.snacks},
            {"new", day.counts.fresh},
            {"cached", day.counts.cached},
            {"xp", day.xp},
            {"badges", day.badges},
            {"hunt", day.huntWon}};
}
void readOffsets(std::map<std::string, int> &out, const json &entries, int low, int high) {
    if (entries.is_null()) return;
    if (!entries.is_object()) throw std::runtime_error("Invalid alignment");
    for (const auto &pair : entries.items()) {
        auto &value = pair.value();
        if (pair.key().size() > 128 || !value.is_number_integer() ||
            (value.is_number_unsigned() && value.get<std::uint64_t>() > unsigned(high)))
            throw std::runtime_error("Invalid display");
        auto offset = value.get<long long>();
        if (offset < low || offset > high) throw std::runtime_error("Invalid offset");
        out.emplace(pair.key(), int(offset));
    }
}
} // namespace

bool State::load(const fs::path &folder) {
    try {
        auto path = folder / "state.json";
        if (!fs::exists(path)) return true;
        auto data = readState(path);
        auto j = json::parse(data);
        int version = integer(j.at("version"), 2);
        if (!version) return false;
        bool legacy = version == 1;
        State s;
        s.kind = integer(j.at("species"), 5);
        s.owned = integer(j.at("owned"), 1023);
        s.dismissed = integer(j.at("dismissed"), 127);
        s.sources = integer(j.at("sources"), 127);
        s.pace = integer(j.at("speed"), 2);
        s.size = integer(j.at("size"), legacy ? 2 : 3);
        s.drop = integer(j.at("food"), 3);
        s.ko = j.at("korean").get<bool>();
        s.grow = j.at("growth").get<bool>();
        s.click = j.at("click").get<bool>();
        s.automatic = j.at("updates").get<bool>();
        s.react = j.at("react").get<bool>();
        s.light = j.at("light").get<bool>();
        s.freeSwim = j.at("free").get<bool>();
        s.eco = j.at("eco").get<bool>();
        s.distance = integer(j.at("tokens"), maxCount);
        s.priorTokens =
            j.contains("priorTokens") ? integer(j.at("priorTokens"), s.distance) : s.distance;
        if (j.contains("harbor")) {
            const auto &h = j.at("harbor");
            if (!h.is_array() || (h.size() != SeaFields && h.size() != SeaOriginalFields)) return false;
            for (int i = 0; i < int(h.size()); ++i)
                s.harbor[i] = integer(h.at(i), maxCount);
            for (int i = SeaDiveGear; i <= SeaPairGear; ++i)
                if (s.harbor[i] && (s.harbor[i] > 32 || seaProduct(int(s.harbor[i] - 1)).slot != i))
                    return false;
            for (int i = SeaHat; i <= SeaBite; ++i)
                if (s.harbor[i] > 28 || (s.harbor[i] && seaProduct(int(s.harbor[i] - 1)).slot != i))
                    return false;
        }
        s.spent = integer(j.at("spent"), seaEarned(s.distance, s.priorTokens) + s.harbor[SeaBonus]);
        readOffsets(s.shifts, j.at("alignment"), -10000, 10000);
        s.today = readDay(j.at("day"), s.distance, legacy);
        if (!legacy) {
            s.growthMode = integer(j.at("growthMode"), 3);
            s.skin = integer(j.at("skin"), 4);
            s.opacity = integer(j.at("opacity"), 3);
            s.lane = integer(j.at("lane"), 2);
            s.nearby = integer(j.at("nearby"), 2);
            s.typing = integer(j.at("typing"), 2);
            s.afterCross = integer(j.at("afterCross"), 4);
            s.reading = integer(j.at("reading"), 6);
            if (j.contains("quotaSync")) s.syncMask = integer(j["quotaSync"], 255);
            s.monitorPaused = j.value("monitorPaused", false);
            if (j.contains("sharedIcon")) s.sharedIcon = j.at("sharedIcon").get<bool>();
            if (j.contains("gitFolder") && j["gitFolder"].is_string()) {
                const auto &folder = j["gitFolder"].get_ref<const std::string &>();
                if (folder.size() <= 4096 && folder.find('\0') == std::string::npos)
                    s.gitFolder = folder;
            }
            s.counter = integer(j.at("counter"), 5);
            if (!j.contains("pins") && s.counter == 1) s.counter = 5;
            if (!j.contains("quotaSync") && s.counter == 5 && (s.reading == 1 || s.reading == 2))
                s.reading = 6;
            if (j.contains("pins") && j["pins"].is_array()) {
                for (const auto &v : j["pins"]) {
                    if (!v.is_number_integer() || v < 0 || v >= brandCount) continue;
                    int i = v.get<int>();
                    if (s.pins.empty() || s.pins.front() != i) s.pins.push_back(i);
                    if (s.pins.size() == 2) break;
                }
            }
            s.corner = integer(j.at("corner"), 4);
            if (j.contains("bestSlalom")) {
                s.lastSlalom = integer(j.at("lastSlalom"), maxInt);
                s.bestSlalom = integer(j.at("bestSlalom"), maxInt);
            }
            s.lastHunt = integer(j.at("lastHunt"), maxInt);
            s.bestHunt = integer(j.at("bestHunt"), maxInt);
            s.lastHearts = integer(j.at("lastHearts"), maxInt);
            s.bestHearts = integer(j.at("bestHearts"), maxInt);
            s.focusCount = integer(j.at("focusCount"), maxInt);
            s.workDays = integer(j.at("workDays"), maxInt);
            s.achievements = integer(j.at("achievements"), 63);
            s.ambientPlay = j.at("ambientPlay").get<bool>();
            s.barLevel = j.at("barLevel").get<bool>();
            s.showXP = j.at("showXP").get<bool>();
            s.animateIcon = j.at("animateIcon").get<bool>();
            s.autoEvolve = j.at("autoEvolve").get<bool>();
            s.tint = j.at("tint").get<bool>();
            s.quietEvolution = j.at("quietEvolution").get<bool>();
            s.showTotals = j.at("showTotals").get<bool>();
            s.showMix = j.at("showMix").get<bool>();
            readOffsets(s.scales, j.at("scales"), 50, 170);
            const auto &days = j.at("recent");
            if (!days.is_array() || days.size() > 58) return false;
            auto total = s.today.fresh();
            for (const auto &day : days) {
                auto d = readDay(day, s.distance, false);
                if (std::abs(d.date - s.today.date) > 29 || d.date == s.today.date ||
                    !s.recent.emplace(d.date, d).second)
                    return false;
                total += d.fresh();
            }
            if (total > s.distance) return false;
        }
        auto &members = j.at("pod");
        if (!members.is_array() || members.empty() || (legacy && members.size() != 6)) return false;
        s.pod.clear();
        std::uint64_t attributed = 0;
        for (size_t i = 0; i < members.size(); ++i) {
            const auto &a = members.at(i);
            Profile p;
            p.xp = integer(a.at("xp"), legacy ? threshold(100) : maxInt);
            p.hat = integer(a.at("hat"), 5);
            p.dye = integer(a.at("dye"), 5);
            if (p.hat && !(s.owned & (1 << (p.hat - 1)))) return false;
            if (p.dye && !(s.owned & (1 << (p.dye + 4)))) return false;
            if (legacy) {
                // v1 had six species slots. Preserve every used slot and the active one.
                if (int(i) != s.kind && !p.xp && !p.hat && !p.dye) continue;
                p.species = int(i);
                if (int(i) == s.kind)
                    s.index = int(s.pod.size());
                else
                    p.name += " " + std::to_string(i + 1);
                p.seed = newSeed(s.pod);
                while (p.pending())
                    ++p.form;
            } else {
                p.name = a.at("name").get<std::string>();
                if (p.name.empty() || profileName(p.name) != p.name) return false;
                p.species = integer(a.at("species"), 5);
                p.born = integer(a.at("born"), 9999999);
                p.seed = integer(a.at("seed"), 0xffffffff);
                p.form = integer(a.at("stage"), 5);
                p.route = integer(a.at("route"), 5);
                p.bond = integer(a.at("bond"), 100);
                if (a.contains("firstEvolutionDay"))
                    p.firstEvolutionDay = integer(a.at("firstEvolutionDay"), 9999999);
                if (a.contains("maxLevelDay"))
                    p.maxLevelDay = integer(a.at("maxLevelDay"), 9999999);
                if (a.contains("visits")) {
                    const auto &visits = a.at("visits");
                    if (!visits.is_array()) return false;
                    for (const auto &v : visits) {
                        int k = integer(v.at(0), 6 + members.size());
                        int last = integer(v.at(1), 9999999), count = integer(v.at(2), last);
                        if ((k >= 7 && k <= 7 + int(i)) || !count || p.visits.count(k)) return false;
                        p.visits[k] = {last, count};
                    }
                }
                p.totalTokens = integer(a.at("tokens"), s.distance - attributed);
                attributed += p.totalTokens;
                if (p.level() < milestones[p.form]) return false;
            }
            s.pod.push_back(p);
        }
        s.region = integer(j.at("region"), s.unlocked());
        if (j.contains("sightings")) s.sightings = integer(j.at("sightings"), (1 << SeaStops) - 1);
        // Old saves implicitly invited new discoveries. Carry over deliberate exclusions.
        if (!j.contains("soloDefault"))
            s.dismissed = s.dismissed ? s.dismissed | (127 & ~s.friends()) : 127;
        if (legacy) {
            s.originalV1 = std::move(data);
            s.workDays = s.today.fresh() > 0;
            s.focusCount = s.today.sessions;
            // v1 did not distinguish token totals by species. Only the pod total is known.
            bool started = s.grow || s.distance || s.pod.size() > 1 || s.active().xp || s.owned;
            for (auto &p : s.pod) {
                if (started) p.born = s.today.date;
                if (p.form >= 2) p.route = s.region % 6;
            }
        } else {
            s.index = integer(j.at("active"), s.pod.size() - 1);
            s.partner = int(integer(j.at("partner"), s.pod.size())) - 1;
            if (s.partner == s.index || (s.grow && s.kind != s.active().species)) return false;
        }
        *this = std::move(s);
        return true;
    } catch (const std::exception &) {
        return false;
    }
}
bool State::save(const fs::path &folder) {
    try {
        fs::create_directories(folder);
        auto dest = folder / "state.json";
        json j = {{"version", 2},
                  {"species", kind},
                  {"owned", owned},
                  {"dismissed", dismissed},
                  {"soloDefault", true},
                  {"sources", sources},
                  {"speed", pace},
                  {"size", size},
                  {"food", drop},
                  {"korean", ko},
                  {"growth", grow},
                  {"click", click},
                  {"updates", automatic},
                  {"react", react},
                  {"light", light},
                  {"free", freeSwim},
                  {"eco", eco},
                  {"tokens", distance},
                  {"spent", spent},
                  {"priorTokens", priorTokens},
                  {"harbor", harbor},
                  {"region", region},
                  {"sightings", sightings},
                  {"alignment", shifts},
                  {"scales", scales},
                  {"growthMode", growthMode},
                  {"skin", skin},
                  {"opacity", opacity},
                  {"lane", lane},
                  {"nearby", nearby},
                  {"typing", typing},
                  {"afterCross", afterCross},
                  {"reading", reading},
                  {"quotaSync", syncMask},
                  {"monitorPaused", monitorPaused},
                  {"sharedIcon", sharedIcon},
                  {"gitFolder", gitFolder},
                  {"counter", counter},
                  {"pins", pins},
                  {"corner", corner},
                  {"lastSlalom", lastSlalom},
                  {"bestSlalom", bestSlalom},
                  {"lastHunt", lastHunt},
                  {"bestHunt", bestHunt},
                  {"lastHearts", lastHearts},
                  {"bestHearts", bestHearts},
                  {"ambientPlay", ambientPlay},
                  {"barLevel", barLevel},
                  {"showXP", showXP},
                  {"animateIcon", animateIcon},
                  {"autoEvolve", autoEvolve},
                  {"tint", tint},
                  {"quietEvolution", quietEvolution},
                  {"showTotals", showTotals},
                  {"showMix", showMix},
                  {"active", index},
                  {"partner", partner + 1},
                  {"focusCount", focusCount},
                  {"workDays", workDays},
                  {"achievements", achievements},
                  {"day", writeDay(today)},
                  {"recent", json::array()}};
        for (const auto &entry : recent)
            j["recent"].push_back(writeDay(entry.second));
        for (const auto &a : pod) {
            auto visits = json::array();
            for (const auto &[key, visit] : a.visits)
                visits.push_back({key, visit.lastDay, visit.count});
            j["pod"].push_back({{"xp", a.xp},
                                {"hat", a.hat},
                                {"dye", a.dye},
                                {"name", a.name},
                                {"species", a.species},
                                {"born", a.born},
                                {"seed", a.seed},
                                {"stage", a.form},
                                {"route", a.route},
                                {"bond", a.bond},
                                {"firstEvolutionDay", a.firstEvolutionDay},
                                {"maxLevelDay", a.maxLevelDay},
                                {"visits", std::move(visits)},
                                {"tokens", a.totalTokens}});
        }
        auto data = j.dump(2);
        if (data.size() >= stateLimit) return false;
        data += '\n';
        if (!originalV1.empty()) {
            if (fs::exists(dest) && readState(dest) != originalV1) return false;
            if (!preserveV1(folder, originalV1)) return false;
        }
        if (!writeState(dest, data, true)) return false;
        originalV1.clear();
        return true;
    } catch (const std::exception &) {
        return false;
    }
}
} // namespace drift
