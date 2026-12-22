## Why

体温曲线视角的「记录明细」在「全部」档下会跨多个月，月份头（`groups.count > 1` 时显示）只是普通文本，上滑时会跟着滚走，跨月浏览时容易丢失「当前在看哪个月」的上下文；同时用户无法快速跳到/聚焦某个月，「全部」档的聚合图表又过于密集难读。需要一个既能吸顶、又能直接筛选月份并联动图表 X 轴的交互（参考银行流水）。

## What Changes

- 「记录明细」列表的月份头改为 **sticky（吸顶）**：上滑时图表、视角 Picker、区间档一起滚走，当前月份头钉在顶部，滚到下一月时被顶替。
- sticky 月份头本身可点击筛选：点击弹出菜单（「全部」+ 当前数据范围内的各可用月份），选中某月后**收窄图表 X 轴与列表到该月**（方案 A：图表与列表数据始终一致，统一由 `range` 驱动）。
- 月份头与筛选**仅在跨多个月时出现**（沿用 `groups.count > 1` 条件），即主要为「全部」档；短区间（本次发烧 / 上次发烧 / 7天 / 昨天）不显示月份头。
- 记录明细在月份内**新增按日分组头**（如「5月31日」），日分组头不吸顶随内容滚动；分组内记录行的时间显示简化为时刻（日期已在日分组头中）。
- 仅作用于**体温曲线视角**；趋势视角（间隔/季节趋势）的 inline「对应记录」卡片保持原样，不引入 sticky/月份筛选。
- 保持单一 `ScrollView` + `ScrollViewReader` 架构不变，确保已有的「图表点击 → 滚动定位到对应记录行」（chart-tap-to-detail）能力不被破坏。

## Capabilities

### New Capabilities
<!-- 无新增能力，复用现有 fever-chart -->

### Modified Capabilities
- `fever-chart`: 修改「记录明细列表」需求，新增 sticky 月份头、月份筛选联动 X 轴、月内按日分组的行为；明确该交互仅在体温曲线视角且跨多月时生效。

## Impact

- 代码：`feverless/feverless/Views/Chart/ChartView.swift`
  - `recordsListSection`：`VStack` → `LazyVStack(pinnedViews: [.sectionHeaders])` + `Section`，月份头升级为可筛选 `Menu`。
  - 新增状态 `selectedMonth: String?`，并入 `range`/`combinedRecords` 解析；切换视角/区间档时一并重置。
  - 月内按日再分组（在现有 `MonthGroup` 之上新增日级分组）。
  - `chartRecordRow` 的点击编辑 / 长按多选 / 侧滑删除逻辑不变。
- 回归验证：chart-tap-to-detail 的体温点击 → `scrollTo` 定位在 sticky 布局下仍正确（pinned header 可能遮挡，`anchor` 需调整）。
- 不影响：数据模型、CSV、Widget、首页、趋势视角下钻卡片。
