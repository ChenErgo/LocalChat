//
//  SettingsView.swift
//  LocalChat
//
//  Created by 陈二狗 on 2026/1/5.
//

import SwiftUI

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var username: String = UIDevice.current.name

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack {
                        Text("设备名称")
                        Spacer()
                        TextField("输入名称", text: $username)
                            .textFieldStyle(.roundedBorder)
                            .frame(width: 150)
                            .multilineTextAlignment(.trailing)
                    }
                } header: {
                    Text("个人信息")
                } footer: {
                    Text("其他设备将通过此名称识别您")
                }

                Section {
                    HStack {
                        Image(systemName: "antenna.radiowaves.left.and.right")
                            .foregroundColor(.blue)
                        Text("服务状态")
                        Spacer()
                        Text("运行中")
                            .foregroundColor(.green)
                            .font(.caption)
                    }

                    HStack {
                        Image(systemName: "network")
                            .foregroundColor(.blue)
                        Text("服务类型")
                        Spacer()
                        Text("localchat")
                            .foregroundColor(.secondary)
                            .font(.caption)
                    }

                    NavigationLink(destination: DebugView()) {
                        HStack {
                            Image(systemName: "ladybug")
                                .foregroundColor(.blue)
                            Text("调试信息")
                            Spacer()
                            Image(systemName: "chevron.right")
                                .foregroundColor(.secondary)
                                .font(.caption)
                        }
                    }
                } header: {
                    Text("连接信息")
                }
            }
            .navigationTitle("设置")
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
}

#Preview {
    SettingsView()
}