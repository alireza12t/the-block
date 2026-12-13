import AuctionKit
import SwiftUI

/// Shared look of a solid section card.
private struct SectionCard<Content: View>: View {
    var fill: Color = BlockColor.surface
    var line: Color?
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 10) { content }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(fill, in: shape)
            .overlay { if let line { shape.strokeBorder(line, lineWidth: 1.5) } }
    }

    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: 14, style: .continuous) }
}

private extension Text {
    func sectionHeading() -> some View {
        font(.title3.bold()).foregroundStyle(BlockColor.ink).accessibilityAddTraits(.isHeader)
    }
}

// MARK: Title warning

/// Salvage and rebuilt titles. Shown inside the auction card, right under the price (not down in the specs).
struct DetailTitleWarning: View {
    let kind: DetailCopy.TitleKind

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.title3)
                .foregroundStyle(BlockColor.warnText)
                .accessibilityHidden(true)
            Text("\(Text(kind.headline + ".").bold()) \(kind.explanation)")
                .font(.body)
                .foregroundStyle(BlockColor.warnInk)
            Spacer(minLength: 0)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(BlockColor.warnFill, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(BlockColor.warnLine, lineWidth: 2) }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Warning. \(kind.headline). \(kind.explanation)")
    }
}

// MARK: Condition

struct DetailConditionSection: View {
    let vehicle: Vehicle
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .title2) private var badgeSize: CGFloat = 68

    var body: some View {
        let kind = DetailCopy.TitleKind(vehicle.titleStatus)
        SectionCard {
            Text("Condition").sectionHeading()
            grade
            if !vehicle.conditionReport.isEmpty {
                Text(vehicle.conditionReport)
                    .font(.body)
                    .foregroundStyle(BlockColor.ink)
            }
            if !kind.isWarning {
                Divider()
                titleRow(kind)
            }
        }
    }

    private var grade: some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10)) : AnyLayout(HStackLayout(alignment: .center, spacing: 14))
        return layout {
            VStack(spacing: 0) {
                Text(AuctionFormat.gradeNumber(vehicle.conditionGrade)).font(.title2.bold())
                    .accessibilityIdentifier("detail.grade")
                Text("of 5").font(.caption2).foregroundStyle(BlockColor.ink2)
            }
            .foregroundStyle(BlockColor.ink)
            .padding(10)
            .frame(minWidth: badgeSize, minHeight: badgeSize)
            .overlay { Circle().strokeBorder(BlockColor.accent, lineWidth: 3) }
            .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 6) {
                Text(vehicle.gradeBand.rawValue).font(.headline).foregroundStyle(BlockColor.ink)
                    .accessibilityIdentifier("detail.gradeBand")
                segments
                Text(DetailCopy.gradeSummary(vehicle.conditionGrade)).font(.footnote).foregroundStyle(BlockColor.ink2)
                    .accessibilityIdentifier("detail.gradeSummary")
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Condition grade: \(AuctionFormat.gradeText(vehicle.conditionGrade)). \(DetailCopy.gradeSummary(vehicle.conditionGrade))")
    }

    private var segments: some View {
        let filled = DetailCopy.filledSegments(vehicle.conditionGrade)
        return HStack(spacing: 3) {
            ForEach(0..<5, id: \.self) { index in
                Capsule()
                    .fill(index < filled ? BlockColor.accent : BlockColor.controlBorder.opacity(0.45))
                    .frame(height: 6)
            }
        }
        .accessibilityHidden(true)
    }

    private func titleRow(_ kind: DetailCopy.TitleKind) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: "checkmark.shield.fill")
                .foregroundStyle(BlockColor.reserveMet)
                .accessibilityHidden(true)
            Text("\(Text(kind.headline).bold()) \(Text(kind.explanation).foregroundStyle(BlockColor.ink2))")
                .font(.subheadline)
                .foregroundStyle(BlockColor.ink)
        }
        .accessibilityElement(children: .combine)
    }
}

// MARK: Damage

struct DetailDamageSection: View {
    let notes: [String]

    var body: some View {
        if notes.isEmpty {
            SectionCard(fill: BlockColor.surface) {
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.title3)
                        .foregroundStyle(BlockColor.reserveMet)
                        .accessibilityHidden(true)
                    Text("\(Text("No damage reported.").bold()) \(Text("The seller listed no damage notes.").foregroundStyle(BlockColor.ink2))")
                        .font(.body)
                        .foregroundStyle(BlockColor.ink)
                }
                .accessibilityElement(children: .combine)
            }
        } else {
            SectionCard(fill: BlockColor.warnFill, line: BlockColor.warnLine) {
                Label("Damage notes · \(notes.count)", systemImage: "exclamationmark.triangle.fill")
                    .font(.title3.bold())
                    .foregroundStyle(BlockColor.warnInk)
                    .accessibilityAddTraits(.isHeader)
                ForEach(Array(notes.enumerated()), id: \.offset) { _, note in
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.footnote)
                            .foregroundStyle(BlockColor.warnText)
                            .accessibilityHidden(true)
                        Text(note).font(.body).foregroundStyle(BlockColor.warnInk)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }
}

// MARK: Specs

struct DetailSpecsSection: View {
    let vehicle: Vehicle
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var copied = false
    @State private var resetTask: Task<Void, Never>?

    var body: some View {
        SectionCard {
            Text("Specs").sectionHeading()
            LazyVGrid(columns: columns, alignment: .leading, spacing: 12) {
                ForEach(specs, id: \.label) { spec in
                    VStack(alignment: .leading, spacing: 1) {
                        Text(spec.label).font(.footnote).foregroundStyle(BlockColor.ink2)
                        Text(spec.value).font(.body.weight(.medium)).foregroundStyle(BlockColor.ink)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityElement(children: .combine)
                }
            }
            Divider()
            vin
        }
    }

    private var columns: [GridItem] {
        let count = typeSize.isAccessibilitySize ? 1 : 2
        return Array(repeating: GridItem(.flexible(), spacing: 16, alignment: .topLeading), count: count)
    }

    private var specs: [(label: String, value: String)] {
        [
            ("Year", String(vehicle.year)), ("Make", vehicle.make), ("Model", vehicle.model), ("Trim", vehicle.trim),
            ("Body style", DetailCopy.sentenceCase(vehicle.bodyStyle)), ("Engine", vehicle.engine), ("Transmission", DetailCopy.sentenceCase(vehicle.transmission)),
            ("Drivetrain", vehicle.drivetrain), ("Fuel", DetailCopy.sentenceCase(vehicle.fuelType)),
            ("Odometer", AuctionFormat.kilometres(vehicle.odometerKm)),
            ("Exterior", vehicle.exteriorColor), ("Interior", vehicle.interiorColor), ("Lot", vehicle.lot)
        ]
    }

    private var vin: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .center) { vinText; Spacer(minLength: 8); copyButton }
            VStack(alignment: .leading, spacing: 8) { vinText; copyButton }
        }
    }

    private var vinText: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text("VIN").font(.footnote).foregroundStyle(BlockColor.ink2)
            Text(vehicle.vin)
                .font(.body.monospaced())
                .foregroundStyle(BlockColor.ink)
                .textSelection(.enabled)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("VIN \(vehicle.vin.map(String.init).joined(separator: " "))")
    }

    private var copyButton: some View {
        Button {
            DetailPasteboard.copy(vehicle.vin)
            copied = true
            AccessibilityNotification.Announcement("VIN copied").post()
            resetTask?.cancel()
            resetTask = Task {
                try? await Task.sleep(for: .seconds(2))
                if !Task.isCancelled { copied = false }
            }
        } label: {
            Label(copied ? "Copied" : "Copy VIN", systemImage: copied ? "checkmark" : "doc.on.doc")
                .font(.subheadline.weight(.semibold))
                .padding(.horizontal, 14)
                .frame(minHeight: 44)
                .background(BlockColor.field, in: Capsule())
                .foregroundStyle(BlockColor.ink)
        }
        .buttonStyle(.plain)
    }
}

enum DetailPasteboard {
    static func copy(_ text: String) {
        #if os(iOS)
        UIPasteboard.general.string = text
        #else
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        #endif
    }
}

// MARK: Seller

struct DetailSellerSection: View {
    let vehicle: Vehicle

    var body: some View {
        SectionCard {
            Text("Seller").sectionHeading()
            HStack(spacing: 12) {
                Image(systemName: "building.2.fill")
                    .font(.title3)
                    .foregroundStyle(BlockColor.ink2)
                    .frame(width: 44, height: 44)
                    .background(BlockColor.background, in: Circle())
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Selling dealership").font(.footnote).foregroundStyle(BlockColor.ink2)
                    Text(vehicle.sellingDealership).font(.headline).foregroundStyle(BlockColor.ink)
                    Label(DetailCopy.place(of: vehicle), systemImage: "mappin.and.ellipse")
                        .font(.subheadline)
                        .foregroundStyle(BlockColor.ink2)
                }
            }
            .accessibilityElement(children: .combine)
        }
    }
}
