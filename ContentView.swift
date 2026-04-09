import SwiftUI
import FoundationModels

// MARK: - Native Preview Schema (JSON-like Generable structure)

@Generable
public struct VibeComponent: Identifiable {
    public let id: String
    @Guide(.anyOf(["text", "button", "vstack", "hstack", "symbol", "spacer", "glass_panel"]))
    public let type: String
    @Guide(description: "Text content, button label, or SF Symbol name")
    public let value: String?
    @Guide(description: "Optional color grouping tint (e.g., 'blue', 'purple', 'green', 'black', 'white', 'orange')")
    public let tintColor: String?
    @Guide(description: "Recursively nest UI components here")
    public let children: [VibeComponent]?
}

@Generable
public struct VibeResponse {
    @Guide(description: "Conversational response discussing what you built or changed.")
    public let message: String
    @Guide(description: "Raw Swift 6 valid code implementation of the UI.")
    public let swiftCode: String
    @Guide(description: "A structural representation that maps closely to the code for live native rendering.")
    public let uiTree: VibeComponent
}

// MARK: - Chat Models & Engine

public enum MessageRole {
    case user
    case ai
}

public struct ChatMessage: Identifiable {
    public let id = UUID()
    public let role: MessageRole
    public let content: String
    public var generatedCode: String?
    public var previewTree: VibeComponent?
}

@MainActor
@Observable
class VibeEngine {
    var messages: [ChatMessage] = []
    var currentPrompt: String = ""
    var isGenerating: Bool = false
    var activePreviewTree: VibeComponent? = nil
    var activePreviewCode: String? = nil
    
    // Natively persists multi-turn transcript automatically
    private var session = LanguageModelSession {
        """
        You are VibeCoder, an elite Swift 6 and iOS 26 developer agent.
        The user wants to iteratively build native apps.
        With every turn, provide the AI message, the exact Swift 6 code, and the structural component tree.
        Utilize Liquid Glass (e.g. glass_panel type or .glassEffect in code) to make the UI look stunning.
        Ensure IDs in the `VibeComponent` tree are completely unique UUIDs.
        """
    }
    
    func sendInteraction() async {
        guard !currentPrompt.isEmpty else { return }
        let promptToProcess = currentPrompt
        currentPrompt = ""
        
        // Add user interaction to chat
        withAnimation(.snappy) {
            messages.append(ChatMessage(role: .user, content: promptToProcess))
        }
        
        guard SystemLanguageModel.default.isAvailable else {
            addMockAIResponse(for: promptToProcess)
            return
        }
        
        isGenerating = true
        defer { isGenerating = false }
        
        do {
            let result = try await session.respond(
                to: promptToProcess,
                generating: VibeResponse.self
            ).content
            
            activePreviewTree = result.uiTree
            activePreviewCode = result.swiftCode
            
            withAnimation(.snappy(duration: 0.6, extraBounce: 0.2)) {
                let aiResponse = ChatMessage(
                    role: .ai,
                    content: result.message,
                    generatedCode: result.swiftCode,
                    previewTree: result.uiTree
                )
                messages.append(aiResponse)
            }
        } catch {
            print("System Generative Error:", error.localizedDescription)
            addMockAIResponse(for: promptToProcess)
        }
    }
    
    private func addMockAIResponse(for prompt: String) {
        isGenerating = false
        // Placeholder preview if no active Model is available
        let mockTree = VibeComponent(
            id: UUID().uuidString,
            type: "vstack", value: nil, tintColor: nil,
            children: [
                VibeComponent(id: UUID().uuidString, type: "symbol", value: "cpu", tintColor: "purple", children: nil),
                VibeComponent(id: UUID().uuidString, type: "text", value: "Apple Intelligence Offline", tintColor: "primary", children: nil),
                VibeComponent(id: UUID().uuidString, type: "button", value: prompt, tintColor: "blue", children: nil)
            ]
        )
        
        let aiMsg = ChatMessage(role: .ai, content: "Apple Intelligence seems inactive, so I mocked a rapid structural component for '\(prompt)'.", generatedCode: "VStack {\n   Image(systemName: \"cpu\")\n   Text(\"Offline\")\n   Button(\"\(prompt)\") {}\n}", previewTree: mockTree)
        
        activePreviewTree = mockTree
        activePreviewCode = aiMsg.generatedCode
        
        withAnimation {
            messages.append(aiMsg)
        }
    }
}

// MARK: - Native Recursive Renderer

struct VibeRenderer: View {
    let component: VibeComponent
    @Namespace private var renderNamespace
    
    var body: some View {
        switch component.type.lowercased() {
        case "text":
            Text(component.value ?? "")
                .font(.body.weight(.medium))
                .foregroundStyle(parseColor(component.tintColor))
        case "button":
            Button(component.value ?? "Button") {}
                .buttonStyle(.glassProminent)
                .buttonBorderShape(.capsule)
                .tint(parseColor(component.tintColor))
        case "symbol":
            Image(systemName: component.value ?? "star.fill")
                .font(.title2)
                .foregroundStyle(parseColor(component.tintColor))
        case "spacer":
            Spacer(minLength: 16)
        case "vstack":
            VStack(spacing: 16) {
                if let children = component.children {
                    ForEach(children) { child in
                        VibeRenderer(component: child)
                    }
                }
            }
        case "hstack":
            HStack(spacing: 16) {
                if let children = component.children {
                    ForEach(children) { child in
                        VibeRenderer(component: child)
                    }
                }
            }
        case "glass_panel":
            GlassEffectContainer {
                VStack {
                    if let children = component.children {
                        ForEach(children) { child in
                            VibeRenderer(component: child)
                        }
                    }
                }
                .padding(24)
                .glassEffect(.regular.tint(parseColor(component.tintColor).opacity(0.8)), in: .rect(cornerRadius: .containerConcentric))
            }
        default:
            Text("Unknown Node: \(component.type)")
                .foregroundStyle(.red)
        }
    }
    
    private func parseColor(_ colorString: String?) -> Color {
        guard let colorString = colorString?.lowercased() else { return .primary }
        switch colorString {
        case "blue": return .blue
        case "purple": return .purple
        case "green": return .green
        case "orange": return .orange
        case "black": return .black
        case "white": return .white
        case "red": return .red
        case "indigo": return .indigo
        case "mint": return .mint
        default: return .primary
        }
    }
}

// MARK: - Main Application View

public struct ContentView: View {
    @State private var engine = VibeEngine()
    @State private var selectedTab = 0
    
    public init() {}
    
    public var body: some View {
        TabView(selection: $selectedTab) {
            Tab("Chat & Build", systemImage: "sparkles.tv", value: 0) {
                VibeChatUI(engine: engine, navigateToPreview: {
                    selectedTab = 1
                })
            }
            Tab("Live Preview", systemImage: "play.display", value: 1) {
                VibePreviewEngine(engine: engine)
            }
            Tab("Community", systemImage: "globe.desk", value: 2) {
                VibeCommunity()
            }
        }
        .tabBarMinimizeBehavior(.onScrollDown)
        .tint(.purple)
        .background(Color.white)
    }
}

// MARK: - Chat UI Interface

struct VibeChatUI: View {
    var engine: VibeEngine
    var navigateToPreview: () -> Void
    @Namespace private var glassUID
    
    var body: some View {
        NavigationStack {
            ZStack {
                Color.white.ignoresSafeArea()
                PixelFormingView()
                
                ScrollViewReader { proxy in
                    ScrollView {
                        VStack(spacing: 20) {
                            if engine.messages.isEmpty {
                                EmptyStateVibe()
                                    .padding(.top, 100)
                            } else {
                                ForEach(engine.messages) { message in
                                    ChatBubble(message: message, navigateToPreview: navigateToPreview)
                                        .id(message.id)
                                }
                                
                                if engine.isGenerating {
                                    HStack {
                                        Image(systemName: "sparkles")
                                            .symbolEffect(.pulse.byLayer)
                                            .padding()
                                            .glassEffect(.regular, in: .circle)
                                        Spacer()
                                    }
                                    .padding(.leading)
                                    .id("typingIndicator")
                                }
                            }
                        }
                        .padding()
                        .padding(.bottom, 140) // Clearance for 100px input
                    }
                    .scrollIndicators(.hidden)
                    .onChange(of: engine.messages.count) { _ in
                        withAnimation {
                            if let last = engine.messages.last {
                                proxy.scrollTo(last.id, anchor: .bottom)
                            }
                        }
                    }
                    .onChange(of: engine.isGenerating) { _ in
                        if engine.isGenerating {
                            withAnimation { proxy.scrollTo("typingIndicator", anchor: .bottom) }
                        }
                    }
                }
            }
            .navigationTitle("Vibe Agent")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(.hidden, for: .navigationBar)
            .safeAreaInset(edge: .bottom) {
                FloatingChatInput(engine: engine, namespace: glassUID)
            }
        }
    }
}

// MARK: - Chat Bubble Component

struct ChatBubble: View {
    let message: ChatMessage
    let navigateToPreview: () -> Void
    
    var body: some View {
        HStack(alignment: .bottom) {
            if message.role == .user {
                Spacer(minLength: 40)
                Text(message.content)
                    .padding(16)
                    .foregroundStyle(.white)
                    .background(Color.purple)
                    .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            } else {
                VStack(alignment: .leading, spacing: 12) {
                    Text(message.content)
                        .foregroundStyle(.primary)
                    
                    if let code = message.generatedCode {
                        ScrollView(.horizontal) {
                            Text(code)
                                .font(.system(.footnote, design: .monospaced))
                                .padding()
                                .foregroundStyle(.green)
                                .background(Color.black.opacity(0.85))
                                .clipShape(RoundedRectangle(cornerRadius: 12))
                        }
                        .scrollIndicators(.hidden)
                        
                        Button {
                            navigateToPreview()
                        } label: {
                            Label("Run Live Preview", systemImage: "play.fill")
                                .padding(.horizontal, 8)
                        }
                        .buttonStyle(.glass)
                        .buttonBorderShape(.capsule)
                        .tint(.indigo)
                    }
                }
                .padding(16)
                .glassEffect(.regular.tint(.gray.opacity(0.1)), in: .rect(cornerRadius: 20, style: .continuous))
                Spacer(minLength: 40)
            }
        }
    }
}

// MARK: - Floating Chat Input

struct FloatingChatInput: View {
    @Bindable var engine: VibeEngine
    var namespace: Namespace.ID
    
    var body: some View {
        GlassEffectContainer(spacing: 16) {
            HStack(spacing: 12) {
                TextField("Message the AI...", text: $engine.currentPrompt, axis: .vertical)
                    .lineLimit(1...2)
                    .font(.body.weight(.medium))
                    .padding(.horizontal, 20)
                    .padding(.vertical, 14)
                    .glassEffect(.regular.tint(.white.opacity(0.85)), in: .capsule)
                    .glassEffectID("chatInput", in: namespace)
                
                Button {
                    Task { await engine.sendInteraction() }
                } label: {
                    Image(systemName: "arrow.up.circle.fill")
                        .font(.system(size: 32, weight: .bold))
                }
                .buttonStyle(.glassProminent)
                .buttonBorderShape(.circle)
                .tint(.purple)
                .disabled(engine.currentPrompt.isEmpty && !engine.isGenerating)
                .glassEffectID("sendChat", in: namespace)
            }
            .frame(height: 100) // Explicit 100px requirement maintained
            .padding(.horizontal, 20)
        }
    }
}

// MARK: - Native Preview Renderer Tab

struct VibePreviewEngine: View {
    var engine: VibeEngine
    
    var body: some View {
        NavigationStack {
            ZStack {
                Color(uiColor: .systemGroupedBackground).ignoresSafeArea()
                
                if let tree = engine.activePreviewTree {
                    ScrollView {
                        VStack {
                            VibeRenderer(component: tree)
                                .animation(.bouncy, value: tree.id)
                        }
                        .padding()
                        .frame(maxWidth: .infinity, alignment: .center)
                    }
                } else {
                    ContentUnavailableView(
                        "No Preview Available",
                        systemImage: "wand.and.stars.inverse",
                        description: Text("Chat with the agent to generate your first live Native Component.")
                    )
                }
            }
            .navigationTitle("Live Device Preview")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if engine.activePreviewCode != nil {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("Copy Code", systemImage: "doc.on.doc") {
                            // In real environment, this copies engine.activePreviewCode to pasteboard
                        }
                        .buttonStyle(.glass)
                    }
                }
            }
        }
    }
}


// MARK: - Legacy Views Repurposed

struct EmptyStateVibe: View {
    var body: some View {
        VStack(spacing: 20) {
            Image(systemName: "sparkles.rectangle.stack.fill")
                .font(.system(size: 70))
                .foregroundStyle(LinearGradient(colors: [.purple, .indigo], startPoint: .topLeading, endPoint: .bottomTrailing))
                .symbolEffect(.bounce.up, options: .repeating)
            
            Text("Continuous Agent Linked")
                .font(.title2.bold())
            
            Text("Chat with VibeCoder to craft Native Apps.\nAsk for tweaks, styles, or new interactive components.")
                .font(.subheadline)
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
        }
        .padding(32)
        .glassEffect(.regular.tint(.white.opacity(0.6)), in: .rect(cornerRadius: .containerConcentric))
    }
}

struct VibeCommunity: View {
    var body: some View {
        NavigationStack {
            ZStack {
                Color.white.ignoresSafeArea()
                PixelFormingView()
                
                VStack(spacing: 20) {
                    Image(systemName: "globe.desk")
                        .font(.system(size: 60))
                        .foregroundStyle(.purple.gradient)
                    Text("The Hive Mind")
                        .font(.title2.bold())
                }
                .padding(40)
                .glassEffect(.regular.tint(.white.opacity(0.8)), in: .rect(cornerRadius: .containerConcentric))
            }
            .navigationTitle("Community")
        }
    }
}

struct PixelFormingView: View {
    var body: some View {
        TimelineView(.animation) { timeline in
            Canvas { context, size in
                let time = timeline.date.timeIntervalSinceReferenceDate
                let resolution: CGFloat = 16
                let cols = Int(size.width / resolution) + 1
                let rows = Int(size.height / resolution) + 1
                let f1_x = (sin(time * 0.4) * 0.3 + 0.5) * size.width
                let f1_y = (cos(time * 0.6) * 0.4 + 0.5) * size.height
                let f2_x = (cos(time * 0.3) * 0.4 + 0.5) * size.width
                let f2_y = (sin(time * 0.5) * 0.3 + 0.5) * size.height
                for col in 0..<cols {
                    for row in 0..<rows {
                        let px = CGFloat(col) * resolution
                        let py = CGFloat(row) * resolution
                        let d1 = sqrt(pow(px - f1_x, 2) + pow(py - f1_y, 2))
                        let d2 = sqrt(pow(px - f2_x, 2) + pow(py - f2_y, 2))
                        let field = (150 / (d1 + 1)) + (120 / (d2 + 1)) + sin(time * 1.5 + Double(row)*0.1) * 0.15
                        if field > 0.5 {
                            let alpha = min(max((field - 0.5) * 1.8, 0), 1.0)
                            let tint = (col + row) % 3 == 0 ? Color.indigo : Color.purple
                            let rect = CGRect(x: px, y: py, width: resolution - 4, height: resolution - 4)
                            context.fill(Path(roundedRect: rect, cornerRadius: 2), with: .color(tint.opacity(alpha * 0.15)))
                        }
                    }
                }
            }
        }
        .allowsHitTesting(false)
        .ignoresSafeArea()
    }
}
