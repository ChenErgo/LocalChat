//
//  DebugView.swift
//  LocalChat
//
//  Created by 陈二狗 on 2026/1/5.
//

import SwiftUI

struct DebugView: View {
    @StateObject private var multipeerConnection = MultipeerConnection.shared

    var body: some View {
        List {
            Section {
                HStack {
                    Text("设备名称")
                    Spacer()
                    Text(UIDevice.current.name)
                        .foregroundColor(.secondary)
                }

                HStack {
                    Text("设备ID")
                    Spacer()
                    Text(UIDevice.current.identifierForVendor?.uuidString ?? "N/A")
                        .foregroundColor(.secondary)
                        .font(.caption)
                }
            } header: {
                Text("设备信息")
            }

            Section {
                HStack {
                    Text("在线设备数")
                    Spacer()
                    Text("\(multipeerConnection.peers.count)")
                        .foregroundColor(.blue)
                }

                ForEach(multipeerConnection.peers, id: \.id) { peer in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(peer.name)
                                .font(.headline)
                            Spacer()
                            Circle()
                                .fill(peer.isConnected ? Color.green : Color.red)
                                .frame(width: 8, height: 8)
                        }
                        Text("ID: \(peer.id)")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                }
            } header: {
                Text("发现的设备")
            }

            Section {
                Button("重新开始搜索") {
                    multipeerConnection.startBrowsing()
                    multipeerConnection.startAdvertising()
                }

                Button("停止搜索") {
                    multipeerConnection.stop()
                }
            } header: {
                Text("控制")
            }
        }
        .navigationTitle("调试信息")
    }
}

#Preview {
    NavigationStack {
        DebugView()
    }
}