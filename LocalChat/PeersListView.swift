//
//  PeersListView.swift
//  LocalChat
//
//  Created by 陈二狗 on 2026/1/5.
//

import SwiftUI
import SwiftData

struct PeersListView: View {
    @Environment(\.modelContext) private var modelContext
    @StateObject private var multipeerConnection = MultipeerConnection.shared
    @State private var selectedPeer: Peer?
    @State private var showingSettings = false
    @Query private var messages: [Message]

    var body: some View {
        NavigationSplitView {
            List {
                ForEach(multipeerConnection.peers.filter { $0.isConnected }, id: \.id) { peer in
                    NavigationLink(value: peer) {
                        MessagesStyleRow(peer: peer)
                    }
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle("信息")
            .navigationDestination(for: Peer.self) { peer in
                ChatView(peer: peer)
            }
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    HStack(spacing: 16) {
                        Button(action: {
                            multipeerConnection.restart()
                        }) {
                            Image(systemName: "arrow.clockwise")
                                .foregroundColor(.blue)
                        }
                        
                        Button(action: { showingSettings = true }) {
                            Image(systemName: "ellipsis.circle")
                                .foregroundColor(.blue)
                        }
                    }
                }
            }
            .overlay(alignment: .bottom) {
                let onlineCount = multipeerConnection.peers.filter { $0.isConnected }.count
                if onlineCount > 0 {
                    HStack(spacing: 8) {
                        Circle()
                            .fill(Color.green)
                            .frame(width: 8, height: 8)
                        
                        Text("\(onlineCount) 个设备在线")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                    .background(
                        Capsule()
                            .fill(Color(.systemBackground))
                            .shadow(color: .black.opacity(0.1), radius: 4, y: 2)
                    )
                    .padding(.bottom, 20)
                }
            }
            .overlay {
                if multipeerConnection.peers.filter({ $0.isConnected }).isEmpty {
                    ContentUnavailableView(
                        "没有发现附近的设备",
                        systemImage: "antenna.radiowaves.left.and.right",
                        description: Text("请确保其他设备已开启LocalChat并处于同一网络\n点击右上角刷新按钮重新搜索")
                    )
                }
            }
        } detail: {
            if let selectedPeer = selectedPeer {
                ChatView(peer: selectedPeer)
            } else {
                ChatPlaceholderView()
            }
        }
        .sheet(isPresented: $showingSettings) {
            SettingsView()
        }
        .onAppear {
            setupConnection()
        }
    }

    private func setupConnection() {
        multipeerConnection.setup(with: modelContext, username: UIDevice.current.name)
        multipeerConnection.startBrowsing()
        multipeerConnection.startAdvertising()
        
        // Monitor changes to peers array
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
            print("📊 Current peers in list: \(multipeerConnection.peers.map { "\($0.name) (\($0.isConnected ? "online" : "offline"))" })")
            multipeerConnection.debugPrintMessages()
        }
    }
}

struct MessagesStyleRow: View {
    let peer: Peer
    @Environment(\.modelContext) private var modelContext

    private var initials: String {
        String(peer.name.prefix(1)).uppercased()
    }

    private var avatarColor: Color {
        let colors: [Color] = [
            .red, .orange, .yellow, .green, .cyan,
            .blue, .purple, .pink, .indigo, .teal
        ]
        let index = abs(peer.name.hashValue) % colors.count
        return colors[index]
    }

    var body: some View {
        HStack(spacing: 16) {
            ZStack(alignment: .topTrailing) {
                if let avatarImage = peer.avatarImage {
                    Image(uiImage: avatarImage)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                        .frame(width: 56, height: 56)
                        .clipShape(Circle())
                        .overlay(
                            Circle()
                                .stroke(Color(.systemBackground), lineWidth: 2)
                        )
                } else {
                    Circle()
                        .fill(avatarColor)
                        .frame(width: 56, height: 56)
                        .overlay(
                            Text(initials)
                                .font(.title2)
                                .fontWeight(.semibold)
                                .foregroundColor(.white)
                        )
                        .overlay(
                            Circle()
                                .stroke(Color(.systemBackground), lineWidth: 2)
                        )
                }

                UnreadBadge(peerID: peer.id)
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(peer.name)
                    .font(.body)
                    .fontWeight(peer.isConnected ? .semibold : .regular)
                    .foregroundColor(.primary)

                Text(peer.isConnected ? "在线" : "离线")
                    .font(.caption)
                    .foregroundColor(peer.isConnected ? .green : .secondary)
            }

            Spacer()
        }
        .contentShape(Rectangle())
    }
}

struct UnreadBadge: View {
    let peerID: String
    @Environment(\.modelContext) private var modelContext
    @Query private var messages: [Message]
    
    var unreadCount: Int {
        messages.filter { $0.peerID == peerID && !$0.isRead }.count
    }
    
    var body: some View {
        if unreadCount > 0 {
            ZStack {
                Circle()
                    .fill(Color.red)
                    .frame(width: 24, height: 24)
                Text("\(unreadCount)")
                    .font(.caption2)
                    .fontWeight(.bold)
                    .foregroundColor(.white)
            }
            .offset(x: 8, y: -8)
        }
    }
}

struct ChatPlaceholderView: View {
    var body: some View {
        VStack(spacing: 20) {
            Image(systemName: "message.badge")
                .font(.system(size: 60))
                .foregroundColor(.gray.opacity(0.3))

            Text("选择一个联系人开始聊天")
                .font(.headline)
                .foregroundColor(.secondary)
        }
    }
}

#Preview {
    PeersListView()
        .modelContainer(for: [Peer.self, Message.self], inMemory: true)
}