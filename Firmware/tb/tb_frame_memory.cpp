// tb_frame_memory.cpp - unit test for the triple-buffered memory controller.
//
// Checks that writes never reach the displayed (front) bank, that a show only
// takes effect on frame_sync, that a second show before frame_sync replaces
// the pending frame, and the chain/lane address mapping.
#include "Vdut.h"

#define CLK_HZ 1   // frame_memory has no timing; tb_common.h needs a value
#include "tb_common.h"

static constexpr int LPC = NUM_LEDS / NUM_CHAINS;

int main(int argc, char **argv) {
    Checker chk;
    Sim<Vdut> sim(argc, argv);
    Vdut *d = sim.top.get();
    std::srand(3);

    d->wr_en = 0;
    d->show_req = 0;
    d->frame_sync = 0;
    d->rd_idx = 0;
    sim.reset();

    auto write_image = [&](const std::vector<uint32_t> &img) {
        for (int a = 0; a < NUM_LEDS; a++) {
            d->wr_en = 1;
            d->wr_addr = a;
            d->wr_data = img[a];
            sim.tick();
        }
        d->wr_en = 0;
    };
    auto pulse = [&](bool show, bool sync) {
        d->show_req = show;
        d->frame_sync = sync;
        sim.tick();
        d->show_req = 0;
        d->frame_sync = 0;
    };
    auto check_front = [&](const std::vector<uint32_t> &img, const char *what) {
        int bad = 0;
        for (int i = 0; i < LPC; i++) {
            d->rd_idx = i;
            sim.tick();                                  // 1-cycle read latency
            for (int c = 0; c < NUM_CHAINS; c++) {
                uint32_t got = bits24(d->rd_data, c * 24);
                uint32_t exp = img[c * LPC + i];
                if (got != exp && bad++ < 5)
                    chk.fail("%s: chain %d idx %d got %06x expected %06x", what, c, i, got, exp);
            }
        }
    };

    auto A = random_image(NUM_LEDS), B = random_image(NUM_LEDS), C = random_image(NUM_LEDS);

    write_image(A);
    pulse(false, true);                                  // frame_sync with nothing pending
    chk.expect(!d->show_pending, "show_pending set without a show");
    pulse(true, false);
    chk.expect(d->show_pending, "show_pending not set after show_req");
    write_image(B);                                      // must not land in A's bank
    pulse(false, true);
    chk.expect(!d->show_pending, "show_pending not cleared by frame_sync");
    check_front(A, "A displayed");

    pulse(true, false);                                  // B pending
    check_front(A, "A still displayed while B pending");
    write_image(C);
    pulse(true, false);                                  // C replaces B
    pulse(false, true);
    check_front(C, "C displayed");

    // show and frame_sync in the same cycle: the pending frame (none) is not
    // displayed, the new one becomes pending.
    write_image(A);
    pulse(true, true);
    chk.expect(d->show_pending, "simultaneous show/frame_sync lost the show");
    check_front(C, "C displayed after simultaneous show/sync");
    pulse(false, true);
    check_front(A, "A displayed after next frame_sync");

    std::printf("  NUM_LEDS=%d NUM_CHAINS=%d, %llu cycles\n", NUM_LEDS, NUM_CHAINS,
                (unsigned long long)sim.cycles);
    return chk.finish("tb_frame_memory");
}
