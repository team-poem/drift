#import <Cocoa/Cocoa.h>
#import "Traffic.h"
int main() {
    @autoreleasepool {
        Traffic t = {0};
        Counter c[2] = {{1, 100, 200}, {3, 20, 10}};
        rates(&t, c, 2, 1);
        assert(!t.ready);
        c[0].received += 800;
        c[1].received += 400;
        c[0].sent += 500;
        rates(&t, c, 2, 1.5);
        assert(t.ready && t.down[0] == 2400 && t.up[0] == 1000);
        for (int i = 0; i < 80; i++)
            rates(&t, c, 2, 2.5 + i);
        assert(t.n == 60 && t.down[59] == 0 && t.stamps[0] == 22.5);
        c[0].received = 0;
        rates(&t, c, 2, 82.5);
        assert(!t.ready);
        rates(&t, c, 1, 83.5);
        assert(!t.ready);
        rates(&t, c, 1, 84.5);
        assert(t.ready);
        rates(&t, c, 1, 100);
        assert(!t.ready);
        rates(&t, NULL, 0, 101);
        assert(!t.ready && !t.failed);
        rates(&t, NULL, -1, 102);
        assert(t.failed);
        assert([rateText(1500000) isEqual:@"1.50 MB/s"]);
        puts("traffic tests passed");
    }
}
