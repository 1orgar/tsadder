import SwiftUI

public enum AddTorrentStatus: Equatable {
    case idle
    case inProgress(String)
    case success(message: String, hash: String?, remainingSeconds: Int?)
    case error(message: String)
}

public struct StatusBannerView: View {
    let status: AddTorrentStatus
    var onRetry: (() -> Void)?
    var onOpenSettings: (() -> Void)?
    var onCancelAutoClose: (() -> Void)?
    var onPlayInPlayer: ((String) -> Void)?

    public init(
        status: AddTorrentStatus,
        onRetry: (() -> Void)? = nil,
        onOpenSettings: (() -> Void)? = nil,
        onCancelAutoClose: (() -> Void)? = nil,
        onPlayInPlayer: ((String) -> Void)? = nil
    ) {
        self.status = status
        self.onRetry = onRetry
        self.onOpenSettings = onOpenSettings
        self.onCancelAutoClose = onCancelAutoClose
        self.onPlayInPlayer = onPlayInPlayer
    }

    public var body: some View {
        Group {
            switch status {
            case .idle:
                EmptyView()

            case .inProgress(let text):
                HStack(spacing: 10) {
                    ProgressView()
                        .controlSize(.small)
                    Text(text)
                        .font(.system(size: 12, weight: .medium))
                    Spacer()
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .background(Color.accentColor.opacity(0.1))
                .cornerRadius(10)
                .fixedSize(horizontal: false, vertical: true)

            case .success(let message, let hash, let remainingSeconds):
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 8) {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 15))
                            .foregroundColor(.green)
                        Text(message)
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundColor(.primary)
                        Spacer()

                        if let hash = hash, let onPlay = onPlayInPlayer {
                            Button(action: { onPlay(hash) }) {
                                Label("Смотреть", systemImage: "play.fill")
                                    .font(.system(size: 11, weight: .medium))
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(.green)
                            .controlSize(.small)
                        }
                    }

                    if let seconds = remainingSeconds {
                        HStack {
                            Text("Окно закроется через \(seconds) сек...")
                                .font(.system(size: 11))
                                .foregroundColor(.secondary)
                            Spacer()
                            if let onCancelAutoClose = onCancelAutoClose {
                                Button("Оставить открытым", action: onCancelAutoClose)
                                    .font(.system(size: 11))
                                    .buttonStyle(.borderless)
                            }
                        }
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .background(Color.green.opacity(0.12))
                .overlay(
                    RoundedRectangle(cornerRadius: 10)
                        .stroke(Color.green.opacity(0.35), lineWidth: 1)
                )
                .cornerRadius(10)
                .fixedSize(horizontal: false, vertical: true)

            case .error(let message):
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 8) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundColor(.red)
                        Text("Не удалось отправить в TorrServer")
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundColor(.red)
                        Spacer()
                    }

                    Text(message)
                        .font(.system(size: 12))
                        .foregroundColor(.primary.opacity(0.85))
                        .fixedSize(horizontal: false, vertical: true)
                        .textSelection(.enabled)

                    HStack(spacing: 10) {
                        if let onRetry = onRetry {
                            Button(action: onRetry) {
                                Label("Повторить", systemImage: "arrow.clockwise")
                                    .font(.system(size: 11.5))
                            }
                            .buttonStyle(.borderedProminent)
                            .controlSize(.small)
                        }

                        if let onOpenSettings = onOpenSettings {
                            Button(action: onOpenSettings) {
                                Label("Настройки сервера", systemImage: "gearshape")
                                    .font(.system(size: 11.5))
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                        }
                    }
                    .padding(.top, 2)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .background(Color.red.opacity(0.11))
                .overlay(
                    RoundedRectangle(cornerRadius: 10)
                        .stroke(Color.red.opacity(0.35), lineWidth: 1)
                )
                .cornerRadius(10)
                .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}
