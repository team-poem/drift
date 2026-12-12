#import <sys/sysctl.h>
#import <net/if.h>
#import <net/route.h>
#import <net/if_dl.h>
#import <ctype.h>

// Physical en* interfaces only. Avoid counting the same traffic again on tunnels.
typedef struct {
    unsigned index;
    uint64_t received, sent;
} Counter;
typedef struct {
    Counter prior[32];
    int count, n;
    double time, down[60], up[60], stamps[60];
    BOOL ready, failed;
} Traffic;
static void rates(Traffic *r, Counter *c, int count, double stamp) {
    double seconds = stamp - r->time;
    BOOL valid = seconds > 0 && seconds < 4 && count == r->count && count > 0;
    double down = 0, up = 0;
    for (int i = 0; i < count && valid; i++) {
        Counter old = r->prior[i];
        if (old.index != c[i].index || old.received > c[i].received || old.sent > c[i].sent) {
            valid = NO;
            break;
        }
        down += (c[i].received - old.received) / seconds;
        up += (c[i].sent - old.sent) / seconds;
    }
    r->ready = valid;
    r->failed = count < 0;
    r->time = stamp;
    r->count = count;
    if (count > 0)
        memcpy(r->prior, c, sizeof(Counter) * count);
    if (!valid) {
        r->n = 0;
        return;
    }
    if (r->n == 60) {
        memmove(r->stamps, r->stamps + 1, 59 * sizeof(double));
        memmove(r->down, r->down + 1, 59 * sizeof(double));
        memmove(r->up, r->up + 1, 59 * sizeof(double));
        r->n--;
    }
    r->stamps[r->n] = stamp;
    r->down[r->n] = down;
    r->up[r->n++] = up;
}
static void sampleTraffic(Traffic *r, double stamp) {
    int mib[] = {CTL_NET, PF_ROUTE, 0, 0, NET_RT_IFLIST2, 0};
    size_t len = 0;
    if (sysctl(mib, 6, NULL, &len, NULL, 0) || !len || len > 4194304) {
        rates(r, NULL, -1, stamp);
        return;
    }
    char *data = malloc(len);
    if (!data || sysctl(mib, 6, data, &len, NULL, 0)) {
        free(data);
        rates(r, NULL, -1, stamp);
        return;
    }
    Counter items[32];
    int count = 0;
    for (size_t pos = 0; pos + 4 <= len && count < 32;) {
        struct if_msghdr2 *h = (void *)(data + pos);
        size_t step = h->ifm_msglen;
        if (step < 4 || step > len - pos)
            break;
        pos += step;
        if (h->ifm_type != RTM_IFINFO2 || step < sizeof(*h) || !(h->ifm_flags & IFF_UP) ||
            !(h->ifm_flags & IFF_RUNNING))
            continue;
        if (step < sizeof(*h) + offsetof(struct sockaddr_dl, sdl_data) + 3)
            continue;
        const struct sockaddr_dl *dl = (const struct sockaddr_dl *)(h + 1);
        if (dl->sdl_family != AF_LINK || dl->sdl_nlen < 3 || strncmp(dl->sdl_data, "en", 2) ||
            !isdigit((unsigned char)dl->sdl_data[2]))
            continue;
        items[count++] = (Counter){h->ifm_index, h->ifm_data.ifi_ibytes, h->ifm_data.ifi_obytes};
    }
    free(data);
    rates(r, items, count, stamp);
}
static NSString *rateText(double rate) {
    if (rate < 1000)
        return [NSString stringWithFormat:@"%.0f B/s", rate];
    if (rate < 1e6)
        return [NSString stringWithFormat:@"%.1f KB/s", rate / 1000];
    if (rate < 1e9)
        return [NSString stringWithFormat:@"%.2f MB/s", rate / 1e6];
    return [NSString stringWithFormat:@"%.2f GB/s", rate / 1e9];
}
