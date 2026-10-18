当前交付：**1.0.2**，652800 字节，SHA-256：`4D1F690C13381A848C0244A7E6464D15F342ED1CD418DB18DC5077F8DE12102E`。现场复核及最新修复验证见 [Intel 笔记本复核记录](evidence/laptop-field/REVIEW.md)。以下历史版本记录原样保留，不代表当前 EXE。

当前交付已更新为 **1.0.1**，大小 648704 字节，SHA-256：`0ED969A91E34606DD4A4AC92007D8922B84275C2EE4A9D8B377E1D2CA82A0916`。修复及最新验证见 [删除修复记录](evidence/deletion-fix/FIX.md)。下面保留的是 1.0.0 历史验收证据，其哈希不代表当前 EXE。

# Target Probe 1.0.0 本机验收记录

日期：2026-10-18（Asia/Shanghai）。实际软件：[dist/TargetProbe.exe](dist/TargetProbe.exe)。

- 大小：648704 字节。
- SHA-256：`6047BC6AAE25CEBCAA8B514230C404A104B86A202AE38C912900556E5879B9DB`。
- Release 构建：PASS；MSVC 19.44.35229（工具目录 14.44.35207），Windows SDK 10.0.26100.0，CUDA 12.8 头文件。工具宿主安装在 D:\Program Files\Microsoft Visual Studio\18\Community，仅使用现有工具。
- 编译参数 -MT，单个自有 EXE 目标；dist 内仅该 EXE。

## 命令与证据

工程根目录执行：

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\build.ps1
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\verify.ps1
```

[构建日志](evidence/build-final.log)、[验证日志](evidence/verification-final.log)、[逐次路径与退出码](evidence/acceptance/verification.json)。验证脚本保存实际完整命令所需参数，所有运行显式 --no-pause 和工程内 --output。

|场景|附加参数|退出码|验证结论|
|---|---|---:|---|
|本机真实检查|默认可选库发现|0|PASS|
|无驱动模拟|--test-no-driver --no-cufft|0|PASS，仅模拟分支|
|超时模拟|--test-no-driver --no-cufft --test-fault timeout|1|PASS，正确记录执行 FAIL|
|异常退出模拟|--test-no-driver --no-cufft --test-fault crash|1|PASS，正确记录执行 FAIL|
|隔离单文件|build/isolated/TargetProbe.exe --no-cufft；PATH 仅 Windows/System32 与 Windows|0|PASS|
|可选库缺失|--cufft 工程内不存在的绝对 DLL 路径|0|PASS，cuFFT NOT_TESTED|
|输出路径为已有文件|--output 最终 EXE 文件路径|2|PASS，明确报错|

最终 JSON 均解析成功，状态、容量字节、实际设备数、中文、必要文件、唯一运行目录及退出码均核验。超时/异常保留 injection.partial；超时 worker 约 312 ms 后终止，错误域 WIN32/PROCESS，码 258，名 TIMEOUT；异常 worker 保留退出码 42。模拟不代替实机验收。

## 本机真实检查

运行 ID：2026-10-18T16-35-54-636_8648_9831000。

[中文报告](evidence/acceptance/real/2026-10-18T16-35-54-636_8648_9831000/REPORT.md)、[JSON](evidence/acceptance/real/2026-10-18T16-35-54-636_8648_9831000/machine_profile.json)、[日志](evidence/acceptance/real/2026-10-18T16-35-54-636_8648_9831000/probe.log)。

- Windows 10.0 build 19045 x64，i7-7700K，8 逻辑处理器，物理内存 34317455360 字节。
- CUDA 设备 1 张：GTX 1060 6GB，计算能力 6.1。独立 DXGI/SetupAPI 也识别 NVIDIA 硬件。
- NVIDIA 驱动 NVML 版本 571.96；nvcuda 文件版本 32.0.15.7196；Driver API 支持版本整数 12080（CUDA 12.8，不是已装 Toolkit 证明）。
- Context、分配、H→D、D→H、4096 整数回环、PTX6.0/sm_50 JIT、Kernel 执行/同步、逐项 CPU 比对及释放：PASS；整数不匹配数为 0。
- NVML/CUDA 按 UUID 关联：PASS。温度、功耗、PCIe 查询证据在原始字段；NVLink 各查询保留接口状态，不推断链路不存在。
- 已有可选 cuFFT v12.8/bin/cufft64_11.dll，库版本整数 11303，工作区 8 字节。N=256 C2C 最大绝对误差 4.1716433974746e-06，容差 0.001：PASS。
- 多卡条件 UNSUPPORTED（仅一卡）；P2P 实际开启/复制/同步/读回/比对/关闭 NOT_TESTED。

## 单 EXE 与依赖

[dumpbin /DEPENDENTS](evidence/dependents.txt) 仅导入 dxgi.dll、SETUPAPI.dll、ADVAPI32.dll、VERSION.dll、KERNEL32.dll。无 Qt、cudart、NVRTC、cuFFT、NVML 或 nvcuda 启动强制导入，也无应用 VC++ 可再分发运行库导入。

build/isolated 中仅放一个 EXE，移除开发 PATH，禁用 cuFFT 后，真实回环和 Kernel 比对仍 PASS。[实际模块路径](evidence/acceptance/isolated-loaded-modules.json) 为本次 worker 观察：程序、Windows 系统库及驱动库；基线未加载 Toolkit/cuFFT。Windows 系统库自身加载的 msvcrt/ucrtbase 不等于应用依赖外置 VC++ 运行库包。

CUDA 驱动限系统目录；NVML 限系统目录/已知 NVIDIA NVSMI 目录；cuFFT 限已知安装位置或显式绝对路径，依赖搜索仅库目录和系统目录。未实现 PATH 盲搜、下载、释放/安装 DLL、联网发送或系统配置修改。

静态导入检查不能证明全部动态依赖；模块清单只是本次观察。隔离运行仍使用本机驱动，不能证明所有干净目标机兼容。

## 限制与待测

- Intel Iris Xe 笔记本、双 RTX A5000、Windows 11：NOT_TESTED。现场 P2P/NVLink、双卡资源释放和两个访问方向待用户实机确认。
- 真实无 NVIDIA 机器、真实权限受限位置的 LocalAppData 回退：NOT_TESTED；无驱动证据仅为明确标记的模拟。
- 异常驱动挂起后的 GPU 释放：UNKNOWN；终止 worker 不保证驱动立即释放 GPU。
- 显式预算不含 Context/JIT/cuFFT 内部管理开销；不提供性能、压力、CT 重建或物理精度结论。

未初始化 Git、提交、发布或启动其他会话。仅交付当前软件及证据，至此停止。