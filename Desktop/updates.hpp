#pragma once
#include <string>

namespace drift {
struct UpdateOffer {
    // An empty digest means that only the manual download is available.
    std::string version, digest;
};

UpdateOffer checkReleases();
bool stageUpdate(UpdateOffer offer);
int finishUpdate(int status);
} // namespace drift
