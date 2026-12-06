import SwiftUI

/// 按用户所选的一章缓存正文和图片；不更改当前阅读进度或全局预缓存任务。
struct BookDetailMangaCache: View {
    @ThemePalette private var palette
    @Environment(\.dismiss) private var dismiss
    let book: Book
    let source: BookSource
    let chapters: [BookChapter]
    let loading: Bool
    @State private var selection: String?
    @State private var request: BookChapter?
    @State private var message: String?
    @State private var failed = false

    private var readable: [BookChapter] { chapters.filter { !$0.isVolume && !$0.url.isEmpty } }
    private var selected: BookChapter? {
        readable.first(where: { $0.id == selection })
            ?? readable.first(where: { $0.index == book.durChapterIndex }) ?? readable.first
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text("选择一章缓存。缓存与漫画阅读器共用，清理缓存后需要重新加载。")
                        .appFont(.footnote).foregroundStyle(palette.secondary)
                    if let request { ProgressView("正在缓存「\(request.title)」…") }
                    if let message {
                        Text(message).appFont(.footnote).foregroundStyle(failed ? .red : palette.primary)
                    }
                }
                .independentGlassRow()
                Section("章节") {
                    if readable.isEmpty {
                        Text(loading ? "目录加载中…" : "暂无可缓存的章节").foregroundStyle(palette.secondary)
                            .independentGlassRow()
                    }
                    ForEach(readable) { chapter in
                        Button {
                            selection = chapter.id
                            message = nil
                        } label: {
                            HStack(spacing: 8) {
                                Text(chapter.title).foregroundStyle(palette.primary).appFont(.body)
                                Spacer(minLength: 8)
                                if chapter.id == selected?.id {
                                    Image(systemName: "checkmark").foregroundStyle(palette.accent)
                                }
                            }
                        }
                        .disabled(request != nil)
                        .accessibilityAddTraits(chapter.id == selected?.id ? .isSelected : [])
                        .independentGlassRow()
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background { AppThemeCanvas().ignoresSafeArea() }
            .navigationTitle("缓存漫画章节").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(request == nil ? "关闭" : "停止并关闭") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("开始缓存") { message = nil; request = selected }
                        .disabled(selected == nil || request != nil)
                }
            }
        }
        .task(id: request?.id) {
            if let request { await cache(request) }
        }
        .presentationDetents([.large])
    }

    @MainActor private func cache(_ chapter: BookChapter) async {
        defer { request = nil }
        do {
            guard !MangaBook.isUnresolvedChapterURL(chapter.url) else {
                failed = true
                message = "目录地址无效，请刷新目录后重试。"
                return
            }
            let next = readable.first { $0.index > chapter.index }?.url
            let content = try await ChapterContentLoader.content(source: source, book: book, chapter: chapter,
                                                                 nextChapterURL: next, priority: .utility)
            try Task.checkCancellation()
            let urls = MangaBook.imageURLs(in: content, baseURL: chapter.url)
            try await MangaImageLoader.cacheChapterPages(urls, source: source)
            try Task.checkCancellation()
            failed = false
            message = "已缓存「\(chapter.title)」"
        } catch where Task.isCancelled {
            // Dismissing cancels the request; already saved pages are reusable.
        } catch {
            failed = true
            message = "缓存未完成：\(error.localizedDescription)"
        }
    }
}
