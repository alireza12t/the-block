import AuctionKit
import SwiftUI

/// The inventory list. On iPhone a tap calls `open` (the shell pushes the detail); on iPad and Mac
/// the list is the split view's content column and a tap changes the selection.
struct InventoryView: View {
    enum Mode {
        case push(open: (Vehicle.ID) -> Void)
        case select(Binding<Vehicle.ID?>)
    }

    let mode: Mode

    @Environment(AuctionStore.self) private var store
    @Environment(\.dynamicTypeSize) private var dynamicType
    @Environment(\.displayScale) private var displayScale
    @AppStorage(BrowsingView.storageKey) private var browsingView = BrowsingView.comfortable

    @State private var query = InventoryQuery(phase: .live)
    @State private var showFilters = false
    @State private var listWidth: CGFloat = 0
    @State private var photoReloadToken = 0
    @State private var prefetcher = Prefetcher()
    @State private var refreshFailed = false
    @State private var resultsCache = InventoryResultsCache()
    @FocusState private var searchFocused: Bool

    var body: some View {
        content
            .navigationTitle("Inventory")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar { bigTextToolbar }
            .offlineBanner(isOnline: store.isOnline)
            .onChange(of: store.isOnline) { _, online in
                // Photos that failed while offline try again when the connection is back.
                if online { photoReloadToken += 1 }
            }
            .sheet(isPresented: $showFilters) { filterSheet }
            .background { findShortcut }
    }

    private static let segmentOrder: [AuctionPhase] = [.live, .upcoming, .ended]

    private var layout: RowLayout { .resolve(browsingView, dynamicType: dynamicType) }

    // MARK: States

    @ViewBuilder private var content: some View {
        switch store.loadState {
        case .loading:
            loadingList
        case .failed(let error):
            LoadFailedView(error: error) { await store.retry() }
        case .loaded:
            loadedList
        }
    }

    private var loadingList: some View {
        List {
            ForEach(0..<6, id: \.self) { _ in
                SkeletonRow(layout: layout, photoSize: layout.photoSize(listWidth: listWidth))
                    .listRowInsets(layout.rowInsets)
                    .listRowBackground(BlockColor.surface)
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(BlockColor.background)
        .scrollDisabled(true)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { listWidth = $0 }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Loading auctions")
    }

    private var loadedList: some View {
        let results = self.results
        let pinsHeader = !dynamicType.isAccessibilitySize
        return Group {
            if results.shown.isEmpty {
                let empty = EmptyResultsView(
                    query: query,
                    counts: results.counts,
                    showSegment: { query.phase = $0 },
                    clear: clearSearchAndFilters
                )
                // A scroll view, so pull to refresh works on an empty list too.
                ScrollView {
                    if !pinsHeader { header(results) }
                    empty.containerRelativeFrame(.vertical) { height, _ in height * 0.7 }
                }
                .background(BlockColor.background)
            } else {
                list(results)
            }
        }
        // At the big text sizes the controls are tall, so they scroll away with the rows.
        .safeAreaInset(edge: .top, spacing: 0) { if pinsHeader { header(results) } }
        .searchable(text: $query.searchText, placement: searchPlacement, prompt: "Make, model, VIN or lot")
        .searchFocused($searchFocused)
        .refreshable {
            await store.refresh()
            refreshFailed = store.refreshError != nil
        }
    }

    private var searchPlacement: SearchFieldPlacement {
        #if os(iOS)
        .navigationBarDrawer(displayMode: .automatic)
        #else
        .automatic
        #endif
    }

    // MARK: The list

    @ViewBuilder private func list(_ results: InventoryResults) -> some View {
        switch mode {
        case .push:
            List { listContent(results) }.modifier(ListLook(width: $listWidth)).id(query.phase)
        case .select(let selection):
            List(selection: selection) { listContent(results) }.modifier(ListLook(width: $listWidth)).id(query.phase)
        }
    }

    @ViewBuilder private func listContent(_ results: InventoryResults) -> some View {
        if dynamicType.isAccessibilitySize {
            header(results)
                .listRowInsets(EdgeInsets())
                .listRowBackground(BlockColor.background)
                .listRowSeparator(.hidden)
        }
        rows(results)
    }

    private func rows(_ results: InventoryResults) -> some View {
        let photoSize = layout.photoSize(listWidth: listWidth)
        return ForEach(results.shown) { vehicle in
            let row = InventoryLotRow(vehicle: vehicle, layout: layout, photoSize: photoSize, reloadToken: photoReloadToken)
            Group {
                switch mode {
                case .push(let open):
                    Button { open(vehicle.id) } label: { row }.buttonStyle(.plain)
                case .select:
                    row
                }
            }
            .listRowInsets(layout.rowInsets)
            .listRowBackground(rowBackground(for: vehicle.id))
            .listRowSeparatorTint(BlockColor.hairline)
            .onAppear { prefetch(after: vehicle, in: results, size: photoSize) }
        }
    }

    /// The system highlight sits under the row background, so a selected row gets its own tint.
    private func rowBackground(for id: Vehicle.ID) -> Color {
        if case .select(let selection) = mode, selection.wrappedValue == id { return BlockColor.accent.opacity(0.18) }
        return BlockColor.surface
    }

    private func prefetch(after vehicle: Vehicle, in results: InventoryResults, size: CGSize?) {
        guard let size, let index = results.indexByID[vehicle.id] else { return }
        let urls = PrefetchPlan.urls(after: index, in: results.shown)
        prefetcher.prefetch(urls, size: PixelSize(points: size, scale: displayScale))
    }

    // MARK: Results

    /// Reads only what decides which lots show and in what order, never the 200 lot states, so a
    /// bid on one lot redraws that row and not the list. Prices are read only by the price sorts.
    private var results: InventoryResults {
        let facts = store.listFacts
        let prices = query.sort.usesPrice ? store.listPrices : nil
        let key = InventoryResultsCache.Key(query: query, factsRevision: facts.revision, pricesRevision: prices?.revision)
        return resultsCache.results(for: key) {
            InventoryResults(vehicles: store.vehicles, facts: facts.byID, prices: prices?.byID, query: query)
        }
    }

    private var bodyStyles: [String] {
        let counts = Dictionary(grouping: store.vehicles, by: \.bodyStyle).mapValues(\.count)
        return counts.keys.sorted { counts[$0]! != counts[$1]! ? counts[$0]! > counts[$1]! : $0 < $1 }
    }

    private func clearSearchAndFilters() {
        query.searchText = ""
        query.bodyStyles = []
        query.cleanTitleOnly = false
        query.hasBuyNow = false
        query.reserveMetOrNone = false
    }

    // MARK: Header

    private func header(_ results: InventoryResults) -> some View {
        VStack(spacing: 0) {
            if let notice = store.notice {
                NoticeBanner(text: notice) { store.dismissNotice() }
            }
            if refreshFailed, store.isOnline {
                NoticeBanner(text: "Couldn't refresh. Showing the last loaded auctions.") { refreshFailed = false }
            }
            VStack(alignment: .leading, spacing: 8) {
                segments(results)
                controls
                if query.activeFilterCount > 0 { activeFilters }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .background(BlockColor.background)
            .overlay(alignment: .bottom) { BlockColor.hairline.frame(height: 1) }
        }
    }

    @ViewBuilder private func segments(_ results: InventoryResults) -> some View {
        let selection = Binding(get: { query.phase ?? .live }, set: { query.phase = $0 })
        let picker = Picker("Auction status", selection: selection) {
            ForEach(Self.segmentOrder, id: \.self) { phase in
                Text("\(phase.title) \(results.count(phase))")
                    .accessibilityLabel("\(phase.title), \(results.count(phase)) vehicles")
                    .tag(phase)
            }
        }
        .labelsHidden()
        // Four words in a segment don't fit at the big text sizes, so they become a menu.
        if dynamicType.isAccessibilitySize {
            picker.pickerStyle(.menu)
        } else {
            picker.pickerStyle(.segmented)
        }
    }

    private var filtersLabel: String {
        query.activeFilterCount > 0 ? "Filters · \(query.activeFilterCount)" : "Filters"
    }

    private var sortMenu: some View {
        Menu {
            Picker("Sort", selection: $query.sort) {
                ForEach(InventoryQuery.SortOrder.allCases) { Text($0.title).tag($0) }
            }
        } label: {
            Label(query.sort.title, systemImage: "arrow.up.arrow.down")
                .foregroundStyle(BlockColor.accent)
                .frame(minHeight: 44)
        }
        .accessibilityLabel("Sort by \(query.sort.title)")
    }

    /// Filters on the left, sort on the right. At the big text sizes they move to the toolbar as
    /// icons, so the list isn't pushed off the screen.
    @ViewBuilder private var controls: some View {
        if !dynamicType.isAccessibilitySize {
            HStack {
                Button { showFilters = true } label: {
                    Label(filtersLabel, systemImage: "line.3.horizontal.decrease")
                }
                .buttonStyle(.bordered)
                .tint(BlockColor.accent)
                .frame(minHeight: 44)
                Spacer(minLength: 8)
                sortMenu
            }
        }
    }

    @ToolbarContentBuilder private var bigTextToolbar: some ToolbarContent {
        if dynamicType.isAccessibilitySize {
            ToolbarItemGroup(placement: .secondaryAction) {
                Button(filtersLabel, systemImage: "line.3.horizontal.decrease") { showFilters = true }
                Picker("Sort by", selection: $query.sort) {
                    ForEach(InventoryQuery.SortOrder.allCases) { Text($0.title).tag($0) }
                }
            }
        }
    }

    private var activeFilters: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(query.bodyStyles.sorted(), id: \.self) { style in
                    chip(FilterSheet.display(style)) { query.bodyStyles.remove(style) }
                }
                if query.cleanTitleOnly { chip("Clean title") { query.cleanTitleOnly = false } }
                if query.hasBuyNow { chip("Buy now") { query.hasBuyNow = false } }
                if query.reserveMetOrNone { chip("Reserve met or none") { query.reserveMetOrNone = false } }
            }
        }
    }

    private func chip(_ title: String, remove: @escaping () -> Void) -> some View {
        Button(action: remove) {
            Label(title, systemImage: "xmark")
                .labelStyle(.titleAndIcon)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(BlockColor.accent)
                .padding(.horizontal, 12)
                .frame(minHeight: 44)
                .background(BlockColor.accent.opacity(0.12), in: Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(title) filter")
        .accessibilityHint("Removes this filter")
    }

    // MARK: Filter sheet

    private var filterSheet: some View {
        let results = self.results
        return FilterSheet(
            query: $query,
            bodyStyles: bodyStyles,
            countWith: { variant in
                var counted = variant
                counted.phase = query.phase
                return self.count(counted)
            },
            resultCount: results.shown.count
        )
    }

    private func count(_ query: InventoryQuery) -> Int {
        InventoryResults(vehicles: store.vehicles, facts: store.listFacts.byID, prices: nil, query: query).shown.count
    }

    // MARK: Keyboard

    /// Command-F puts the cursor in search. A zero-size button carries the shortcut on iPad keyboards and the Mac.
    private var findShortcut: some View {
        Button("Find") { searchFocused = true }
            .keyboardShortcut("f", modifiers: .command)
            .frame(width: 0, height: 0)
            .opacity(0)
            .accessibilityHidden(true)
    }
}

/// One row. It reads its own lot, so a change to another lot doesn't redraw it.
private struct InventoryLotRow: View {
    let vehicle: Vehicle
    let layout: RowLayout
    let photoSize: CGSize?
    let reloadToken: Int

    @Environment(AuctionStore.self) private var store

    var body: some View {
        LotRow(
            content: LotRowContent(vehicle: vehicle, state: store.state(for: vehicle)),
            layout: layout,
            photoSize: photoSize,
            reloadToken: reloadToken
        )
    }
}

/// Plain look shared by both list variants, and the width the Comfortable photo is sized from.
private struct ListLook: ViewModifier {
    @Binding var width: CGFloat

    func body(content: Content) -> some View {
        content
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .background(BlockColor.background)
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
            .accessibilityIdentifier("inventory.list")
    }
}

/// Remembers which photos were already asked for, so scrolling doesn't start the same loads again.
/// A photo that failed is forgotten, so the next row appearing asks for it again.
@MainActor
final class Prefetcher {
    private var requested: Set<String> = []

    func prefetch(_ urls: [URL], size: PixelSize) {
        let fresh = urls.map { (key: "\($0.absoluteString)#\(size.width)x\(size.height)", url: $0) }
            .filter { requested.insert($0.key).inserted }
        guard !fresh.isEmpty else { return }
        Task(priority: .utility) {
            for item in fresh {
                do {
                    _ = try await ImagePipeline.shared.image(for: item.url, size: size)
                } catch {
                    requested.remove(item.key)
                }
            }
        }
    }
}
