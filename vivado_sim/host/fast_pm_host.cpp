#include <algorithm>
#include <array>
#include <cctype>
#include <cstdint>
#include <cstdlib>
#include <fstream>
#include <iomanip>
#include <iostream>
#include <stdexcept>
#include <string>
#include <vector>

#include "experimental/xrt_bo.h"
#include "experimental/xrt_device.h"
#include "experimental/xrt_kernel.h"
#include "experimental/xrt_xclbin.h"

namespace {

constexpr std::size_t kWordBytes = 64;
constexpr std::size_t kLineHexChars = 132;
constexpr std::size_t kSidebandHexChars = 4;
constexpr std::size_t kDataHexChars = 128;

struct PacketFlit {
    std::array<std::uint8_t, kWordBytes> data{};
    std::array<std::uint8_t, kWordBytes> meta{};
};

struct Stats {
    std::uint32_t reg_sm_pkt = 0;
    std::uint32_t reg_sm_meta = 0;
    std::uint32_t reg_sm_rule = 0;
    std::uint32_t reg_sm_check_pkt = 0;
    std::uint32_t reg_sm_check_pkt_sop = 0;
    std::uint32_t reg_sm_nocheck_pkt = 0;
    std::uint32_t reg_sm_bypass_af = 0;
    std::uint32_t reg_sm_cdc_af = 0;
    std::uint32_t rule_write_count = 0;
};

std::uint8_t hex_byte(const std::string& text, std::size_t pos) {
    return static_cast<std::uint8_t>(std::stoul(text.substr(pos, 2), nullptr, 16));
}

std::string trim(std::string line) {
    line.erase(std::remove_if(line.begin(), line.end(),
                              [](unsigned char c) { return std::isspace(c); }),
               line.end());
    return line;
}

std::vector<PacketFlit> load_packet_file(const std::string& path) {
    std::ifstream input(path);
    if (!input) {
        throw std::runtime_error("Could not open packet file: " + path);
    }

    std::vector<PacketFlit> flits;
    std::string line;
    while (std::getline(input, line)) {
        line = trim(line);
        if (line.empty()) {
            continue;
        }
        if (line.size() != kLineHexChars) {
            throw std::runtime_error("Unexpected packet line width in " + path +
                                     ": got " + std::to_string(line.size()) +
                                     " hex chars, expected " +
                                     std::to_string(kLineHexChars));
        }

        PacketFlit flit;
        const auto sideband = static_cast<std::uint16_t>(
            std::stoul(line.substr(0, kSidebandHexChars), nullptr, 16));
        const bool sop = ((sideband >> 12) & 0x1) != 0;
        const bool eop = ((sideband >> 8) & 0x1) != 0;
        const auto empty = static_cast<std::uint8_t>(sideband & 0x3f);

        flit.meta[0] = static_cast<std::uint8_t>((sop ? 0x1 : 0x0) |
                                                 (eop ? 0x2 : 0x0) |
                                                 ((empty & 0x3f) << 2));

        const std::string data_hex = line.substr(kSidebandHexChars, kDataHexChars);
        for (std::size_t byte_idx = 0; byte_idx < kWordBytes; ++byte_idx) {
            const auto value = hex_byte(data_hex, byte_idx * 2);
            flit.data[kWordBytes - 1 - byte_idx] = value;
        }

        flits.push_back(flit);
    }

    return flits;
}

std::uint32_t read_le32(const std::uint8_t* bytes, std::size_t lane) {
    const auto base = lane * sizeof(std::uint32_t);
    return static_cast<std::uint32_t>(bytes[base]) |
           (static_cast<std::uint32_t>(bytes[base + 1]) << 8) |
           (static_cast<std::uint32_t>(bytes[base + 2]) << 16) |
           (static_cast<std::uint32_t>(bytes[base + 3]) << 24);
}

Stats decode_stats(const std::uint8_t* bytes) {
    Stats stats;
    stats.reg_sm_pkt = read_le32(bytes, 0);
    stats.reg_sm_meta = read_le32(bytes, 1);
    stats.reg_sm_rule = read_le32(bytes, 2);
    stats.reg_sm_check_pkt = read_le32(bytes, 3);
    stats.reg_sm_check_pkt_sop = read_le32(bytes, 4);
    stats.reg_sm_nocheck_pkt = read_le32(bytes, 5);
    stats.reg_sm_bypass_af = read_le32(bytes, 6);
    stats.reg_sm_cdc_af = read_le32(bytes, 7);
    stats.rule_write_count = read_le32(bytes, 8);
    return stats;
}

void print_stats(const Stats& stats) {
    std::cout << "------------\n";
    std::cout << "REG_SM_PKT                :\t" << stats.reg_sm_pkt << '\n';
    std::cout << "REG_SM_META               :\t" << stats.reg_sm_meta << '\n';
    std::cout << "REG_SM_RULE               :\t" << stats.reg_sm_rule << '\n';
    std::cout << "REG_SM_CHECK_PKT          :\t" << stats.reg_sm_check_pkt << '\n';
    std::cout << "REG_SM_CHECK_PKT_SOP      :\t" << stats.reg_sm_check_pkt_sop << '\n';
    std::cout << "REG_SM_NOCHECK_PKT        :\t" << stats.reg_sm_nocheck_pkt << '\n';
    std::cout << "REG_SM_BYPASS_AF          :\t" << stats.reg_sm_bypass_af << '\n';
    std::cout << "REG_SM_CDC_AF             :\t" << stats.reg_sm_cdc_af << '\n';
    std::cout << "RULE_WRITE_COUNT          :\t" << stats.rule_write_count << '\n';
    std::cout << "------------\n";
}

}  // namespace

int main(int argc, char** argv) {
    try {
        if (argc < 3 || argc > 4) {
            std::cerr << "Usage: " << argv[0]
                      << " <xclbin> <output.pkt> [device_index]\n";
            return 2;
        }

        const std::string xclbin_path = argv[1];
        const std::string pkt_path = argv[2];
        const unsigned int device_index = (argc == 4)
                                              ? static_cast<unsigned int>(std::stoul(argv[3]))
                                              : 0U;

        auto flits = load_packet_file(pkt_path);
        if (flits.empty()) {
            throw std::runtime_error("Packet file is empty: " + pkt_path);
        }

        constexpr std::uint32_t max_rule_flits = 1024;
        constexpr std::uint32_t drain_cycles = 4096;

        xrt::device device(device_index);
        auto uuid = device.load_xclbin(xclbin_path);
        xrt::kernel kernel(device, uuid, "fast_pm_xrt_kernel");

        const auto data_bytes = flits.size() * kWordBytes;
        const auto meta_bytes = flits.size() * kWordBytes;
        const auto rule_bytes = static_cast<std::size_t>(max_rule_flits) * kWordBytes;
        const auto stats_bytes = kWordBytes;

        auto memory_group = kernel.group_id(0);
        xrt::bo pkt_data_bo(device, data_bytes, memory_group);
        xrt::bo pkt_meta_bo(device, meta_bytes, memory_group);
        xrt::bo rule_out_bo(device, rule_bytes, memory_group);
        xrt::bo stats_bo(device, stats_bytes, memory_group);

        auto* pkt_data = pkt_data_bo.map<std::uint8_t*>();
        auto* pkt_meta = pkt_meta_bo.map<std::uint8_t*>();
        auto* rule_out = rule_out_bo.map<std::uint8_t*>();
        auto* stats_raw = stats_bo.map<std::uint8_t*>();

        std::fill(pkt_data, pkt_data + data_bytes, 0);
        std::fill(pkt_meta, pkt_meta + meta_bytes, 0);
        std::fill(rule_out, rule_out + rule_bytes, 0);
        std::fill(stats_raw, stats_raw + stats_bytes, 0);

        for (std::size_t i = 0; i < flits.size(); ++i) {
            std::copy(flits[i].data.begin(), flits[i].data.end(),
                      pkt_data + (i * kWordBytes));
            std::copy(flits[i].meta.begin(), flits[i].meta.end(),
                      pkt_meta + (i * kWordBytes));
        }

        pkt_data_bo.sync(XCL_BO_SYNC_BO_TO_DEVICE);
        pkt_meta_bo.sync(XCL_BO_SYNC_BO_TO_DEVICE);
        rule_out_bo.sync(XCL_BO_SYNC_BO_TO_DEVICE);
        stats_bo.sync(XCL_BO_SYNC_BO_TO_DEVICE);

        std::cout << "Loaded flits              :\t" << flits.size() << '\n';
        std::cout << "Max rule flits            :\t" << max_rule_flits << '\n';
        std::cout << "Drain cycles              :\t" << drain_cycles << '\n';

        auto run = kernel(pkt_data_bo,
                          pkt_meta_bo,
                          rule_out_bo,
                          stats_bo,
                          static_cast<std::uint32_t>(flits.size()),
                          max_rule_flits,
                          drain_cycles);
        run.wait();

        stats_bo.sync(XCL_BO_SYNC_BO_FROM_DEVICE);
        rule_out_bo.sync(XCL_BO_SYNC_BO_FROM_DEVICE);

        const auto stats = decode_stats(stats_raw);
        print_stats(stats);

        return 0;
    } catch (const std::exception& ex) {
        std::cerr << "ERROR: " << ex.what() << '\n';
        return 1;
    }
}
