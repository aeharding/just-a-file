import SwiftUI
import UniformTypeIdentifiers

#if canImport(UIKit)
import UIKit
#endif

// MARK: - Editorial Design System

enum JAFTheme {
    static var surfaceBackground: Color {
        #if os(iOS)
        Color(uiColor: .systemGroupedBackground)
        #else
        Color(nsColor: .windowBackgroundColor)
        #endif
    }

    static var cardBackground: Color {
        #if os(iOS)
        Color(uiColor: .secondarySystemGroupedBackground)
        #else
        Color(nsColor: .controlBackgroundColor)
        #endif
    }

    static var codeBackground: Color {
        Color(red: 0.10, green: 0.115, blue: 0.145)
    }

    static var codeText: Color {
        Color(red: 0.92, green: 0.94, blue: 0.98)
    }

    static var inkPrimary: Color {
        Color(red: 0.115, green: 0.135, blue: 0.180)
    }

    static var hairline: Color {
        Color.primary.opacity(0.08)
    }

    static var textPrimary: Color {
        #if os(iOS)
        Color(uiColor: .label)
        #else
        Color(nsColor: .labelColor)
        #endif
    }

    static var textSecondary: Color {
        #if os(iOS)
        Color(uiColor: .secondaryLabel)
        #else
        Color(nsColor: .secondaryLabelColor)
        #endif
    }
}

struct JAFPressButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.72 : 1.0)
            .scaleEffect(configuration.isPressed ? 0.985 : 1.0)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

struct JAFToastOverlay: ViewModifier {
    let message: String?

    func body(content: Content) -> some View {
        ZStack {
            content
            if let message {
                VStack {
                    Spacer()
                    Text(message)
                        .font(.subheadline.weight(.medium))
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .background(.regularMaterial, in: Capsule())
                        .shadow(color: .black.opacity(0.14), radius: 10, y: 4)
                        .padding(.bottom, 24)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
                .animation(.snappy, value: message)
                .allowsHitTesting(false)
            }
        }
    }
}

extension View {
    func jafToast(_ message: String?) -> some View {
        modifier(JAFToastOverlay(message: message))
    }
}

// MARK: - Signature Dog-Eared ".json" Document Mark

struct DocumentMarkView: View {
    var size: CGFloat = 68

    var body: some View {
        let width = size * 0.82
        let height = size
        let fold = width * 0.28
        let cornerRadius = width * 0.10

        ZStack(alignment: .bottom) {
            DogEaredDocumentShape(foldSize: fold, cornerRadius: cornerRadius)
                .fill(JAFTheme.cardBackground)
                .overlay(
                    DogEaredDocumentShape(foldSize: fold, cornerRadius: cornerRadius)
                        .stroke(Color.primary.opacity(0.14), lineWidth: 1)
                )
                .shadow(color: .black.opacity(0.09), radius: size * 0.14, y: size * 0.06)

            // Subtle code skeleton lines in upper paper area
            VStack(alignment: .leading, spacing: height * 0.06) {
                Capsule().fill(Color.secondary.opacity(0.28)).frame(width: width * 0.34, height: max(2.5, height * 0.032))
                Capsule().fill(Color.secondary.opacity(0.22)).frame(width: width * 0.56, height: max(2.5, height * 0.032))
                    .padding(.leading, width * 0.08)
                Capsule().fill(Color.secondary.opacity(0.22)).frame(width: width * 0.44, height: max(2.5, height * 0.032))
                    .padding(.leading, width * 0.08)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .padding(.top, height * 0.26)
            .padding(.horizontal, width * 0.15)

            // Dog-ear fold corner
            DogEarFlapShape(foldSize: fold)
                .fill(Color.secondary.opacity(0.22))
                .frame(width: width, height: height)

            // Crisp monospace ".json" band across the bottom
            Text(".json")
                .font(.system(size: width * 0.25, weight: .bold, design: .monospaced))
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .frame(height: height * 0.32)
                .background(JAFTheme.inkPrimary)
                .clipShape(
                    UnevenRoundedRectangle(
                        topLeadingRadius: 0,
                        bottomLeadingRadius: cornerRadius,
                        bottomTrailingRadius: cornerRadius,
                        topTrailingRadius: 0
                    )
                )
        }
        .frame(width: width, height: height)
    }
}

private struct DogEaredDocumentShape: Shape {
    let foldSize: CGFloat
    let cornerRadius: CGFloat

    func path(in rect: CGRect) -> Path {
        var p = Path()
        let r = cornerRadius
        p.move(to: CGPoint(x: rect.minX + r, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX - foldSize, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.minY + foldSize))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - r))
        p.addArc(
            tangent1End: CGPoint(x: rect.maxX, y: rect.maxY),
            tangent2End: CGPoint(x: rect.maxX - r, y: rect.maxY),
            radius: r
        )
        p.addLine(to: CGPoint(x: rect.minX + r, y: rect.maxY))
        p.addArc(
            tangent1End: CGPoint(x: rect.minX, y: rect.maxY),
            tangent2End: CGPoint(x: rect.minX, y: rect.maxY - r),
            radius: r
        )
        p.addLine(to: CGPoint(x: rect.minX, y: rect.minY + r))
        p.addArc(
            tangent1End: CGPoint(x: rect.minX, y: rect.minY),
            tangent2End: CGPoint(x: rect.minX + r, y: rect.minY),
            radius: r
        )
        p.closeSubpath()
        return p
    }
}

private struct DogEarFlapShape: Shape {
    let foldSize: CGFloat

    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.maxX - foldSize, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX - foldSize, y: rect.minY + foldSize))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.minY + foldSize))
        p.closeSubpath()
        return p
    }
}

// MARK: - File Export & Share Infrastructure

struct CredentialFileDocument: FileDocument {
    static var readableContentTypes: [UTType] {
        var types: [UTType] = [.json, .plainText]
        if let pem = UTType(filenameExtension: "pem") {
            types.append(pem)
        }
        return types
    }

    let data: Data

    init(data: Data) {
        self.data = data
    }

    init(configuration: ReadConfiguration) throws {
        self.data = configuration.file.regularFileContents ?? Data()
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

enum ExportTempFileWriter {
    static func write(data: Data, filename: String) throws -> URL {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("JustAFileExports", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let url = dir.appendingPathComponent(filename)
        try data.write(to: url, options: [.atomic])
        return url
    }
}

struct ShareURLItem: Identifiable {
    let id = UUID()
    let url: URL
}

struct ShareableCredentialFile: Transferable {
    let data: Data
    let filename: String

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(exportedContentType: .data) { item in
            let url = try ExportTempFileWriter.write(data: item.data, filename: item.filename)
            return SentTransferredFile(url)
        }
    }
}

#if os(iOS)
struct ActivityShareSheet: UIViewControllerRepresentable {
    let url: URL
    let onComplete: (Bool) -> Void

    func makeUIViewController(context: Context) -> UIActivityViewController {
        let controller = UIActivityViewController(activityItems: [url], applicationActivities: nil)
        controller.completionWithItemsHandler = { _, completed, _, _ in
            onComplete(completed)
        }
        return controller
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}
#endif
