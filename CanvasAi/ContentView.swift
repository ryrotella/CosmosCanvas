import SwiftUI

/// Root composition — ZStack layering all canvas elements
struct ContentView: View {
    @State private var viewModel = CanvasViewModel()
    @State private var promptExpanded = false
    @State private var showSettings = false
    @AppStorage("screenCaptureConsent") private var screenCaptureConsent = false

    var body: some View {
        ZStack {
            // Layer 1: Warm beige background
            Color.canvasBackground
                .ignoresSafeArea()

            // Layer 2: Warped perspective grid
            WarpedGridView()
                .ignoresSafeArea()

            // Layer 3: Infinite canvas (pan/zoom/drag + all canvas content)
            InfiniteCanvasView(viewModel: viewModel, promptExpanded: promptExpanded)

            // Layer 4: Ambient label (bottom center overlay)
            VStack {
                Spacer()
                AmbientLabelView(text: viewModel.ambientText)
                    .padding(.bottom, 60)
            }
            .allowsHitTesting(false)

            // Layer 5: Undo toast (when undo available)
            if let snapshot = viewModel.undoSnapshot {
                VStack {
                    Spacer()
                    UndoToastView(
                        reason: snapshot.reason,
                        onUndo: { viewModel.undoRearrange() }
                    )
                    .padding(.bottom, 100)
                }
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }

            // Layer 6: Card detail overlay (dimmed backdrop + detail modal)
            if viewModel.detailItem != nil {
                Color.black.opacity(0.3)
                    .ignoresSafeArea()
                    .onTapGesture {
                        withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
                            viewModel.detailItem = nil
                        }
                    }
                    .zIndex(50)
            }

            if let detailItem = viewModel.detailItem {
                CardDetailView(
                    itemId: detailItem.id,
                    connections: viewModel.connections,
                    items: viewModel.items,
                    onPrompt: { nodeId, question in
                        await viewModel.handleCardPrompt(nodeId: nodeId, question: question)
                    },
                    onUpdateContent: { nodeId, newContent in
                        viewModel.updateNodeContent(id: nodeId, content: newContent)
                    },
                    onDelete: { nodeId in
                        viewModel.deleteNode(id: nodeId)
                        withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
                            viewModel.detailItem = nil
                        }
                    },
                    onDismiss: {
                        withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
                            viewModel.detailItem = nil
                        }
                    }
                )
                .zIndex(51)
            }

            // Layer 7: Empty state glass card
            if viewModel.items.isEmpty {
                GlassCardView()
            }

            // Layer 8: Animated prompt bar (mouse-following circle → text input)
            AnimatedPromptBarView(
                onSubmit: { text in
                    viewModel.addNode(type: .text, content: text)
                },
                isExpanded: $promptExpanded
            )
            .zIndex(20)

            // Layer 9: Settings gear (top-left)
            VStack {
                HStack {
                    Button {
                        showSettings.toggle()
                    } label: {
                        Image(systemName: "gearshape")
                            .font(.system(size: 14))
                            .foregroundStyle(.primary.opacity(0.5))
                            .frame(width: 28, height: 28)
                            .background(Color.white.opacity(0.7))
                            .background(.thinMaterial)
                            .clipShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .popover(isPresented: $showSettings, arrowEdge: .bottom) {
                        SettingsPopoverView(
                            screenCaptureEnabled: $screenCaptureConsent,
                            onToggleScreenCapture: { enabled in
                                viewModel.setScreenCapture(enabled: enabled)
                            }
                        )
                    }
                    .padding(.leading, 16)
                    .padding(.top, 12)
                    Spacer()
                }
                Spacer()
            }
            .zIndex(25)
        }
        .animation(.spring(response: 0.35, dampingFraction: 0.8), value: promptExpanded)
        .animation(.spring(response: 0.35, dampingFraction: 0.8), value: viewModel.undoSnapshot != nil)
        .animation(.spring(response: 0.35, dampingFraction: 0.8), value: viewModel.items.isEmpty)
        .animation(.spring(response: 0.35, dampingFraction: 0.8), value: viewModel.detailItem?.id)
        .accessibilityIdentifier("contentView")
        .onAppear {
            viewModel.start()
            // Restore screen capture preference (only starts if user previously opted in)
            if screenCaptureConsent {
                viewModel.setScreenCapture(enabled: true)
            }
        }
    }
}

// MARK: - Settings Popover

struct SettingsPopoverView: View {
    @Binding var screenCaptureEnabled: Bool
    let onToggleScreenCapture: (Bool) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Privacy")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.primary)

            VStack(alignment: .leading, spacing: 8) {
                Toggle(isOn: $screenCaptureEnabled) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Context awareness")
                            .font(.system(size: 12, weight: .medium))
                        Text("Shares your active window title with the AI to provide contextual suggestions.")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .toggleStyle(.switch)
                .controlSize(.small)
                .onChange(of: screenCaptureEnabled) { _, newValue in
                    onToggleScreenCapture(newValue)
                }
            }
        }
        .padding(16)
        .frame(width: 280)
    }
}
