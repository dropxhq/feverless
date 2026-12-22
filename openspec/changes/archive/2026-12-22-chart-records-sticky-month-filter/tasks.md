## 1. 月份筛选状态与 range 联动

- [x] 1.1 在 `ChartView` 新增 `@State private var selectedMonth: Date?`（自然月月初，nil = 区间档主导）
- [x] 1.2 修改 `range` 解析：当 `selectedMonth != nil` 时覆盖为该自然月 `[月初, min(下月初, now)]`，否则维持 `timeRange` 逻辑
- [x] 1.3 确认图表 X 轴（`effectiveRangeStart`/`xDomain`）与 `combinedRecords` 均经由 `range` 读取，选月后图表与列表同步收窄
- [x] 1.4 在既有 `onChange(of: perspective/timeRange/trendTab)` 重置块中追加 `selectedMonth = nil`

## 2. 可用月份枚举

- [x] 2.1 新增计算属性：基于**父区间**（`timeRange` 对应范围，忽略 `selectedMonth`）枚举该范围内全部记录的去重月份 key，倒序
- [x] 2.2 提供月份 key → 显示文案（"yyyy年M月"）转换，复用现有 DateFormatter 思路
- [x] 2.3 计算「是否显示月份头」：`selectedMonth == nil ? 父区间分组数 > 1 : true`

## 3. 日级分组

- [x] 3.1 在 `MonthGroup` 基础上新增月内按 `Calendar.startOfDay` 的日级子组结构（含日 key 与显示文案"M月d日"）
- [x] 3.2 实现 `groupedRecords` 的两级分组：年月 → 日，保持整体时间倒序
- [x] 3.3 `chartRecordRow` 增加「隐藏日期、仅显示时刻」的参数（默认 false，仅体温曲线明细传 true），趋势视角复用处不传

## 4. sticky 月份头 + 筛选菜单

- [x] 4.1 `recordsListSection` 内层 `VStack` 改为 `LazyVStack(pinnedViews: [.sectionHeaders])`
- [x] 4.2 每个月份组渲染为 `Section { 日头 + 行 } header: { 月份头 }`，仅月份头进入 pinnedViews
- [x] 4.3 月份头实现为 `Menu`：菜单含「全部」+ 各可用月份，绑定 `selectedMonth`；头部显示当前月文案 + ▼
- [x] 4.4 日分组头渲染为普通（非吸顶）视图，行按日归入
- [x] 4.5 短区间（本次/上次/7天/昨天）及单组情形按 2.3 条件不显示月份头

## 5. chart-tap-to-detail 兼容

- [x] 5.1 保持最外层 `ScrollViewReader` 与行 `.id(record.id)` 不变
- [x] 5.2 调整体温点击定位的 `scrollTo` `anchor`，避免目标行被 pinned 月份头遮挡
- [x] 5.3 验证 `LazyVStack` 懒加载下 `scrollTo` 仍能驱动滚动并命中目标行

## 6. 验证

- [x] 6.1 「全部」档跨多月：月份头吸顶、滚动顶替正确
- [x] 6.2 点月份头选某月：图表 X 轴与列表同时收窄到该月；选「全部」恢复
- [x] 6.3 单月态下月份头仍可切月与回「全部」
- [x] 6.4 短区间未跨月时不出现月份头；日分组头与时刻显示正确
- [x] 6.5 趋势视角 inline「对应记录」卡片无 sticky/月份筛选，行为不变
- [x] 6.6 体温点击定位回归正常，不被 pinned 头遮挡
- [x] 6.7 通过 Xcode 确认无编译报错
