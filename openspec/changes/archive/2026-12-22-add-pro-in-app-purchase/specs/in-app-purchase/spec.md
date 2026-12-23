## ADDED Requirements

### Requirement: 一次性购买 Feverless Pro

系统 SHALL 以非消耗型商品提供 Pro，在「我的」提供入口，并在可购买时显示 StoreKit 返回的本地化价格。只有有效且经过 StoreKit 验证的对应商品交易才能解锁权益。

#### Scenario: 购买成功
- **WHEN** 用户完成购买且 StoreKit 返回有效交易
- **THEN** 系统解锁 Pro 并完成交易

#### Scenario: 购买取消或等待批准
- **WHEN** 用户取消购买或交易仍在等待批准
- **THEN** 未拥有 Pro 的用户保持免费状态，等待批准时显示对应提示

#### Scenario: 无法获取商品
- **WHEN** StoreKit 未返回可购买商品
- **THEN** 页面显示暂时无法购买并提供重试，恢复购买入口仍可用

### Requirement: 恢复和更新购买权益

系统 SHALL 提供手动恢复购买，并在启动、回到前台及收到交易更新时重新检查有效权益。

#### Scenario: 恢复有效购买
- **WHEN** StoreKit 在当前设备返回已验证的有效 Pro 交易
- **THEN** 系统解锁 Pro

#### Scenario: Pro 已退款或撤销
- **WHEN** StoreKit 当前权益中不再包含有效的 Pro 交易
- **THEN** 系统停止显示 Pro 内容并继续开放免费功能
