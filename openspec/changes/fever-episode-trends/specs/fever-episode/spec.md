## ADDED Requirements

### Requirement: 多段发烧病程检测
系统 SHALL 提供 `FeverEpisodeDetector.allEpisodes(for:)`，接受 `[DataRecord]` 并返回按时间正序排列的 `[FeverEpisode]`。检测 SHALL 展开所有 `DataRecord.temperatures` 子读数，通过 `TemperatureReading.isFever` 筛出高温读数，按父 `DataRecord.timestamp` 排序；相邻高温读数时间间隔超过 24 小时处切分为不同病程。最后一段若距今未超过 24 小时则标记为进行中（`isOngoing=true`）。

#### Scenario: 切分为多段病程
- **WHEN** 记录中存在两组高温读数，组间间隔超过 24 小时
- **THEN** `allEpisodes` 返回两个 `FeverEpisode`

#### Scenario: 同一病程内的跨夜起伏
- **WHEN** 高温读数之间的最大间隔不超过 24 小时（如夜间退、白天复烧）
- **THEN** 这些读数归入同一个 `FeverEpisode`

#### Scenario: 无发烧记录
- **WHEN** 所有读数均不发烧
- **THEN** `allEpisodes` 返回空数组

### Requirement: 发烧病程结束时间
`FeverEpisode` SHALL 提供 `endDate: Date?`，值为该病程内最后一条高温读数的 `DataRecord.timestamp`；进行中的病程 `endDate` 为 `nil`。

#### Scenario: 已结束病程的结束时间
- **WHEN** 某发烧病程最后一条高温读数的时间为 14:00 且距今超过 24 小时
- **THEN** 该 `FeverEpisode.endDate` 为 14:00

#### Scenario: 进行中病程
- **WHEN** 某发烧病程为最近一段且距今未超过 24 小时
- **THEN** 该 `FeverEpisode.endDate` 为 `nil`，`isOngoing` 为 `true`

## MODIFIED Requirements

### Requirement: 发烧周期自动检测
系统 SHALL 根据数据记录自动判断发烧周期：`FeverEpisodeDetector.currentEpisode(for:)` SHALL 接受 `[DataRecord]` 作为输入，遍历所有 `DataRecord.temperatures` 子读数，通过 `TemperatureReading.isFever` 判断是否发烧。

当存在 isFever=true 的读数时，发烧周期开始；当后续所有读数均不发烧且已连续 24 小时无高温时，发烧周期自动结束。当前周期的起点 SHALL 通过相邻高温读数间隔超过 **24 小时**（与结束判定统一的断点）回溯切分确定，等价于 `allEpisodes(for:).last` 中标记为进行中的病程。

#### Scenario: 发烧开始
- **WHEN** 新录入 DataRecord，其 temperatures 包含 TemperatureReading(positionRaw:"腋下", value:38.0)
- **THEN** 系统标记发烧周期开始时间为该 DataRecord.timestamp

#### Scenario: 发烧进行中
- **WHEN** 存在进行中的发烧周期
- **THEN** 首页展示"发烧中"状态和持续时长

#### Scenario: 发烧自动结束
- **WHEN** 上一条含高温读数的 DataRecord 距今超过 24 小时，且此后无新的高温 DataRecord
- **THEN** 发烧周期标记为已结束

#### Scenario: 跨夜复烧归为同一周期
- **WHEN** 夜间体温退至正常、次日白天再次出现高温，且两次高温间隔不超过 24 小时
- **THEN** 系统将其判定为同一个进行中的发烧周期（不再因 12 小时间隔切分为两次）
