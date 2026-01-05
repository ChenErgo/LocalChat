//
//  ChatView.swift
//  LocalChat
//
//  Created by 陈二狗 on 2026/1/5.
//

import SwiftUI
import SwiftData
import AVFoundation
import AVKit
import UIKit

struct ChatView: View {
    let peer: Peer
    @Environment(\.modelContext) private var modelContext
    @StateObject private var multipeerConnection = MultipeerConnection.shared
    @State private var messageText = ""
    @FocusState private var isInputFocused: Bool
    @Query private var allMessages: [Message]
    @State private var showingImagePicker = false

    private var messages: [Message] {
        allMessages.filter { $0.peerID == peer.id }
            .sorted { $0.timestamp < $1.timestamp }
    }

    private var messageList: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 12) {
                    ForEach(messages) { message in
                        MessagesBubble(message: message)
                            .id(message.id)
                            .onTapGesture {
                                markAsRead(message)
                            }
                            .padding(.horizontal)
                    }
                    // Add extra spacing at bottom
                    Color.clear
                        .frame(height: 20)
                        .id("bottomSpacer")
                }
                .background(Color(.systemGroupedBackground))
                .onAppear {
                    scrollToBottom(proxy: proxy, delay: 0.2)
                    // Second attempt with longer delay for images to load
                    scrollToBottom(proxy: proxy, delay: 0.5)
                    // Third attempt for safety
                    scrollToBottom(proxy: proxy, delay: 0.8)
                }
                .onChange(of: messages.count) { _, _ in
                    scrollToBottom(proxy: proxy, delay: 0.1)
                    scrollToBottom(proxy: proxy, delay: 0.3)
                }
            }
        }
    }

    private func scrollToBottom(proxy: ScrollViewProxy, delay: TimeInterval) {
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
            withAnimation(.easeInOut(duration: 0.3)) {
                proxy.scrollTo("bottomSpacer", anchor: .bottom)
            }
        }
    }

    private var messageInputView: some View {

            HStack(alignment: .bottom, spacing: 12) {

                Button(action: { showingImagePicker = true }) {

                    Image(systemName: "photo")

                        .font(.system(size: 24))

                        .foregroundColor(.blue)

                }

    

                ZStack(alignment: .topLeading) {

                    if messageText.isEmpty {

                        Text("输入消息...")

                            .foregroundColor(.gray)

                            .padding(.horizontal, 16)

                            .padding(.vertical, 12)

                            .frame(maxWidth: .infinity, alignment: .leading)

                    }

    

                    TextEditor(text: $messageText)

                        .frame(minHeight: 40, maxHeight: 120)

                        .scrollContentBackground(.hidden)

                        .padding(.horizontal, 8)

                        .padding(.vertical, 8)

                        .focused($isInputFocused)

                }

                .background(Color(.systemGray6))

                .cornerRadius(20)

    

                Button(action: sendMessage) {

                    Image(systemName: "arrow.up.circle.fill")

                        .font(.system(size: 32))

                        .foregroundColor(.blue)

                }

                .disabled(messageText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

            }

            .padding()

            .background(Color(.systemBackground))

        }

    

        var body: some View {

            VStack(spacing: 0) {

                messageList

                messageInputView

            }

            .navigationTitle(peer.name)

            .navigationBarTitleDisplayMode(.inline)

            .background(Color(.systemGroupedBackground))

            .onAppear {

                sendReadReceipts()

            }

            .onChange(of: messages.count) { _, _ in

                markNewMessagesAsRead()

            }

            .sheet(isPresented: $showingImagePicker) {

                            MediaPickerSheet { images, videos in

                                sendMedia(images: images, videos: videos)

                            }

                        }

    

        }

    private func sendMessage() {
        guard !messageText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }

        multipeerConnection.send(message: messageText, to: peer)
        messageText = ""
        isInputFocused = false
    }

    private func sendImages(_ images: [UIImage]) {
        guard !images.isEmpty else { return }

        multipeerConnection.sendImages(images, to: peer) { progress in
            print("📤 Sending progress: \(progress * 100)%")
        }
    }

    private func sendMedia(images: [UIImage], videos: [URL]) {
        guard !images.isEmpty || !videos.isEmpty else { return }

        multipeerConnection.sendMedia(images: images, videos: videos, to: peer) { progress in
            print("📤 Sending progress: \(progress * 100)%")
        }
    }

    private func markAsRead(_ message: Message) {
        if !message.isRead && !message.isFromCurrentUser {
            message.isRead = true
            try? modelContext.save()
        }
    }

    private func sendReadReceipts() {
        print("📖 sendReadReceipts called for peer: \(peer.name)")

        var markedAsRead = 0
        var receiptsSent = 0
        for message in messages where !message.isFromCurrentUser && !message.isRead {
            message.isRead = true
            try? modelContext.save()
            markedAsRead += 1

            if let originalMessageID = message.originalMessageID {
                print("📖 Sending read receipt for originalMessageID: \(originalMessageID)")
                multipeerConnection.sendReadReceipt(messageID: originalMessageID, to: peer)
                receiptsSent += 1
            }
        }
        print("📖 Marked \(markedAsRead) messages as read")
        print("📖 Sent \(receiptsSent) read receipts")
    }

    private func markNewMessagesAsRead() {
        print("📖 New message arrived, marking as read")
        sendReadReceipts()
    }
}

struct MessagesBubble: View {
    let message: Message
    @State private var selectedImageIndex: Int?
    @State private var carouselIndex: Int = 0

    var body: some View {
        HStack(alignment: .bottom, spacing: 8) {
            if message.isFromCurrentUser {
                Spacer()
                bubbleView
            } else {
                bubbleView
                Spacer()
            }
        }
        .padding(.horizontal, 4)
        .sheet(item: Binding(
            get: { selectedImageIndex.map { ImagePreviewItem(imageData: message.imageData ?? [], videoData: message.videoData, index: $0) } },
            set: { _ in selectedImageIndex = nil }
        )) { item in
            ImagePreviewView(item: item)
        }
    }

    private var bubbleView: some View {
        VStack(alignment: message.isFromCurrentUser ? .trailing : .leading, spacing: 2) {
            // Display media (images and videos) if available - use carousel style
            if let imageData = message.imageData, !imageData.isEmpty {
                let imageCount = imageData.count

                ZStack(alignment: message.isFromCurrentUser ? .topTrailing : .topLeading) {
                    // Carousel view for images
                    TabView(selection: $carouselIndex) {
                        ForEach(Array(imageData.enumerated()), id: \.offset) { index, data in
                            MessageImageView(data: data)
                                .tag(index)
                        }
                    }
                    .tabViewStyle(.page(indexDisplayMode: imageCount > 1 ? .automatic : .never))
                    .frame(height: 250)
                    .background(
                        RoundedRectangle(cornerRadius: 16)
                            .fill(message.isFromCurrentUser ? Color.blue : Color(.systemGray5))
                    )
                    .padding(8)

                    // Unread indicator for received images
                    if !message.isFromCurrentUser && !message.isRead {
                        Circle()
                            .fill(Color.red)
                            .frame(width: 10, height: 10)
                            .padding(12)
                    }
                }
                .onTapGesture {
                    // Open full-screen preview
                    selectedImageIndex = carouselIndex
                }
            } else if !message.text.isEmpty {
                // Text message
                HStack(spacing: 2) {
                    Text(message.text)
                        .font(.body)
                        .foregroundColor(message.isFromCurrentUser ? .white : .primary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(
                            RoundedRectangle(cornerRadius: 16)
                                .fill(message.isFromCurrentUser ? Color.blue : Color(.systemGray5))
                        )

                    if !message.isFromCurrentUser && !message.isRead {
                        Circle()
                            .fill(Color.red)
                            .frame(width: 8, height: 8)
                    }
                }
            }

            HStack(spacing: 2) {
                Text(formatTime(message.timestamp))
                    .font(.caption2)
                    .foregroundColor(.secondary)

                if !message.isFromCurrentUser && !message.isRead && message.imageData == nil {
                    Text("未读")
                        .font(.caption2)
                        .foregroundColor(.red)
                }

                if message.isFromCurrentUser {
                    if message.readReceipt {
                        Text("已读")
                            .font(.caption2)
                            .foregroundColor(.blue)
                    } else {
                        Text("未读")
                            .font(.caption2)
                            .foregroundColor(.gray)
                    }
                }
            }
        }
    }

    private func formatTime(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.timeStyle = .short
        return formatter.string(from: date)
    }

    private var totalMediaCount: Int {
        let imageCount = message.imageData?.count ?? 0
        let videoCount = message.videoData?.count ?? 0
        return imageCount + videoCount
    }

    private func saveVideoToTempFile(data: Data) -> URL? {
        let tempDir = FileManager.default.temporaryDirectory
        let fileName = UUID().uuidString + ".mp4"
        let fileURL = tempDir.appendingPathComponent(fileName)
        
        do {
            try data.write(to: fileURL)
            return fileURL
        } catch {
            print("❌ Failed to save video to temp file: \(error)")
            return nil
        }
    }
}

struct VideoPlayerView: View {
    let url: URL
    @State private var player: AVPlayer?

    var body: some View {
        VStack {
            if let player = player {
                VideoPlayer(player: player)
                    .onAppear {
                        player.play()
                    }
                    .onDisappear {
                        player.pause()
                    }
            } else {
                ProgressView()
                    .onAppear {
                        player = AVPlayer(url: url)
                    }
            }
        }
    }
}

struct ImagePreviewItem: Identifiable {
    let id = UUID()
    let imageData: [Data]
    let videoData: [Data]?
    let index: Int
}

struct ImagePreviewView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var scale: CGFloat = 1.0
    @State private var lastScale: CGFloat = 1.0
    @State private var offset: CGSize = .zero
    @State private var lastOffset: CGSize = .zero
    @State private var currentIndex: Int
    @State private var dragOffset: CGFloat = 0
    let item: ImagePreviewItem

    init(item: ImagePreviewItem) {
        self.item = item
        self._currentIndex = State(initialValue: item.index)
    }

    var body: some View {
        NavigationView {
            TabView(selection: $currentIndex) {
                // Display images first
                ForEach(Array(item.imageData.enumerated()), id: \.offset) { index, data in
                    if let image = UIImage(data: data) {
                        ZStack {
                            Color.black.ignoresSafeArea()

                            Image(uiImage: image)
                                .resizable()
                                .aspectRatio(contentMode: .fit)
                                .scaleEffect(scale)
                                .offset(offset)
                                .offset(y: dragOffset)
                                .gesture(
                                    // Priority: zoom gesture
                                    MagnificationGesture()
                                        .onChanged { value in
                                            let delta = value / lastScale
                                            lastScale = value
                                            scale *= delta
                                        }
                                        .onEnded { _ in
                                            withAnimation(.spring()) {
                                                scale = max(1.0, scale)
                                            }
                                            lastScale = 1.0
                                        }
                                )
                                .gesture(
                                    // Pan gesture - only when zoomed in
                                    DragGesture()
                                        .onChanged { value in
                                            if scale > 1.0 {
                                                offset = CGSize(
                                                    width: lastOffset.width + value.translation.width,
                                                    height: lastOffset.height + value.translation.height
                                                )
                                            }
                                        }
                                        .onEnded { _ in
                                            withAnimation(.spring()) {
                                                if scale > 1.0 {
                                                    lastOffset = offset
                                                } else {
                                                    offset = .zero
                                                    lastOffset = .zero
                                                }
                                            }
                                        }
                                )
                                .gesture(
                                    // Swipe down to dismiss - only when not zoomed in
                                    DragGesture()
                                        .onChanged { value in
                                            if scale == 1.0 {
                                                dragOffset = max(0, value.translation.height)
                                            }
                                        }
                                        .onEnded { value in
                                            if scale == 1.0 && dragOffset > 100 {
                                                dismiss()
                                            }
                                            withAnimation(.spring()) {
                                                dragOffset = 0
                                            }
                                        }
                                )
                                .onTapGesture(count: 2) {
                                    withAnimation(.spring()) {
                                        if scale > 1.0 {
                                            scale = 1.0
                                            offset = .zero
                                            lastOffset = .zero
                                        } else {
                                            scale = 2.0
                                        }
                                    }
                                }
                        }
                        .tag(index)
                    }
                }

                // Display videos after images
                if let videoData = item.videoData {
                    ForEach(Array(videoData.enumerated()), id: \.offset) { index, data in
                        if let url = saveVideoToTempFile(data: data) {
                            ZStack {
                                Color.black.ignoresSafeArea()

                                VideoPlayer(player: AVPlayer(url: url))
                                    .disabled(true)
                            }
                            .tag(item.imageData.count + index)
                        }
                    }
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .automatic))
            .indexViewStyle(.page(backgroundDisplayMode: .always))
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
    
    private func saveVideoToTempFile(data: Data) -> URL? {
        let tempDir = FileManager.default.temporaryDirectory
        let fileName = UUID().uuidString + ".mp4"
        let fileURL = tempDir.appendingPathComponent(fileName)
        
        do {
            try data.write(to: fileURL)
            return fileURL
        } catch {
            print("❌ Failed to save video to temp file: \(error)")
            return nil
        }
    }
}

// Component for displaying a single image in a message
struct MessageImageView: View {
    let data: Data

    var body: some View {
        if let image = UIImage(data: data) {
            Image(uiImage: image)
                .resizable()
                .aspectRatio(contentMode: .fit)
                .frame(maxWidth: 250, maxHeight: 250)
                .cornerRadius(12)
        } else {
            ProgressView()
                .frame(maxWidth: 250, maxHeight: 250)
        }
    }
}

#Preview {
    NavigationStack {
        ChatView(peer: Peer(id: "test", name: "测试设备"))
    }
    .modelContainer(for: [Peer.self, Message.self], inMemory: true)
}