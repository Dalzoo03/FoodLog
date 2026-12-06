import Foundation
import SwiftData
import SwiftUI
import ImageIO
import UniformTypeIdentifiers

@Model final class VisitPhoto {
    @Attribute(.unique) var id: UUID
    var visitID: UUID
    var position: Int
    @Attribute(.externalStorage) var data: Data
    init(draft: VisitPhotoDraft, visitID: UUID, position: Int) {
        self.id = draft.id; self.visitID = visitID; self.position = position; self.data = draft.data
    }
}

struct VisitPhotoDraft: Identifiable, Sendable {
    let id: UUID
    let data: Data
}

enum VisitPhotoImport {
    static let limit = 4
    static func compress(_ data: Data) throws -> Data {
        guard data.count <= 30_000_000,
              let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: 1600
              ] as CFDictionary) else { throw DiaryError.invalid("이 사진을 불러오지 못했어요. 다른 사진을 선택해 주세요.") }
        let output = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(output, UTType.jpeg.identifier as CFString, 1, nil) else {
            throw DiaryError.invalid("사진을 준비하지 못했어요.")
        }
        // Re-encoding the pixels omits location and camera metadata.
        CGImageDestinationAddImage(destination, image, [kCGImageDestinationLossyCompressionQuality: 0.78] as CFDictionary)
        guard CGImageDestinationFinalize(destination), output.length <= 2_000_000 else {
            throw DiaryError.invalid("사진 용량이 너무 커요. 다른 사진을 선택해 주세요.")
        }
        return output as Data
    }
    static func validate(_ photos: [VisitPhotoDraft]) throws {
        guard photos.count <= limit, Set(photos.map(\.id)).count == photos.count else {
            throw DiaryError.invalid("사진은 최대 4장까지 첨부할 수 있어요.")
        }
        for photo in photos {
            guard !photo.data.isEmpty, photo.data.count <= 2_000_000,
                  let source = CGImageSourceCreateWithData(photo.data as CFData, nil),
                  let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
                  let width = properties[kCGImagePropertyPixelWidth] as? Int,
                  let height = properties[kCGImagePropertyPixelHeight] as? Int,
                  (1...1600).contains(width), (1...1600).contains(height) else {
                throw DiaryError.invalid("사진을 확인하지 못했어요. 다시 선택해 주세요.")
            }
        }
    }
}

struct VisitPhotoSummary {
    let image: UIImage
    let count: Int
}

struct VisitPhotoThumbnail: View {
    let summary: VisitPhotoSummary
    var size: CGFloat = 60
    var cornerRadius: CGFloat = 14
    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            Image(uiImage: summary.image)
                .resizable()
                .scaledToFill()
                .frame(width: size, height: size)
                .clipped()
                .clipShape(RoundedRectangle(cornerRadius: cornerRadius))
            if summary.count > 1 {
                Text("+\(summary.count - 1)")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(.black.opacity(0.68), in: Capsule())
                    .padding(4)
            }
        }
        .accessibilityHidden(true)
    }
}

struct VisitPhotoStrip: View {
    @ViewBuilder private func thumbnail(_ photo: VisitPhotoDraft, size: CGFloat) -> some View {
        if let image = UIImage(data: photo.data) {
            Image(uiImage: image).resizable().scaledToFill()
                .frame(width: size, height: size).clipped()
                .clipShape(RoundedRectangle(cornerRadius: 16))
        }
    }
    let photos: [VisitPhotoDraft]
    var onRemove: ((UUID) -> Void)?
    var onCrop: ((UUID, Data) -> Void)? = nil
    var trailing: AnyView? = nil
    @State private var selectedID: UUID?
    @State private var croppingID: UUID?
    private var selectedIndex: Int {
        photos.firstIndex(where: { $0.id == selectedID }) ?? 0
    }
    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 12) {
                ForEach(Array(photos.enumerated()), id: \.element.id) { index, photo in
                    if let onRemove {
                        // Editor: tap crops; delete moves to a small × in the corner.
                        Button { croppingID = photo.id } label: {
                            thumbnail(photo, size: 96)
                                .overlay(alignment: .bottomLeading) {
                                    Image(systemName: "crop")
                                        .font(.caption2.weight(.bold)).foregroundStyle(.white)
                                        .frame(width: 24, height: 24)
                                        .background(.black.opacity(0.55), in: Circle())
                                        .padding(6)
                                }
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("사진 \(index + 1) 자르기")
                        .overlay(alignment: .topTrailing) {
                            Button { onRemove(photo.id) } label: {
                                Image(systemName: "xmark")
                                    .font(.caption.weight(.bold)).foregroundStyle(.white)
                                    .frame(width: 26, height: 26)
                                    .background(.black.opacity(0.55), in: Circle())
                                    .padding(4)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("사진 \(index + 1) 삭제")
                        }
                    } else {
                        Button { selectedID = photo.id } label: { thumbnail(photo, size: 108) }
                            .buttonStyle(.plain).accessibilityLabel("첨부 사진 \(index + 1) 보기")
                    }
                }
                if let trailing { trailing }
            }.padding(.vertical, 4)
        }
        .fullScreenCover(isPresented: Binding(get: { croppingID != nil }, set: { if !$0 { croppingID = nil } })) {
            if let id = croppingID, let photo = photos.first(where: { $0.id == id }), let image = UIImage(data: photo.data) {
                PhotoCropSheet(image: image) { data in onCrop?(id, data); croppingID = nil } onCancel: { croppingID = nil }
            }
        }
        .sheet(isPresented: Binding(get: { selectedID != nil }, set: { if !$0 { selectedID = nil } })) {
            NavigationStack {
                VStack(spacing: 12) {
                    TabView(selection: Binding(get: { selectedID ?? photos.first?.id ?? UUID() }, set: { selectedID = $0 })) {
                        ForEach(Array(photos.enumerated()), id: \.element.id) { index, photo in
                            Group {
                                if let image = UIImage(data: photo.data) {
                                    Image(uiImage: image)
                                        .resizable()
                                        .scaledToFit()
                                        .padding(.horizontal, 12)
                                        .accessibilityLabel("선택한 첨부 사진 \(index + 1)")
                                }
                            }
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .tag(photo.id)
                        }
                    }
                    .tabViewStyle(.page(indexDisplayMode: photos.count > 1 ? .automatic : .never))
                    if photos.count > 1 {
                        Text("\(selectedIndex + 1) / \(photos.count)")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(.secondary)
                            .padding(.bottom, 12)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(FoodLogStyle.page)
                .navigationTitle("첨부 사진").navigationBarTitleDisplayMode(.inline)
                .toolbar { Button("닫기") { selectedID = nil } }
            }
        }
    }
}


/// Pure crop geometry in image pixels. The base rect is the largest `aspect` (w/h) rect
/// centred in the image; zoom (1...4) shrinks it and `offset` moves its centre, clamped inside the image.
enum PhotoCrop {
    static let zoomRange: ClosedRange<CGFloat> = 1...4
    static func rect(imageSize: CGSize, aspect: CGFloat, zoom: CGFloat, offset: CGSize) -> CGRect {
        let z = min(max(zoom, zoomRange.lowerBound), zoomRange.upperBound)
        var width = imageSize.width, height = width / aspect
        if height > imageSize.height { height = imageSize.height; width = height * aspect }
        width /= z; height /= z
        let maxX = (imageSize.width - width) / 2, maxY = (imageSize.height - height) / 2
        let dx = min(max(offset.width, -maxX), maxX), dy = min(max(offset.height, -maxY), maxY)
        return CGRect(x: maxX + dx, y: maxY + dy, width: width, height: height).integral
            .intersection(CGRect(origin: .zero, size: imageSize))
    }
    /// Offset clamped to what `rect` would accept, so the on-screen image never drifts past the frame.
    static func clampedOffset(imageSize: CGSize, aspect: CGFloat, zoom: CGFloat, offset: CGSize) -> CGSize {
        let r = rect(imageSize: imageSize, aspect: aspect, zoom: zoom, offset: offset)
        return CGSize(width: r.midX - imageSize.width / 2, height: r.midY - imageSize.height / 2)
    }
    /// Crops and re-encodes through the existing import pipeline (resize, no metadata).
    static func crop(_ image: UIImage, aspect: CGFloat, zoom: CGFloat, offset: CGSize) throws -> Data {
        let renderer = UIGraphicsImageRenderer(size: image.size, format: { let f = UIGraphicsImageRendererFormat(); f.scale = 1; return f }())
        let upright = renderer.image { _ in image.draw(at: .zero) } // bakes in orientation
        guard let cg = upright.cgImage else { throw DiaryError.invalid("사진을 자르지 못했어요.") }
        let size = CGSize(width: cg.width, height: cg.height)
        guard let cropped = cg.cropping(to: rect(imageSize: size, aspect: aspect, zoom: zoom, offset: offset)),
              let jpeg = UIImage(cgImage: cropped).jpegData(compressionQuality: 0.92) else {
            throw DiaryError.invalid("사진을 자르지 못했어요.")
        }
        return try VisitPhotoImport.compress(jpeg)
    }
}

struct PhotoCropSheet: View {
    let image: UIImage
    let onApply: (Data) -> Void
    let onCancel: () -> Void
    @State private var aspect: CGFloat = 16.0 / 10.0
    @State private var zoom: CGFloat = 1
    @State private var baseZoom: CGFloat = 1
    @State private var offset: CGSize = .zero   // image pixels
    @State private var baseOffset: CGSize = .zero
    @State private var error: String?
    private var pixelSize: CGSize { CGSize(width: image.size.width * image.scale, height: image.size.height * image.scale) }

    var body: some View {
        VStack(spacing: 18) {
            Picker("비율", selection: $aspect) {
                Text("16:10").tag(CGFloat(16.0 / 10.0))
                Text("1:1").tag(CGFloat(1))
            }
            .pickerStyle(.segmented).padding(.horizontal, 24)
            .onChange(of: aspect) { _, _ in reset() }
            GeometryReader { geo in
                // Fit both axes so the visible frame always matches the chosen aspect (landscape too).
                let frameW = max(1, min(geo.size.width - 32, geo.size.height * aspect))
                let frame = CGSize(width: frameW, height: frameW / aspect)
                let crop = PhotoCrop.rect(imageSize: pixelSize, aspect: aspect, zoom: zoom, offset: offset)
                let scale = frame.width / crop.width   // view points per image pixel
                Image(uiImage: image).resizable()
                    .frame(width: pixelSize.width * scale, height: pixelSize.height * scale)
                    .offset(x: (pixelSize.width / 2 - crop.midX) * scale, y: (pixelSize.height / 2 - crop.midY) * scale)
                    .frame(width: frame.width, height: frame.height)
                    .clipped()
                    .overlay {
                        ZStack {
                            Rectangle().strokeBorder(.white, lineWidth: 2)
                            // Rule-of-thirds guides.
                            Path { p in
                                for i in 1...2 {
                                    let x = frame.width * CGFloat(i) / 3, y = frame.height * CGFloat(i) / 3
                                    p.move(to: CGPoint(x: x, y: 0)); p.addLine(to: CGPoint(x: x, y: frame.height))
                                    p.move(to: CGPoint(x: 0, y: y)); p.addLine(to: CGPoint(x: frame.width, y: y))
                                }
                            }.stroke(.white.opacity(0.45), lineWidth: 0.5)
                        }
                    }
                    .contentShape(Rectangle())
                    .gesture(SimultaneousGesture(
                        MagnificationGesture()
                            .onChanged { zoom = min(max(baseZoom * $0, PhotoCrop.zoomRange.lowerBound), PhotoCrop.zoomRange.upperBound) }
                            .onEnded { _ in baseZoom = zoom; settle() },
                        DragGesture()
                            .onChanged { value in
                                // Dragging the photo right reveals more of its left side.
                                offset = CGSize(width: baseOffset.width - value.translation.width / scale,
                                                height: baseOffset.height - value.translation.height / scale)
                            }
                            .onEnded { _ in settle() }
                    ))
                    .position(x: geo.size.width / 2, y: geo.size.height / 2)
                    .accessibilityLabel("자를 영역. 두 손가락으로 확대하고 끌어서 구도를 맞춰요.")
            }
            if let error { Text(error).font(.footnote).foregroundStyle(.red) }
            HStack(spacing: 12) {
                Button("취소", action: onCancel).buttonStyle(CropButtonStyle(filled: false))
                Button("초기화", action: reset).buttonStyle(CropButtonStyle(filled: false))
                Button("적용") {
                    do { onApply(try PhotoCrop.crop(image, aspect: aspect, zoom: zoom, offset: offset)) }
                    catch { self.error = error.localizedDescription }
                }.buttonStyle(CropButtonStyle(filled: true))
            }
            .padding(.horizontal, 24).padding(.bottom, 12)
        }
        .padding(.top, 24)
        .background(Color.black.ignoresSafeArea())
        .environment(\.colorScheme, .dark) // local only: preferredColorScheme would leak to the editor
    }
    private func settle() {
        offset = PhotoCrop.clampedOffset(imageSize: pixelSize, aspect: aspect, zoom: zoom, offset: offset)
        baseOffset = offset
    }
    private func reset() { zoom = 1; baseZoom = 1; offset = .zero; baseOffset = .zero }
}

private struct CropButtonStyle: ButtonStyle {
    let filled: Bool
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(filled ? FoodLogStyle.dock : .white)
            .frame(maxWidth: .infinity, minHeight: 48)
            .background(filled ? Color(red: 0.894, green: 0.929, blue: 0.878) : Color.white.opacity(0.14), in: Capsule())
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}
