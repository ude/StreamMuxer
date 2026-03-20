import SwiftUI

struct FileStreamsListView: View {
    let files: [MediaFile]
    @Binding var selectedStreamIds: Set<String>
    let onRemoveFile: (String) -> Void
    let onToggleStream: (String) -> Void
    
    var body: some View {
        List {
            ForEach(files) { file in
                Section {
                    if file.isProbing {
                        HStack {
                            ProgressView()
                                .scaleEffect(0.8)
                            Text("Reading streams…")
                                .foregroundStyle(.secondary)
                        }
                        .padding(.vertical, 4)
                    } else if let err = file.probeError {
                        Label(err, systemImage: "exclamationmark.triangle")
                            .foregroundStyle(.red)
                            .font(.caption)
                    } else {
                        ForEach(file.streams) { stream in
                            StreamRowView(
                                stream: stream,
                                isSelected: selectedStreamIds.contains(stream.id)
                            ) {
                                onToggleStream(stream.id)
                            }
                        }
                    }
                } header: {
                    HStack {
                        Text(file.fileName)
                            .font(.subheadline.weight(.medium))
                        Spacer()
                        Button(role: .destructive) {
                            onRemoveFile(file.id)
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.body)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .listStyle(.inset(alternatesRowBackgrounds: true))
    }
}

struct StreamRowView: View {
    let stream: MediaStream
    let isSelected: Bool
    let onToggle: () -> Void
    @State private var isExpanded = false
    
    var body: some View {
        if stream.expandedDetailRows.isEmpty {
            rowLabel
        } else {
            expandableRow
        }
    }

    private var expandableRow: some View {
        DisclosureGroup(isExpanded: $isExpanded) {
            VStack(alignment: .leading, spacing: 2) {
                ForEach(Array(stream.expandedDetailRows.enumerated()), id: \.offset) { _, row in
                    Text(row)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                        .truncationMode(.tail)
                }
            }
            .padding(.leading, 28)
            .padding(.top, 2)
        } label: {
            rowLabel
        }
    }

    private var rowLabel: some View {
        HStack(alignment: .center, spacing: 10) {
            Button(action: onToggle) {
                Image(systemName: isSelected ? "checkmark.square.fill" : "square")
                    .foregroundStyle(isSelected ? Color.accentColor : .secondary)
            }
            .buttonStyle(.plain)
            VStack(alignment: .leading, spacing: 2) {
                Text(stream.displayLabel)
                    .font(.system(.body, design: .monospaced))
                    .lineLimit(1)
                    .truncationMode(.middle)
                if !stream.detailLine.isEmpty {
                    Text(stream.detailLine)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
            }
            Spacer()
        }
        .padding(.vertical, 4)
    }
}
