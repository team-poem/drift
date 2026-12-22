#include "state.hpp"
#include <nlohmann/json.hpp>
#include <fstream>
#include <ctime>
#ifdef _WIN32
#include <windows.h>
#else
#include <sys/stat.h>
#endif

namespace drift {
using json = nlohmann::json;
int State::unlocked() const {
    int best = 1, n = 0;
    for (auto &profile : pod)
        best = std::max(best, profile.level());
    while (n < 6 && distance / 1000 >= std::uint64_t(km[n + 1]) && best >= required[n + 1])
        ++n;
    return n;
}
int State::friends() const {
    return distance < 1000 ? 0 : (1 << (unlocked() + 1)) - 1;
}
void State::midnight() {
    auto now = std::time(nullptr);
    std::tm tm{};
#ifdef _WIN32
    localtime_s(&tm, &now);
#else
    localtime_r(&now, &tm);
#endif
    int day = (1900 + tm.tm_year) * 1000 + tm.tm_yday;
    if (day != today.date) {
        today = {};
        today.date = day;
    }
}
int State::earn(int amount) {
    if (!grow) return 0;
    int before = unlocked(), n = std::clamp(amount, 0, threshold(100) - active().xp);
    active().xp += n;
    if (unlocked() > before) region = unlocked();
    return n;
}
int State::play() {
    if (!grow || today.plays >= 3) return 0;
    ++today.plays;
    return earn(5);
}
int State::catchFood() {
    if (!grow) return 0;
    if (today.catches >= 5) return earn(1);
    ++today.catches;
    return earn(12);
}
int State::consume(Tokens t) {
    if (!grow) return 0;
    int before = unlocked(), xp = today.tokenXP();
    for (unsigned i = 0; i < 5; i++) {
        if (!(sources & (1u << i))) continue;
        auto n = std::min(t.fresh[i], maxCount - distance);
        distance += n;
        today.counts.fresh[i] += n;
        today.counts.cached[i] += std::min(t.cached[i], maxCount - today.counts.cached[i]);
    }
    int delta = earn(today.tokenXP() - xp);
    if (unlocked() > before) region = unlocked();
    return delta;
}
bool State::equip(int item) {
    if (!grow || item < 0 || item >= 10) return false;
    if (!(owned & (1 << item))) {
        if (pearls() < std::uint64_t(price[item])) return false;
        spent += price[item];
        owned |= 1 << item;
    }
    int &slot = item < 5 ? active().hat : active().dye;
    slot = slot == item % 5 + 1 ? 0 : item % 5 + 1;
    return true;
}
bool State::load(const fs::path &folder) {
    try {
        auto path = folder / "state.json";
        if (!fs::exists(path)) return true;
        if (fs::file_size(path) > 65536) return false;
        std::ifstream file(path);
        auto j = json::parse(file);
        auto integer = [](const json &v, std::uint64_t high) {
            if (!v.is_number_unsigned() || v.get<std::uint64_t>() > high)
                throw std::runtime_error("Invalid counter");
            return v.get<std::uint64_t>();
        };
        if (integer(j.at("version"), 1) != 1) return false;
        State s;
        s.kind = integer(j.at("species"), 5);
        s.owned = integer(j.at("owned"), 1023);
        s.dismissed = integer(j.at("dismissed"), 127);
        s.sources = integer(j.at("sources"), 31);
        s.pace = integer(j.at("speed"), 2);
        s.size = integer(j.at("size"), 2);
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
        s.spent = integer(j.at("spent"), s.distance / 1000);
        for (int i = 0; i < 6; i++) {
            auto &a = j.at("pod").at(i);
            auto &p = s.pod[i];
            p.xp = integer(a.at("xp"), threshold(100));
            p.hat = integer(a.at("hat"), 5);
            p.dye = integer(a.at("dye"), 5);
            if (p.hat && !(s.owned & (1 << (p.hat - 1)))) return false;
            if (p.dye && !(s.owned & (1 << (p.dye + 4)))) return false;
        }
        for (const auto &pair : j.at("alignment").items()) {
            if (pair.key().size() > 128 || !pair.value().is_number_integer()) return false;
            auto offset = pair.value().get<long long>();
            if (offset < -10000 || offset > 10000) return false;
            s.shifts.emplace(pair.key(), int(offset));
        }
        s.region = integer(j.at("region"), s.unlocked());
        const auto &d = j.at("day");
        s.today.date = integer(d.at("date"), 9999999);
        s.today.plays = integer(d.at("plays"), 3);
        s.today.catches = integer(d.at("catches"), 5);
        s.today.sessions = integer(d.at("sessions"), 3);
        s.today.snacks = integer(d.at("snacks"), 3);
        for (int i = 0; i < 5; i++) {
            s.today.counts.fresh[i] = integer(d.at("new").at(i), s.distance);
            s.today.counts.cached[i] = integer(d.at("cached").at(i), maxCount);
        }
        if (s.today.fresh() > s.distance) return false;
        *this = s;
        return true;
    } catch (const std::exception &) {
        return false;
    }
}
bool State::save(const fs::path &folder) const {
    try {
        fs::create_directories(folder);
        auto dest = folder / "state.json", tmp = folder / "state.json.tmp";
        json j = {{"version", 1},
                  {"species", kind},
                  {"owned", owned},
                  {"dismissed", dismissed},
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
                  {"region", region},
                  {"alignment", shifts},
                  {"day",
                   {{"date", today.date},
                    {"plays", today.plays},
                    {"catches", today.catches},
                    {"sessions", today.sessions},
                    {"snacks", today.snacks},
                    {"new", today.counts.fresh},
                    {"cached", today.counts.cached}}}};
        for (auto &a : pod)
            j["pod"].push_back({{"xp", a.xp}, {"hat", a.hat}, {"dye", a.dye}});
        std::error_code ec;
        fs::remove(tmp, ec);
        if (ec) return false;
        std::ofstream out(tmp, std::ios::binary);
        out.exceptions(std::ios::badbit | std::ios::failbit);
#ifndef _WIN32
        if (chmod(tmp.c_str(), 0600)) return false;
#endif
        out << j.dump(2) << '\n';
        out.close();
#ifdef _WIN32
        return MoveFileExW(tmp.c_str(), dest.c_str(),
                           MOVEFILE_REPLACE_EXISTING | MOVEFILE_WRITE_THROUGH);
#else
        fs::rename(tmp, dest);
        return true;
#endif
    } catch (const std::exception &) {
        return false;
    }
}
} // namespace drift
