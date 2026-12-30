import SwiftUI

struct MemoryCard: View {
    let visit: Visit
    let cover: Photo
    let touring: Bool
    let canTour: Bool
    let open: () -> Void
    let startTour: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 8) {
                Button(action: open) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(visit.heading)
                            .font(.system(.title2, design: .serif).weight(.semibold))
                            .foregroundStyle(Palette.ink).lineLimit(1)
                        ViewThatFits(in: .horizontal) {
                            Label(visit.subtitle, systemImage: "mappin.and.ellipse").fixedSize()
                            Text(visit.subtitle).font(.footnote).lineLimit(1)
                                .minimumScaleFactor(0.85).truncationMode(.middle)
                        }
                        .font(.subheadline).foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
                }
                if canTour && !touring {
                    Button(action: startTour) {
                        HStack(spacing: 5) {
                            Image(systemName: "play.fill").font(.caption)
                            Text("漫游").font(.subheadline.weight(.medium))
                        }
                        .foregroundStyle(Palette.accent).padding(.horizontal, 12).frame(height: 34)
                        .background(Palette.accent.opacity(0.1), in: Capsule())
                        .frame(minHeight: 44).contentShape(Rectangle())
                    }
                    .fixedSize()
                    .accessibilityLabel("开始回忆漫游")
                    .accessibilityHint("从这里出发，随机回看当前范围内的足迹")
                } else {
                    Button(action: open) {
                        Image(systemName: "chevron.right").foregroundStyle(Palette.accent)
                            .frame(width: 44, height: 44).contentShape(Rectangle())
                    }.accessibilityLabel("查看故事")
                }
            }
            Button(action: open) {
                Picture(photo: cover)
                    .overlay(alignment: .bottomLeading) {
                        if touring && !visit.note.isEmpty {
                            Text(visit.note).font(.subheadline.weight(.medium)).foregroundStyle(.white)
                                .lineLimit(2).multilineTextAlignment(.leading)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(12).padding(.top, 16)
                                .background(LinearGradient(colors: [.clear, .black.opacity(0.78)],
                                                           startPoint: .top, endPoint: .bottom))
                        }
                    }
                    .overlay(alignment: .bottomTrailing) {
                        if !touring && visit.photos.count > 1 {
                            Label("\(visit.photos.count)", systemImage: "photo.stack")
                                .font(.caption.weight(.medium)).foregroundStyle(.white)
                                .padding(7).background(.black.opacity(0.6), in: .rect(cornerRadius: 7))
                                .padding(8)
                        }
                    }
                    .clipShape(.rect(cornerRadius: 12))
            }
            .accessibilityLabel("查看故事，\(visit.photos.count) 张照片")
            .accessibilityHint("左右滑动切换地点，上滑查看故事")
        }.buttonStyle(.plain)
    }
}
