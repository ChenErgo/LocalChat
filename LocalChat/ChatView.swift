//
//  ChatView.swift
//  LocalChat
//
//  Created by 陈二狗 on 2026/1/5.
//

import SwiftUI
import SwiftData

struct ChatView: View {
    let peer: Peer
    @Environment(\.modelContext) private var modelContext
    @StateObject private var multipeerConnection = MultipeerConnection.shared
    @State private var messageText = ""
    @FocusState private var isInputFocused: Bool
    @Query private var allMessages: [Message]

    private var messages: [Message] {
        allMessages.filter { $0.peerID == peer.id }
            .sorted { $0.timestamp < $1.timestamp }
    }

    private var messageList: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 4) {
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
                    if let lastMessage = messages.last {
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                            withAnimation(.easeInOut(duration: 0.2)) {
                                proxy.scrollTo("bottomSpacer", anchor: .bottom)
                            }
                        }
                    }
                }
                .onChange(of: messages.count) { _, _ in
                    if let lastMessage = messages.last {
                        DispatchQueue.main.async {
                            withAnimation(.easeInOut(duration: 0.2)) {
                                proxy.scrollTo("bottomSpacer", anchor: .bottom)
                            }
                        }
                    }
                }
            }
        }
    }

    private var messageInputView: some View {
        HStack(alignment: .bottom, spacing: 12) {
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
    }

    private func sendMessage() {
        guard !messageText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }

        multipeerConnection.send(message: messageText, to: peer)
        messageText = ""
        isInputFocused = false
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
    }

    private var bubbleView: some View {
        VStack(alignment: message.isFromCurrentUser ? .trailing : .leading, spacing: 2) {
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

            HStack(spacing: 2) {
                Text(formatTime(message.timestamp))
                    .font(.caption2)
                    .foregroundColor(.secondary)

                if !message.isFromCurrentUser && !message.isRead {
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
}

#Preview {
    NavigationStack {
        ChatView(peer: Peer(id: "test", name: "测试设备"))
    }
    .modelContainer(for: [Peer.self, Message.self], inMemory: true)
}