## Why

用户希望以接近的价格在两个买断档位之间选择。现有功能版覆盖已发布的付费功能，全功能版同时覆盖未来新增的付费功能。

## What Changes

- 现有功能版目标价为中国区 ¥19.90，买断发烧间隔趋势和季节趋势。
- 全功能版目标价为中国区 ¥20.00，买断上述趋势及未来新增的付费功能。
- 购买页展示两个商品的权益和 StoreKit 本地化价格，恢复购买时按有效交易恢复对应权益。

## Capabilities

### Modified Capabilities

- `in-app-purchase`：两档买断、分档恢复及固定功能范围。

## Impact

更改 StoreKit 商品、购买界面及图表权益检查。正式价格由 App Store Connect 配置。
