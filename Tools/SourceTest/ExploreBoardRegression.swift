import Foundation

/// 探索版式、旧数据迁移和模块存储的离线回归。
enum ExploreBoardRegression {
    static func run(_ check: (Bool, String) -> Void) throws {
        let layouts: [ExploreLayout] = [.editorial, .compactRow, .bookCarousel, .asymmetricShelf, .chart, .genreStack]
        check(ExploreLayout.allCases == layouts, "探索：只提供六种白鸟社风格版式")
        for layout in layouts {
            check(ExploreLayout.normalized(layout.rawValue) == layout, "探索：保留已有版式 \(layout.rawValue)")
        }

        let oldLayouts: [(String, ExploreLayout)] = [
            ("bestseller", .editorial), ("coverGrid", .compactRow), ("rankColumns", .chart),
            ("newBookRank", .chart), ("categoryFeed", .bookCarousel), ("forYou", .editorial)
        ]
        for (raw, layout) in oldLayouts {
            check(ExploreLayout(rawValue: raw) == nil, "探索：旧版式 \(raw) 不再可选")
            check(ExploreLayout.normalized(raw, categoryCount: 1) == layout, "探索：旧版式 \(raw) 可迁移")
        }
        check(ExploreLayout.normalized(nil) == .editorial, "探索：缺失版式回退到编辑精选")
        check(ExploreLayout.normalized("unknown") == .editorial, "探索：未知版式回退到编辑精选")

        let suggestions: [(String, ExploreLayout)] = [
            ("编辑精选", .editorial), ("轻小说", .compactRow), ("横向书单", .bookCarousel),
            ("主推书单", .asymmetricShelf), ("新书榜", .chart), ("题材分组", .genreStack)
        ]
        for (name, layout) in suggestions {
            check(ExploreLayout.suggested(forCategory: name) == layout, "探索：分类 \(name) 匹配新版式")
        }

        let first = ExploreCategory(sourceURL: "https://s.invalid", url: "/first", title: "穿越榜")
        let second = ExploreCategory(sourceURL: "https://second.invalid", url: "/second", title: "系统流榜")
        let empty = ExploreCategory(sourceURL: "https://s.invalid", url: "  ", title: "无效分类")
        let categories = [first, second]
        var board = ExploreBoard(id: "custom", layout: .compactRow, categories: categories, count: 10)
        check(board.displayTitle == first.title, "探索：横向书架默认使用首分类标题")
        board.title = "  我的书架  "
        check(board.displayTitle == "我的书架", "探索：自定义标题去首尾空白")
        check(board.displayedCategories == [first] && board.moreCategory == first, "探索：单分类布局只加载首分类")
        let grouped = ExploreBoard(layout: .genreStack, categories: [empty, first, second])
        check(grouped.displayTitle == "题材分组", "探索：分组使用版式标题")
        check(grouped.displayedCategories == categories && grouped.count == 8, "探索：分组按顺序展示全部有效分类")
        check(ExploreBoard(layout: .editorial).displaySubtitle == "编辑精选", "探索：编辑精选的默认副标题")
        check(ExploreBoard(subtitle: "  今日精选  ").displaySubtitle == "今日精选", "探索：手动副标题优先")
        check(ExploreBoard(layout: .chart).displaySubtitle == nil, "探索：热读榜没有默认副标题")

        let encoded = try JSONEncoder().encode([board, grouped])
        let decoded = try JSONDecoder().decode([ExploreBoard].self, from: encoded)
        check(decoded == [board, grouped], "探索：新配置编解码往返一致")

        // 有多个已选分类的旧标签式板块改用题材分组，不能悄悄丢掉其余分类。
        let legacy = """
        [{"id":"old","layout":"rankColumns","title":"用户的榜单","subtitle":"手写副标题","count":99,"tags":["奇幻"],"categories":[
          {"sourceURL":"https://s.invalid","url":"/first","title":"穿越榜"},
          {"sourceURL":"https://second.invalid","url":"/second","title":"系统流榜"}
        ]}]
        """
        let migrated = try JSONDecoder().decode([ExploreBoard].self, from: Data(legacy.utf8)).first
        check(migrated?.layout == .genreStack && migrated?.displayedCategories == categories,
              "探索：旧多分类模块迁移后保留所有书源与分类顺序")
        check(migrated?.id == "old" && migrated?.title == "用户的榜单" && migrated?.subtitle == "手写副标题"
              && migrated?.tags == ["奇幻"] && migrated?.count == 30, "探索：迁移保留手动配置并限制显示数量")
        let missing = try JSONDecoder().decode(ExploreBoard.self, from: Data("{}".utf8))
        check(missing.layout == .editorial && missing.count == 6 && missing.categories.isEmpty && missing.tags.isEmpty,
              "探索：缺失配置字段使用默认值")

        let suite = "explore.regression.\(UUID().uuidString)"
        if let defaults = UserDefaults(suiteName: suite) {
            defer { defaults.removePersistentDomain(forName: suite) }
            let autoPicks = ExploreBoard(id: "ai-explore-picks", categories: [first])
            let aiForYou = ExploreBoard(id: "ai-for-you")
            let manualEmpty = ExploreBoard(id: "manual-empty", title: "为你推荐")
            ExploreBoardStore.save([autoPicks, board, aiForYou, manualEmpty], to: defaults)
            check(ExploreBoardStore.load(from: defaults) == [board, manualEmpty],
                  "探索：只移除旧自动 AI 模块，保留同名手动模块和顺序")

            let duplicateA = ExploreBoard(id: "same", title: "甲")
            let duplicateB = ExploreBoard(id: "same", title: "乙")
            ExploreBoardStore.save([duplicateA, duplicateB], to: defaults)
            let fixed = ExploreBoardStore.load(from: defaults)
            check(fixed.count == 2 && fixed.first?.id == "same" && fixed.first?.id != fixed.last?.id,
                  "探索：读取时修正重复 ID")
            check(fixed.map(\.title) == ["甲", "乙"], "探索：修正重复 ID 不影响顺序")
        } else {
            check(false, "探索：临时 UserDefaults 可用")
        }
        let oldWrapped = #"{"boards":[{"id":"ai-for-you","layout":"forYou"},{"id":"manual","layout":"editorial"}]}"#
        check(ExploreBoardStore.decode(json: oldWrapped)?.map(\.id) == ["manual"],
              "探索：导入旧配置时也跳过自动 AI 模块")
        check(ExploreBoardStore.decode(json: "{\"boards\":[]}")?.isEmpty == true, "探索：支持配置包装格式")
        check(ExploreBoardStore.decode(json: "not json") == nil, "探索：坏 JSON 不崩溃")

        check(ExploreFormat.wordCount("2040000") == "204万字", "探索：纯数字字数换算")
        check(ExploreFormat.wordCount("8500") == "8500字", "探索：不足万字按字显示")
        check(ExploreFormat.wordCount("204万字") == "204万字", "探索：带单位的字数原样显示")
        check(ExploreFormat.wordCount("  ") == nil, "探索：空字数")
        check(ExploreFormat.metaLine(kind: "都市异能", wordCount: "204万字") == "都市异能 · 204万字", "探索：元信息行")
        check(ExploreFormat.metaLine(kind: "  ", wordCount: nil) == nil, "探索：没有元信息不显示空点")
        check(ExploreFormat.tags("求生游戏, 悬疑流，游戏异界、多女主") == ["求生游戏", "悬疑流", "游戏异界", "多女主"],
              "探索：手动标签分隔符")
        check(ExploreFormat.tagText(["悬疑流", "多女主"]) == "悬疑流、多女主", "探索：手动标签回写")
    }
}
