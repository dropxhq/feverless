//
//  AppIconSwitcher.swift
//  feverless
//

import UIKit

/// 根据发烧状态切换桌面图标。系统只允许 App 在前台时切换，且每次切换会弹出系统提示。
@MainActor
enum AppIconSwitcher {
    static let sickIconName = "AppIconSick"

    static func update(isFeverOngoing: Bool) {
        let app = UIApplication.shared
        guard app.supportsAlternateIcons else { return }
        let target: String? = isFeverOngoing ? sickIconName : nil
        guard app.alternateIconName != target else { return }
        app.setAlternateIconName(target) { _ in }
    }
}
