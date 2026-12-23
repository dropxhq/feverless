## ADDED Requirements

### Requirement: 历史趋势的 Pro 权益

图表页 SHALL 将间隔趋势、季节趋势及其下钻明细作为 Pro 功能，保留免费体温曲线和历史记录访问能力。

#### Scenario: 免费用户查看趋势
- **WHEN** 没有有效 Pro 权益的用户切换到趋势视角
- **THEN** 系统显示升级入口，体温曲线、历史记录和 CSV 导入导出仍可以使用

#### Scenario: Pro 用户查看趋势
- **WHEN** 有效 Pro 用户切换到趋势视角
- **THEN** 系统按两个趋势各自的数据条件显示图表及支持下钻
