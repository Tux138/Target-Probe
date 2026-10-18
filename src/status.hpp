#pragma once
#include "json.hpp"

inline bool failedChecks(const J& worker) {
    for (const auto& check : worker["checks"].arr())
        if (check["status"].str() == "FAIL") return true;
    return false;
}

// Independent, completed hardware discovery is required. Preserve all raw
// errors and other failures; recompute from checks, never from a stale summary.
inline bool normalizeNoNvidia(J& worker, const J& display) {
    if (display["data"]["nvidia_hardware"].dump() != "false") return false;
    bool changed = false;
    for (auto& check : worker["checks"].arr()) {
        if (check["id"].str() != "driver.load" ||
            check["error"]["domain"].str() != "WIN32" ||
            check["error"]["code"].num(-1) != 126) continue;
        check["status"] = "UNSUPPORTED";
        check["reason"] = "独立硬件枚举未发现 NVIDIA，且系统 CUDA 驱动接口缺失";
        worker["data"]["cuda_device_count"] = 0;
        changed = true;
    }
    if (changed) worker["status"] = failedChecks(worker) ? "FAIL" : "UNSUPPORTED";
    return changed;
}
