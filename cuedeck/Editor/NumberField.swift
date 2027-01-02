import SwiftUI

/// A labeled number with its unit. Reports only real changes, so that leaving the field is not an undo step.
struct NumberField: View {
    let title: String
    let unit: String
    let value: Double
    let onChange: (Double) -> Void

    init(_ title: String, _ unit: String, value: Double, onChange: @escaping (Double) -> Void) {
        self.title = title
        self.unit = unit
        self.value = value
        self.onChange = onChange
    }

    var body: some View {
        LabeledContent(title) {
            HStack(spacing: 4) {
                TextField(
                    title, value: Binding(get: { value }, set: { if $0 != value { onChange($0) } }),
                    format: .number.precision(.fractionLength(0...2))
                )
                .labelsHidden()
                .multilineTextAlignment(.trailing)
                Text(unit).foregroundStyle(.secondary)
            }
        }
    }
}
