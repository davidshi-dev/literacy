import SwiftUI

extension View {
    /// Asks before a delete. An alert always shows both buttons. A confirmation dialog can show as a popover with no
    /// Cancel.
    func confirmDelete(_ title: String, message: String, isPresented: Binding<Bool>, confirm: String = "Delete",
                       perform: @escaping () -> Void) -> some View {
        alert(title, isPresented: isPresented) {
            Button(confirm, role: .destructive, action: perform)
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(message)
        }
    }

    func confirmDelete<Item>(_ title: String, message: String, confirm: String = "Delete", item: Binding<Item?>,
                             perform: @escaping () -> Void) -> some View {
        confirmDelete(title, message: message,
                      isPresented: Binding(get: { item.wrappedValue != nil }, set: { if !$0 { item.wrappedValue = nil } }), confirm: confirm,
                      perform: perform)
    }
}
