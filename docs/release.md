# Feverless 发布

[GitHub Actions](https://github.com/dropxhq/feverless/actions) 在面向 main 的 PR 和 main 推送时，用 macos-26 的默认 Xcode 编译主应用和 Widget。项目目前没有自动化测试 target。

## 首次设置

在 App Store Connect 确认已创建 `top.dropx.feverless` 的 App 记录。在 [GitHub 环境设置](https://github.com/dropxhq/feverless/settings/environments) 打开 `release`，只允许 main 分支部署。

### Environment secrets

| 名称 | 内容 |
| --- | --- |
| `DISTRIBUTION_P12_BASE64` | 团队 BKV2NSQ2P2 的 Apple Distribution 证书及对应私钥，导出为加密 .p12 后转 Base64 |
| `DISTRIBUTION_P12_PASSWORD` | 导出 .p12 时设置的密码，原文 |
| `APP_PROFILE_BASE64` | 主应用 top.dropx.feverless 的 App Store Connect 描述文件，转 Base64 |
| `WIDGET_PROFILE_BASE64` | 扩展 top.dropx.feverless.feverlessWidget 的 App Store Connect 描述文件，转 Base64 |
| `ASC_KEY_P8_BASE64` | App Store Connect 团队 API 密钥 AuthKey_….p8，转 Base64 |

在 Mac 钥匙串访问的「我的证书」中，展开 Apple Distribution，确认能看到私钥后导出 .p12。请使用手动创建的分发描述文件。Xcode 自动管理的描述文件与 CI 手动签名冲突。在 [Apple Developer Profiles](https://developer.apple.com/account/resources/profiles/list) 中为两个 App ID 分别创建 App Store Connect 分发描述文件，勾选同一张证书。两个 ID 都要启用 App Group `group.top.dropx.feverless`，主应用还需要 Push Notifications 和 iCloud / CloudKit 容器 `iCloud.top.dropx.feverless`。更改能力或更换分发证书后，重新生成相关描述文件。

在 [App Store Connect 用户和访问](https://appstoreconnect.apple.com/access/integrations/api) 的「集成 → App Store Connect API → 团队密钥」创建 Developer 角色密钥，下载并妥善保管只能下载一次的 .p8。团队密钥的访问范围覆盖该团队的应用。

在 macOS 终端每次执行一行，替换为本机路径后将剪贴板内容粘贴到对应 Secret。原始文件保存在仓库外。

```bash
base64 -i ~/Downloads/Distribution.p12 | pbcopy
base64 -i ~/Downloads/App.mobileprovision | pbcopy
base64 -i ~/Downloads/Widget.mobileprovision | pbcopy
base64 -i ~/Downloads/AuthKey_XXXXXXXXXX.p8 | pbcopy
```

### Environment variables

| 名称 | 内容 |
| --- | --- |
| `ASC_KEY_ID` | 上述团队密钥的 Key ID |
| `ASC_ISSUER_ID` | 同页的 Issuer ID（UUID） |

## 发布

若 GitHub 提示 macOS ARM 运行器资源不足，可在手动运行时勾选 **Use an Intel Mac if Apple Silicon runners are busy**。重试前先确认上一轮任务已结束。

1. 确认 main 上的 iOS build 通过。升级对外版本时，在 Xcode 中同步调整主应用和 Widget 的 Marketing Version。
2. 在 [Upload to TestFlight](https://github.com/dropxhq/feverless/actions/workflows/testflight.yml) 选择 Run workflow → main。默认只验证 Apple API、签名和 IPA 导出。要发布测试版，勾选 **Upload the signed IPA to TestFlight after verification**。工作流按主应用 Release 版本查询 Apple 最新上传的整数构建号并加一，两个 target 使用相同版本和构建号。首次上传从 1 开始。发布任务串行执行，期间避免从本机同时上传。
3. 在运行摘要查看版本和构建号。上传成功后，等待 Apple 处理，按需在 TestFlight 完成出口合规问答和测试组分配。若上传中断，先在 App Store Connect 核对构建是否已收到。
4. 真机验证升级后记录、iCloud 同步、Widget 和内购恢复。验收通过后，在 App Store Connect 选择同一构建号，填写版本说明并手动提交审核，发布方式选手动发布。
