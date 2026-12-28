// Generates Terminal.app profiles (.terminal) from shared/palette.json. macOS only: the colors are
// archived NSColor objects, which build-terminal-themes.ps1 cannot write on Windows.
//   swift tools/build-terminal-app-profiles.swift [theme ...]      default: every theme in palette.json
// Writes two profiles per theme to macos/terminal:
//   RetroTerm-<Theme>.terminal   a normal shell
//   Claude-<Theme>.terminal      the same look, runs claude
// macos/install.sh adds them to Terminal. Terminal names an imported profile after the file.
import AppKit

let opacity: CGFloat = 0.70   // background only; lower = more see-through
let args = CommandLine.arguments
let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()

func fail(_ msg: String) -> Never { FileHandle.standardError.write((msg + "\n").data(using: .utf8)!); exit(1) }
func archive(_ o: Any) throws -> Data { try NSKeyedArchiver.archivedData(withRootObject: o, requiringSecureCoding: false) }
func color(_ hex: String, alpha: CGFloat = 1) throws -> Data {
  guard hex.count == 7, let v = Int(hex.dropFirst(), radix: 16) else { fail("Bad color: \(hex)") }
  return try archive(NSColor(srgbRed: CGFloat((v >> 16) & 255) / 255, green: CGFloat((v >> 8) & 255) / 255,
                             blue: CGFloat(v & 255) / 255, alpha: alpha))
}

guard let palette = try JSONSerialization.jsonObject(with: Data(contentsOf: root.appendingPathComponent("shared/palette.json"))) as? [String: Any]
else { fail("Could not read palette.json") }

// Same font as the other schemes; Menlo ships with macOS.
guard let font = NSFont(name: "Inconsolata", size: 16) ?? NSFont(name: "Inconsolata-Regular", size: 16) ?? NSFont(name: "Menlo-Regular", size: 14)
else { fail("No font found") }

let names = ["Black", "Red", "Green", "Yellow", "Blue", "Magenta", "Cyan", "White"]
for theme in args.count > 1 ? Array(args.dropFirst()) : palette.keys.filter({ !$0.hasPrefix("$") }).sorted() {
  guard let t = (palette[theme] as? [String: Any])?["terminal"] as? [String: Any],
        let ansi = t["ansi"] as? [String], ansi.count == 16,
        let bg = t["background"] as? String, let fg = t["foreground"] as? String,
        let cursor = t["cursor"] as? String, let selection = t["selection"] as? String
  else { fail("No usable terminal colors for theme '\(theme)' in palette.json") }

  var look: [String: Any] = [
    "type": "Window Settings", "ProfileCurrentVersion": 2.07,
    "BackgroundColor": try color(bg, alpha: opacity), "TextColor": try color(fg),
    "TextBoldColor": try color(t["bold"] as? String ?? ansi[10]),
    "CursorColor": try color(cursor), "SelectionColor": try color(selection),
    "Font": try archive(font), "FontAntialias": true,
    "columnCount": 120, "rowCount": 36,
  ]
  for i in 0..<16 { look["ANSI\(i < 8 ? "" : "Bright")\(names[i % 8])Color"] = try color(ansi[i]) }

  for (prefix, command) in [("RetroTerm", nil), ("Claude", "claude")] as [(String, String?)] {
    var p = look
    p["name"] = "\(prefix)-\(theme.capitalized)"
    if let command { p["CommandString"] = command; p["RunCommandAsShell"] = false }
    let out = root.appendingPathComponent("macos/terminal/\(prefix)-\(theme.capitalized).terminal")
    try PropertyListSerialization.data(fromPropertyList: p, format: .xml, options: 0).write(to: out)
    print("\(out.path) (font: \(font.fontName))")
  }
}
