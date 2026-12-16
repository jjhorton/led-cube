// tb_common.h - shared helpers for the Verilator testbenches.
//
//   Sim<T>        : clocked wrapper around a Verilated model. When built with
//                   -DTRACE (make wave-<test>) it writes a VCD of every signal
//                   to the path given by +vcd=<path> (default wave.vcd), with
//                   timestamps in real picoseconds derived from CLK_HZ.
//   Ws2812Decoder : decodes a WS2812 data line and checks it against the
//                   WS2812B datasheet timing
//   UartTx        : bit-level 8N1 UART transmitter model
//   Checker       : error counting / reporting
#pragma once

#include <verilated.h>
#ifdef TRACE
#include <verilated_vcd_c.h>
#endif

#include <cmath>
#include <cstdarg>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <deque>
#include <memory>
#include <string>
#include <vector>

#ifndef CLK_HZ
#error "CLK_HZ must be defined (the Makefile passes every -G parameter as -D)"
#endif

// ---------------------------------------------------------------------------
struct Checker {
    int errors = 0;
    void fail(const char *fmt, ...) __attribute__((format(printf, 2, 3))) {
        if (errors < 20) {
            va_list ap;
            va_start(ap, fmt);
            std::fputs("ERROR: ", stdout);
            std::vprintf(fmt, ap);
            std::fputs("\n", stdout);
            va_end(ap);
        }
        errors++;
    }
    void expect(bool cond, const char *what) {
        if (!cond) fail("%s", what);
    }
    int finish(const char *name) {
        if (errors) std::printf("FAIL %s: %d error(s)\n", name, errors);
        else        std::printf("PASS %s\n", name);
        return errors ? 1 : 0;
    }
};

// ---------------------------------------------------------------------------
template <typename T>
class Sim {
  public:
    std::unique_ptr<VerilatedContext> ctx;
    std::unique_ptr<T> top;
    uint64_t cycles = 0;
#ifdef TRACE
    std::unique_ptr<VerilatedVcdC> vcd;
#endif

    Sim(int argc, char **argv) : ctx(new VerilatedContext) {
        ctx->commandArgs(argc, argv);
#ifdef TRACE
        ctx->traceEverOn(true);
#endif
        top.reset(new T{ctx.get()});
#ifdef TRACE
        std::string path = "wave.vcd";
        const char *arg = ctx->commandArgsPlusMatch("vcd=");
        if (arg && *arg) path = std::string(arg).substr(std::strlen("+vcd="));
        vcd.reset(new VerilatedVcdC);
        top->trace(vcd.get(), 99);
        vcd->set_time_unit("1ps");
        vcd->set_time_resolution("1ps");
        vcd->open(path.c_str());
        vcd->dump(0);
        std::printf("  VCD: %s\n", path.c_str());
#endif
        top->clk = 0;
        top->eval();
    }
    ~Sim() {
        top->final();
#ifdef TRACE
        vcd->close();
#endif
    }

    // Settle combinational logic for the current inputs (clk low).
    void settle() { top->eval(); }

    // One full clock cycle: rising edge then falling edge.
    void tick() {
        top->clk = 1;
        top->eval();
        dump();
        top->clk = 0;
        top->eval();
        dump();
        cycles++;
    }

    void reset(int n = 4) {
        top->rst = 1;
        for (int i = 0; i < n; i++) tick();
        top->rst = 0;
    }

  private:
    // Simulation time in ps: half-cycles * half the clock period, computed
    // from the running count so non-integer periods do not accumulate error.
    uint64_t half_cycles_ = 0;
    void dump() {
        half_cycles_++;
        uint64_t t = uint64_t(std::llround(half_cycles_ * (1e12 / 2.0) / CLK_HZ));
        if (t <= ctx->time()) t = ctx->time() + 1;
        ctx->time(t);
#ifdef TRACE
        vcd->dump(t);
#endif
    }
};

// ---------------------------------------------------------------------------
// Decodes a WS2812 line sampled once per clock. Frames are delimited by a low
// period of at least DETECT_RESET_NS; each bit is checked against the
// WS2812B datasheet (T0H 400, T1H 800, T0L 850, T1L 450 ns, all +/-150 ns).
class Ws2812Decoder {
  public:
    static constexpr double DETECT_RESET_NS = 50000.0;
    static constexpr double MIN_RESET_NS    = 280000.0;   // WS2812B (2018+)

    std::vector<std::vector<uint32_t>> frames;  // GRB pixels
    double min_reset_ns = 1e18;

    Ws2812Decoder(Checker &chk, const char *name) : chk_(chk), name_(name) {}

    void sample(int v) {
        v = v ? 1 : 0;
        if (v == level_) {
            run_++;
            if (!level_ && in_frame_ && run_ == RESET_CYC)
                end_frame();
            return;
        }
        if (level_) {
            high_ = run_;                 // falling edge
        } else if (in_frame_) {
            bit(high_, run_);             // rising edge inside a frame
        } else {
            if (seen_frame_) {            // rising edge after a reset gap
                double gap = run_ * NS;
                if (gap < min_reset_ns) min_reset_ns = gap;
            }
            in_frame_ = true;
        }
        level_ = v;
        run_ = 1;
    }

    int pending_bits() const { return nbits_; }

  private:
    static constexpr double NS = 1e9 / CLK_HZ;
    const uint64_t RESET_CYC = uint64_t(std::ceil(DETECT_RESET_NS / NS));

    void bit(uint64_t high, uint64_t low) {
        double h = high * NS, l = low * NS;
        bool one = h > 600.0;
        if (one) {
            if (h < 650 || h > 950) chk_.fail("%s: T1H %.0f ns out of spec", name_, h);
            if (low && (l < 300 || l > 600)) chk_.fail("%s: T1L %.0f ns out of spec", name_, l);
        } else {
            if (h < 250 || h > 550) chk_.fail("%s: T0H %.0f ns out of spec", name_, h);
            if (low && (l < 700 || l > 1000)) chk_.fail("%s: T0L %.0f ns out of spec", name_, l);
        }
        cur_ = (cur_ << 1) | (one ? 1u : 0u);
        if (++nbits_ == 24) {
            pixels_.push_back(cur_ & 0xffffff);
            cur_ = 0;
            nbits_ = 0;
        }
    }

    void end_frame() {
        bit(high_, 0);                    // last bit: low time runs into reset
        if (nbits_) chk_.fail("%s: frame ended mid-pixel (%d bits)", name_, nbits_);
        frames.push_back(pixels_);
        pixels_.clear();
        cur_ = 0;
        nbits_ = 0;
        in_frame_ = false;
        seen_frame_ = true;
    }

    Checker &chk_;
    const char *name_;
    int level_ = 0;
    uint64_t run_ = 0, high_ = 0;
    bool in_frame_ = false, seen_frame_ = false;
    uint32_t cur_ = 0;
    int nbits_ = 0;
    std::vector<uint32_t> pixels_;
};

// ---------------------------------------------------------------------------
// 8N1 UART transmitter model, advanced once per clock with next().
class UartTx {
  public:
    explicit UartTx(double baud) : cyc_per_bit_(CLK_HZ / baud) {}

    void send(uint8_t b) { q_.push_back(b); }
    void send(const std::vector<uint8_t> &v) { q_.insert(q_.end(), v.begin(), v.end()); }
    bool idle() const { return q_.empty() && pos_ < 0; }

    // Line level for the next clock cycle.
    int next() {
        if (pos_ < 0) {
            if (q_.empty()) return 1;
            shreg_ = 0x200u | (uint32_t(q_.front()) << 1);   // stop, data, start
            q_.pop_front();
            pos_ = 0;
            t_ = 0;
        }
        int bitno = int(t_ / cyc_per_bit_);
        int v = (shreg_ >> bitno) & 1;
        t_ += 1.0;
        if (t_ >= 10 * cyc_per_bit_) pos_ = -1;
        return v;
    }

  private:
    double cyc_per_bit_;
    std::deque<uint8_t> q_;
    uint32_t shreg_ = 0;
    int pos_ = -1;
    double t_ = 0;
};

// Cube wiring: one chain through the layers in order, every odd layer's panel
// rotated 180 degrees. Maps a logical address (layer*LAYER_LEDS + pos) to its
// position along the physical chain; the mapping is its own inverse.
#ifndef LAYER_LEDS
#define LAYER_LEDS 64
#endif
#ifndef ROTATE_ODD_LAYERS
#define ROTATE_ODD_LAYERS 1
#endif
static inline int chain_pos(int logical) {
    if (ROTATE_ODD_LAYERS && (logical / LAYER_LEDS) % 2) return logical ^ (LAYER_LEDS - 1);
    return logical;
}

static inline uint32_t rgb_to_grb(uint32_t rgb) {
    return ((rgb & 0x00ff00) << 8) | ((rgb & 0xff0000) >> 8) | (rgb & 0xff);
}

// Extract a 24-bit field from a Verilated port of any width.
static inline uint32_t bits24(uint64_t v, int lsb) {
    return uint32_t(v >> lsb) & 0xffffff;
}
template <std::size_t N>
static inline uint32_t bits24(const VlWide<N> &w, int lsb) {
    size_t i = size_t(lsb) / 32;
    uint64_t lo = w[i];
    uint64_t hi = (i + 1 < N) ? w[i + 1] : 0;
    return uint32_t(((hi << 32) | lo) >> (lsb % 32)) & 0xffffff;
}

static inline std::vector<uint32_t> random_image(int n) {
    std::vector<uint32_t> v(n);
    for (auto &p : v) p = uint32_t(std::rand()) & 0xffffff;
    return v;
}
