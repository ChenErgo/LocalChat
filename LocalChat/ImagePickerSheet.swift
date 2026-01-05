//
//  ImagePickerSheet.swift
//  LocalChat
//
//  Created by 陈二狗 on 2026/1/5.
//

import SwiftUI
import PhotosUI
import AVFoundation
import UIKit

// Main sheet view - only supports images
struct MediaPickerSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var selectedImages: [UIImage] = []
    @State private var isSending = false
    @State private var sendingProgress: Double = 0.0
    @State private var selectedPickerItems: [PhotosPickerItem] = []

    let onSend: ([UIImage], [URL]) -> Void

    var body: some View {
        NavigationView {
            VStack(spacing: 0) {
                // Media selection area
                ScrollView {
                    VStack(spacing: 12) {
                        // Add images button - PhotosPicker (images only)
                        PhotosPicker(
                            selection: $selectedPickerItems,
                            maxSelectionCount: 9,
                            matching: .images
                        ) {
                            HStack(spacing: 12) {
                                Image(systemName: "plus.app")
                                    .foregroundColor(.blue)
                                Text("选择图片")
                                    .foregroundColor(.blue)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 20)
                            .background(Color(.systemGray6))
                            .cornerRadius(12)
                        }
                        .onChange(of: selectedPickerItems) { _, _ in
                            Task {
                                await loadImages()
                            }
                        }

                        // Selected images grid
                        if !selectedImages.isEmpty {
                            LazyVGrid(columns: [GridItem(.adaptive(minimum: 90))], spacing: 12) {
                                ForEach(Array(selectedImages.enumerated()), id: \.offset) { index, image in
                                    ZStack(alignment: .topTrailing) {
                                        Image(uiImage: image)
                                            .resizable()
                                            .aspectRatio(contentMode: .fill)
                                            .frame(width: 90, height: 90)
                                            .cornerRadius(10)

                                        Button(action: {
                                            selectedImages.remove(at: index)
                                        }) {
                                            Image(systemName: "xmark.circle.fill")
                                                .foregroundColor(.white)
                                                .background(Circle().fill(Color.black.opacity(0.6)))
                                                .frame(width: 20, height: 20)
                                        }
                                        .padding(4)
                                    }
                                }
                            }
                            .padding(.top, 8)
                        }
                    }
                    .padding()
                }

                Divider()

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
                        selectedPickerItems.removeAll()
                    }) {
                        Text("清空")
                            .frame(maxWidth: .infinity)
                            .padding()
                            .background(Color(.systemGray6))
                            .cornerRadius(10)
                    }
                    .disabled(isSending)

                    Button(action: {
                        isSending = true
                        sendingProgress = 0.0

                        let total = Double(selectedImages.count)
                        for index in 0..<selectedImages.count {
                            DispatchQueue.main.asyncAfter(deadline: .now() + Double(index) * 0.1) {
                                sendingProgress = Double(index + 1) / total
                                if index == selectedImages.count - 1 {
                                    onSend(selectedImages, [])
                                    dismiss()
                                }
                            }
                        }
                    }) {
                        Text("发送 (\(selectedImages.count))")
                            .frame(maxWidth: .infinity)
                            .padding()
                            .background(selectedImages.isEmpty || isSending ? Color.gray : Color.blue)
                            .foregroundColor(.white)
                            .cornerRadius(10)
                    }
                    .disabled(selectedImages.isEmpty || isSending)
                }
                .padding()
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

    private func loadImages() async {
        for item in selectedPickerItems {
            await Task.detached(priority: .userInitiated) {
                if let data = try? await item.loadTransferable(type: Data.self),
                   let image = UIImage(data: data) {
                    await MainActor.run {
                        selectedImages.append(image)
                        print("✅ Added image: \(data.count) bytes")
                    }
                }
            }.value
        }
        selectedPickerItems.removeAll()
    }
}