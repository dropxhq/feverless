## 1. 实现

- [x] 1.1 配置 PR 和 main 模拟器编译。
- [x] 1.2 创建仅 main 可用的 release 环境，配置手动签名、构建号和上传。
- [x] 1.3 记录凭据和发布步骤。

## 2. 验证

- [x] 2.1 校验 OpenSpec、工作流、缺少凭据时的行为及 Xcode 构建。
- [x] 2.2 验证 GitHub Actions 编译检查。[首次构建通过](https://github.com/dropxhq/feverless/actions/runs/51804835069)。
- [ ] 2.3 在 release 环境验证 Apple API、分发签名和 IPA 导出，跳过上传。
- [x] 2.4 在归档前检查可用的分发签名身份、描述文件管理方式和证书匹配情况。
