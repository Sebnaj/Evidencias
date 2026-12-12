import SwiftUI
import AppKit
import UniformTypeIdentifiers

struct Problem: LocalizedError {
    let message: String
    var errorDescription: String? { message }
}

struct Entry: Identifiable {
    let id = UUID()
    let student: String
    let source: String
    let output: String
    let url: URL?
    let member: String?
}
struct Scan {
    let rows: [Entry]
    let missing: [String]
    let wrapper: String?
}
struct Outcome {
    var copied = 0
    var skipped = 0
    var errors: [String] = []
}
struct Notice: Identifiable {
    let id = UUID()
    let title: String
    let message: String
}

enum Organizer {
    static let fm = FileManager.default
    static func sorted(_ values: [String]) -> [String] {
        values.sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }
    static func student(_ folder: String) -> String {
        let parts = folder.components(separatedBy: " - ")
        return (parts.count > 1 ? parts[1] : folder)
            .split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
    }
    static func safeName(_ value: String) -> Bool {
        !value.isEmpty && !value.contains("/") && !value.contains(":") &&
        !value.unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0) })
    }
    static func runUnzip(_ args: [String], output: URL? = nil) throws -> Data {
        let temp = fm.temporaryDirectory.appendingPathComponent("organizador-" + UUID().uuidString, isDirectory: true)
        try fm.createDirectory(at: temp, withIntermediateDirectories: false)
        defer { try? fm.removeItem(at: temp) }
        let stdout = output ?? temp.appendingPathComponent("out")
        let stderr = temp.appendingPathComponent("err")
        guard fm.createFile(atPath: stdout.path, contents: nil),
              fm.createFile(atPath: stderr.path, contents: nil) else {
            throw Problem(message: "No se pudo crear el archivo temporal.")
        }
        let out = try FileHandle(forWritingTo: stdout)
        let err = try FileHandle(forWritingTo: stderr)
        defer { try? out.close(); try? err.close() }
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/unzip")
        p.arguments = args
        p.standardOutput = out
        p.standardError = err
        p.standardInput = FileHandle.nullDevice
        try p.run()
        p.waitUntilExit()
        try out.synchronize()
        try err.synchronize()
        guard p.terminationStatus == 0 else {
            let detail = (try? String(contentsOf: stderr, encoding: .utf8)) ?? ""
            throw Problem(message: "No se pudo leer el ZIP. \(detail.prefix(400))")
        }
        return output == nil ? try Data(contentsOf: stdout) : Data()
    }
    static func scan(source: URL, prefix: String) throws -> Scan {
        var groups: [String: [(String, URL?, String?)]] = [:]
        var wrapper: String?
        let rv = try source.resourceValues(forKeys: [.isDirectoryKey])
        if rv.isDirectory == true {
            let folders = try fm.contentsOfDirectory(at: source, includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey], options: [.skipsHiddenFiles])
            for folder in folders {
                let f = try folder.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
                guard f.isDirectory == true, f.isSymbolicLink != true, folder.lastPathComponent != "__MACOSX" else { continue }
                let key = folder.lastPathComponent
                groups[key] = []
                let files = try fm.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.isRegularFileKey, .isSymbolicLinkKey], options: [.skipsHiddenFiles])
                for file in files where file.pathExtension.lowercased() == "pdf" {
                    let f = try file.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey])
                    guard f.isRegularFile == true, f.isSymbolicLink != true else { continue }
                    groups[key, default: []].append((file.lastPathComponent, file, nil))
                }
            }
        } else {
            guard source.pathExtension.lowercased() == "zip" else { throw Problem(message: "Selecciona una carpeta o un archivo ZIP.") }
            let data = try runUnzip(["-Z", "-1", source.path])
            guard let listing = String(data: data, encoding: .utf8) else {
                throw Problem(message: "El ZIP contiene nombres con una codificación no compatible. Descomprímelo en Finder y selecciona la carpeta.")
            }
            var items: [(String, [String], Bool)] = []
            var seen = Set<String>()
            for line in listing.split(separator: "\n", omittingEmptySubsequences: true) {
                let raw = String(line)
                let dir = raw.hasSuffix("/")
                let parts = raw.split(separator: "/", omittingEmptySubsequences: false).map(String.init)
                let path = dir ? Array(parts.dropLast()) : parts
                guard !path.isEmpty, path.allSatisfy({ !$0.isEmpty && $0 != "." && $0 != ".." && safeName($0) && !$0.contains("\\") }),
                      !raw.hasPrefix("-") else {
                    throw Problem(message: "El ZIP contiene una ruta no compatible o insegura. Descomprímelo en Finder y revisa su estructura.")
                }
                if path.contains(where: { $0.hasPrefix(".") || $0 == "__MACOSX" }) { continue }
                guard seen.insert(raw).inserted else {
                    throw Problem(message: "El ZIP contiene rutas duplicadas: \(raw)")
                }
                items.append((raw, path, dir))
            }
            // Remove a single enclosing directory only when it has no direct PDFs
            // and at least one PDF is located in a child directory.
            let roots = Set(items.compactMap { $0.1.first })
            if roots.count == 1, let root = roots.first,
               !items.contains(where: { !$0.2 && $0.1.count == 2 && $0.1.last!.lowercased().hasSuffix(".pdf") }),
               items.contains(where: { !$0.2 && $0.1.count >= 3 && $0.1.last!.lowercased().hasSuffix(".pdf") }) {
                wrapper = root
            }
            for (raw, full, dir) in items {
                let parts = wrapper == nil ? full : Array(full.dropFirst())
                guard let key = parts.first else { continue }
                if (dir && parts.count >= 1) || parts.count >= 2 {
                    if groups[key] == nil { groups[key] = [] }
                }
                if !dir && parts.count == 2 && parts[1].lowercased().hasSuffix(".pdf") {
                    groups[key, default: []].append((parts[1], nil, raw))
                }
            }
        }
        var rows: [Entry] = []
        var missing: [String] = []
        for folder in sorted(Array(groups.keys)) {
            let name = student(folder)
            guard safeName(name) else { throw Problem(message: "Nombre de alumno no válido: \(folder)") }
            let files = groups[folder]!.sorted { $0.0.localizedStandardCompare($1.0) == .orderedAscending }
            if files.isEmpty { missing.append(folder); continue }
            for (i, file) in files.enumerated() {
                let suffix = files.count == 1 ? "" : " (\(i+1))"
                rows.append(Entry(student: name, source: file.0, output: "\(prefix) \(name)\(suffix).pdf", url: file.1, member: file.2))
            }
        }
        return Scan(rows: rows, missing: missing, wrapper: wrapper)
    }
    // Info-ZIP interprets member names as glob patterns. Escape every
    // metacharacter so that a single exact entry is selected.
    static func literalPattern(_ value: String) -> String {
        value.reduce(into: "") { result, c in
            if c == "[" { result += "[[]" }
            else if c == "]" { result.append(c) }
            else if c == "*" { result += "[*]" }
            else if c == "?" { result += "[?]" }
            else { result.append(c) }
        }
    }
    static func copy(scan: Scan, source: URL, destination: URL) -> Outcome {
        var result = Outcome()
        for row in scan.rows {
            let target = destination.appendingPathComponent(row.output, isDirectory: false)
            let temp = destination.appendingPathComponent(".organizador-" + UUID().uuidString)
            defer { try? fm.removeItem(at: temp) }
            do {
                if fm.fileExists(atPath: target.path) { result.skipped += 1; continue }
                if let url = row.url {
                    let rv = try url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey])
                    guard rv.isRegularFile == true, rv.isSymbolicLink != true else { throw Problem(message: "El archivo de origen cambió.") }
                    try fm.copyItem(at: url, to: temp)
                } else if let member = row.member {
                    _ = try runUnzip(["-p", source.path, literalPattern(member)], output: temp)
                } else { throw Problem(message: "No hay archivo de origen.") }
                // moveItem fails rather than overwriting an existing file.
                try fm.moveItem(at: temp, to: target)
                result.copied += 1
            } catch {
                if fm.fileExists(atPath: target.path) { result.skipped += 1 }
                else { result.errors.append("\(row.output): \(error.localizedDescription)") }
            }
        }
        return result
    }
}

@main
struct OrganizadorApp: App {
    var body: some Scene {
        WindowGroup("Organizador de entregas") {
            MainView().frame(minWidth: 740, minHeight: 610)
        }
        .commands { CommandGroup(replacing: .newItem) {} }
    }
}

struct MainView: View {
    @AppStorage("materia") private var subject = "AVT"
    @AppStorage("tipo") private var kind = "T"
    @State private var number = "1"
    @State private var source: URL?
    @State private var destination: URL?
    @State private var preview: Scan?
    @State private var busy = false
    @State private var targeted = false
    @State private var notice: Notice?
    @State private var outcome: Outcome?
    private var materia: String { subject.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var valid: Bool { !number.isEmpty && number.allSatisfy { $0.isASCII && $0.isNumber } && Organizer.safeName(materia) }
    private var prefix: String { "\(kind)\(number) \(materia)" }
    private var previewCount: Int { preview?.rows.count ?? 0 }
    var body: some View {
        VStack(alignment: .leading, spacing: 15) {
            HStack(spacing: 12) {
                Image(systemName: "folder.badge.plus").font(.system(size: 35)).foregroundColor(.accentColor)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Organizador de entregas").font(.system(size: 25, weight: .semibold))
                    Text("Extrae y renombra los PDF de tus alumnos en un solo paso.").foregroundColor(.secondary)
                }
                Spacer()
                Text("1.0").font(.caption).foregroundColor(.secondary)
            }
            GroupBox("Origen y destino") {
                VStack(spacing: 9) {
                    HStack {
                        Image(systemName: "folder").font(.title2)
                        VStack(alignment: .leading) {
                            Text(source?.lastPathComponent ?? "Arrastra una carpeta o un ZIP aquí").font(.headline)
                            Text(source?.path ?? "También puedes seleccionarlo desde Finder.").font(.caption).lineLimit(1).truncationMode(.middle).foregroundColor(.secondary)
                        }
                        Spacer()
                        Button("Seleccionar…") { chooseSource() }
                    }
                    .padding(9)
                    .background(RoundedRectangle(cornerRadius: 7).fill(targeted ? Color.accentColor.opacity(0.15) : Color.secondary.opacity(0.07)))
                    .onDrop(of: [UTType.fileURL], isTargeted: $targeted) { providers in
                        guard !busy, providers.count == 1, let provider = providers.first else { return false }
                        provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
                            let url = (item as? URL) ?? (item as? Data).flatMap { URL(dataRepresentation: $0, relativeTo: nil) }
                            DispatchQueue.main.async { if let url = url, !busy { setSource(url) } }
                        }
                        return true
                    }
                    HStack {
                        Image(systemName: "folder.fill").foregroundColor(.secondary)
                        Text(destination?.path ?? "Carpeta de salida").lineLimit(1).truncationMode(.middle)
                        Spacer()
                        Button("Elegir destino…") { chooseDestination() }
                    }.padding(.horizontal, 9)
                }.padding(5)
            }
            GroupBox("Datos de la entrega") {
                HStack(spacing: 15) {
                    Picker("Tipo", selection: $kind) { Text("Tarea").tag("T"); Text("Examen").tag("E") }.pickerStyle(.segmented).frame(width: 220)
                    Text("Número")
                    TextField("1", text: $number).textFieldStyle(.roundedBorder).frame(width: 55)
                    Text("Materia")
                    TextField("AVT", text: $subject).textFieldStyle(.roundedBorder)
                    Spacer(minLength: 0)
                }.padding(7)
            }
            HStack {
                Text("Vista previa").font(.headline)
                if let p = preview {
                    Text("\(p.rows.count) PDF · \(p.missing.count) carpetas sin PDF").font(.caption).foregroundColor(.secondary)
                }
                Spacer()
                Button("Revisar archivos") { scan() }.disabled(!valid || source == nil || busy)
            }
            if let p = preview {
                if let wrapper = p.wrapper { Text("Carpeta raíz del ZIP: \(wrapper)").font(.caption).foregroundColor(.secondary) }
                Table(p.rows) {
                    TableColumn("Alumno", value: \.student)
                    TableColumn("Original", value: \.source)
                    TableColumn("Nombre de salida", value: \.output)
                    TableColumn("Estado") { row in
                        if let d = destination, FileManager.default.fileExists(atPath: d.appendingPathComponent(row.output).path) {
                            Text("Existe").foregroundColor(.orange)
                        } else { Text("Listo").foregroundColor(.secondary) }
                    }.width(75)
                }.frame(minHeight: 160)
                if !p.missing.isEmpty {
                    DisclosureGroup("Carpetas sin PDF (\(p.missing.count))") {
                        ScrollView { Text(p.missing.joined(separator: "\n")).frame(maxWidth: .infinity, alignment: .leading).textSelection(.enabled) }.frame(maxHeight: 85)
                    }.font(.caption)
                }
            } else {
                VStack(spacing: 9) {
                    Image(systemName: "doc.on.doc").font(.system(size: 34)).foregroundColor(.secondary)
                    Text("Selecciona el origen y revisa los archivos.").foregroundColor(.secondary)
                    if valid { Text("Ejemplo: \(prefix) Pérez Juan.pdf").font(.system(.caption, design: .monospaced)) }
                }.frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            HStack {
                if busy { ProgressView().controlSize(.small); Text("Procesando…") }
                else if let o = outcome {
                    Text("\(o.copied) copiados · \(o.skipped) omitidos · \(o.errors.count) errores").foregroundColor(o.errors.isEmpty ? .secondary : .orange)
                    if let d = destination { Button("Mostrar en Finder") { NSWorkspace.shared.open(d) } }
                } else { Text("Los originales no se modifican.").foregroundColor(.secondary).font(.caption) }
                Spacer()
                Button("Organizar \(previewCount) PDF") { organize() }.buttonStyle(.borderedProminent).controlSize(.large).disabled(busy || !valid || previewCount == 0 || destination == nil)
            }
        }.padding(22)
        .disabled(busy)
        .onChange(of: subject) { _ in invalidate() }
        .onChange(of: number) { _ in invalidate() }
        .onChange(of: kind) { _ in invalidate() }
        .alert(item: $notice) { n in Alert(title: Text(n.title), message: Text(n.message), dismissButton: .default(Text("Aceptar"))) }
    }
    private func invalidate() { preview = nil; outcome = nil }
    private func chooseSource() {
        let p = NSOpenPanel()
        p.canChooseFiles = true; p.canChooseDirectories = true; p.allowsMultipleSelection = false
        p.allowedContentTypes = [.zip]
        if p.runModal() == .OK, let url = p.url { setSource(url) }
    }
    private func setSource(_ url: URL) {
        guard url.isFileURL else { return }
        let dir = (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true
        guard dir || url.pathExtension.lowercased() == "zip" else {
            notice = Notice(title: "Origen no válido", message: "Selecciona una carpeta o un ZIP."); return
        }
        source = url
        destination = dir ? url : url.deletingLastPathComponent()
        invalidate()
    }
    private func chooseDestination() {
        let p = NSOpenPanel(); p.canChooseFiles = false; p.canChooseDirectories = true
        p.canCreateDirectories = true; p.allowsMultipleSelection = false; p.directoryURL = destination
        if p.runModal() == .OK { destination = p.url; outcome = nil }
    }
    private func scan() {
        guard valid, let input = source else { return }
        let stem = prefix
        busy = true; outcome = nil; preview = nil
        DispatchQueue.global(qos: .userInitiated).async {
            let result = Result { try Organizer.scan(source: input, prefix: stem) }
            DispatchQueue.main.async {
                busy = false
                switch result {
                case .success(let value): preview = value
                case .failure(let error): notice = Notice(title: "No se pudo leer el origen", message: error.localizedDescription)
                }
            }
        }
    }
    private func organize() {
        guard let p = preview, let s = source, let d = destination else { return }
        busy = true
        DispatchQueue.global(qos: .userInitiated).async {
            let result = Organizer.copy(scan: p, source: s, destination: d)
            DispatchQueue.main.async {
                busy = false; outcome = result
                let detail = result.errors.prefix(8).joined(separator: "\n")
                notice = Notice(title: "Proceso terminado", message: "\(result.copied) PDF copiados\n\(result.skipped) archivos existentes omitidos\n\(p.missing.count) carpetas sin PDF\n\(result.errors.count) errores\n\n\(detail)")
            }
        }
    }
}
