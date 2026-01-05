//
//  ImagePickerSheet.swift
//  LocalChat
//
//  Created by 陈二狗 on 2026/1/5.
//

import SwiftUI
import PhotosUI

struct ImagePickerSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var selectedItems: [PhotosPickerItem] = []
    @State private var selectedImages: [UIImage] = []
    @State private var isSending = false
    @State private var sendingProgress: Double = 0.0

    let onSend: ([UIImage]) -> Void

    var body: some View {
        NavigationView {
            VStack(spacing: 20) {
                if selectedImages.isEmpty {
                    PhotosPicker(
                        selection: $selectedItems,
                        maxSelectionCount: 9,
                        matching: .images
                    ) {
                        VStack(spacing: 12) {
                            Image(systemName: "photo.on.rectangle.angled")
                                .font(.system(size: 60))
                                .foregroundColor(.blue)
                            Text("选择图片")
                                .font(.headline)
                            Text("最多选择 9 张图片")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 40)
                        .background(Color(.systemGray6))
                        .cornerRadius(12)
                    }
                    .onChange(of: selectedItems) { _, newItems in
                        Task {
                            await loadImages(from: newItems)
                        }
                    }
                } else {
                    // Display selected images in grid
                    ScrollView {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 100))], spacing: 10) {
                            ForEach(Array(selectedImages.enumerated()), id: \.offset) { index, image in
                                ZStack(alignment: .topTrailing) {
                                    Image(uiImage: image)
                                        .resizable()
                                        .aspectRatio(contentMode: .fill)
                                        .frame(width: 100, height: 100)
                                        .clipped()
                                        .cornerRadius(8)

                                    Button(action: {
                                        selectedImages.remove(at: index)
                                    }) {
                                        Image(systemName: "xmark.circle.fill")
                                            .foregroundColor(.white)
                                            .background(Circle().fill(Color.black.opacity(0.5)))
                                    }
                                    .padding(4)
                                }
                            }
                        }
                        .padding()
                    }

                    // Progress bar
                    if isSending {
                        VStack(spacing: 8) {
                            Text("发送中...")
                                .font(.caption)
                                .foregroundColor(.secondary)

                            ProgressView(value: sendingProgress)
                                .progressViewStyle(LinearProgressViewStyle())
                        }
                        .padding()
                    }

                    // Action buttons
                    HStack(spacing: 16) {
                        Button(action: {
                            selectedImages.removeAll()
                            selectedItems.removeAll()
                        }) {
                            Text("取消")
                                .frame(maxWidth: .infinity)
                                .padding()
                                .background(Color(.systemGray6))
                                .cornerRadius(10)
                        }
                        .disabled(isSending)

                        Button(action: {
                            isSending = true
                            sendingProgress = 0.0

                            // Simulate progress
                            let total = Double(selectedImages.count)
                            for (index, _) in selectedImages.enumerated() {
                                DispatchQueue.main.asyncAfter(deadline: .now() + Double(index) * 0.1) {
                                    sendingProgress = Double(index + 1) / total
                                    if index == selectedImages.count - 1 {
                                        onSend(selectedImages)
                                        dismiss()
                                    }
                                }
                            }
                        }) {
                            Text("发送")
                                .frame(maxWidth: .infinity)
                                .padding()
                                .background(isSending ? Color.gray : Color.blue)
                                .foregroundColor(.white)
                                .cornerRadius(10)
                        }
                        .disabled(isSending)
                    }
                    .padding()
                }
            }
            .navigationTitle("选择图片")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("完成") {
                        dismiss()
                    }
                }
            }
        }
    }

    private func loadImages(from items: [PhotosPickerItem]) async {
        selectedImages.removeAll()

        for item in items {
            if let data = try? await item.loadTransferable(type: Data.self),
               let image = UIImage(data: data) {
                selectedImages.append(image)
            }
        }
    }
}