## Why

为 Feverless 引入应用内购买，同时让用户继续免费记录体温和用药、查看历史记录及使用用药安全检查。

## What Changes

- 提供一次性买断的 Feverless Pro，解锁发烧间隔趋势和季节趋势。
- 在「我的」提供购买与恢复购买入口，在「图表 → 趋势」提供升级入口。
- 保留免费体温曲线、历史记录、儿童档案、CSV 导入导出、iCloud 同步和 Widget。

## Capabilities

### New Capabilities

- `in-app-purchase`：购买、恢复和验证 Pro 权益。

### Modified Capabilities

- `fever-chart`：间隔趋势与季节趋势依据 Pro 权益显示。

## Impact

影响主 App 的 StoreKit 服务、图表和个人页。Widget、SwiftData schema 和已有记录不需要迁移。正式发布需要在 App Store Connect 配置非消耗型商品。
