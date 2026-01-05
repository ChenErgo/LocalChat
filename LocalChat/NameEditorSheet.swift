//
//  NameEditorSheet.swift
//  LocalChat
//
//  Created by 陈二狗 on 2026/1/5.
//

import SwiftUI

struct NameEditorSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var name: String
    let currentName: String?
    let onSave: (String) -> Void
    
    init(currentName: String?, onSave: @escaping (String) -> Void) {
        self._name = State(initialValue: currentName ?? "")
        self.currentName = currentName
        self.onSave = onSave
    }
    
    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("自定义名称", text: $name)
                        .textInputAutocapitalization(.words)
                    
                    if name.isEmpty {
                        Text("留空则使用系统默认名称")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                } header: {
                    Text("设备名称")
                } footer: {
                    Text("其他设备将看到您设置的名称")
                }
                
                Section {
                    Button(action: {
                        onSave(name)
                        dismiss()
                    }) {
                        Text("保存")
                            .frame(maxWidth: .infinity)
                            .foregroundColor(.blue)
                    }
                    .disabled(name == currentName)
                }
            }
            .navigationTitle("修改名称")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("取消") {
                        dismiss()
                    }
                }
            }
        }
    }
}

#Preview {
    NameEditorSheet(currentName: "我的设备") { newName in
        print("Saved: \(newName)")
    }
}