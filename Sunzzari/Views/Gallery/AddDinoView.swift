import SwiftUI
import PhotosUI

struct AddPhotoView: View {
    let onSave: (FamilyPhoto) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var selectedTags: Set<FamilyPhoto.Tag> = []
    @State private var selectedItem: PhotosPickerItem?
    @State private var selectedImage: UIImage?
    @State private var takenDate: Date?
    @State private var isUploading = false
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            ZStack {
                Color.miraclesBackground.ignoresSafeArea()

                ScrollView {
                    VStack(spacing: 24) {
                        // Photo picker
                        PhotosPicker(selection: $selectedItem, matching: .images) {
                            ZStack {
                                RoundedRectangle(cornerRadius: 16)
                                    .fill(Color.miraclesSurface)
                                    .frame(height: 220)

                                if let image = selectedImage {
                                    Image(uiImage: image)
                                        .resizable()
                                        .scaledToFill()
                                        .frame(height: 220)
                                        .clipped()
                                        .clipShape(RoundedRectangle(cornerRadius: 16))
                                } else {
                                    VStack(spacing: 12) {
                                        Image(systemName: "camera.fill")
                                            .font(.system(size: 40, design: .serif))
                                            .foregroundStyle(Color.miraclesAccent)
                                        Text("Tap to choose a photo")
                                            .font(.system(.subheadline, design: .serif))
                                            .foregroundStyle(Color.miraclesSecondary)
                                    }
                                }
                            }
                        }
                        .onChange(of: selectedItem) { _, newItem in
                            Task {
                                if let data = try? await newItem?.loadTransferable(type: Data.self),
                                   let image = UIImage(data: data) {
                                    selectedImage = image
                                    takenDate = PhotoDate.taken(from: data)
                                }
                            }
                        }

                        // Name field
                        VStack(alignment: .leading, spacing: 8) {
                            Label("Name", systemImage: "textformat")
                                .font(.system(.caption, design: .serif, weight: .semibold))
                                .foregroundStyle(Color.miraclesSecondary)
                            TextField("e.g. Mom's garden", text: $name)
                                .padding()
                                .background(Color.miraclesSurface)
                                .clipShape(RoundedRectangle(cornerRadius: 12))
                                .foregroundStyle(Color.miraclesText)
                        }

                        // Tags
                        VStack(alignment: .leading, spacing: 12) {
                            Label("Tags", systemImage: "tag")
                                .font(.system(.caption, design: .serif, weight: .semibold))
                                .foregroundStyle(Color.miraclesSecondary)
                            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                                ForEach(FamilyPhoto.Tag.allCases, id: \.self) { tag in
                                    Button {
                                        if selectedTags.contains(tag) {
                                            selectedTags.remove(tag)
                                        } else {
                                            selectedTags.insert(tag)
                                        }
                                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                    } label: {
                                        Text(tag.rawValue)
                                            .font(.system(.subheadline, design: .serif, weight: .medium))
                                            .frame(maxWidth: .infinity)
                                            .padding(.vertical, 10)
                                            .background(
                                                selectedTags.contains(tag)
                                                    ? Color(hex: tag.color).opacity(0.3)
                                                    : Color.miraclesSurface
                                            )
                                            .foregroundStyle(
                                                selectedTags.contains(tag)
                                                    ? Color(hex: tag.color)
                                                    : Color.miraclesSecondary
                                            )
                                            .clipShape(RoundedRectangle(cornerRadius: 10))
                                            .overlay(
                                                RoundedRectangle(cornerRadius: 10)
                                                    .strokeBorder(
                                                        selectedTags.contains(tag)
                                                            ? Color(hex: tag.color)
                                                            : Color.clear,
                                                        lineWidth: 1.5
                                                    )
                                            )
                                    }
                                }
                            }
                        }

                        if let errorMessage {
                            Text(errorMessage)
                                .font(.system(.caption, design: .serif))
                                .foregroundStyle(.red)
                                .multilineTextAlignment(.center)
                        }

                        // Save button
                        Button {
                            Task { await save() }
                        } label: {
                            HStack(spacing: 10) {
                                if isUploading {
                                    ProgressView().tint(.miraclesBackground)
                                }
                                Text(isUploading ? "Uploading..." : "Save Photo")
                                    .font(.system(.headline, design: .serif))
                            }
                            .frame(maxWidth: .infinity)
                            .padding()
                            .background(canSave ? Color.miraclesAccent : Color.miraclesSurface)
                            .foregroundStyle(canSave ? Color.miraclesBackground : Color.miraclesSecondary)
                            .clipShape(RoundedRectangle(cornerRadius: 14))
                        }
                        .disabled(!canSave || isUploading)
                    }
                    .padding(20)
                }
            }
            .miraclesInlineTitle("New Photo")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Cancel") { dismiss() }
                        .foregroundStyle(Color.miraclesSecondary)
                }
            }
        }
    }

    private var canSave: Bool { !name.isEmpty && selectedImage != nil }

    private func save() async {
        guard let image = selectedImage else { return }
        isUploading = true
        errorMessage = nil
        defer { isUploading = false }

        do {
            let url = try await CloudinaryService.shared.upload(image: image)
            let photo = FamilyPhoto(
                id:            UUID().uuidString,
                name:          name,
                cloudinaryURL: url,
                dateAdded:     takenDate ?? Date(),
                isFavorite:    false,
                tags:          Array(selectedTags)
            )
            try await NotionService.shared.createPhoto(photo)
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            onSave(photo)
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
