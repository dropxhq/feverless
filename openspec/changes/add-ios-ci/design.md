## Context

共享 scheme 构建两个可执行文件，各自需要独立的签名描述文件。

## Decisions

- PR 和 main 使用通用 iOS 模拟器，避免依赖特定设备型号。
- 手动发布限制到 main 和 release 环境，使用临时钥匙串和按 target 指定的描述文件。使用 runner 自带的 Fastlane 调用 Apple API，串行分配构建号。
- 由用户在 App Store Connect 选择已验收的构建提交审核并控制上架时间。

## Risks

证书过期、Apple 处理延迟或手动上传可能造成失败。先检查最新构建，再重新触发发布。
