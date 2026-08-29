import SwiftUI

public enum AddTorrentStatus: Equatable {
    case idle
    case inProgress(String)
    case success(message: String, remainingSeconds: Int?)
    case error(message: String)
}

public struct StatusBannerView: View {
    let status: AddTorrentStatus
    var onRetry: (() -> Void)?
    var onOpenSettings: (() -> Void)?
    var onCancelAutoClose: (() -> Void)?

    public init(
        status: AddTorrentStatus,
        onRetry: (() -> Void)? = nil,
        onOpenSettings: (() -> Void)? = nil,
        onCancelAutoClose: (() -> Void)? = nil
    ) {
        self.status = status
        self.onRetry = onRetry
        self.onOpenSettings = onOpenSettings
        self.onCancelAutoClose = onCancelAutoClose
    }

    public var body: some View {
        Group {
            switch status {
            case .idle:
                EmptyView()

            case .inProgress(let text):
                HStack(spacing: 12) {
                    ProgressView()
                        .scaleEffect(0.8)
                        .frame(width: 16, height: 16)
                    Text(text)
                        .font(.system(size: 13, weight: .medium))
                    Spacer()
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(Color.accentColor.opacity(0.1))
                .cornerRadius(10)

            case .success(let message, let remainingSeconds):
                VStack(spacing: 6) {
                    HStack(spacing: 10) {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 16))
                            .foregroundColor(.green)
                        Text(message)
                            .font(.system(size: 13, weight: .medium))
                            .foregroundColor(.primary)
                        Spacer()
                    }

                    if let seconds = remainingSeconds {
                        HStack {
                            Text("Окно закроется через \(seconds) сек...")
                                .font(.system(size: 11))
                                .foregroundColor(.secondary)
                            Spacer()
                            if let onCancelAutoClose = onCancelAutoClose {
                                Button("Отменить", action: onCancelAutoClose)
                                    .font(.system(size: 11))
                                    .buttonStyle(.borderless)
                            }
                        }
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(Color.green.opacity(0.12))
                .overlay(
                    RoundedRectangle(cornerRadius: 10)
                        .stroke(Color.green.opacity(0.3), lineWidth: 1)
                )
                .cornerRadius(10)

            case .error(let message):
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 8) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundColor(.red)
                        Text("Ошибка отправки в TorrServer")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(.red)
                        Spacer()
                    }

                    Text(message)
                        .font(.system(size: 12))
                        .foregroundColor(.secondary)
                        .fixedSize(horizontal: false, vertical: true)

                    HStack(spacing: 10) {
                        if let onRetry = onRetry {
                            Button(action: onRetry) {
                                Label("Повторить", systemImage: "arrow.clockwise")
                                    .font(.system(size: 12))
                            }
                            .buttonStyle(.borderedProminent)
                            .controlSize(.small)
                        }

                        if let onOpenSettings = onOpenSettings {
                            Button(action: onOpenSettings) {
                                Label("Настройки", systemImage: "gearshape")
                                    .font(.system(size: 12))
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                        }
                    }
                    .padding(.top, 2)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(Color.red.opacity(0.1))
                .overlay(
                    RoundedRectangle(cornerRadius: 10)
                        .stroke(Color.red.opacity(0.3), lineWidth: 1)
                )
                .cornerRadius(10)
            }
        }
    }
}
