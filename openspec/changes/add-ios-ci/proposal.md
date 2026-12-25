## Why

Feverless 需要在合并代码前检查主应用和 Widget，并减少手动归档上传的步骤。

## What Changes

- 增加无签名的模拟器编译检查和手动 TestFlight 发布工作流。
- 记录 GitHub 环境凭据与发布操作。

## Capabilities

### New Capabilities

- `ios-release`：持续构建与测试版分发。

## Impact

使用 GitHub 托管 macOS runner、Xcode 和 Fastlane。发布依赖 Apple 分发签名及 App Store Connect API。
