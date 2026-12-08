import SwiftUI

enum ForgeStyle {
    static let background = Color(red: 0.035, green: 0.055, blue: 0.08)
    static let surface = Color(red: 0.075, green: 0.10, blue: 0.13)
    static let mint = Color(red: 0.43, green: 0.95, blue: 0.76)
    static let secondary = Color(red: 0.57, green: 0.64, blue: 0.69)
    static func color(_ kind: ConversionKind) -> Color {
        switch kind { case .video: return mint; case .extractAudio: return Color(red: 0.62, green: 0.65, blue: 1); case .audio: return Color(red: 1, green: 0.76, blue: 0.48); case .image: return Color(red: 0.5, green: 0.79, blue: 1) }
    }
}

struct Surface<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View { content.padding(20).frame(maxWidth: .infinity, alignment: .leading).background(ForgeStyle.surface, in: RoundedRectangle(cornerRadius: 24)) }
}
struct PrimaryButton: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.headline).foregroundStyle(ForgeStyle.background).frame(maxWidth: .infinity).padding(.vertical, 17)
            .background(ForgeStyle.mint.opacity(configuration.isPressed ? 0.7 : 1), in: RoundedRectangle(cornerRadius: 18))
    }
}
struct FileLine: View {
    let file: LibraryFile
    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: file.symbol).font(.title3).foregroundStyle(ForgeStyle.mint).frame(width: 48, height: 48).background(ForgeStyle.mint.opacity(0.1), in: RoundedRectangle(cornerRadius: 14))
            VStack(alignment: .leading, spacing: 5) {
                Text(file.name).font(.subheadline.weight(.medium)).lineLimit(1)
                Text("\(file.typeLabel)  ·  \(ByteCountFormatter.string(fromByteCount: file.size, countStyle: .file))").font(.caption).foregroundStyle(ForgeStyle.secondary)
            }
        }.padding(.vertical, 4)
    }
}
