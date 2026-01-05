//
//  AvatarEditorSheet.swift
//  LocalChat
//
//  Created by 陈二狗 on 2026/1/5.
//

import SwiftUI
import SwiftData
import PhotosUI
import UIKit

struct AvatarEditorSheet: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @StateObject private var multipeerConnection = MultipeerConnection.shared

    var onDismiss: (() -> Void)?

    @State private var selectedItem: PhotosPickerItem?
    @State private var selectedImage: UIImage?
    @State private var cropRect: CGRect = .zero
    @State private var isCropping = false

    @Query private var profiles: [UserProfile]

    var body: some View {
        NavigationView {
            VStack(spacing: 20) {
                if let image = selectedImage {
                    ZStack {
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFit()
                            .frame(maxHeight: 300)
                            .clipShape(Circle())

                        if isCropping {
                            Rectangle()
                                .stroke(Color.blue, lineWidth: 2)
                                .frame(width: 150, height: 150)
                        }
                    }
                    .onTapGesture(count: 2) {
                        isCropping.toggle()
                    }

                    if isCropping {
                        Text("双击切换裁剪模式")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                } else {
                    Circle()
                        .fill(Color(.systemGray5))
                        .frame(width: 150, height: 150)
                        .overlay(
                            Image(systemName: "person.crop.circle.badge.plus")
                                .font(.system(size: 50))
                                .foregroundColor(.gray)
                        )
                }

                PhotosPicker(
                    selection: $selectedItem,
                    matching: .images
                ) {
                    Label("选择照片", systemImage: "photo")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)

                if selectedImage != nil {
                    Button(action: saveAvatar) {
                        Label("保存头像", systemImage: "checkmark.circle.fill")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)

                    Button(action: {
                        selectedImage = nil
                        isCropping = false
                    }) {
                        Label("取消", systemImage: "xmark.circle.fill")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                }
            }
            .padding()
            .navigationTitle("设置头像")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("完成") {
                        dismiss()
                    }
                }
            }
            .onChange(of: selectedItem) { _, newItem in
                Task {
                    if let data = try? await newItem?.loadTransferable(type: Data.self),
                       let image = UIImage(data: data) {
                        selectedImage = image
                    }
                }
            }
        }
    }

    private func saveAvatar() {
        guard let image = selectedImage else { return }

        // Crop image to center square
        let croppedImage = cropToSquare(image: image)

        // Resize to 200x200
        let resizedImage = resizeImage(image: croppedImage, targetSize: CGSize(width: 200, height: 200))

        guard let imageData = resizedImage.jpegData(compressionQuality: 0.8) else {
            print("❌ Failed to convert image to data")
            return
        }

        // Save to UserProfile
        if let profile = profiles.first {
            profile.avatarData = imageData
            try? modelContext.save()
        }

        // Broadcast avatar change to all peers
        multipeerConnection.broadcastAvatarChange(avatarData: imageData)

        dismiss()
        onDismiss?()
    }

    private func cropToSquare(image: UIImage) -> UIImage {
        let refWidth = image.size.width
        let refHeight = image.size.height
        let minSize = min(refWidth, refHeight)

        let x = (refWidth - minSize) / 2.0
        let y = (refHeight - minSize) / 2.0

        let cropRect = CGRect(x: x, y: y, width: minSize, height: minSize)

        guard let cgImage = image.cgImage?.cropping(to: cropRect) else {
            return image
        }

        return UIImage(cgImage: cgImage, scale: image.scale, orientation: image.imageOrientation)
    }

    private func resizeImage(image: UIImage, targetSize: CGSize) -> UIImage {
        let size = image.size

        let widthRatio  = targetSize.width  / size.width
        let heightRatio = targetSize.height / size.height

        var newSize: CGSize
        if widthRatio > heightRatio {
            newSize = CGSize(width: size.width * heightRatio, height: size.height * heightRatio)
        } else {
            newSize = CGSize(width: size.width * widthRatio,  height: size.height * widthRatio)
        }

        let rect = CGRect(origin: .zero, size: newSize)

        UIGraphicsBeginImageContextWithOptions(newSize, false, 1.0)
        image.draw(in: rect)
        let newImage = UIGraphicsGetImageFromCurrentImageContext()
        UIGraphicsEndImageContext()

        return newImage ?? image
    }
}