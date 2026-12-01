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

struct VisitPhotoStrip: View {
    let photos: [VisitPhotoDraft]
    var onRemove: ((UUID) -> Void)?
    @State private var selected: VisitPhotoDraft?
    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 12) {
                ForEach(Array(photos.enumerated()), id: \.element.id) { index, photo in
                    VStack(spacing: 6) {
                        Button { selected = photo } label: {
                            if let image = UIImage(data: photo.data) {
                                Image(uiImage: image).resizable().scaledToFill()
                                    .frame(width: 108, height: 108).clipped()
                                    .clipShape(RoundedRectangle(cornerRadius: 16))
                            }
                        }.buttonStyle(.plain).accessibilityLabel("첨부 사진 \(index + 1) 보기")
                        if let onRemove {
                            Button("사진 \(index + 1) 삭제", role: .destructive) { onRemove(photo.id) }
                                .font(.caption).frame(minHeight: 44).buttonStyle(.borderless)
                        }
                    }
                }
            }.padding(.vertical, 4)
        }
        .sheet(item: $selected) { photo in
            NavigationStack {
                Group {
                    if let image = UIImage(data: photo.data) {
                        Image(uiImage: image).resizable().scaledToFit().accessibilityLabel("선택한 첨부 사진")
                    }
                }.frame(maxWidth: .infinity, maxHeight: .infinity).background(FoodLogStyle.page)
                    .navigationTitle("첨부 사진").navigationBarTitleDisplayMode(.inline)
                    .toolbar { Button("닫기") { selected = nil } }
            }
        }
    }
}
