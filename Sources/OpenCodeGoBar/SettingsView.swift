import SwiftUI
import AppKit
import OpenCodeGoCore

struct SettingsView: View {
    @ObservedObject var model: AppModel
    @ObservedObject var settings: AppSettings

    @State private var launchAtLogin: Bool
    @State private var launchNote: String?

    init(model: AppModel, settings: AppSettings) {
        _model = ObservedObject(wrappedValue: model)
        _settings = ObservedObject(wrappedValue: settings)
        _launchAtLogin = State(initialValue: LaunchAtLogin.isEnabled)
    }

    var body: some View {
        Form {
            Section("菜单栏") {
                Picker("显示", selection: $settings.metric) {
                    ForEach(MenuBarMetric.allCases, id: \.self) { metric in
                        Text(metric.displayName).tag(metric)
                    }
                }
                Text("默认显示 5 小时窗口的剩余百分比。")
                    .font(.system(size: 10.5))
                    .foregroundStyle(.secondary)
            }

            Section("更新") {
                Picker("刷新间隔", selection: $settings.refreshIntervalSeconds) {
                    ForEach(AppSettings.refreshOptions) { option in
                        Text(option.label).tag(option.seconds)
                    }
                }
                Text("打开弹窗时会额外检查一次；系统唤醒后也会刷新。")
                    .font(.system(size: 10.5))
                    .foregroundStyle(.secondary)
            }

            Section("启动") {
                Toggle("登录时自动启动", isOn: $launchAtLogin)
                    .onChange(of: launchAtLogin) { value in
                        updateLaunchAtLogin(value)
                    }
                if LaunchAtLogin.needsApproval {
                    Text("需要在「系统设置 › 通用 › 登录项」中允许 OpenCode Go Bar。")
                        .font(.system(size: 10.5))
                        .foregroundStyle(.orange)
                }
                if let launchNote {
                    Text(launchNote)
                        .font(.system(size: 10.5))
                        .foregroundStyle(.red)
                }
            }

            Section("数据源") {
                LabeledContent("凭据", value: model.credentialSummary)
                LabeledContent("本次来源", value: model.snapshot?.source.displayName ?? "—")
                if let snapshot = model.snapshot {
                    LabeledContent("最近成功", value: QuotaFormat.updatedAgo(snapshot.fetchedAt))
                }
                if let error = model.errorMessage {
                    Text(error)
                        .font(.system(size: 10.5))
                        .foregroundStyle(.red)
                        .textSelection(.enabled)
                }
                if !model.credentialNotes.isEmpty {
                    Text(model.credentialNotes.joined(separator: "\n"))
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                }

                HStack {
                    Button("立即刷新") {
                        model.refresh()
                    }
                    .disabled(model.isLoading)

                    Spacer()

                    Button("打开日志") {
                        NSWorkspace.shared.selectFile(
                            AppLog.logURL.path,
                            inFileViewerRootedAtPath: AppLog.logURL.deletingLastPathComponent().path
                        )
                    }
                }
            }

            Section {
                Text("只读取本机 opencode 凭据，数据仅发送到 opencode.ai，不记录 Key，也不上传任何分析数据。\n版本 0.1.0（M1）")
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .frame(width: 460, height: 470)
    }

    private func updateLaunchAtLogin(_ enabled: Bool) {
        do {
            try LaunchAtLogin.setEnabled(enabled)
            launchNote = nil
        } catch {
            launchNote = "设置失败：\(error.localizedDescription)"
            launchAtLogin = LaunchAtLogin.isEnabled
        }
    }
}
