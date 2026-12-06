import Foundation

/// 探索页只提供六种白鸟社风格模块；纯数据逻辑可离线回归。
enum ExploreLayout: String, Codable, CaseIterable, Identifiable {
    case editorial, compactRow, bookCarousel, asymmetricShelf, chart, genreStack
    var id: String { rawValue }
    var title: String {
        switch self {
        case .editorial: return "编辑精选"
        case .compactRow: return "紧凑书架"
        case .bookCarousel: return "横向书单"
        case .asymmetricShelf: return "主推书单"
        case .chart: return "热读榜"
        case .genreStack: return "题材分组"
        }
    }
    var detail: String {
        switch self {
        case .editorial: return "大封面主推 + 横向精选书架"
        case .compactRow: return "紧凑封面横向书架"
        case .bookCarousel: return "横向滑动的大封面书单"
        case .asymmetricShelf: return "一张主推卡 + 下方双列精选"
        case .chart: return "纵向编号榜单，展示封面与简介"
        case .genreStack: return "多个发现分类依次展示为书架"
        }
    }
    var symbol: String {
        switch self {
        case .editorial: return "rectangle.inset.filled"
        case .compactRow: return "rectangle.compress.vertical"
        case .bookCarousel: return "rectangle.3.group"
        case .asymmetricShelf: return "rectangle.split.2x2"
        case .chart: return "chart.bar.xaxis"
        case .genreStack: return "square.stack.3d.up"
        }
    }
    var usesSubtitle: Bool { self == .editorial || self == .asymmetricShelf }
    var defaultCount: Int {
        switch self {
        case .editorial: return 6
        case .compactRow, .bookCarousel, .genreStack: return 8
        case .asymmetricShelf: return 5
        case .chart: return 10
        }
    }
    var placeholderSubtitle: String? {
        switch self {
        case .editorial: return "编辑精选"
        case .asymmetricShelf: return "本周精选推荐"
        default: return nil
        }
    }

    /// 保留已有版式；旧标签式板块有多分类时改成题材分组，避免只剩首分类可见。
    static func normalized(_ raw: String?, categoryCount: Int = 0) -> ExploreLayout {
        guard let raw else { return .editorial }
        if let layout = ExploreLayout(rawValue: raw) { return layout }
        switch raw {
        case "coverGrid": return .compactRow
        case "rankColumns", "newBookRank": return categoryCount > 1 ? .genreStack : .chart
        case "categoryFeed": return categoryCount > 1 ? .genreStack : .bookCarousel
        default: return .editorial  // 旧畅销精选、手动创建的猜你喜欢，以及未知版式
        }
    }

    /// 根据书源分类名选择展示方式，不调用 AI 服务。
    static func suggested(forCategory title: String) -> ExploreLayout {
        let name = title.trimmingCharacters(in: .whitespacesAndNewlines)
        if ["题材分组", "分类书架", "分组书架"].contains(where: { name.contains($0) }) { return .genreStack }
        if ["主推书单", "主推推荐"].contains(where: { name.contains($0) }) { return .asymmetricShelf }
        if ["榜", "排行", "排名"].contains(where: { name.contains($0) }) { return .chart }
        if ["横向书单", "轮播书单", "新书", "新作"].contains(where: { name.contains($0) }) { return .bookCarousel }
        if ["主编推荐", "精选", "畅销"].contains(where: { name.contains($0) }) { return .editorial }
        return .compactRow
    }
}

/// 一个书源发现分类的引用。板块保存的是分类地址而不是书单，刷新时重新取。
struct ExploreCategory: Codable, Hashable, Identifiable {
    var sourceURL: String
    var url: String
    var title: String

    init(sourceURL: String, url: String, title: String) {
        self.sourceURL = sourceURL
        self.url = url
        self.title = title
    }

    /// 同一地址可能出现在不同书源里，id 必须带上书源地址。
    var id: String { sourceURL + "\u{1F}" + url }
    /// 书单缓存键（与 `DiscoverBlockCache` 用 source+url 的规则一致）。
    var key: String { id }

    var isEmpty: Bool {
        url.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private enum CodingKeys: String, CodingKey { case sourceURL, url, title }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        sourceURL = (try? c.decode(String.self, forKey: .sourceURL)) ?? ""
        url = (try? c.decode(String.self, forKey: .url)) ?? ""
        title = (try? c.decode(String.self, forKey: .title)) ?? ""
    }
}

/// 一张探索模块卡片。题材分组逐类展示，其他版式使用第一个有效分类。
struct ExploreBoard: Codable, Hashable, Identifiable {
    var id: String
    /// 自定义标题；留空使用默认标题。
    var title: String
    /// 可手动填写的副标题。
    var subtitle: String
    var layout: ExploreLayout
    var categories: [ExploreCategory]
    /// 展示数量（不是全部书单的数量，「更多」里是完整列表）。
    var count: Int
    /// 卡片展示用的自定义标签。
    var tags: [String]

    init(id: String = UUID().uuidString,
         title: String = "",
         subtitle: String = "",
         layout: ExploreLayout = .editorial,
         categories: [ExploreCategory] = [],
         count: Int? = nil,
         tags: [String] = []) {
        self.id = id
        self.title = title
        self.subtitle = subtitle
        self.layout = layout
        self.categories = categories
        self.count = min(max(count ?? layout.defaultCount, 1), 30)
        self.tags = tags
    }

    var displayTitle: String {
        let custom = title.trimmingCharacters(in: .whitespacesAndNewlines)
        if !custom.isEmpty { return custom }
        if layout == .editorial || layout == .chart || layout == .genreStack {
            return layout.title
        }
        if let first = visibleCategories.first, !first.title.isEmpty { return first.title }
        return layout.title
    }

    /// 副标题：用户填的优先，否则用版式默认文案；再没有就不显示。
    var displaySubtitle: String? {
        let custom = subtitle.trimmingCharacters(in: .whitespacesAndNewlines)
        if !custom.isEmpty { return custom }
        return layout.placeholderSubtitle
    }

    /// 真正能加载的分类（去掉空地址）。
    var visibleCategories: [ExploreCategory] {
        categories.filter { !$0.isEmpty }
    }

    /// 题材分组用全部有效分类；其他版式只展示首分类。
    var displayedCategories: [ExploreCategory] {
        let valid = visibleCategories
        return layout == .genreStack ? valid : Array(valid.prefix(1))
    }

    /// 单分类版式的「更多」目标。
    var moreCategory: ExploreCategory? { visibleCategories.first }

    private enum CodingKeys: String, CodingKey {
        case id, title, subtitle, layout, categories, count, tags
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? c.decode(String.self, forKey: .id)) ?? UUID().uuidString
        title = (try? c.decode(String.self, forKey: .title)) ?? ""
        subtitle = (try? c.decode(String.self, forKey: .subtitle)) ?? ""
        let decodedCategories = (try? c.decode([ExploreCategory].self, forKey: .categories)) ?? []
        categories = decodedCategories
        layout = ExploreLayout.normalized(try? c.decode(String.self, forKey: .layout),
                                          categoryCount: decodedCategories.filter { !$0.isEmpty }.count)
        let stored = (try? c.decode(Int.self, forKey: .count)) ?? layout.defaultCount
        count = min(max(stored, 1), 30)
        tags = (try? c.decode([String].self, forKey: .tags)) ?? []
    }
}

/// 板块配置的落盘：UserDefaults 里一段 JSON，顺序即页面顺序。
enum ExploreBoardStore {
    static let defaultsKey = "explore.boards.v1"

    static func load(from defaults: UserDefaults = .standard) -> [ExploreBoard] {
        guard let data = defaults.data(forKey: defaultsKey) else { return [] }
        guard let boards = try? JSONDecoder().decode([ExploreBoard].self, from: data) else { return [] }
        return migratedBoards(boards)
    }

    private static func migratedBoards(_ boards: [ExploreBoard]) -> [ExploreBoard] {
        // 只按旧自动推荐模块的固定 ID 过滤，不影响用户手动创建的模块。
        return uniqueIDs(boards.filter { $0.id != "ai-for-you" && $0.id != "ai-explore-picks" })
    }

    /// 修掉重复 id：同一个 id 的第二张起换成新 UUID。
    static func uniqueIDs(_ boards: [ExploreBoard]) -> [ExploreBoard] {
        var seen = Set<String>()
        var result: [ExploreBoard] = []
        result.reserveCapacity(boards.count)
        for var board in boards {
            if seen.contains(board.id) { board.id = UUID().uuidString }
            seen.insert(board.id)
            result.append(board)
        }
        return result
    }

    static func save(_ boards: [ExploreBoard], to defaults: UserDefaults = .standard) {
        guard let data = try? JSONEncoder().encode(boards) else { return }
        defaults.set(data, forKey: defaultsKey)
    }

    /// 把剪贴板/文件里的配置读进来：接受整段 `[...]`，也接受 `{"boards":[...]}`。
    static func decode(json: String) -> [ExploreBoard]? {
        let text = json.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let data = text.data(using: .utf8) else { return nil }
        let decoder = JSONDecoder()
        if let boards = try? decoder.decode([ExploreBoard].self, from: data) {
            return migratedBoards(boards)
        }
        guard let file = try? decoder.decode(ExploreBoardFile.self, from: data) else { return nil }
        return migratedBoards(file.boards)
    }
}

/// 配置文件外层包装：`{"boards":[...]}`。
private struct ExploreBoardFile: Codable {
    var boards: [ExploreBoard]
}

/// 探索页的文本整理：分类字数、标签、元信息行。
enum ExploreFormat {
    /// 书源里的字数可能是 "204万字"、"2040000"、"2040千字" 等，统一成一行能读的文本。
    static func wordCount(_ raw: String?) -> String? {
        guard let raw else { return nil }
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        // 纯数字：按字换算成 万字。
        if text.allSatisfy({ $0.isNumber }), let value = Int(text) {
            if value >= 10_000 {
                let wan = Double(value) / 10_000
                return wan >= 100 ? "\(Int(wan.rounded()))万字"
                    : String(format: "%.1f万字", wan).replacingOccurrences(of: ".0万字", with: "万字")
            }
            return "\(value)字"
        }
        return text
    }

    /// "都市异能 · 204万字"；其中之一缺失时不留下孤零零的点。
    static func metaLine(kind: String?, wordCount raw: String?) -> String? {
        let kindText = (kind ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let countText = wordCount(raw)
        let parts = [kindText, countText].compactMap { $0 }.filter { !$0.isEmpty }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    /// 用户输入的标签："求生游戏, 悬疑流，游戏异界" → ["求生游戏", "悬疑流", "游戏异界"]。
    static func tags(_ raw: String) -> [String] {
        raw.split(whereSeparator: { ",，、|/".contains($0) })
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }

    static func tagText(_ tags: [String]) -> String {
        tags.joined(separator: "、")
    }
}
