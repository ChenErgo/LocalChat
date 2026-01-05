//
//  SettingsView.swift
//  LocalChat
//
//  Created by 陈二狗 on 2026/1/5.
//

import SwiftUI
import SwiftData
import UIKit

struct SettingsView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @StateObject private var multipeerConnection = MultipeerConnection.shared
    @State private var showingDebug = false
    @State private var showingNameEditor = false
    @State private var showingAvatarEditor = false
    @State private var customName: String = ""
    @State private var refreshID = UUID()

    var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack(spacing: 16) {
                        // Avatar
                        Button(action: { showingAvatarEditor = true }) {
                            ZStack {
                                if let avatarImage = currentProfile.avatarImage {
                                    Image(uiImage: avatarImage)
                                        .resizable()
                                        .aspectRatio(contentMode: .fill)
                                        .frame(width: 60, height: 60)
                                        .clipShape(Circle())
                                } else {
                                    Circle()
                                        .fill(Color(.systemGray5))
                                        .frame(width: 60, height: 60)
                                        .overlay(
                                            Image(systemName: "person.crop.circle")
                                                .font(.system(size: 30))
                                                .foregroundColor(.gray)
                                        )
                                }

                                Image(systemName: "camera.circle.fill")
                                    .font(.system(size: 24))
                                    .foregroundColor(.blue)
                                    .offset(x: 20, y: 20)
                            }
                        }

                        VStack(alignment: .leading, spacing: 4) {
                            Text(currentProfile.displayName)
                                .font(.headline)

                            Text(currentProfile.deviceName)
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                    }
                    .padding(.vertical, 8)
                } header: {
                    Text("个人资料")
                }

                Section {
                    Button(action: {
                        customName = currentProfile.customName ?? ""
                        showingNameEditor = true
                    }) {
                        HStack {
                            Text("自定义名称")
                            Spacer()
                            if let customName = currentProfile.customName {
                                Text(customName)
                                    .foregroundColor(.blue)
                            } else {
                                Text("未设置")
                                    .foregroundColor(.secondary)
                            }
                        }
                    }
                } header: {
                    Text("设备信息")
                }

                Section {
                    Button(action: { showingDebug = true }) {
                        HStack {
                            Text("调试信息")
                            Spacer()
                            Image(systemName: "chevron.right")
                                .foregroundColor(.secondary)
                        }
                    }
                } header: {
                    Text("开发")
                }
            }
            .navigationTitle("设置")
            .sheet(isPresented: $showingDebug) {
                DebugView()
            }
            .sheet(isPresented: $showingNameEditor) {
                NameEditorSheet(
                    currentName: currentProfile.customName,
                    onSave: { newName in
                        saveCustomName(newName)
                    }
                )
            }
            .sheet(isPresented: $showingAvatarEditor) {
                AvatarEditorSheet {
                    refreshID = UUID()
                }
            }
            .onAppear {
                ensureProfileExists()
            }
            .id(refreshID)
        }
    }
    
    private var currentProfile: UserProfile {
        // Always fetch from SwiftData to ensure we have the correct object
        let descriptor = FetchDescriptor<UserProfile>()
        if let profile = try? modelContext.fetch(descriptor).first {
            return profile
        }
        
        // Create new profile if none exists
        let newProfile = UserProfile()
        modelContext.insert(newProfile)
        _ = try? modelContext.save()
        return newProfile
    }
    
    private func ensureProfileExists() {
        let descriptor = FetchDescriptor<UserProfile>()
        let profiles = try? modelContext.fetch(descriptor)
        if profiles == nil || profiles!.isEmpty {
            let newProfile = UserProfile()
            modelContext.insert(newProfile)
            _ = try? modelContext.save()
        }
    }
    
    private func saveCustomName(_ name: String) {
        print("💾 Saving custom name: \(name)")
        
        currentProfile.customName = name.isEmpty ? nil : name
        _ = try? modelContext.save()
        
        print("✅ Custom name saved: \(currentProfile.displayName)")
        
        // Force UI refresh
        refreshID = UUID()
        
        // Broadcast name change to all connected peers
        let message = NameChangeMessage(
            newName: currentProfile.displayName,
            deviceID: MultipeerConnection.shared.myUniqueID,
            timestamp: Date()
        )
        
        print("📢 Broadcasting name change: \(currentProfile.displayName)")
        multipeerConnection.broadcastNameChange(message)
        
        // Restart connection with new name
        multipeerConnection.restart()
    }
}

#Preview {
    SettingsView()
}