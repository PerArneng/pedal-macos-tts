import Foundation
import PedalMacOSTTSInterfaces
import SwiftUI

/// Non-scrolling live visualization of recent TTS messages, newest on top and fading out downward.
struct LiveView: View {
    static let windowID = "live-view"

    let engine: any Engine

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [Color(red: 0.09, green: 0.10, blue: 0.16), Color(red: 0.05, green: 0.06, blue: 0.10)],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()

            VStack(alignment: .leading, spacing: 16) {
                header

                if engine.speechLog.isEmpty {
                    Spacer()
                    Text("Waiting for speech…")
                        .font(.title3)
                        .foregroundStyle(.white.opacity(0.35))
                        .frame(maxWidth: .infinity, alignment: .center)
                    Spacer()
                } else {
                    VStack(alignment: .leading, spacing: 14) {
                        ForEach(Array(engine.speechLog.enumerated()), id: \.element.id) { index, entry in
                            entryRow(entry, opacity: rowOpacity(for: index))
                                .transition(.opacity.combined(with: .move(edge: .top)))
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .clipped()
                    .mask(
                        LinearGradient(
                            stops: [
                                .init(color: .white, location: 0.0),
                                .init(color: .white, location: 0.72),
                                .init(color: .clear, location: 1.0),
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .animation(.easeOut(duration: 0.25), value: engine.speechLog.first?.id)
                }
            }
            .padding(24)
        }
        .frame(minWidth: 520, minHeight: 360)
    }

    private var header: some View {
        HStack(spacing: 8) {
            Circle()
                .fill(statusColor)
                .frame(width: 8, height: 8)
            Text(engine.status.title)
                .font(.caption.weight(.medium))
                .foregroundStyle(.white.opacity(0.55))
            Spacer()
        }
    }

    private func entryRow(_ entry: SpeechLogEntry, opacity: Double) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(Self.timestampFormatter.string(from: entry.timestamp))
                .font(.system(.caption, design: .monospaced))
                .foregroundStyle(Color(red: 0.91, green: 0.35, blue: 0.27))
                .fixedSize()
            Text(entry.text)
                .font(.system(.body, design: .rounded))
                .foregroundStyle(.white)
                .lineLimit(3)
                .fixedSize(horizontal: false, vertical: true)
        }
        .opacity(opacity)
    }

    private func rowOpacity(for index: Int) -> Double {
        max(0.08, pow(0.76, Double(index)))
    }

    private var statusColor: Color {
        switch engine.status {
        case .listening: .green
        case .loading: .orange
        case .disabled: .gray
        case .error: .red
        }
    }

    private static let timestampFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
        return formatter
    }()
}
