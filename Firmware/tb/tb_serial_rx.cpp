// tb_serial_rx.cpp - unit test for the serial receiver subsystem.
//
// Drives the UART line with the cube protocol and checks the resulting
// frame-memory writes and show pulses, including garbage bytes, out-of-range
// addresses and the inter-byte timeout that resynchronises the parser.
#include "Vdut.h"
#include "tb_common.h"

struct Event {
    bool show;
    uint32_t addr, data;
    bool operator==(const Event &o) const {
        return show == o.show && (show || (addr == o.addr && data == o.data));
    }
};

int main(int argc, char **argv) {
    Checker chk;
    Sim<Vdut> sim(argc, argv);
    Vdut *d = sim.top.get();
    UartTx uart(BAUD);
    std::srand(2);

    std::vector<Event> got, want;

    auto run = [&](uint64_t extra) {         // until UART idle, then extra cycles
        uint64_t n = 0;
        while (n < extra) {
            d->rx = uart.next();
            sim.tick();
            if (d->wr_en) got.push_back({false, d->wr_addr, d->wr_data});
            if (d->show)  got.push_back({true, 0, 0});
            if (d->rx_error) chk.fail("unexpected UART framing error");
            if (uart.idle()) n++;
        }
    };
    const uint64_t byte_cycles = uint64_t(10.0 * CLK_HZ / BAUD) + 10;
    const uint64_t timeout_cycles = uint64_t(CLK_HZ / 1000) * TIMEOUT_US / 1000;

    d->rx = 1;
    sim.reset();

    // Garbage where a command is expected is ignored.
    uart.send({0x55, 0xaa, 0x00, 0xff});

    // SET_PIXEL, in range and out of range.
    uart.send({0x01, 0x00, 0x05, 0x11, 0x22, 0x33});
    want.push_back({false, 5, 0x112233});
    uart.send({0x01, uint8_t((NUM_LEDS - 1) >> 8), uint8_t(NUM_LEDS - 1), 0xa1, 0xb2, 0xc3});
    want.push_back({false, NUM_LEDS - 1, 0xa1b2c3});
    uart.send({0x01, uint8_t(NUM_LEDS >> 8), uint8_t(NUM_LEDS), 1, 2, 3});   // dropped
    uart.send(0x03);
    want.push_back({true, 0, 0});

    // WRITE_FRAME + SHOW.
    auto img = random_image(NUM_LEDS);
    uart.send(0x02);
    for (int i = 0; i < NUM_LEDS; i++) {
        uart.send({uint8_t(img[i] >> 16), uint8_t(img[i] >> 8), uint8_t(img[i])});
        want.push_back({false, uint32_t(i), img[i]});
    }
    uart.send(0x03);
    want.push_back({true, 0, 0});
    run(byte_cycles);

    // A stalled command times out: the trailing 0x03 is a SHOW, not ADDR_LO.
    uart.send({0x01, 0x00});
    run(timeout_cycles + 100);
    uart.send(0x03);
    want.push_back({true, 0, 0});

    // A stall shorter than the timeout does not break a command.
    uart.send({0x01, 0x00});
    run(timeout_cycles / 2);
    uart.send({0x07, 0x01, 0x02, 0x03});
    want.push_back({false, 7, 0x010203});
    run(byte_cycles);

    if (got.size() != want.size())
        chk.fail("got %zu events, expected %zu", got.size(), want.size());
    for (size_t i = 0; i < std::min(got.size(), want.size()); i++)
        if (!(got[i] == want[i]))
            chk.fail("event %zu: got %s %u=%06x, expected %s %u=%06x", i,
                     got[i].show ? "SHOW" : "WR", got[i].addr, got[i].data,
                     want[i].show ? "SHOW" : "WR", want[i].addr, want[i].data);

    std::printf("  CLK_HZ=%d BAUD=%d: %zu events, %llu cycles\n", CLK_HZ, BAUD, got.size(),
                (unsigned long long)sim.cycles);
    return chk.finish("tb_serial_rx");
}
