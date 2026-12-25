## ADDED Requirements

### Requirement: 多儿童档案权益
系统 SHALL 将添加多个儿童档案纳入现有功能版与全功能版，并在购买页说明免费用户可创建一个儿童档案。

#### Scenario: 购买或恢复任一版本
- **WHEN** StoreKit 确认任一版本的有效交易
- **THEN** 允许用户创建第二个及更多儿童档案

#### Scenario: 取消购买或退款
- **WHEN** 用户没有任一有效 Pro 权益且已有儿童档案
- **THEN** 系统限制新增档案并允许继续使用已有档案
