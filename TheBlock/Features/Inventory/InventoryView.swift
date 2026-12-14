import AuctionKit
import SwiftUI

/// The inventory list. `mode` says what a tap does (see `LotListMode`).
struct InventoryView: View {
    let mode: LotListMode
    /// Search text, filters, segment and sort. Owned by the shell, so they outlive a switch between
    /// tabs and split view.
    @Binding var query: InventoryQuery
    @Binding var showFilters: Bool

    @Environment(AuctionStore.self) private var store
    @Environment(\.dynamicTypeSize) private var dynamicType
    @Environment(\.displayScale) private var displayScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(BrowsingView.storageKey) private var browsingView = BrowsingView.comfortable

    @State private var listWidth: CGFloat = 0
    @State private var photoReloadToken = 0
    @State private var prefetcher = Prefetcher()
    @State private var refreshFailed = false
    @State private var resultsCache = InventoryResultsCache()
    /// The row order on screen, held while the buyer reads (see `HeldOrder`).
    @State private var heldOrder = HeldOrderBox()
    /// Live changes apply at once only while the list sits still at the top.
    @State private var isAtTop = true
    @State private var isScrolling = false
    /// Rows that moved or joined when the buyer showed the waiting updates, tinted for two seconds.
    @State private var highlighted: Set<String> = []
    /// Counts the times the buyer took the waiting updates. The held order lives in a plain class,
    /// so this is what redraws the list when nothing moved and only rows left.
    @State private var appliedUpdates = 0
    @FocusState private var searchFocused: Bool

    var body: some View {
        content
            .navigationTitle("Inventory")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar { bigTextToolbar }
            .offlineBanner(isOnline: store.isOnline, since: store.offlineSince)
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
            LoadFailedView(
                error: error,
                retryDelay: store.autoRetryDelay,
                failures: store.failedLoads,
                stoppedTrying: store.stoppedRetryingByItself
            ) {
                await store.retry()
            }
        case .loaded:
            loadedList
        }
    }

    private var loadingList: some View {
        InventorySkeleton(layout: layout, photoSize: layout.photoSize(listWidth: listWidth))
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { listWidth = $0 }
    }

    private var loadedList: some View {
        let results = self.results
        let pinsHeader = !dynamicType.isAccessibilitySize
        let shown = shownRows(results)
        return Group {
            if shown.vehicles.isEmpty {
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
                list(results, shown: shown)
            }
        }
        // At the big text sizes the controls are tall, so they scroll away with the rows.
        .safeAreaInset(edge: .top, spacing: 0) { if pinsHeader { header(results) } }
        .searchable(text: $query.searchText, placement: searchPlacement, prompt: "Make, model, VIN or lot")
        .searchFocused($searchFocused)
        // Scrolling the results closes the keyboard, so the rows aren't hidden behind it.
        .scrollDismissesKeyboard(.immediately)
        .refreshable {
            await store.refresh()
            refreshFailed = store.refreshError != nil
            // A pull takes the waiting updates too.
            showUpdates()
        }
        .onChange(of: query.phase) { _, _ in isAtTop = true }
        .task(id: highlighted) {
            guard !highlighted.isEmpty else { return }
            try? await Task.sleep(for: Motion.tintLifetime)
            guard !Task.isCancelled else { return }
            withAnimation(Motion.quick) { highlighted = [] }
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

    private func list(_ results: InventoryResults, shown: ShownRows) -> some View {
        LotList(mode: mode, width: $listWidth, accessibilityID: "inventory.list") { listContent(results, shown: shown) }
            .id(query.phase)
            .onScrollGeometryChange(for: Bool.self) { geometry in
                geometry.contentOffset.y <= -geometry.contentInsets.top + 8
            } action: { _, top in
                isAtTop = top
            }
            .onScrollPhaseChange { _, phase in isScrolling = phase != .idle }
            .onChange(of: isAtTop && !isScrolling) { _, settledAtTop in
                if settledAtTop { showUpdates() }
            }
            .overlay(alignment: .top) {
                if heldOrder.order.pending > 0 {
                    UpdatesPill(count: heldOrder.order.pending, show: showUpdates)
                        .padding(.top, 8)
                        .slideIn(from: .top, reduceMotion: reduceMotion)
                }
            }
            .animation(Motion.choose(Motion.standard, reduceMotion: reduceMotion), value: heldOrder.order.pending > 0)
            .animation(Motion.choose(Motion.standard, reduceMotion: reduceMotion), value: appliedUpdates)
    }

    @ViewBuilder private func listContent(_ results: InventoryResults, shown: ShownRows) -> some View {
        if dynamicType.isAccessibilitySize {
            header(results)
                .listRowInsets(EdgeInsets())
                .listRowBackground(BlockColor.background)
                .listRowSeparator(.hidden)
        }
        rows(shown)
    }

    private func rows(_ shown: ShownRows) -> some View {
        let photoSize = layout.photoSize(listWidth: listWidth)
        return ForEach(shown.vehicles) { vehicle in
            LotListRow(
                mode: mode, vehicle: vehicle, layout: layout, photoSize: photoSize, reloadToken: photoReloadToken,
                isHighlighted: highlighted.contains(vehicle.id)
            )
            .modifier(LoadedRowFade(row: shown.indexByID[vehicle.id] ?? .max, loadedAt: store.firstLoadedAt))
            .onAppear { prefetch(after: vehicle, in: shown, size: photoSize) }
        }
    }

    private func prefetch(after vehicle: Vehicle, in shown: ShownRows, size: CGSize?) {
        guard let size, let index = shown.indexByID[vehicle.id] else { return }
        let urls = PrefetchPlan.urls(after: index, in: shown.vehicles)
        prefetcher.prefetch(urls, size: PixelSize(points: size, scale: displayScale))
    }

    // MARK: Held order

    /// The rows on screen: the latest results, or the order held while the buyer reads.
    private struct ShownRows {
        let vehicles: [Vehicle]
        let indexByID: [String: Int]
    }

    private func shownRows(_ results: InventoryResults) -> ShownRows {
        let latest = results.shown.map(\.id)
        // Waiting updates are never taken here silently: coming back to the top takes them through
        // `showUpdates()`, with the tint and the announcement.
        let canApply = isAtTop && !isScrolling && heldOrder.order.pending == 0
        let ids = heldOrder.order.resolve(latest: latest, token: query, canApply: canApply)
        if ids == latest { return ShownRows(vehicles: results.shown, indexByID: results.indexByID) }
        let vehicles = ids.compactMap { store.vehicle(withID: $0) }
        return ShownRows(vehicles: vehicles, indexByID: Dictionary(vehicles.enumerated().map { ($1.id, $0) }, uniquingKeysWith: { first, _ in first }))
    }

    /// Applies the waiting order. Rows that moved slide to their new place and get a short tint;
    /// with Reduce Motion they re-sort without moving and the tint still shows what changed.
    private func showUpdates() {
        let count = heldOrder.order.pending
        guard count > 0 else { return }
        let changed = heldOrder.order.apply(results.shown.map(\.id))
        withAnimation(reduceMotion ? nil : Motion.standard) {
            highlighted = changed
            appliedUpdates += 1
        }
        AccessibilityNotification.Announcement(count == 1 ? "List updated. 1 change." : "List updated. \(count) changes.").post()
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
            RefreshFailedNotice(isShown: $refreshFailed, isOnline: store.isOnline)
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
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                    .accessibilityLabel("\(phase.title), \(results.count(phase)) vehicles")
                    .tag(phase)
            }
        }
        .labelsHidden()
        // Four words in a segment don't fit at the big text sizes, so they become a menu. Its label is
        // our own, so "Upcoming 105" can wrap and the header grows with it (QA Q2-03).
        if dynamicType.isAccessibilitySize {
            let current = query.phase ?? .live
            Menu {
                picker.pickerStyle(.inline)
            } label: {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text("\(current.title) \(results.count(current))")
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                    Image(systemName: "chevron.up.chevron.down")
                        .imageScale(.small)
                        .accessibilityHidden(true)
                }
                .foregroundStyle(BlockColor.accent)
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .contentShape(Rectangle())
            }
            .accessibilityLabel("\(current.title), \(results.count(current)) vehicles")
            .accessibilityHint("Auction status")
            .accessibilityIdentifier("inventory.statusMenu")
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
                .lineLimit(1)
                .minimumScaleFactor(0.8)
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
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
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

/// Remembers which photos were already asked for, so scrolling doesn't start the same loads again.
/// A photo that failed is forgotten, so the next row appearing asks for it again.
@MainActor
final class Prefetcher {
    private var requested: Set<ImagePipeline.Key> = []

    func prefetch(_ urls: [URL], size: PixelSize) {
        let fresh = urls.map { ImagePipeline.Key(url: $0, size: size) }.filter { requested.insert($0).inserted }
        guard !fresh.isEmpty else { return }
        Task(priority: .utility) {
            for key in fresh {
                do {
                    _ = try await ImagePipeline.shared.image(for: key.url, size: key.size)
                } catch {
                    requested.remove(key)
                }
            }
        }
    }
}
