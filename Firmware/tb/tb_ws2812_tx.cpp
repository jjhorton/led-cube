// tb_ws2812_tx.cpp - unit test for the WS2812 serialiser.
//
// Streams frames of various lengths back-to-back through the handshake,
// decodes the output waveform and checks pixel data, bit timing against the
// WS2812B datasheet and the latch (reset) time between frames.
#include "Vdut.h"
#include "tb_common.h"

int main(int argc, char **argv) {
    Checker chk;
    Sim<Vdut> sim(argc, argv);
    Vdut *d = sim.top.get();
    Ws2812Decoder dec(chk, "dout");
    std::srand(1);

    std::vector<std::vector<uint32_t>> sent;
    std::deque<std::pair<uint32_t, bool>> q;
    for (int len : {1, 2, 7, 24, 64}) {
        auto img = random_image(len);
        img[0] = 0xffffff;            // exercise all-ones and all-zeros pixels
        if (len > 1) img[1] = 0x000000;
        sent.push_back(img);
        for (int i = 0; i < len; i++) q.push_back({img[i], i == len - 1});
    }

    d->pixel_valid = 0;
    d->pixel_data = 0;
    d->pixel_last = 0;
    sim.reset();

    uint64_t quiet = 0;
    while (quiet < 100 && sim.cycles < 10'000'000) {
        d->pixel_valid = !q.empty();
        if (!q.empty()) {
            d->pixel_data = q.front().first;
            d->pixel_last = q.front().second;
        }
        sim.settle();
        bool fire = d->pixel_valid && d->pixel_ready;
        sim.tick();
        if (fire) q.pop_front();
        dec.sample(d->dout);
        quiet = (q.empty() && !d->busy) ? quiet + 1 : 0;
    }

    chk.expect(q.empty(), "not all pixels were accepted");
    if (dec.frames.size() != sent.size())
        chk.fail("decoded %zu frames, expected %zu", dec.frames.size(), sent.size());
    for (size_t f = 0; f < std::min(dec.frames.size(), sent.size()); f++) {
        if (dec.frames[f].size() != sent[f].size()) {
            chk.fail("frame %zu: %zu pixels, expected %zu", f, dec.frames[f].size(), sent[f].size());
            continue;
        }
        for (size_t i = 0; i < sent[f].size(); i++)
            if (dec.frames[f][i] != sent[f][i])
                chk.fail("frame %zu pixel %zu: got %06x expected %06x", f, i, dec.frames[f][i], sent[f][i]);
    }
    if (dec.min_reset_ns < Ws2812Decoder::MIN_RESET_NS)
        chk.fail("latch time %.0f ns is below %.0f ns", dec.min_reset_ns, Ws2812Decoder::MIN_RESET_NS);

    std::printf("  CLK_HZ=%d: %zu frames, min latch %.1f us, %llu cycles\n", CLK_HZ,
                dec.frames.size(), dec.min_reset_ns / 1000, (unsigned long long)sim.cycles);
    return chk.finish("tb_ws2812_tx");
}
