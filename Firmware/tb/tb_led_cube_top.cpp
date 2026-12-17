// tb_led_cube_top.cpp - end-to-end test of the complete cube firmware.
//
// Sends two full frames (WRITE_FRAME + SHOW) over the UART and decodes every
// WS2812 chain. Every displayed frame must be exactly one of: the power-up
// contents, image A or image B (no tearing), in that order, and the cube must
// settle on image B. Expected chain order follows the cube wiring (odd layers
// rotated 180 degrees), see chain_pos().
#include "Vdut.h"
#include "tb_common.h"

static constexpr int LPC = NUM_LEDS / NUM_CHAINS;

int main(int argc, char **argv) {
    Checker chk;
    Sim<Vdut> sim(argc, argv);
    Vdut *d = sim.top.get();
    UartTx uart(BAUD);
    std::srand(4);

    std::vector<Ws2812Decoder> dec;
    std::vector<std::string> names;
    for (int c = 0; c < NUM_CHAINS; c++) names.push_back("chain" + std::to_string(c));
    for (int c = 0; c < NUM_CHAINS; c++) dec.emplace_back(chk, names[c].c_str());

    std::vector<std::vector<uint32_t>> images = {random_image(NUM_LEDS), random_image(NUM_LEDS)};
    for (auto &img : images) {
        uart.send(0x02);
        for (uint32_t p : img) uart.send({uint8_t(p >> 16), uint8_t(p >> 8), uint8_t(p)});
        uart.send(0x03);
    }

    d->uart_rx = 1;
    sim.reset();

    uint64_t syncs = 0;
    size_t target = 0;
    while (sim.cycles < 50'000'000) {
        d->uart_rx = uart.next();
        sim.tick();
        for (int c = 0; c < NUM_CHAINS; c++) dec[c].sample((d->led_dout >> c) & 1);
        syncs += d->frame_sync;
        if (d->rx_error) chk.fail("unexpected UART framing error");
        if (uart.idle() && !target) target = dec[0].frames.size() + 3;
        if (target && dec[0].frames.size() >= target) break;
    }
    chk.expect(target && dec[0].frames.size() >= target, "simulation timed out");

    // Classify each decoded frame: 0 = power-up contents, 1 = A, 2 = B.
    for (int c = 0; c < NUM_CHAINS; c++) {
        int prev = 0;
        for (size_t f = 0; f < dec[c].frames.size(); f++) {
            const auto &fr = dec[c].frames[f];
            if (fr.size() != size_t(LPC)) {
                chk.fail("chain %d frame %zu: %zu pixels, expected %d", c, f, fr.size(), LPC);
                continue;
            }
            int kind = -1;
            for (int k = 0; k < 2 && kind < 0; k++) {
                bool match = true;
                for (int i = 0; i < LPC && match; i++)
                    match = fr[i] == rgb_to_grb(images[k][chain_pos(c * LPC + i)]);
                if (match) kind = k + 1;
            }
            if (kind < 0 && f > 0 && prev > 0)
                chk.fail("chain %d frame %zu matches neither image (torn?)", c, f);
            if (kind >= 0) {
                if (kind < prev) chk.fail("chain %d frame %zu went backwards", c, f);
                prev = kind;
            }
        }
        if (prev != 2) chk.fail("chain %d did not end on the last image", c);
        if (dec[c].min_reset_ns < Ws2812Decoder::MIN_RESET_NS)
            chk.fail("chain %d latch %.0f ns too short", c, dec[c].min_reset_ns);
    }
    if (syncs + 1 < dec[0].frames.size())
        chk.fail("frame_sync pulsed %llu times for %zu frames", (unsigned long long)syncs,
                 dec[0].frames.size());

    double frame_ms = 1e3 * sim.cycles / CLK_HZ / std::max<size_t>(1, dec[0].frames.size());
    std::printf("  NUM_CHAINS=%d: %zu frames/chain, ~%.2f ms/frame (%.0f Hz), %llu cycles\n",
                NUM_CHAINS, dec[0].frames.size(), frame_ms, 1000 / frame_ms,
                (unsigned long long)sim.cycles);
    return chk.finish("tb_led_cube_top");
}
