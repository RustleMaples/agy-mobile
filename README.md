# AGY Mobile

从零构建的 **Flutter + Rust** Android 原生客户端，用于直接在已 Root 的 Android 手机/平板上运行 Google Antigravity (`agy`)：

- **零 Termux / 零 PRoot 依赖**：Rust 核心（`agy-core`）通过 `su -M` 直接管理原生 Linux ARM64 `chroot`（支持 `/dev/bus/usb` 直通与 `/sdcard` 挂载）。
- **官方 ACP 协议驱动**：通过 `agy acp --stdio`（Agent Client Protocol JSON-RPC 2.0）进行结构化流式通信，支持思考过程、工具调用卡片和内联权限审批。
- **原生中文输入法**：Flutter Material 3 原生 UI，彻底告别终端中文 IME 异常。

## 目录结构

- `rust/`：`agy-core`（Axum HTTP + WebSocket 服务、Root `chroot` 管理器、ACP JSON-RPC 客户端），编译为 `libagy_core.so` 打包进 APK `jniLibs/arm64-v8a/`。
- `app/`：Flutter Android 客户端源码与 Android 覆盖配置。
- `.github/workflows/build-apk.yml`：GitHub Actions 自动交叉编译 Rust + 打包 ARM64 Release APK。
