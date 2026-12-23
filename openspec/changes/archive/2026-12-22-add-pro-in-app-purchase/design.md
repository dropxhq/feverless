## Context

图表页已有免费体温曲线、记录列表和两个历史趋势。购买状态独立于 SwiftData 和 iCloud 健康记录。

## Goals / Non-Goals

- 一次购买解锁两项历史统计，支持重装后恢复及运行中撤销。
- 为免费用户保留原有日常记录、查看和数据迁移路径。
- 此变更无需自建购买服务器或订阅续费逻辑。

## Decisions

- 使用 StoreKit 2 非消耗型商品 `top.dropx.feverless.pro`。购买页使用 StoreKit 返回的本地化价格。
- 权益仅来自 StoreKit 已验证的当前交易，不写入 UserDefaults。启动、回到前台和收到交易更新时重新检查。
- 图表只在权益有效时构建趋势内容。权益无效时保留趋势入口并解释升级后可用的功能。
- 将本地 StoreKit 商品配置用于开发。正式价格和地区可用性由 App Store Connect 管理。

## Risks / Trade-offs

- 商品不可用时暂停购买并提供重试。恢复购买和已验证权益不依赖商品详情加载。
- 用户原有记录始终可从免费体温曲线和历史列表访问。

## Verification

- 使用共享的 `feverless` scheme 运行，其 Run action 加载 `ProTesting.storekit`。配置中的价格仅供本地测试。
- 在无交易状态下确认体温曲线和历史记录可用，趋势显示升级入口。购买后确认趋势可用，重启后仍可进入。
- 在 Xcode 的 StoreKit 交易管理器中模拟批准、恢复和退款，检查对应状态。退款后确认可继续查看和导出已有记录。
- 在 App Store Connect 创建同 ID 的非消耗型商品并填写正式价格。使用 App Store 沙盒时将 Run action 的 StoreKit Configuration 设置为 None。

## Verification Results

- Xcode 27.3 的 iOS 27.2 独立模拟器通过本地 StoreKit 验证。无购买时恢复显示无可恢复交易，模拟购买解锁两个趋势，已拥有 Pro 时恢复后权益继续有效。
- Xcode 交易管理器模拟退款后，趋势重新显示升级入口。退款后的免费用户仍可添加 36.6°C 测试体温，并在首页、体温曲线和历史列表查看。
- iOS Debug、Release 和模拟器构建通过。Xcode 对此次修改的 Swift 文件报告零诊断。
