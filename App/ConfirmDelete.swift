import SwiftUI

extension View {
    /// Asks before a delete with an alert that always shows both buttons. (A confirmation dialog can show as a popover
    /// with no Cancel, so the owner could not tell that tapping outside cancels.)
    func confirmDelete(_ title: String, message: String, isPresented: Binding<Bool>,
                       perform: @escaping () -> Void) -> some View {
        alert(title, isPresented: isPresented) {
            Button("Delete", role: .destructive, action: perform)
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(message)
        }
    }

    /// The same, asking while `item` is set; dismissing it clears `item`.
    func confirmDelete<Item>(_ title: String, message: String, item: Binding<Item?>,
                             perform: @escaping () -> Void) -> some View {
        confirmDelete(title, message: message,
                      isPresented: Binding(get: { item.wrappedValue != nil }, set: { if !$0 { item.wrappedValue = nil } }),
                      perform: perform)
    }
}
