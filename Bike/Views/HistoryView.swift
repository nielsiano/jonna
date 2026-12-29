import SwiftUI

/// Ride history: header, a fixed list of rides on the left, the selected ride on the right.
struct HistoryView: View {
    @EnvironmentObject private var store: RideStore
    @Environment(\.theme) private var theme
    @Environment(\.dismissSheet) private var dismiss
    @Environment(\.units) private var units
    @State private var selectedID: UUID?
    @State private var exportMessage: String?
    #if os(iOS)
    @Environment(\.horizontalSizeClass) private var sizeClass
    #endif

    private var selected: RideRecord? { store.rides.first { $0.id == selectedID } ?? store.rides.first }

    var body: some View {
        VStack(spacing: 0) {
            header
            Rectangle().fill(theme.stroke).frame(height: 1)
            if store.rides.isEmpty {
                emptyState
            } else if isCompact {
                // iPhone: list only; tapping a ride opens its summary.
                NavigationStack {
                    HUDScroll {
                        VStack(spacing: 2) {
                            ForEach(store.rides) { ride in
                                NavigationLink {
                                    HUDScroll { RideSummaryContent(ride: ride, exportMessage: $exportMessage).padding(16) }
                                        .background(theme.background)
                                } label: { row(ride, highlight: false) }
                                .buttonStyle(.plain)
                                .contextMenu {
                                    Button("Delete ride", role: .destructive) { store.delete(ride) }
                                }
                            }
                        }
                        .padding(12)
                    }
                    .background(theme.background)
                }
            } else {
                HStack(spacing: 0) {
                    rideList.frame(width: 320)
                    Rectangle().fill(theme.stroke).frame(width: 1)
                    if let selected {
                        HUDScroll {
                            RideSummaryContent(ride: selected, exportMessage: $exportMessage)
                                .padding(24)
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
            }
        }
        .sheetFrame(width: 1100, height: 720)
        .background(theme.background)
    }

    private var isCompact: Bool {
        #if os(iOS)
        sizeClass == .compact
        #else
        false
        #endif
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text("History").font(.system(size: 17, weight: .semibold)).foregroundStyle(theme.primary)
            if !store.rides.isEmpty {
                Text("\(store.rides.count) \(store.rides.count == 1 ? "ride" : "rides")")
                    .font(.system(size: 13))
                    .foregroundStyle(theme.dim)
            }
            Spacer()
            Button("Close") { dismiss() }
                .buttonStyle(SettingsButtonStyle())
                .keyboardShortcut(.cancelAction)
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 16)
    }

    private var emptyState: some View {
        VStack(spacing: 6) {
            Text("No rides yet").font(.system(size: 15, weight: .medium)).foregroundStyle(theme.primary)
            Text("Finished rides are saved here, ready to export to Strava.")
                .font(.system(size: 13))
                .foregroundStyle(theme.dim)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var rideList: some View {
        HUDScroll {
            VStack(spacing: 2) {
                ForEach(store.rides) { ride in
                    Button {
                        selectedID = ride.id
                        exportMessage = nil
                    } label: {
                        row(ride)
                    }
                    .buttonStyle(HoverPlainButtonStyle(cornerRadius: 8))
                    .contextMenu {
                        Button("Delete ride", role: .destructive) { store.delete(ride) }
                    }
                }
            }
            .padding(12)
        }
    }

    private func row(_ ride: RideRecord, highlight: Bool = true) -> some View {
        let isSelected = highlight && ride.id == selected?.id
        return VStack(alignment: .leading, spacing: 3) {
            HStack(alignment: .firstTextBaseline) {
                Text(ride.title)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(theme.primary)
                    .lineLimit(1)
                Spacer(minLength: 8)
                Text(ride.start.formatted(date: .abbreviated, time: .omitted))
                    .font(.system(size: 12))
                    .foregroundStyle(theme.dim)
            }
            Text("\(Fmt.clock(ride.movingTime)) · \(units.distanceLabel(ride.distanceKm)) · \(ride.avgPower) W · TSS \(ride.tss)")
                .font(.system(size: 12).monospacedDigit())
                .foregroundStyle(theme.dim)
                .lineLimit(1)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 8).fill(theme.primary.opacity(isSelected ? 0.08 : 0)))
        .contentShape(Rectangle())
    }
}
