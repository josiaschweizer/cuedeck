import SwiftUI

/// All iPhones this Mac knows, in the order that decides which phone is "Gerät 1", "Gerät 2", …
struct DeviceManagerView: View {
    private let store = DeviceOrderStore.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if store.devices.isEmpty {
                ContentUnavailableView(
                    "Noch keine iPhones", systemImage: "iphone.slash",
                    description: Text("iPhone per USB-Kabel einstecken, entsperren und dem Mac vertrauen."))
            } else {
                List {
                    ForEach(Array(store.devices.enumerated()), id: \.element.id) { index, device in
                        row(number: index + 1, device: device)
                    }
                    .onMove { store.move(from: $0, to: $1) }
                }
            }
            Divider()
            Text(
                "Reihenfolge per Ziehen oder mit den Pfeilen ändern. Gerät 1 erscheint in Rahmen mit «Gerät 1» usw. "
                    + "Neu eingesteckte iPhones kommen ans Ende. Die Reihenfolge gilt für alle Projekte auf diesem Mac."
            )
            .font(.callout)
            .foregroundStyle(.secondary)
            .padding(12)
        }
        .frame(minWidth: 420, minHeight: 300)
        .onAppear { store.refresh() }
    }

    private func row(number: Int, device: KnownDevice) -> some View {
        let isConnected = store.connected.contains(device.id)
        return HStack(spacing: 10) {
            Text("Gerät \(number)").monospacedDigit().font(.headline).frame(width: 70, alignment: .leading)
            Circle().fill(isConnected ? .green : .secondary).frame(width: 8, height: 8)
            VStack(alignment: .leading) {
                Text(device.name)
                Text(isConnected ? "verbunden" : "nicht verbunden").font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Button("Nach oben", systemImage: "arrow.up") {
                store.move(from: [number - 1], to: number - 2)
            }
            .disabled(number == 1)
            Button("Nach unten", systemImage: "arrow.down") {
                store.move(from: [number - 1], to: number + 1)
            }
            .disabled(number == store.devices.count)
            Button("Entfernen", systemImage: "trash") { store.remove(device.id) }
                .disabled(isConnected)
                .help("Nur nicht verbundene iPhones lassen sich entfernen.")
        }
        .labelStyle(.iconOnly)
        .buttonStyle(.borderless)
        .padding(.vertical, 2)
    }
}
