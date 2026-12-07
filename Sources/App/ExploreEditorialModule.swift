import SwiftUI

enum ExploreEditorialStyle: Equatable {
    case stack, bento
}

/// 首页叠封面卡、对应详情头图和顶部导航共用一组颜色。
struct ExploreTopicPalette {
    private typealias Swatches = (top: UInt32, middle: UInt32, bottom: UInt32, caption: UInt32, control: UInt32)
    private static let palettes: [Swatches] = [
        (0x356780, 0x2c5268, 0x234254, 0xcdeeff, 0x41768f),
        (0x3f6e60, 0x33594d, 0x2b4c42, 0xc8f5e6, 0x477b6d),
        (0x6b4e4c, 0x613d3b, 0x542f2d, 0xffd8d1, 0x815c59),
        (0x5d4766, 0x4e3857, 0x422e4a, 0xead6ff, 0x715779),
        (0x43627a, 0x365066, 0x2d4457, 0xcbe7fc, 0x4d718c)
    ]

    private let swatches: Swatches

    init(index: Int) { swatches = Self.palettes[max(0, index) % Self.palettes.count] }

    var top: Color { ExploreLook.rgb(swatches.top) }
    var caption: Color { ExploreLook.rgb(swatches.caption) }
    var control: Color { ExploreLook.rgb(swatches.control) }
    var gradient: LinearGradient {
        LinearGradient(stops: [
            .init(color: top, location: 0),
            .init(color: ExploreLook.rgb(swatches.middle), location: 0.55),
            .init(color: ExploreLook.rgb(swatches.bottom), location: 1)
        ], startPoint: .top, endPoint: .bottom)
    }
}

/// 240×320 专题卡：叠封面和拼图交替，每张卡指向一个 BookOn 书源分类。
struct ExploreEditorialTopicCard: View {
    @Environment(\.colorScheme) private var scheme
    let books: [Book]
    let title: String
    let subtitle: String?
    let kicker: String?
    let style: ExploreEditorialStyle
    let palette: ExploreTopicPalette

    private var isStack: Bool { style == .stack }
    private var look: ExploreLook { ExploreLook(isDark: scheme == .dark) }
    private var captionColor: Color { isStack ? palette.caption : look.secondary }
    private var titleColor: Color { isStack ? .white : look.title }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 16)
        VStack(alignment: .leading, spacing: 0) {
            if isStack { stackArtwork } else { bentoArtwork }
            copy
                .padding(.horizontal, 18)
                .padding(.bottom, 8)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
            footer
        }
        .frame(width: 240, height: 320)
        .background {
            if isStack {
                palette.gradient
            } else {
                look.panel
            }
        }
        .clipShape(shape)
        .overlay {
            shape.strokeBorder(isStack ? .white.opacity(0.15) : look.hairline, lineWidth: 0.5)
        }
        .shadow(color: .black.opacity(look.isDark && !isStack ? 0 : 0.06), radius: isStack ? 5 : 9,
                x: 0, y: isStack ? 4 : 6)
        .contentShape(shape)
        .accessibilityElement(children: .combine)
    }

    private func book(_ index: Int) -> Book? {
        books.indices.contains(index) ? books[index] : nil
    }

    private var stackArtwork: some View {
        ZStack(alignment: .topLeading) {
            ExploreReferenceCover(book: book(1), size: .stackRear).offset(x: 22, y: 65)
            ExploreReferenceCover(book: book(2), size: .stackRear).offset(x: 126, y: 65)
            ExploreReferenceCover(book: book(0), size: .stackFront).offset(x: 59, y: 28)
        }
        .frame(width: 240, height: 214, alignment: .topLeading)
        .accessibilityHidden(true)
    }

    private var bentoArtwork: some View {
        HStack(alignment: .top, spacing: 11) {
            ExploreReferenceCover(book: book(0), size: .bentoFront)
            VStack(spacing: 10) {
                HStack(spacing: 9) {
                    ExploreReferenceCover(book: book(1), size: .bentoMini)
                    ExploreReferenceCover(book: book(2), size: .bentoMini)
                }
                HStack(spacing: 9) {
                    ExploreReferenceCover(book: book(3), size: .bentoMini)
                    ExploreReferenceCover(book: book(4), size: .bentoMini)
                }
            }
        }
        .fixedSize(horizontal: true, vertical: false)
        .padding(.leading, 18)
        .padding(.top, 34)
        .frame(width: 240, height: 214, alignment: .topLeading)
        .clipped()
        .accessibilityHidden(true)
    }

    private var copy: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let kicker, !kicker.isEmpty {
                Text(kicker).font(.system(size: 10, weight: .medium)).tracking(0.1)
                    .foregroundStyle(captionColor).lineLimit(1).padding(.bottom, 1.5)
            }
            Text(title).font(.system(size: 14.5, weight: .semibold)).tracking(-0.2)
                .foregroundStyle(titleColor).lineLimit(1).frame(minHeight: 18, alignment: .leading)
            if let subtitle, !subtitle.isEmpty {
                Text(subtitle).font(.system(size: isStack ? 11 : 11.5))
                    .foregroundStyle(captionColor).lineLimit(1).padding(.top, isStack ? 2.5 : 3)
            }
        }
    }

    private var footer: some View {
        let names = books.prefix(2).map(\.name).joined(separator: " · ")
        return HStack(spacing: 4) {
            if !names.isEmpty {
                Text("代表作：").foregroundStyle(captionColor).fixedSize()
            }
            Text(names.isEmpty ? "查看专题书单" : names)
                .fontWeight(.medium).foregroundStyle(titleColor).lineLimit(1)
        }
        .font(.system(size: 10))
        .padding(.horizontal, 18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .frame(height: 29)
        .background(isStack ? .white.opacity(0.08) : look.panel)
        .overlay(alignment: .top) {
            if !isStack {
                Rectangle().fill(look.hairline).frame(height: 0.5).padding(.horizontal, 18)
            }
        }
    }
}
