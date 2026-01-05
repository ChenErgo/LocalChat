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
            // When new messages arrive while viewing the chat, mark them as read immediately
            markNewMessagesAsRead()
        }
    }

    private var messageList: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 8) {
                    ForEach(messages) { message in
                        MessagesBubble(message: message)
                            .id(message.id)
                            .onTapGesture {
                                markAsRead(message)
                            }
                    }
                }
                .padding()
            }
            .background(Color(.systemGroupedBackground))
            .onChange(of: messages.count) { _, _ in
                if let lastMessage = messages.last {
                    DispatchQueue.main.async {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            proxy.scrollTo(lastMessage.id, anchor: .bottom)
                        }
                    }
                }
            }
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

        // Send read receipt for all unread messages from this peer
        var markedAsRead = 0
        var receiptsSent = 0
        for message in messages where !message.isFromCurrentUser && !message.isRead {
            message.isRead = true
            try? modelContext.save()
            markedAsRead += 1

            // Send read receipt to the sender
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

    private func sendMessage() {
        guard !messageText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }

        multipeerConnection.send(message: messageText, to: peer)
        messageText = ""
        isInputFocused = false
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
        VStack(alignment: message.isFromCurrentUser ? .trailing : .leading, spacing: 4) {
            HStack(spacing: 4) {
                Text(message.text)
                    .font(.body)
                    .foregroundColor(message.isFromCurrentUser ? .white : .primary)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(
                        RoundedRectangle(cornerRadius: 18)
                            .fill(message.isFromCurrentUser ? Color.blue : Color(.systemGray5))
                    )

                // 显示未读标识（仅对方发来的未读消息）
                if !message.isFromCurrentUser && !message.isRead {
                    Circle()
                        .fill(Color.red)
                        .frame(width: 8, height: 8)
                }
            }

            HStack(spacing: 4) {
                Text(formatTime(message.timestamp))
                    .font(.caption2)
                    .foregroundColor(.secondary)

                // 对方发来的未读消息
                if !message.isFromCurrentUser && !message.isRead {
                    Text("未读")
                        .font(.caption2)
                        .foregroundColor(.red)
                }

                // 我发送的消息的已读状态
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