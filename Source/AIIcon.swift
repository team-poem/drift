import AppKit

// Lobe Icons 1.107.0, monochrome SVGs. See NOTICE for attribution.
enum AIIcon {
  static let files = [
    "Claude": "claude",
    "Codex": "codex",
    "Gemini": "gemini",
    "Cursor": "cursor",
    "OpenCode": "opencode",
    "Copilot": "githubcopilot",
    "ChatGPT": "openai",
    "DeepSeek": "deepseek",
    "Grok": "grok",
    "Qwen": "qwen",
    "Mistral": "mistral",
    "Perplexity": "perplexity",
    "Kimi": "kimi",
    "Llama": "meta",
    "Z.ai": "zai",
    "MiniMax": "minimax",
    "Doubao": "doubao",
    "Groq": "groq",
    "Ollama": "ollama",
    "HuggingFace": "huggingface",
    "Cohere": "cohere",
    "OpenRouter": "openrouter",
    "Windsurf": "windsurf",
    "Antigravity": "antigravity",
    "Gemma": "gemma",
    "Kiro": "kiro",
    "Cline": "cline",
    "Replit": "replit",
    "Trae": "trae",
  ]
  static let additional = files.keys.filter { name in
    !AIUsage.providers.contains { Allowance.key($0) == name }
  }.sorted()
  static func reportName(_ raw: String) -> String? {
    let key = raw.lowercased()
    switch key {
    case "openai", "gpt": return "ChatGPT"
    case "meta": return "Llama"
    case "zai", "glm": return "Z.ai"
    case "xai": return "Grok"
    default: return additional.first { $0.lowercased() == key }
    }
  }

  private static var cache = [String: NSImage]()
  static func image(_ name: String) -> NSImage? {
    guard let file = files[name] else { return nil }
    if let cached = cache[file] { return cached }
    guard let url = Bundle.main.url(forResource: file, withExtension: "svg", subdirectory: "AIIcons"),
      let image = NSImage(contentsOf: url) else { return nil }
    image.size = NSSize(width: 16, height: 16)
    image.isTemplate = true
    cache[file] = image
    return image
  }

  static func draw(_ name: String, in rect: CGRect, tint: NSColor = .black) {
    guard let ctx = NSGraphicsContext.current?.cgContext else { return }
    ctx.saveGState()
    defer { ctx.restoreGState() }
    if let logo = image(name) {
      ctx.beginTransparencyLayer(auxiliaryInfo: nil)
      logo.draw(in: rect, from: .zero, operation: .sourceOver, fraction: 1,
                respectFlipped: true, hints: [.interpolation: NSImageInterpolation.high.rawValue])
      ctx.setBlendMode(.sourceIn)
      tint.setFill()
      ctx.fill(rect)
      ctx.endTransparencyLayer()
    } else {
      tint.setFill()
      let dot = rect.width / 5
      for i in 0..<3 {
        ctx.fillEllipse(in: CGRect(x: rect.minX + CGFloat(i * 2) * dot, y: rect.midY - dot / 2,
                                   width: dot, height: dot))
      }
    }
  }
}
