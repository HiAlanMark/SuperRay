import SwiftUI

/// Legacy manual core updater sheet retired intentionally:
/// All embedded protocol kernels are locked to compatibility-verified built-in versions for 100% stability.
struct XrayCoreUpdateSheet: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        AdaptiveModalSheet(
            title: tr("多内核专长矩阵与运行日志"),
            cancelTitle: tr("关闭"),
            onCancel: { dismiss() }
        ) {
            CenteredPageScroll {
                SurfaceGroup(title: "内嵌多协议核心与专长分工（内置稳定锁定）") {
                    Text(tr("所有协议内核均已锁定为经严格兼容性认证的内置稳定版本，随软件版本统一迭代，杜绝手工替换内核导致的配置不兼容故障。"))
                        .font(AppTheme.metaFont)
                        .foregroundStyle(.secondary)
                        .padding(.vertical, 12)
                }
            }
        }
    }
}
