#define NOMINMAX
#define WIN32_LEAN_AND_MEAN
#include <windows.h>

#include <vise.h>

#include <cstddef>
#include <cstdint>
#include <cstdio>
#include <cstring>

namespace {

// ============================================================================
// Relaxed Driving Unlock Patches (relaxed_driving.asi) v3.1.0
// GTA VI Xbox Series 1.0.2.1 | VISE 1.2.2+ | Vodka Launcher
//
// Minimal, zero-hook, zero-overhead native engine unlock companion for
// scripts/relaxed_driving.luau (which handles all hot-reloadable pose logic):
//
//   1. RVA 0x00564311 (CanPlayInVehicleIdles @ 0x00564150):
//      Removes the weather/rain gate (call 0x00564400 -> 0.0f > [0x14AB49F68])
//      that forced breakout and blocked relaxed driving poses during rain.
//      Original: 0F 85 83 00 00 00 (jne 0x0056439A) -> 6x NOP (90)
//
//   2. RVA 0x046CE813 (In-Vehicle Elbow/BaseVariation FP gate @ 0x046CE7B0):
//      Removes the First-Person camera check (call 0x05073AD0) that exited
//      the elbow-on-window controller whenever switching into First Person.
//      Original: 0F 85 33 01 00 00 (jne 0x046CE94C) -> 6x NOP (90)
//
//   3. RVA 0x042D4840 (In-Vehicle MoVE FirstPerson Blackboard feeder):
//      Only called by the in-vehicle MoVE updater (0x042D47F9, 0x042D48AE,
//      0x042D6C76) which writes PedBlackboard[0x3ABB3332E] = isFirstPerson
//      and clears active base variations whenever F7 First Person toggles on.
//      Original: 56 48 83 EC 20 E8 -> 31 C0 C3 90 90 90 (xor eax,eax; ret)
// ============================================================================

struct BytePatch {
    const char* name;
    uintptr_t   rva;
    uint8_t     expected[6];
    uint8_t     replacement[6];
    bool        applied;
};

static BytePatch g_patches[] = {
    {
        "RemoveRainIdleBlock",
        0x00564311,
        { 0x0F, 0x85, 0x83, 0x00, 0x00, 0x00 },
        { 0x90, 0x90, 0x90, 0x90, 0x90, 0x90 },
        false
    },
    {
        "AllowFirstPersonElbowRest",
        0x046CE813,
        { 0x0F, 0x85, 0x33, 0x01, 0x00, 0x00 },
        { 0x90, 0x90, 0x90, 0x90, 0x90, 0x90 },
        false
    },
    {
        "AllowFirstPersonMoveGraph",
        0x042D4840,
        { 0x56, 0x48, 0x83, 0xEC, 0x20, 0xE8 },
        { 0x31, 0xC0, 0xC3, 0x90, 0x90, 0x90 },
        false
    },
};

static const vise_host_api_v1* g_host = nullptr;
static uintptr_t g_game_base = 0;

static inline vise_str_view_t sv(const char* s) {
    return vise_str_view_t{ s, s ? std::strlen(s) : 0 };
}

static void log_info(const char* msg) {
    if (g_host && g_host->log) {
        g_host->log(g_host->ctx, VISE_LOG_INFO, sv(msg));
    }
}

static void log_warn(const char* msg) {
    if (g_host && g_host->log) {
        g_host->log(g_host->ctx, VISE_LOG_WARN, sv(msg));
    }
}

static bool write_patch(uintptr_t addr, const uint8_t* bytes, size_t len) {
    DWORD old_prot = 0;
    if (!VirtualProtect(reinterpret_cast<void*>(addr), len, PAGE_EXECUTE_READWRITE, &old_prot)) {
        return false;
    }
    std::memcpy(reinterpret_cast<void*>(addr), bytes, len);
    FlushInstructionCache(GetCurrentProcess(), reinterpret_cast<void*>(addr), len);
    DWORD dummy = 0;
    VirtualProtect(reinterpret_cast<void*>(addr), len, old_prot, &dummy);
    return true;
}

static void apply_all_patches() {
    int ok_count = 0;
    constexpr int total = static_cast<int>(sizeof(g_patches) / sizeof(g_patches[0]));
    for (auto& p : g_patches) {
        uintptr_t addr = g_game_base + p.rva;
        if (std::memcmp(reinterpret_cast<const void*>(addr), p.expected, sizeof(p.expected)) != 0) {
            char buf[192];
            const auto* cur = reinterpret_cast<const uint8_t*>(addr);
            std::snprintf(buf, sizeof(buf),
                "[RelaxedDriving] Patch %s ignorado (bytes @ 0x%llX = %02X %02X %02X %02X %02X %02X)",
                p.name, static_cast<unsigned long long>(p.rva),
                cur[0], cur[1], cur[2], cur[3], cur[4], cur[5]);
            log_warn(buf);
            continue;
        }
        if (write_patch(addr, p.replacement, sizeof(p.replacement))) {
            p.applied = true;
            ++ok_count;
            char buf[160];
            std::snprintf(buf, sizeof(buf), "[RelaxedDriving] Patch aplicado: %s (RVA 0x%llX)",
                p.name, static_cast<unsigned long long>(p.rva));
            log_info(buf);
        } else {
            char buf[160];
            std::snprintf(buf, sizeof(buf), "[RelaxedDriving] Falha VirtualProtect em %s (RVA 0x%llX)",
                p.name, static_cast<unsigned long long>(p.rva));
            log_warn(buf);
        }
    }

    char summary[180];
    std::snprintf(summary, sizeof(summary),
        "[RelaxedDriving] v3.1.0 pronto (%d/%d travas removidas: chuva + 1a pessoa + MoVE 1a pessoa).",
        ok_count, total);
    log_info(summary);
}

static void restore_all_patches() {
    if (!g_game_base) return;
    for (auto& p : g_patches) {
        if (!p.applied) continue;
        write_patch(g_game_base + p.rva, p.expected, sizeof(p.expected));
        p.applied = false;
    }
}

} // namespace

VISE_PLUGIN_ENTRY(const vise_host_api_v1* host, vise_plugin_info_v1* info) {
    if (!host || !info) return VISE_ERR_INVALID_ARG;
    if (host->abi_major != VISE_ABI_MAJOR || host->abi_minor < 2) {
        return VISE_ERR_ABI_MISMATCH;
    }

    g_host = host;

    info->size      = sizeof(vise_plugin_info_v1);
    info->abi_major = VISE_ABI_MAJOR;
    info->abi_minor = 2;
    info->name      = sv("relaxed_driving");
    info->version   = sv("3.1.0");
    info->author    = sv("Pedro");

    vise_target_image_info_v1 img{};
    img.size = sizeof(img);
    if (!host->target_image || host->target_image(host->ctx, &img) != VISE_OK || !img.base_address) {
        log_warn("[RelaxedDriving] target_image indisponivel.");
        return VISE_ERR_UNAVAILABLE;
    }

    g_game_base = static_cast<uintptr_t>(img.base_address);
    apply_all_patches();
    return VISE_OK;
}

VISE_PLUGIN_SHUTDOWN(const vise_host_api_v1* /*host*/) {
    restore_all_patches();
    g_host = nullptr;
    g_game_base = 0;
}
