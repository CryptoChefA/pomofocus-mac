import SwiftUI

/// Focus quality in one big word, over the five-step scale you rate blocks with.
struct FocusQualityScale: View {
    let quality: FocusQuality
    @ScaledMetric private var wordSize: CGFloat = 40

    private var step: Int { (FocusQuality.words.firstIndex(of: quality.word) ?? 0) }

    private var detail: String {
        let good = quality.goodSeconds < 60 ? "None" : quality.goodSeconds.focusDurationString
        return "\(good) of \(quality.ratedSeconds.focusDurationString) was Focused or Flow, from \(quality.ratedCount) rated blocks"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 1) {
                Text(quality.days.map { "Focus quality, last \($0) days" } ?? "Focus quality")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(NonnaTheme.secondaryInk)
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    Text(quality.word)
                        .font(.system(size: wordSize, weight: .bold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                    if let trend = quality.trend {
                        Text(trend)
                            .font(.system(size: 12))
                            .foregroundStyle(NonnaTheme.secondaryInk)
                    }
                }
            }
            scale
            Text(detail)
                .font(.system(size: 12).monospacedDigit())
                .foregroundStyle(NonnaTheme.secondaryInk)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Focus quality")
        .accessibilityValue("\(quality.word), \(String(format: "%.1f", quality.average)) out of 5. \(detail). \(quality.trend ?? "")")
    }

    private var scale: some View {
        VStack(spacing: 7) {
            HStack(spacing: 4) {
                ForEach(0..<5, id: \.self) { index in
                    Capsule()
                        .fill(NonnaTheme.terracotta.opacity(0.18 + 0.2 * Double(index)))
                        .frame(height: 10)
                }
            }
            .overlay {
                // Each word covers one fifth, so the marker always sits over the word above.
                GeometryReader { proxy in
                    Circle()
                        .fill(NonnaTheme.ink)
                        .overlay { Circle().strokeBorder(NonnaTheme.raisedPaper, lineWidth: 3) }
                        .frame(width: 20, height: 20)
                        .position(x: min(proxy.size.width - 10, max(10, proxy.size.width * (quality.average - 0.5) / 5)), y: proxy.size.height / 2)
                }
            }
            .padding(.vertical, 5)
            HStack(spacing: 4) {
                ForEach(0..<5, id: \.self) { index in
                    Text(FocusQuality.words[index])
                        .font(.system(size: 11, weight: index == step ? .semibold : .regular))
                        .foregroundStyle(index == step ? NonnaTheme.ink : NonnaTheme.secondaryInk)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .frame(maxWidth: .infinity)
                }
            }
        }
        .help("\(String(format: "%.1f", quality.average)) out of 5")
    }
}
