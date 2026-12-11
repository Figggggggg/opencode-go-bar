import SwiftUI
import AppKit
import OpenCodeGoCore

struct PopoverView: View {
    @ObservedObject var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            header

            if let snapshot = model.snapshot {
                planLine(snapshot)

                VStack(spacing: 14) {
                    ForEach(snapshot.sortedWindows) { quota in
                        QuotaRowView(quota: quota)
                    }
                }
                .padding(.top, 2)
            } else if model.isLoading {
                loadingView
            } else {
                emptyView
            }

            if let error = model.errorMessage {
                errorView(error)
            }

            Divider()
            footer
        }
        .padding(16)
        .frame(width: 340)
    }

    private var header: some View {
        HStack(spacing: 8) {
            Image(systemName: "chart.pie.fill")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(.tint)

            Text("OpenCode Go")
                .font(.system(size: 14, weight: .semibold))

            if model.snapshot?.plan != nil {
                Text("订阅")
                    .font(.system(size: 9, weight: .semibold))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(Color.accentColor.opacity(0.13)))
                    .foregroundStyle(Color.accentColor)
            }

            Spacer()

            Button {
                model.openSettings()
            } label: {
                Image(systemName: "gearshape")
                    .font(.system(size: 12, weight: .medium))
            }
            .buttonStyle(.plain)
            .help("设置")
        }
    }

    private func planLine(_ snapshot: GoSnapshot) -> some View {
        Group {
            if let plan = snapshot.plan, let term = plan.termEndsAt {
                HStack(spacing: 4) {
                    Image(systemName: "calendar")
                        .font(.system(size: 9))
                    Text(planText(plan: plan, term: term))
                        .font(.system(size: 11))
                }
                .foregroundStyle(.secondary)
            } else if snapshot.source == .apiKey {
                Text("数据来源：Go API Key")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func planText(plan: PlanInfo, term: Date) -> String {
        if plan.cancelAtPeriodEnd == true {
            return "将于 \(QuotaFormat.dayOnly(term)) 到期"
        }
        var text = "下次续费 \(QuotaFormat.dayOnly(term))"
        if let amount = plan.renewalUSD {
            text += " · \(QuotaFormat.usd(amount))"
        }
        return text
    }

    private var loadingView: some View {
        HStack(spacing: 8) {
            ProgressView()
                .controlSize(.small)
            Text("正在获取订阅用量…")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, minHeight: 110)
    }

    private var emptyView: some View {
        VStack(spacing: 8) {
            Image(systemName: "exclamationmark.circle")
                .font(.system(size: 24))
                .foregroundStyle(.secondary)
            Text("没有读到 OpenCode Go 数据")
                .font(.system(size: 12, weight: .medium))
            Text("请确认 opencode 已登录并订阅 Go")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
            Button("重试") {
                model.refresh()
            }
            .controlSize(.small)
        }
        .frame(maxWidth: .infinity, minHeight: 130)
    }

    private func errorView(_ message: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Label("更新失败", systemImage: "exclamationmark.triangle.fill")
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(.red)
            Text(message)
                .font(.system(size: 10))
                .foregroundStyle(.secondary)
                .lineLimit(3)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color.red.opacity(0.08))
        )
    }

    private var footer: some View {
        HStack(spacing: 8) {
            if model.isLoading {
                ProgressView()
                    .controlSize(.mini)
                Text("正在更新…")
            } else if model.errorMessage != nil, model.snapshot != nil {
                Text("更新失败")
            } else if let snapshot = model.snapshot {
                Text("更新于 \(QuotaFormat.updatedAgo(snapshot.fetchedAt))")
            } else {
                Text("尚未获取数据")
            }

            if model.snapshot?.source == .cache {
                Text("缓存")
                    .font(.system(size: 9, weight: .medium))
                    .padding(.horizontal, 5)
                    .padding(.vertical, 1)
                    .background(Capsule().fill(Color.orange.opacity(0.14)))
                    .foregroundStyle(.orange)
            }

            Spacer()

            Button {
                model.refresh()
            } label: {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 11, weight: .medium))
            }
            .buttonStyle(.plain)
            .disabled(model.isLoading)
            .help("立即刷新")

            Button {
                NSApplication.shared.terminate(nil)
            } label: {
                Image(systemName: "power")
                    .font(.system(size: 11, weight: .medium))
            }
            .buttonStyle(.plain)
            .help("退出 OpenCode Go Bar")
        }
        .font(.system(size: 10.5))
        .foregroundStyle(.secondary)
    }
}

private struct QuotaRowView: View {
    let quota: WindowQuota

    private var color: Color {
        if quota.percentRemaining < 20 { return .red }
        if quota.percentRemaining < 50 { return .orange }
        return .green
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .firstTextBaseline) {
                Text(quota.window.displayName)
                    .font(.system(size: 12, weight: .medium))
                Spacer()
                Text("剩余 \(QuotaFormat.percent(quota.percentRemaining))")
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(color)
            }

            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color.primary.opacity(0.08))
                    if quota.percentRemaining > 0 {
                        Capsule()
                            .fill(color)
                            .frame(width: geometry.size.width * CGFloat(quota.percentRemaining / 100))
                    }
                }
            }
            .frame(height: 6)

            Text(detail)
                .font(.system(size: 10.5))
                .monospacedDigit()
                .foregroundStyle(.secondary)
        }
    }

    private var detail: String {
        let reset = QuotaFormat.countdown(to: quota.resetsAt)
        if let used = quota.usedUSD, let limit = quota.limitUSD {
            return "\(QuotaFormat.usd(used)) / \(QuotaFormat.usd(limit)) · \(reset)"
        }
        return reset
    }
}
