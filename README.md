<div align="center">
  <img src="feverless/feverless/Assets.xcassets/AppIcon.appiconset/FeverlessAppIcon.png" width="112" alt="Feverless application icon">
  <h1>Feverless</h1>
  <p><strong>凌晨三点，也能从容记录孩子的发烧。</strong></p>
  <p>A simple, native iOS fever and medication journal for parents.</p>
  <p><a href="https://apps.apple.com/us/app/feverless/id6851421027"><strong>在 App Store 下载 · Download on the App Store</strong></a></p>
  <p>
    <img alt="iOS 26+" src="https://img.shields.io/badge/iOS-26%2B-blue?logo=apple">
    <img alt="SwiftUI" src="https://img.shields.io/badge/SwiftUI-native-orange?logo=swift">
    <img alt="License Apache 2.0" src="https://img.shields.io/badge/license-Apache%202.0-green">
  </p>
</div>

Feverless 帮助家长集中记录儿童体温、用药及发烧过程，回顾时间线和变化趋势，减少在夜间翻找纸条或聊天记录的负担。

## 应用截图

以下截图来自 1.0 Build 4 对应源代码的实际应用视图，使用隔离模拟器内存中的虚构演示数据，不包含真实儿童的健康记录。

<table>
  <tr>
    <th>首页 · 发烧状态</th>
    <th>快速记录</th>
    <th>体温曲线</th>
  </tr>
  <tr>
    <td><img src="docs/screenshots/home.png" alt="发烧状态、快速记录按钮与最近体温" width="250"></td>
    <td><img src="docs/screenshots/record.png" alt="体温、测量方式、用药和时间记录" width="250"></td>
    <td><img src="docs/screenshots/chart.png" alt="本次发烧体温曲线及记录明细" width="250"></td>
  </tr>
</table>

## 主要功能

| 功能 | 介绍 |
| --- | --- |
| 快速记录 | 添加体温、测量位置、药品、用药时间等信息，在首页回顾近期记录。 |
| 发烧状态 | 自动整理发烧事件，展示近期体温变化，并随发烧状态切换宝宝头像及应用备用图标。 |
| 趋势图表 | 用时间范围和趋势图观察体温变化、发烧间隔与季节趋势（部分高级趋势为 Pro 功能）。 |
| 用药记录 | 维护自定义药品信息，查看用药历史和间隔提示，不必靠记忆追踪。 |
| 儿童档案 | 免费创建一个档案。添加第二个及更多孩子需购买任一版本的 Pro，已有档案可随时切换。 |
| 主屏幕小组件 | 快速查看最近状态，进入体温或用药记录入口。 |
| 数据管理 | CSV 导入、导出和字段映射；通过 SwiftData 保存，支持可用的 iCloud/CloudKit 同步。 |

## 本地构建

- iOS 26 或更新版本；使用支持 iOS 26 SDK 的 Xcode。
- SwiftUI、SwiftData、Swift Charts、WidgetKit、StoreKit 2。
- 打开项目：

```bash
open feverless/feverless.xcodeproj
```

在 Xcode 中选择 `feverless` scheme 和模拟器运行。如需在真机调试，请设置自己的 Apple Developer Team，并配置所需的 App Group、iCloud 容器及签名。

## 项目结构

```text
feverless/
  feverless/        # iOS 主应用：视图、数据模型和服务
  feverlessWidget/  # WidgetKit 小组件
openspec/           # 功能规格与迭代记录
docs/               # 项目文档与应用截图
```

## 注意事项

Feverless 仅用于记录和整理信息，不提供诊断、处方或专业医疗建议。遇到身体不适或用药疑问，请咨询医疗专业人员。

## License

[Apache License 2.0](LICENSE)
